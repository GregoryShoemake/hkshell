$script:PersistHost = '127.0.0.1'
$script:PersistPort = 47119

$script:PersistHost = '127.0.0.1'
$script:PersistPort = 47119

$script:PersistKeyPath = "$HOME/.hkshell/persist/secret.key"

<#
.SYNOPSIS
Creates the local encryption key. Run on ONE device, then copy the file.
#>
function New-PersistKey
{
    [CmdletBinding()]
    param([switch]$Help)
    ___start New-PersistKey
    if ($Help)
    { return ___return (Get-Help New-PersistKey -Full) 
    }

    if (Test-Path $script:PersistKeyPath)
    { Write-Warning 'Key already exists'; return ___return 
    }
    New-Item -ItemType Directory (Split-Path $script:PersistKeyPath) -Force | Out-Null
    $key = [Security.Cryptography.RandomNumberGenerator]::GetBytes(32)
    [IO.File]::WriteAllText($script:PersistKeyPath, [Convert]::ToBase64String($key))
    if ($IsLinux)
    { chmod 600 $script:PersistKeyPath 
    }
    return ___return
}

<#
.SYNOPSIS
Encrypts one value, bound to its key name.
#>
function Protect-PersistValue
{
    [CmdletBinding()]
    param([string]$Name, $Value, [switch]$Help)
    ___start Protect-PersistValue
    if ($Help)
    { return ___return (Get-Help Protect-PersistValue -Full) 
    }

    $key = [Convert]::FromBase64String((Get-Content $script:PersistKeyPath -Raw -ErrorAction Stop))
    $plain = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Value -Compress -Depth 10))
    $nonce = [Security.Cryptography.RandomNumberGenerator]::GetBytes(12)
    $cipher = [byte[]]::new($plain.Length)
    $tag = [byte[]]::new(16)
    $aes = [Security.Cryptography.AesGcm]::new($key, 16)
    try
    { $aes.Encrypt($nonce, $plain, $cipher, $tag, [Text.Encoding]::UTF8.GetBytes($Name)) 
    } finally
    { $aes.Dispose() 
    }

    return ___return @{
        persist_enc = 'A256GCM'
        n = [Convert]::ToBase64String($nonce)
        t = [Convert]::ToBase64String($tag)
        c = [Convert]::ToBase64String($cipher)
    }
}

<#
.SYNOPSIS
Decrypts an encrypted value; passes others through.
#>
function Unprotect-PersistValue
{
    [CmdletBinding()]
    param([string]$Name, $Value, [switch]$Help)
    ___start Unprotect-PersistValue
    if ($Help)
    { return ___return (Get-Help Unprotect-PersistValue -Full) 
    }
    if ($Value.persist_enc -ne 'A256GCM')
    { return ___return $Value 
    }

    $key = [Convert]::FromBase64String((Get-Content $script:PersistKeyPath -Raw -ErrorAction Stop))
    $cipher = [Convert]::FromBase64String($Value.c)
    $plain = [byte[]]::new($cipher.Length)
    $aes = [Security.Cryptography.AesGcm]::new($key, 16)
    try
    {
        $aes.Decrypt([Convert]::FromBase64String($Value.n), $cipher,
            [Convert]::FromBase64String($Value.t), $plain, [Text.Encoding]::UTF8.GetBytes($Name))
    } finally
    { $aes.Dispose() 
    }

    return ___return ([Text.Encoding]::UTF8.GetString($plain) | ConvertFrom-Json -NoEnumerate)
}


<#
.SYNOPSIS
Sends one raw command to the persist daemon and returns the reply line.
.PARAMETER Command
Command line, e.g. "PING" or "GET key".
.EXAMPLE
Invoke-PersistRaw "PING"
#>
function Invoke-PersistRaw
{
    [CmdletBinding(DefaultParameterSetName='Run')]
    param(
        [Parameter(Mandatory, Position=0, ParameterSetName='Run')][string]$Command,
        [Parameter(Mandatory, ParameterSetName='Help')][switch]$Help
    )
    ___start Invoke-PersistRaw
    if ($Help)
    { return ___return (Get-Help Invoke-PersistRaw -Full) 
    }
    ___debug "Command:$Command"

    $client = [System.Net.Sockets.TcpClient]::new()
    try
    {
        $client.ReceiveTimeout = 500
        $client.SendTimeout = 500
        $client.Connect($script:PersistHost, $script:PersistPort)
        $stream = $client.GetStream()
        $writer = [System.IO.StreamWriter]::new($stream)
        $reader = [System.IO.StreamReader]::new($stream)
        $writer.AutoFlush = $true
        $writer.WriteLine($Command)
        try
        {
            return ___return $reader.ReadLine()
        } catch
        {
            return ___return $_
        }
    } finally
    {
        $client.Dispose()
    }
}

<#
.SYNOPSIS
Saves each hashtable entry as a persisted key/value.
.PARAMETER Data
Keys and values to store.
.EXAMPLE
Set-Persist @{ theme = 'dark' }
#>
function Set-Persist
{
    [CmdletBinding(DefaultParameterSetName='Run')]
    param(
        [Parameter(Mandatory, Position=0, ParameterSetName='Run')][hashtable]$Data,
        [Parameter(ParameterSetName='Run')][switch]$Encrypt,
        [Parameter(Mandatory, ParameterSetName='Help')][switch]$Help
    )
    ___start Set-Persist
    if ($Help)
    { return ___return (Get-Help Set-Persist -Full) 
    }

    if ($Encrypt)
    {
        $sealed = @{}
        foreach ($k in $Data.Keys)
        { $sealed[$k] = Protect-PersistValue $k $Data[$k] 
        }
        $Data = $sealed
    }

    $json = $Data | ConvertTo-Json -Compress -Depth 10
    ___debug "Data:$json"
    return ___return ((Invoke-PersistRaw "SET $json") | ConvertFrom-Json)
}
New-Alias -Name psset -Value Set-Persist -Scope Global -Force -ErrorAction SilentlyContinue

<#
.SYNOPSIS
Lists all keys, values and sync states from the local store file.
.PARAMETER Path
Path to persist.json.
.EXAMPLE
Get-PersistAll
#>
function Get-PersistAll
{
    [CmdletBinding()]
    param(
        [string]$Path = "$HOME\.hkshell\persist\persist.json",
        [switch]$Help
    )
    ___start Get-PersistAll
    if ($Help)
    { return ___return (Get-Help Get-PersistAll -Full) 
    }
    ___debug "Path:$Path"

    if (-not (Test-Path $Path))
    { return ___return $null 
    }
    $store = Get-Content $Path -Raw | ConvertFrom-Json

    $all = $store.items.PSObject.Properties |
        Where-Object { -not $_.Value.deleted } |
        ForEach-Object {
            [pscustomobject]@{
                Key   = $_.Name
                Value = Unprotect-PersistValue $_.Name $_.Value.value
                State = $_.Value.sync_state
            }
        }
    return ___return $all
}

<#
.SYNOPSIS
Reads a persisted value, or $null if missing.
.PARAMETER Key
Key to read. If null all values are returned
.PARAMETER Meta
Include metadata (read/update counts, origin, sync state).
.EXAMPLE
Get-Persist theme -Meta
#>
function Get-Persist
{
    [CmdletBinding(DefaultParameterSetName='Run')]
    param(
        [Parameter(Position=0, ParameterSetName='Run')][string]$Key,
        [Parameter(ParameterSetName='Run')][switch]$Meta,
        [Parameter(Mandatory, ParameterSetName='Help')][switch]$Help
    )
    ___start Get-Persist
    if ($Help)
    { return ___return (Get-Help Get-Persist -Full) 
    }
    ___debug "Key:$Key Meta:$Meta"

    if ([string]::IsNullOrWhiteSpace($Key))
    {
        return ___return (Get-PersistAll)
    }

    $verb = if ($Meta)
    { 'META' 
    } else
    { 'GET' 
    }
    $raw = Invoke-PersistRaw "$verb $Key"
    if ([string]::IsNullOrWhiteSpace($raw) -or $raw -eq 'null')
    { return ___return $null 
    }
    $result = $raw | ConvertFrom-Json
    if ($Meta)
    { $result.value = Unprotect-PersistValue $Key $result.value 
    } else
    { $result = Unprotect-PersistValue $Key $result 
    }
    return ___return $result
}
New-Alias -Name psget -Value Get-Persist -Scope Global -Force -ErrorAction SilentlyContinue

<#
.SYNOPSIS
Deletes a persisted key.
.PARAMETER Key
Key to delete.
.EXAMPLE
Remove-Persist theme
#>
function Remove-Persist
{
    [CmdletBinding(DefaultParameterSetName='Run')]
    param(
        [Parameter(Mandatory, Position=0, ParameterSetName='Run')][string]$Key,
        [Parameter(Mandatory, ParameterSetName='Help')][switch]$Help
    )
    ___start Remove-Persist
    if ($Help)
    { return ___return (Get-Help Remove-Persist -Full) 
    }
    ___debug "Key:$Key"

    return ___return ((Invoke-PersistRaw "DEL $Key") | ConvertFrom-Json)
}
New-Alias -Name psrem -Value Remove-Persist -Scope Global -Force -ErrorAction SilentlyContinue

<#
.SYNOPSIS
Forces an immediate sync with the peer.
.EXAMPLE
Sync-PersistNow
#>
function Sync-PersistNow
{
    [CmdletBinding()]
    param([switch]$Help)
    ___start Sync-PersistNow
    if ($Help)
    { return ___return (Get-Help Sync-PersistNow -Full) 
    }

    return ___return ((Invoke-PersistRaw 'SYNC_NOW') | ConvertFrom-Json)
}

<#
.SYNOPSIS
Shows the persist cheat sheet and TCP API reference (alias: pshlp).
.EXAMPLE
pshlp
#>
function Show-PersistHelp
{
    [CmdletBinding()]
    param([switch]$Help)
    ___start Show-PersistHelp
    if ($Help)
    { return ___return (Get-Help Show-PersistHelp -Full) 
    }

    $sheet = [ordered]@{
        'Set-Persist @{ key = "value" }' = 'Save one or more values'
        'Get-Persist <key>'              = 'Read a value'
        'Get-Persist <key> -Meta'        = 'Read a value with metadata'
        'Remove-Persist <key>'           = 'Delete a key'
        'Sync-PersistNow'                = 'Sync with the peer now'
        'Invoke-PersistRaw "PING"'       = 'Check daemon and peer status'
        '<function> -Help'               = 'Full help for a function'
    }

    Write-Host "`nHKShell Persist" -ForegroundColor Cyan
    foreach ($item in $sheet.GetEnumerator())
    {
        Write-Host ("  {0,-34}" -f $item.Key) -ForegroundColor Yellow -NoNewline
        Write-Host $item.Value
    }

    Write-Host "`nAPI Reference (TCP $script:PersistPort, newline-delimited)" -ForegroundColor Cyan
    Write-Host @'
  PING                  -> {"ok":true,"node":"arch","peer_reachable":true,"pending":0}
  SET <json_object>     -> Merges keys, increments times_updated, marks sync_state
                           "pending", queues PendingOp, attempts immediate sync
  GET <key>             -> Raw JSON value or null; increments times_read in memory,
                           flushes periodically
  META <key>            -> times_updated, times_read, updated_at_ms, origin,
                           sync_state, value
  DEL <key>             -> Tombstones key for replication
  SYNC_NOW              -> Forces handshake and pending-queue flush
  HELLO <node_id> <seq> -> Internal peer handshake
  SYNC_OP <json>        -> Internal replication frame
'@
    return ___return
}
Set-Alias -Name pshlp -Value Show-PersistHelp

<#
.SYNOPSIS
Compares the local and Arch copies of the persist Zig source.
.EXAMPLE
Test-PersistSource -File src/main.zig
#>
function Test-PersistSource
{
    [CmdletBinding()]
    param(
        [string]$File = 'src/persist.zig',
        [string]$Remote = 'hks@192.168.1.41',
        [switch]$Help
    )
    ___start Test-PersistSource
    if ($Help)
    { return ___return (Get-Help Test-PersistSource -Full) 
    }
    ___debug "File:$File Remote:$Remote"

    $path = "C:/Users/grego/.hks/hkshell/modules/persist/$File"
    if (-not (Test-Path $path))
    { Write-Warning "Not found: $path"; return ___return $false 
    }

    $bytes = [byte[]]([IO.File]::ReadAllBytes($path) | Where-Object { $_ -ne 13 })
    $local = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))

    $out = ssh -o ConnectTimeout=5 $Remote "bash -c `"tr -d '\r' < /home/hks/hksmob/hkshell/modules/persist/$File | sha256sum`""
    $arch = if ($LASTEXITCODE -eq 0 -and $out)
    { (-split $out)[0] 
    }

    $text = Get-Content $path -Raw
    return ___return ([pscustomobject]@{
            Match       = if ($arch)
            { $local -eq $arch 
            } else
            { 'Arch unreachable' 
            }
            HandleLine  = $text -match 'fn handleLine\('
            FlushFixed  = [regex]::Matches($text, 'peerHandshakeAndFlush\(').Count -eq 3
        })
}

<#
.SYNOPSIS
Shows line differences between the local and Arch source. No output rows means a match.
.EXAMPLE
Compare-PersistSource
#>
function Compare-PersistSource
{
    [CmdletBinding()]
    param(
        [string]$File = 'src/persist.zig',
        [string]$Remote = 'hks@192.168.1.41',
        [switch]$Help
    )
    ___start Compare-PersistSource
    if ($Help)
    { return ___return (Get-Help Compare-PersistSource -Full) 
    }
    ___debug "File:$File Remote:$Remote"

    $tmp = New-TemporaryFile
    try
    {
        scp -q -o ConnectTimeout=5 "${Remote}:/home/hks/hksmob/hkshell/modules/persist/$File" $tmp.FullName
        if ($LASTEXITCODE -ne 0)
        { Write-Warning 'Copy failed'; return ___return 
        }

        $local = Get-Content "C:/Users/grego/.hks/hkshell/modules/persist/$File"
        $arch = Get-Content $tmp.FullName
        $diff = Compare-Object $local $arch -CaseSensitive
        if (-not $diff)
        { Write-Host 'Match' -ForegroundColor Green 
        }
        return ___return $diff
    } finally
    { Remove-Item $tmp -ErrorAction SilentlyContinue 
    }
}
