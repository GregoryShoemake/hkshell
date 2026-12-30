const std = @import("std");

const DEFAULT_PORT: u16 = 47119;
const ARCH_IP = "192.168.1.41";
const WIN11_IP = "192.168.1.42";

const SyncState = enum {
    synced,
    pending,

    pub fn asStr(self: SyncState) []const u8 {
        return switch (self) {
            .synced => "synced",
            .pending => "pending",
        };
    }
};

const PersistItem = struct {
    times_updated: u64 = 0,
    times_read: u64 = 0,
    updated_at_ms: i64 = 0,
    origin: []u8 = &.{},
    seq: u64 = 0,
    deleted: bool = false,
    sync_state: SyncState = .pending,
    raw_json: []u8,

    pub fn deinit(self: *PersistItem, alloc: std.mem.Allocator) void {
        if (self.origin.len > 0) alloc.free(self.origin);
        alloc.free(self.raw_json);
    }
};

const PendingOp = struct {
    op_id: u64,
    kind: enum { set, del },
    key: []u8,
    raw_json: []u8,
    updated_at_ms: i64,
    origin: []u8,
    seq: u64,
};

const Config = struct {
    node_id: []const u8,
    peer_ip: []const u8,
    port: u16 = DEFAULT_PORT,
    store_path: []const u8,
    dirty_reads_before_save: u64 = 25,
};

const Store = struct {
    alloc: std.mem.Allocator,
    io: std.Io,
    mutex: std.Io.Mutex = .init,
    map: std.StringHashMap(PersistItem),
    pending: std.ArrayList(PendingOp),
    seq: u64 = 0,
    reads_since_save: u64 = 0,
    peer_reachable: bool = false,
    cfg: Config,

    pub fn init(alloc: std.mem.Allocator, io: std.Io, cfg: Config) Store {
        return .{
            .alloc = alloc,
            .io = io,
            .map = std.StringHashMap(PersistItem).init(alloc),
            .pending = .empty,
            .cfg = cfg,
        };
    }

    pub fn deinit(self: *Store) void {
        var it = self.map.iterator();
        while (it.next()) |entry| {
            self.alloc.free(entry.key_ptr.*);
            entry.value_ptr.deinit(self.alloc);
        }
        self.map.deinit();

        for (self.pending.items) |*op| {
            self.alloc.free(op.key);
            self.alloc.free(op.raw_json);
            self.alloc.free(op.origin);
        }
        self.pending.deinit(self.alloc);
    }

    fn nowMs(io: std.Io) i64 {
        const ts = std.Io.Clock.now(.real, io);
        return @intCast(@divFloor(ts.nanoseconds, std.time.ns_per_ms));
    }
    pub fn load(self: *Store) !void {
        try self.mutex.lock(self.io);
        defer self.mutex.unlock(self.io);

        const dir_path = std.fs.path.dirname(self.cfg.store_path) orelse return;
        const base_name = std.fs.path.basename(self.cfg.store_path);

        var dir = std.Io.Dir.openDirAbsolute(self.io, dir_path, .{}) catch |err| switch (err) {
            error.FileNotFound => return,
            else => return err,
        };
        defer dir.close(self.io);

        const data = dir.readFileAlloc(self.io, base_name, self.alloc, .limited(16 * 1024 * 1024)) catch |err| switch (err) {
            error.FileNotFound => return,
            else => return err,
        };
        defer self.alloc.free(data);

        var parsed = try std.json.parseFromSlice(std.json.Value, self.alloc, data, .{});
        defer parsed.deinit();
        if (parsed.value != .object) return;

        if (parsed.value.object.get("seq")) |s| {
            if (s == .integer and s.integer >= 0) self.seq = @intCast(s.integer);
        }

        if (parsed.value.object.get("items")) |items_val| {
            if (items_val == .object) {
                var it = items_val.object.iterator();
                while (it.next()) |entry| {
                    const obj = entry.value_ptr.object;
                    const times_updated: u64 = @intCast((obj.get("times_updated") orelse continue).integer);
                    const times_read: u64 = @intCast((obj.get("times_read") orelse continue).integer);
                    const updated_at_ms: i64 = (obj.get("updated_at_ms") orelse continue).integer;
                    const item_seq: u64 = @intCast((obj.get("seq") orelse continue).integer);
                    const deleted = if (obj.get("deleted")) |d| d == .bool and d.bool else false;
                    const origin_str = if (obj.get("origin")) |o| if (o == .string) o.string else self.cfg.node_id else self.cfg.node_id;
                    const state_str = if (obj.get("sync_state")) |st| if (st == .string) st.string else "synced" else "synced";
                    const sync_state: SyncState = if (std.mem.eql(u8, state_str, "pending")) .pending else .synced;

                    const val = obj.get("value") orelse continue;
                    const raw_json = try std.json.Stringify.valueAlloc(self.alloc, val, .{});
                    const key_copy = try self.alloc.dupe(u8, entry.key_ptr.*);
                    const origin_copy = try self.alloc.dupe(u8, origin_str);

                    try self.map.put(key_copy, .{
                        .times_updated = times_updated,
                        .times_read = times_read,
                        .updated_at_ms = updated_at_ms,
                        .origin = origin_copy,
                        .seq = item_seq,
                        .deleted = deleted,
                        .sync_state = sync_state,
                        .raw_json = raw_json,
                    });
                }
            }
        }

        if (parsed.value.object.get("pending")) |pend_val| {
            if (pend_val == .array) {
                for (pend_val.array.items) |elem| {
                    if (elem != .object) continue;
                    const o = elem.object;
                    const kind_str = if (o.get("kind")) |k| if (k == .string) k.string else "set" else "set";
                    const key_val = o.get("key") orelse continue;
                    if (key_val != .string) continue;
                    const key_str = key_val.string;
                    const origin_str = if (o.get("origin")) |k| if (k == .string) k.string else self.cfg.node_id else self.cfg.node_id;
                    const raw_json = if (o.get("raw_json")) |r|
                        try std.json.Stringify.valueAlloc(self.alloc, r, .{})
                    else
                        try self.alloc.dupe(u8, "null");

                    try self.pending.append(self.alloc, .{
                        .op_id = @intCast((o.get("op_id") orelse continue).integer),
                        .kind = if (std.mem.eql(u8, kind_str, "del")) .del else .set,
                        .key = try self.alloc.dupe(u8, key_str),
                        .raw_json = raw_json,
                        .updated_at_ms = (o.get("updated_at_ms") orelse continue).integer,
                        .origin = try self.alloc.dupe(u8, origin_str),
                        .seq = @intCast((o.get("seq") orelse continue).integer),
                    });
                }
            }
        }
    }

    pub fn saveLocked(self: *Store) !void {
        const dir_path = std.fs.path.dirname(self.cfg.store_path) orelse return error.InvalidPath;
        const base_name = std.fs.path.basename(self.cfg.store_path);

        try std.Io.Dir.cwd().createDirPath(self.io, dir_path);
        var dir = try std.Io.Dir.openDirAbsolute(self.io, dir_path, .{});
        defer dir.close(self.io);

        var out: std.Io.Writer.Allocating = .init(self.alloc);
        defer out.deinit();
        const w = &out.writer;

        try w.print("{{\"node\":\"{s}\",\"seq\":{d},\"items\":{{", .{ self.cfg.node_id, self.seq });
        var first = true;
        var it = self.map.iterator();
        while (it.next()) |entry| {
            if (!first) try w.writeByte(',');
            first = false;
            const item = entry.value_ptr.*;
            try std.json.Stringify.encodeJsonString(entry.key_ptr.*, .{}, w);
            try w.print(
                ":{{\"times_updated\":{d},\"times_read\":{d},\"updated_at_ms\":{d},\"origin\":",
                .{ item.times_updated, item.times_read, item.updated_at_ms },
            );
            try std.json.Stringify.encodeJsonString(item.origin, .{}, w);
            try w.print(
                ",\"seq\":{d},\"deleted\":{},\"sync_state\":\"{s}\",\"value\":{s}}}",
                .{ item.seq, item.deleted, item.sync_state.asStr(), item.raw_json },
            );
        }
        try w.writeAll("},\"pending\":[");
        for (self.pending.items, 0..) |op, idx| {
            if (idx > 0) try w.writeByte(',');
            try w.print(
                "{{\"op_id\":{d},\"kind\":\"{s}\",\"key\":",
                .{ op.op_id, if (op.kind == .del) "del" else "set" },
            );
            try std.json.Stringify.encodeJsonString(op.key, .{}, w);
            try w.print(",\"raw_json\":{s},\"updated_at_ms\":{d},\"origin\":", .{ op.raw_json, op.updated_at_ms });
            try std.json.Stringify.encodeJsonString(op.origin, .{}, w);
            try w.print(",\"seq\":{d}}}", .{op.seq});
        }
        try w.writeAll("]}\n");

        const tmp_name = "persist.json.tmp";
        try dir.writeFile(self.io, .{ .sub_path = tmp_name, .data = out.written() });
        try std.Io.Dir.rename(dir, tmp_name, dir, base_name, self.io);
        self.reads_since_save = 0;
    }

    fn enqueuePendingLocked(
        self: *Store,
        kind: @TypeOf(@as(PendingOp, undefined).kind),
        key: []const u8,
        raw_json: []const u8,
        updated_at_ms: i64,
        origin: []const u8,
        seq: u64,
    ) !void {
        try self.pending.append(self.alloc, .{
            .op_id = seq,
            .kind = kind,
            .key = try self.alloc.dupe(u8, key),
            .raw_json = try self.alloc.dupe(u8, raw_json),
            .updated_at_ms = updated_at_ms,
            .origin = try self.alloc.dupe(u8, origin),
            .seq = seq,
        });
    }

    pub fn setJsonObject(self: *Store, json_line: []const u8, updated_keys: *std.ArrayList([]u8)) !bool {
        var parsed = try std.json.parseFromSlice(std.json.Value, self.alloc, json_line, .{});
        defer parsed.deinit();
        if (parsed.value != .object) return error.ExpectedJsonObject;

        const now_ms = nowMs(self.io);

        try self.mutex.lock(self.io);
        defer self.mutex.unlock(self.io);

        var it = parsed.value.object.iterator();
        while (it.next()) |entry| {
            const raw_json = try std.json.Stringify.valueAlloc(self.alloc, entry.value_ptr.*, .{});
            errdefer self.alloc.free(raw_json);

            self.seq += 1;
            const op_seq = self.seq;

            if (self.map.getPtr(entry.key_ptr.*)) |existing| {
                self.alloc.free(existing.raw_json);
                existing.raw_json = raw_json;
                existing.times_updated += 1;
                existing.updated_at_ms = now_ms;
                existing.seq = op_seq;
                existing.deleted = false;
                existing.sync_state = .pending;
                self.alloc.free(existing.origin);
                existing.origin = try self.alloc.dupe(u8, self.cfg.node_id);
            } else {
                const key_copy = try self.alloc.dupe(u8, entry.key_ptr.*);
                try self.map.put(key_copy, .{
                    .times_updated = 1,
                    .times_read = 0,
                    .updated_at_ms = now_ms,
                    .origin = try self.alloc.dupe(u8, self.cfg.node_id),
                    .seq = op_seq,
                    .deleted = false,
                    .sync_state = .pending,
                    .raw_json = raw_json,
                });
            }

            try updated_keys.append(self.alloc, try self.alloc.dupe(u8, entry.key_ptr.*));
            try self.enqueuePendingLocked(.set, entry.key_ptr.*, raw_json, now_ms, self.cfg.node_id, op_seq);
        }

        try self.saveLocked();
        return self.pending.items.len > 0;
    }

    pub fn getValueAlloc(self: *Store, key: []const u8) ![]u8 {
        try self.mutex.lock(self.io);
        defer self.mutex.unlock(self.io);

        if (self.map.getPtr(key)) |item| {
            if (item.deleted) return self.alloc.dupe(u8, "null");
            item.times_read += 1;
            self.reads_since_save += 1;
            if (self.reads_since_save >= self.cfg.dirty_reads_before_save) {
                self.saveLocked() catch {};
            }
            return self.alloc.dupe(u8, item.raw_json);
        }
        return self.alloc.dupe(u8, "null");
    }

    pub fn getMetaAlloc(self: *Store, key: []const u8) ![]u8 {
        try self.mutex.lock(self.io);
        defer self.mutex.unlock(self.io);

        if (self.map.getPtr(key)) |item| {
            if (item.deleted) return self.alloc.dupe(u8, "null");
            return std.fmt.allocPrint(
                self.alloc,
                "{{\"times_updated\":{d},\"times_read\":{d},\"updated_at_ms\":{d},\"origin\":\"{s}\",\"sync_state\":\"{s}\",\"value\":{s}}}",
                .{ item.times_updated, item.times_read, item.updated_at_ms, item.origin, item.sync_state.asStr(), item.raw_json },
            );
        }
        return self.alloc.dupe(u8, "null");
    }

    pub fn deleteKey(self: *Store, key: []const u8) !bool {
        const now_ms = nowMs(self.io);
        try self.mutex.lock(self.io);
        defer self.mutex.unlock(self.io);

        const item = self.map.getPtr(key) orelse return false;
        self.seq += 1;
        item.deleted = true;
        item.updated_at_ms = now_ms;
        item.seq = self.seq;
        item.sync_state = .pending;
        self.alloc.free(item.origin);
        item.origin = try self.alloc.dupe(u8, self.cfg.node_id);

        try self.enqueuePendingLocked(.del, key, "null", now_ms, self.cfg.node_id, item.seq);
        try self.saveLocked();
        return true;
    }

    pub fn applyRemoteOp(
        self: *Store,
        kind_set: bool,
        key: []const u8,
        raw_json: []const u8,
        updated_at_ms: i64,
        origin: []const u8,
        op_seq: u64,
    ) !void {
        try self.mutex.lock(self.io);
        defer self.mutex.unlock(self.io);

        if (self.map.getPtr(key)) |existing| {
            const incoming_newer = (updated_at_ms > existing.updated_at_ms) or
                (updated_at_ms == existing.updated_at_ms and op_seq > existing.seq);
            if (!incoming_newer) return;

            self.alloc.free(existing.raw_json);
            existing.raw_json = try self.alloc.dupe(u8, raw_json);
            existing.deleted = !kind_set;
            existing.updated_at_ms = updated_at_ms;
            existing.seq = op_seq;
            existing.sync_state = .synced;
            if (kind_set) existing.times_updated += 1;
            self.alloc.free(existing.origin);
            existing.origin = try self.alloc.dupe(u8, origin);
        } else {
            const key_copy = try self.alloc.dupe(u8, key);
            try self.map.put(key_copy, .{
                .times_updated = if (kind_set) 1 else 0,
                .times_read = 0,
                .updated_at_ms = updated_at_ms,
                .origin = try self.alloc.dupe(u8, origin),
                .seq = op_seq,
                .deleted = !kind_set,
                .sync_state = .synced,
                .raw_json = try self.alloc.dupe(u8, raw_json),
            });
        }
        try self.saveLocked();
    }

    pub fn markSyncedForKey(self: *Store, key: []const u8) void {
        self.mutex.lock(self.io) catch return;
        defer self.mutex.unlock(self.io);
        if (self.map.getPtr(key)) |item| {
            item.sync_state = .synced;
        }
    }
};

fn writeAllStream(stream: *std.Io.net.Stream, io: std.Io, data: []const u8) !void {
    var buf: [4096]u8 = undefined;
    var sw = stream.writer(io, &buf);
    try sw.interface.writeAll(data);
    try sw.interface.flush();
}

fn readStream(stream: *std.Io.net.Stream, io: std.Io, buf: []u8) !usize {
    var iov = [_][]u8{buf};
    return stream.read(io, &iov);
}

fn peerHandshakeAndFlush(store: *Store, alloc: std.mem.Allocator) void {
    const addr = std.Io.net.IpAddress.parseIp4(store.cfg.peer_ip, store.cfg.port) catch return;
    var stream = addr.connect(store.io, .{ .mode = .stream }) catch {
        store.mutex.lock(store.io) catch return;
        store.peer_reachable = false;
        store.mutex.unlock(store.io);
        return;
    };
    defer stream.close(store.io);

    store.mutex.lock(store.io) catch return;
    const local_seq = store.seq;
    store.mutex.unlock(store.io);

    const hello = std.fmt.allocPrint(alloc, "HELLO {s} {d}\n", .{ store.cfg.node_id, local_seq }) catch return;
    defer alloc.free(hello);
    writeAllStream(&stream, store.io, hello) catch return;

    var resp_buf: [256]u8 = undefined;
    const n = readStream(&stream, store.io, &resp_buf) catch return;
    if (n == 0 or !std.mem.startsWith(u8, resp_buf[0..n], "HELLO_OK")) return;

    var ops_copy: std.ArrayList(PendingOp) = .empty;
    defer {
        for (ops_copy.items) |*op| {
            alloc.free(op.key);
            alloc.free(op.raw_json);
            alloc.free(op.origin);
        }
        ops_copy.deinit(alloc);
    }

    store.mutex.lock(store.io) catch return;
    store.peer_reachable = true;
    for (store.pending.items) |op| {
        ops_copy.append(alloc, .{
            .op_id = op.op_id,
            .kind = op.kind,
            .key = alloc.dupe(u8, op.key) catch continue,
            .raw_json = alloc.dupe(u8, op.raw_json) catch continue,
            .updated_at_ms = op.updated_at_ms,
            .origin = alloc.dupe(u8, op.origin) catch continue,
            .seq = op.seq,
        }) catch continue;
    }
    store.mutex.unlock(store.io);

    var acked_ids: std.ArrayList(u64) = .empty;
    defer acked_ids.deinit(alloc);

    for (ops_copy.items) |op| {
        const frame = std.fmt.allocPrint(
            alloc,
            "SYNC_OP {{\"kind\":\"{s}\",\"key\":\"{s}\",\"raw_json\":{s},\"updated_at_ms\":{d},\"origin\":\"{s}\",\"seq\":{d}}}\n",
            .{ if (op.kind == .del) "del" else "set", op.key, op.raw_json, op.updated_at_ms, op.origin, op.seq },
        ) catch continue;
        defer alloc.free(frame);

        writeAllStream(&stream, store.io, frame) catch break;
        const ack_n = readStream(&stream, store.io, &resp_buf) catch break;
        if (ack_n > 0 and std.mem.indexOf(u8, resp_buf[0..ack_n], "\"ok\":true") != null) {
            acked_ids.append(alloc, op.op_id) catch {};
            store.markSyncedForKey(op.key);
        } else {
            break;
        }
    }

    if (acked_ids.items.len > 0) {
        store.mutex.lock(store.io) catch return;
        defer store.mutex.unlock(store.io);

        var i: usize = 0;
        while (i < store.pending.items.len) {
            var found = false;
            for (acked_ids.items) |id| {
                if (store.pending.items[i].op_id == id) {
                    found = true;
                    break;
                }
            }
            if (found) {
                const removed = store.pending.orderedRemove(i);
                alloc.free(removed.key);
                alloc.free(removed.raw_json);
                alloc.free(removed.origin);
            } else {
                i += 1;
            }
        }
        store.saveLocked() catch {};
    }
}

fn syncLoop(store: *Store) void {
    while (true) {
        peerHandshakeAndFlush(store, store.alloc);
        std.Io.sleep(store.io, .fromSeconds(5), .awake) catch {};
    }
}

fn handleLine(store: *Store, stream: *std.Io.net.Stream, line: []const u8) void {
    const alloc = store.alloc;

    if (std.mem.eql(u8, line, "PING")) {
        store.mutex.lock(store.io) catch return;
        const reachable = store.peer_reachable;
        const pend = store.pending.items.len;
        store.mutex.unlock(store.io);
        const resp = std.fmt.allocPrint(
            alloc,
            "{{\"ok\":true,\"node\":\"{s}\",\"peer_reachable\":{},\"pending\":{d}}}\n",
            .{ store.cfg.node_id, reachable, pend },
        ) catch return;
        defer alloc.free(resp);
        writeAllStream(stream, store.io, resp) catch {};
        return;
    }

    if (std.mem.startsWith(u8, line, "HELLO ")) {
        store.mutex.lock(store.io) catch return;
        const current_seq = store.seq;
        store.mutex.unlock(store.io);

        const resp = std.fmt.allocPrint(alloc, "HELLO_OK {s} {d}\n", .{ store.cfg.node_id, current_seq }) catch return;
        defer alloc.free(resp);
        writeAllStream(stream, store.io, resp) catch {};
        return;
    }

    if (std.mem.startsWith(u8, line, "SYNC_OP ")) {
        const payload = line["SYNC_OP ".len..];
        var parsed = std.json.parseFromSlice(std.json.Value, alloc, payload, .{}) catch {
            writeAllStream(stream, store.io, "{\"ok\":false,\"error\":\"bad_json\"}\n") catch {};
            return;
        };
        defer parsed.deinit();
        const obj = parsed.value.object;
        const kind_str = obj.get("kind").?.string;
        const key = obj.get("key").?.string;
        const raw_json = std.json.Stringify.valueAlloc(alloc, obj.get("raw_json").?, .{}) catch return;
        defer alloc.free(raw_json);
        const updated_at_ms = obj.get("updated_at_ms").?.integer;
        const origin = obj.get("origin").?.string;
        const op_seq: u64 = @intCast(obj.get("seq").?.integer);

        store.applyRemoteOp(std.mem.eql(u8, kind_str, "set"), key, raw_json, updated_at_ms, origin, op_seq) catch {
            writeAllStream(stream, store.io, "{\"ok\":false,\"error\":\"apply_failed\"}\n") catch {};
            return;
        };
        writeAllStream(stream, store.io, "{\"ok\":true}\n") catch {};
        return;
    }

    if (std.mem.startsWith(u8, line, "SET ")) {
        const payload = line["SET ".len..];
        var keys: std.ArrayList([]u8) = .empty;
        defer {
            for (keys.items) |k| alloc.free(k);
            keys.deinit(alloc);
        }
        _ = store.setJsonObject(payload, &keys) catch {
            writeAllStream(stream, store.io, "{\"ok\":false,\"error\":\"invalid_set\"}\n") catch {};
            return;
        };
        peerHandshakeAndFlush(store, alloc);

        store.mutex.lock(store.io) catch return;
        const has_pending = store.pending.items.len > 0;
        store.mutex.unlock(store.io);

        const resp = std.fmt.allocPrint(alloc, "{{\"ok\":true,\"pending\":{}}}\n", .{has_pending}) catch return;
        defer alloc.free(resp);
        writeAllStream(stream, store.io, resp) catch {};
        return;
    }

    if (std.mem.startsWith(u8, line, "GET ")) {
        const key = std.mem.trim(u8, line["GET ".len..], " ");
        const val = store.getValueAlloc(key) catch return;
        defer alloc.free(val);
        writeAllStream(stream, store.io, val) catch {};
        writeAllStream(stream, store.io, "\n") catch {};
        return;
    }

    if (std.mem.startsWith(u8, line, "META ")) {
        const key = std.mem.trim(u8, line["META ".len..], " ");
        const meta = store.getMetaAlloc(key) catch return;
        defer alloc.free(meta);
        writeAllStream(stream, store.io, meta) catch {};
        writeAllStream(stream, store.io, "\n") catch {};
        return;
    }

    if (std.mem.startsWith(u8, line, "DEL ")) {
        const key = std.mem.trim(u8, line["DEL ".len..], " ");
        const deleted = store.deleteKey(key) catch false;
        peerHandshakeAndFlush(store, alloc);
        const resp = std.fmt.allocPrint(alloc, "{{\"ok\":true,\"deleted\":{}}}\n", .{deleted}) catch return;
        defer alloc.free(resp);
        writeAllStream(stream, store.io, resp) catch {};
        return;
    }

    if (std.mem.eql(u8, line, "SYNC_NOW")) {
        peerHandshakeAndFlush(store, alloc);
        store.mutex.lock(store.io) catch return;
        const rem = store.pending.items.len;
        const reach = store.peer_reachable;
        store.mutex.unlock(store.io);
        const resp = std.fmt.allocPrint(alloc, "{{\"ok\":true,\"peer_reachable\":{},\"remaining\":{d}}}\n", .{ reach, rem }) catch return;
        defer alloc.free(resp);
        writeAllStream(stream, store.io, resp) catch {};
        return;
    }

    writeAllStream(stream, store.io, "{\"ok\":false,\"error\":\"unknown_command\"}\n") catch {};
}

fn handleClient(store: *Store, stream_in: std.Io.net.Stream) void {
    var stream = stream_in;
    defer stream.close(store.io);

    var buf: [64 * 1024]u8 = undefined;
    var sr = stream.reader(store.io, &buf);
    while (true) {
        const raw = (sr.interface.takeDelimiter('\n') catch return) orelse return;
        handleLine(store, &stream, std.mem.trimEnd(u8, raw, "\r"));
    }
}

fn defaultStorePathAlloc(alloc: std.mem.Allocator, environ_map: *std.process.Environ.Map) ![]u8 {
    const home = environ_map.get("USERPROFILE") orelse
        environ_map.get("HOME") orelse
        return error.NoHomeDir;
    return std.fs.path.join(alloc, &.{ home, ".hkshell", "persist", "persist.json" });
}

pub fn main(init: std.process.Init) !void {
    const alloc = init.gpa;
    const io = init.io;

    var args = try init.minimal.args.iterateAllocator(alloc);
    defer args.deinit();
    _ = args.next();

    var node_id: []const u8 = "arch";
    var peer_ip: []const u8 = WIN11_IP;
    var port: u16 = DEFAULT_PORT;
    var store_path = try defaultStorePathAlloc(alloc, init.environ_map);
    defer alloc.free(store_path);

    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--node-id")) {
            node_id = args.next() orelse node_id;
        } else if (std.mem.eql(u8, arg, "--peer")) {
            peer_ip = args.next() orelse peer_ip;
        } else if (std.mem.eql(u8, arg, "--port")) {
            port = try std.fmt.parseInt(u16, args.next() orelse "47119", 10);
        } else if (std.mem.eql(u8, arg, "--store")) {
            alloc.free(store_path);
            store_path = try alloc.dupe(u8, args.next() orelse continue);
        }
    }

    if (std.mem.eql(u8, node_id, "win11") and std.mem.eql(u8, peer_ip, WIN11_IP)) {
        peer_ip = ARCH_IP;
    }

    var store = Store.init(alloc, io, .{
        .node_id = node_id,
        .peer_ip = peer_ip,
        .port = port,
        .store_path = store_path,
    });
    defer store.deinit();

    try store.load();
    try store.saveLocked();

    const sync_thread = try std.Thread.spawn(.{}, syncLoop, .{&store});
    sync_thread.detach();

    const addr = try std.Io.net.IpAddress.parseIp4("0.0.0.0", port);
    var server = try addr.listen(io, .{ .reuse_address = true });
    defer server.deinit(io);

    while (true) {
        const stream = server.accept(io) catch continue;
        const t = std.Thread.spawn(.{}, handleClient, .{ &store, stream }) catch {
            stream.close(io);
            continue;
        };
        t.detach();
    }
}
