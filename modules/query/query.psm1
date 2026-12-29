function ConvertTo-BytesString ($bytes)
{
    $units = [ordered]@{ PB=1PB; TB=1TB; GB=1GB; MB=1MB; KB=1KB }
    foreach ($k in $units.Keys)
    {
        if ($bytes -gt $units[$k])
        { return "$([Math]::Round($bytes / $units[$k], 3)) $k"
        }
    }
    "$bytes bytes"
}

function Get-DirectorySum
{
    [CmdletBinding()]
    param (
        [Parameter(Position = 0, ValueFromPipeline = $true)]
        $Directory,
        [switch]$ls,
        [switch]$string
    )

    begin
    {
        $targets = [System.Collections.Generic.List[object]]::new()
    }

    process
    {
        if ($null -eq $Directory)
        {
            $targets.Add((Get-Location).Path)
            return
        }

        if ($Directory -is [System.Array])
        {
            foreach ($item in $Directory)
            {
                if ($null -ne $item)
                { $targets.Add($item)
                }
            }
        } else
        {
            $targets.Add($Directory)
        }
    }

    end
    {
        $sumEntry = {
            param($target)

            if ($target -is [System.IO.FileInfo])
            {
                return [PSCustomObject]@{
                    Name  = $target.Name
                    Bytes = [int64]$target.Length
                }
            }

            $path = if ($target -is [System.IO.DirectoryInfo])
            {
                $target.FullName
            } else
            {
                [string]$target
            }

            $resolved = (Resolve-Path -LiteralPath $path -ErrorAction SilentlyContinue)?.Path
            if (-not $resolved)
            {
                Write-Warning "Path not found: $path"
                return $null
            }

            $item = Get-Item -LiteralPath $resolved -Force -ErrorAction SilentlyContinue
            if ($item -is [System.IO.FileInfo])
            {
                return [PSCustomObject]@{
                    Name  = $item.Name
                    Bytes = [int64]$item.Length
                }
            }

            $measure = Get-ChildItem -LiteralPath $resolved -Recurse -Force -File -ErrorAction SilentlyContinue |
                Measure-Object -Property Length -Sum

            $bytes = [int64]($measure.Sum ?? 0)
            return [PSCustomObject]@{
                Name  = $item.Name
                Bytes = $bytes
            }
        }

        $formatBytes = {
            param([int64]$bytes)
            if (Get-Command ConvertTo-BytesString -ErrorAction SilentlyContinue)
            {
                return (ConvertTo-BytesString $bytes)
            }
            return "$bytes B"
        }

        if ($ls)
        {
            $entries = foreach ($t in $targets)
            {
                $basePath = if ($t -is [System.IO.DirectoryInfo])
                { $t.FullName
                } elseif ($t -is [System.IO.FileInfo])
                { $t.DirectoryName
                } else
                { [string]$t
                }

                foreach ($child in (Get-ChildItem -LiteralPath $basePath -Force -ErrorAction SilentlyContinue))
                {
                    $entry = & $sumEntry $child
                    if ($null -eq $entry)
                    { continue
                    }

                    $displayVal = if ($string)
                    { & $formatBytes $entry.Bytes
                    } else
                    { $entry.Bytes
                    }
                    $name = $entry.Name
                    if ($name.Length -gt 25)
                    {
                        $name = $name.Substring(0, 25)
                    } else
                    {
                        $name = $name.PadRight(25, '.')
                    }
                    Write-Host "$name $displayVal"
                }
            }
            return
        }

        if ($targets.Count -eq 1)
        {
            $entry = & $sumEntry $targets[0]
            if ($null -eq $entry)
            { return $null
            }
            return $(if ($string)
                { & $formatBytes $entry.Bytes
                } else
                { $entry.Bytes
                })
        }

        $results = foreach ($t in $targets)
        {
            $entry = & $sumEntry $t
            if ($null -eq $entry)
            { continue
            }
            [PSCustomObject]@{
                Name  = $entry.Name
                Bytes = $entry.Bytes
                Size  = & $formatBytes $entry.Bytes
            }
        }
        return $results
    }
}
New-Alias -Name dirsum -Value Get-DirectorySum -Scope Global -Force

function Get-AllVolumes
{
    [CmdletBinding()]
    param (
        [Parameter()]
        [switch]
        $info,
        [Parameter()]
        [switch]
        $forceWMI,
        [Parameter()]
        [string]$expand
    )

    if ($info)
    {
        $i = @'
.SYNOPSIS
    Attempts to return a list of all volumes that are fixed/removable and have assigned drive letters.

    On Windows PowerShell 5.1 and PowerShell 7+ (pwsh), tries Get-Volume first, then falls back
    to Get-CimInstance / Get-WmiObject Win32_Volume when needed. On Linux, enumerates block
    devices from /sys/block and /dev.

    Return value is a hashtable:
    @{ Function = "Get-Volume"; Volumes = $volumes }
    @{ Function = "Get-CimInstance"; Volumes = $volumes }
    @{ Function = "Get-WmiObject"; Volumes = $volumes }
    @{ Function = "LinuxBlockDevices"; Volumes = $volumes }

.PARAMS
    -forceWMI   Forces CIM/WMI Win32_Volume query instead of Get-Volume.
    -expand     Returns "Volumes" (v/vol/volumes) or "Function" (f/fn/func/function).
'@
        OutInfo $i
        return
    }

    $selectReturn = {
        param([string]$fnName, $vols)
        $hash = @{ Function = $fnName; Volumes = $vols }
        if ([string]::IsNullOrWhiteSpace($expand))
        {
            return $hash
        }

        switch -Regex ($expand.ToLowerInvariant())
        {
            '^v(s|ol(s|ume(s)?)?)?$'
            { return $hash.Volumes
            }
            '^f(o{2}|u?n(c(tion)?)?)?$'
            { return $hash.Function
            }
            default
            {
                Write-Warning "Unrecognized argument for -expand: $expand"
                return $hash
            }
        }
    }

    $isWindowsHost = if ($null -ne (Get-Variable -Name IsWindows -ErrorAction SilentlyContinue))
    {
        [bool]$IsWindows
    } else
    {
        $true
    }

    $isLinuxHost = if ($null -ne (Get-Variable -Name IsLinux -ErrorAction SilentlyContinue))
    {
        [bool]$IsLinux
    } else
    {
        $false
    }

    if ($isLinuxHost)
    {
        $devs = Get-ChildItem -Path /dev -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -match '^(sd|nvme|vd|xvd|mmcblk).*[0-9p]'
        }
        return (& $selectReturn 'LinuxBlockDevices' @($devs))
    }

    if (-not $isWindowsHost)
    {
        Write-Warning "Get-AllVolumes: unsupported OS platform."
        return (& $selectReturn 'Unsupported' @())
    }

    $queryCimOrWmi = {
        if (Get-Command -Name Get-CimInstance -ErrorAction SilentlyContinue)
        {
            $vols = Get-CimInstance -ClassName Win32_Volume -ErrorAction Stop | Where-Object {
                ($_.DriveLetter -match '^[A-Za-z]:?$') -and
                (@('NTFS', 'FAT32', 'EXFAT') -contains ($_.FileSystem -as [string]).ToUpperInvariant())
            }
            return @{ Function = 'Get-CimInstance'; Volumes = @($vols) }
        }

        if (Get-Command -Name Get-WmiObject -ErrorAction SilentlyContinue)
        {
            $vols = Get-WmiObject -Class Win32_Volume -ErrorAction Stop | Where-Object {
                ($_.DriveLetter -match '^[A-Za-z]:?$') -and
                (@('NTFS', 'FAT32', 'EXFAT') -contains ($_.FileSystem -as [string]).ToUpperInvariant())
            }
            return @{ Function = 'Get-WmiObject'; Volumes = @($vols) }
        }

        throw "Neither Get-CimInstance nor Get-WmiObject is available."
    }

    if ($forceWMI)
    {
        $cimResult = & $queryCimOrWmi
        return (& $selectReturn $cimResult.Function $cimResult.Volumes)
    }

    if (Get-Command -Name Get-Volume -ErrorAction SilentlyContinue)
    {
        try
        {
            $volumes = Get-Volume -ErrorAction Stop | Where-Object {
                ($_.DriveLetter -match '^[A-Za-z]$') -and ($_.DriveType -match 'Fixed|Removable')
            }
            return (& $selectReturn 'Get-Volume' @($volumes))
        } catch [System.Management.Automation.CommandNotFoundException]
        {
            # Fall through to CIM/WMI
        } catch
        {
            Write-Verbose "Get-Volume failed ($($_.Exception.Message)); falling back to CIM/WMI."
        }
    }

    $fallback = & $queryCimOrWmi
    return (& $selectReturn $fallback.Function $fallback.Volumes)
}
New-Alias -Name allvol -Value Get-AllVolumes -Scope Global -Force

<#
.SYNOPSIS
    Unified filesystem query engine supporting horizontal, vertical, and reverse (upward)
    searches with wildcard filtering, regex name/content matching, and .not directory pruning.

.DESCRIPTION
    Invoke-Query (alias: query) dispatches searches across three directional engines powered by
    Invoke-FastQuery:
      - Horizontal (Default): Level-by-level downward search, 10 levels deep by default, via hquery.
      - Vertical (-vertical): Searches only the starting folder, or all subfolders with -recurse,
        via vquery.
      - Reverse (-reverse): Upward parent-directory traversal via rquery.

    Any directory containing a '.not' marker file is automatically skipped and pruned.

    The first positional argument (-filter) is a wildcard, not a regex. Use -name to match item
    names by regex and -content to match file contents by regex. When several of these are
    supplied, an item must satisfy all of them. Also supports pipeline input, result caching
    ($global:QueryResult), and custom formatting via Format-ChildItem.

.PARAMETER filter
    (Position 0) Fast wildcard filter (* and ? only, e.g., "*.rs") matched against item names.
    Text without a wildcard is wrapped automatically, so "router" becomes "*router*".

.PARAMETER path
    (Position 1) The starting directory (or FileInfo/DirectoryInfo object). Relative paths are
    resolved against the current PowerShell location. A file uses its parent folder. Defaults
    to the current location.

.PARAMETER name
    Regular expression pattern matched against file and directory names.

.PARAMETER help
    Displays this detailed explanation and usage examples in the console.

.PARAMETER vertical
    Uses vertical downward search (vquery) instead of the default horizontal search.
    Cannot be combined with -reverse.

.PARAMETER reverse
    Searches upward through parent directories to the drive root (rquery).
    Cannot be combined with -vertical.

.PARAMETER pipe
    Accepts piped filesystem objects or paths to filter directly without re-scanning the disk.
    The -filter, -name and -content conditions all apply to piped items.

.PARAMETER recurse
    Enables subdirectory recursion when using -vertical.

.PARAMETER depth
    Horizontal mode: number of levels to search, where 1 is the starting folder only. Defaults to 10.
    Vertical mode with -recurse: number of subfolder levels below the starting folder. Unlimited
    when omitted or 0. Ignored in vertical mode without -recurse, and in reverse mode.

.PARAMETER content
    Regular expression pattern matched against each line of file contents (files only; skips
    directories). When combined with -name, both patterns must match.

.PARAMETER cache
    (Alias: -c) Stores all matched objects in $global:QueryResult for later use, replacing any
    earlier results. Queries without -cache leave $global:QueryResult unchanged.

.PARAMETER format
    Formats the output using Format-ChildItem (imports 'nav' via importhks).

.EXAMPLE
    query router
    Searches from the current directory for files or folders with "router" in the name.

.EXAMPLE
    query router C:\dev -c
    Searches C:\dev for items with "router" in the name and caches them in $global:QueryResult.

.EXAMPLE
    query -name "\.rs$" -content "Invoke-FastQuery"
    Searches for .rs files that also contain "Invoke-FastQuery".

.EXAMPLE
    query -reverse -name "^\.git$"
    Walks upward through parent folders to find .git directories.

.EXAMPLE
    query "*.log" -vertical -recurse -content "error|fatal" -cache -format
    Recursively finds .log files containing "error" or "fatal", caches them in
    $global:QueryResult, and formats the output.
#>
function Invoke-Query
{
    [CmdletBinding()]
    param (
        [Parameter()]
        [switch]$help,

        [Parameter()]
        [switch]$vertical,

        [Parameter(Position = 1)]
        $path,

        [Parameter(ValueFromPipeline = $true)]
        $pipe,

        [Parameter()]
        [Alias('c')]
        [switch]$cache,

        [Parameter(Position = 0)]
        $filter,

        [Parameter()]
        [switch]$recurse,

        [Parameter()]
        [switch]$format,

        [Parameter()]
        $depth,

        [Parameter()]
        $name,

        [Parameter()]
        $content,

        [Parameter()]
        [switch]$reverse
    )

    begin
    {
        $abortQuery = $false

        if ($help)
        {
            Get-Help $MyInvocation.MyCommand.Name -Detailed
            return
        }

        if ($vertical -and $reverse)
        {
            Write-Host "Cannot accept -vertical and -reverse switches together" -ForegroundColor Red
            $abortQuery = $true
            return
        }

        $pipedItems = [System.Collections.Generic.List[object]]::new()

        # Pre-compile regexes once for maximum speed across large file sets.
        # An invalid pattern must stop the query, otherwise it would match everything.
        $nameRegex    = $null
        $contentRegex = $null
        try
        {
            if ($null -ne $name)
            {
                $nameRegex = [regex]::new([string]$name, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            }
            if ($null -ne $content)
            {
                $contentRegex = [regex]::new([string]$content, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            }
        } catch
        {
            Write-Host "Invalid regex in -name or -content: $($_.Exception.GetBaseException().Message)" -ForegroundColor Red
            $abortQuery = $true
            return
        }
    }

    process
    {
        if ($help -or $abortQuery)
        { return
        }

        if ($PSBoundParameters.ContainsKey('pipe') -and $null -ne $pipe)
        {
            foreach ($item in $pipe)
            {
                $pipedItems.Add($item)
            }
        }
    }

    end
    {
        if ($help -or $abortQuery)
        { return
        }

        # An empty pipeline still counts as piped input, so it never triggers a disk scan
        $usePipe = $MyInvocation.ExpectingInput -or ($pipedItems.Count -gt 0)

        if (-not $usePipe)
        {
            if ($null -eq $path)
            {
                $path = (Get-Location).ProviderPath
            } elseif ($path -is [System.IO.FileInfo])
            {
                $path = $path.Directory.FullName
            } elseif ($path -is [System.IO.DirectoryInfo])
            {
                $path = $path.FullName
            } else
            {
                # .NET does not follow the PowerShell location, so resolve relative paths here
                $path = $PSCmdlet.GetUnresolvedProviderPathFromPSPath([string]$path)
            }

            if ([System.IO.File]::Exists($path))
            {
                $path = [System.IO.Path]::GetDirectoryName($path)
            } elseif (-not [System.IO.Directory]::Exists($path))
            {
                Write-Host "Path not found: $path" -ForegroundColor Red
                return
            }
        }

        ___start "Invoke-Query"
        try
        {
            ___debug "Parameters ~|
            vertical:$vertical
            reverse:$reverse
            path:$path
            pipedCount:$($pipedItems.Count)
            filter:$filter
            recurse:$recurse
            depth:$depth
            name:$name
            content:$content"

            $filter = [string]$filter
            if ([string]::IsNullOrWhiteSpace($filter))
            {
                $filter = '*'
            } elseif ($filter -notmatch '[*?]')
            {
                $filter = "*$filter*"
                ___debug "filter missing wildcards, appending... result: $filter"
            }

            # 1. Resolve the candidate set (either from pipeline input or directional query engine)
            $candidates = if ($usePipe)
            {
                $pipedItems
            } elseif ($vertical)
            {
                $vParams = @{ Path = $path; Filter = $filter; Recurse = $recurse }
                if ($null -ne $depth)
                { $vParams['Depth'] = [int]$depth
                }
                vquery @vParams
            } elseif ($reverse)
            {
                rquery -Path $path -Filter $filter
            } else
            {
                hquery -Path $path -Depth $depth -Filter $filter
            }

            # Disk searches apply the wildcard during enumeration; piped items need it applied here
            $pipeFilterRegex = $null
            if ($usePipe -and $filter -ne '*')
            {
                $pipePattern = '^' + [regex]::Escape($filter).Replace('\*', '.*').Replace('\?', '.') + '$'
                $pipeFilterRegex = [regex]::new($pipePattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            }

            # 2. Apply regex filtering, deduplication, and caching
            $seenPaths = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            # Assign directly: an empty list returned from an if block unrolls to $null
            $cacheList = [System.Collections.Generic.List[object]]::new()

            $results = foreach ($entry in $candidates)
            {
                if ($null -eq $entry)
                { continue
                }

                # Normalize string paths from pipeline if needed
                if ($entry -is [string])
                {
                    if (Test-Path -LiteralPath $entry)
                    {
                        $entry = Get-Item -LiteralPath $entry -Force
                    } else
                    {
                        continue
                    }
                }

                $fullName = $entry.FullName
                if ([string]::IsNullOrEmpty($fullName))
                { continue
                }
                if (-not $seenPaths.Add($fullName))
                { continue
                }

                # Every supplied condition must match. Names are checked first because that is
                # cheap and avoids reading file contents when possible.
                if ($null -ne $pipeFilterRegex -and -not $pipeFilterRegex.IsMatch($entry.Name))
                { continue
                }

                if ($null -ne $nameRegex -and -not $nameRegex.IsMatch($entry.Name))
                { continue
                }

                if ($null -ne $contentRegex)
                {
                    # Items enumerated through .NET have no PSIsContainer property, so test the type
                    if ($entry -isnot [System.IO.FileInfo])
                    { continue
                    }

                    $contentMatched = $false
                    try
                    {
                        # Stream lines lazily so large files stop reading on the very first matching line
                        foreach ($line in [System.IO.File]::ReadLines($fullName))
                        {
                            if ($contentRegex.IsMatch($line))
                            {
                                $contentMatched = $true
                                break
                            }
                        }
                    } catch
                    {
                        # Ignore locked or inaccessible files
                    }

                    if (-not $contentMatched)
                    { continue
                    }
                }

                if ($cache)
                { $cacheList.Add($entry)
                }
                $entry
            }

            # Only -cache touches the shared result; no matches leaves it $null
            if ($cache)
            {
                $global:QueryResult = $null
                if ($cacheList.Count -gt 0)
                {
                    $global:QueryResult = $cacheList.ToArray()
                }
            }

            # 3. Output raw objects or pass to Format-ChildItem
            if ($format)
            {
                if ($null -ne $results)
                {
                    $null = importhks nav
                    Format-ChildItem $results
                }
            } else
            {
                $results
            }
        } finally
        {
            # Close the ___start trace without adding anything to the output
            $null = ___return $null
        }
    }
}

New-Alias -Name query -Value Invoke-Query -Scope Global -Force


function Invoke-FastQuery
{
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter()]
        [string]$Filter = '*',

        [Parameter()]
        [ValidateSet('BreadthFirst', 'Upward')]
        [string]$Direction = 'BreadthFirst',

        [Parameter()]
        [int]$MaxDepth = 1
    )

    if ([string]::IsNullOrWhiteSpace($Filter))
    { $Filter = '*'
    }

    # .NET does not follow the PowerShell location, so resolve relative paths here
    # for direct calls to hquery, vquery and rquery as well
    $Path = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)

    $enumOptions = [System.IO.EnumerationOptions]@{
        IgnoreInaccessible    = $true
        RecurseSubdirectories = $false
        AttributesToSkip      = [System.IO.FileAttributes]::ReparsePoint
    }

    # --- MODE 1: UPWARD TRAVERSAL (Replaces Get-ChildItem loop in rquery) ---
    if ($Direction -eq 'Upward')
    {
        $currentDir = [System.IO.DirectoryInfo]::new($Path)

        while ($null -ne $currentDir -and $currentDir.Exists)
        {
            # Skip this directory if it contains a .not file
            if (-not [System.IO.File]::Exists([System.IO.Path]::Combine($currentDir.FullName, '.not')))
            {
                try
                {
                    foreach ($entry in $currentDir.EnumerateFileSystemInfos($Filter, $enumOptions))
                    {
                        $entry
                    }
                } catch
                {
                }
            }
            $currentDir = $currentDir.Parent
        }
        return
    }

    # --- MODE 2: BREADTH-FIRST DOWNWARD TRAVERSAL (Replaces Get-ChildItem in vquery & hquery) ---
    if ($MaxDepth -le 0)
    { return
    }

    $queue = [System.Collections.Generic.Queue[System.Tuple[System.IO.DirectoryInfo, int]]]::new()
    $queue.Enqueue([System.Tuple]::Create([System.IO.DirectoryInfo]::new($Path), 0))

    while ($queue.Count -gt 0)
    {
        $item       = $queue.Dequeue()
        $currentDir = $item.Item1
        $level      = $item.Item2

        # Prune immediately if this folder contains a .not file
        if ([System.IO.File]::Exists([System.IO.Path]::Combine($currentDir.FullName, '.not')))
        {
            continue
        }

        # Yield matches at the current depth level
        try
        {
            foreach ($entry in $currentDir.EnumerateFileSystemInfos($Filter, $enumOptions))
            {
                $entry
            }
        } catch
        {
            continue
        }

        # Queue child directories if we haven't reached MaxDepth
        if (($level + 1) -lt $MaxDepth)
        {
            try
            {
                foreach ($subDir in $currentDir.EnumerateDirectories('*', $enumOptions))
                {
                    $queue.Enqueue([System.Tuple]::Create($subDir, $level + 1))
                }
            } catch
            {
                continue
            }
        }
    }
}


<#
.SYNOPSIS
    Searches upward through parent directories for items matching a filter.

.DESCRIPTION
    Starts at the specified directory (or the current working directory if none is provided)
    and searches for files or folders matching the given wildcard filter. It then steps up
    one parent directory at a time, repeating the search until it reaches the root of the drive,
    and returns all combined results.

.PARAMETER path
    The starting directory path for the upward search. Defaults to the current location.

.PARAMETER filter
    A wildcard filter string to match item names (e.g., "*.json" or ".git"). Defaults to "*".

.EXAMPLE
    rquery -filter "*.csproj"
    Searches the current folder and every parent folder above it for .csproj files.
#>
function rquery
{
    [CmdletBinding()]
    param (
        [Parameter()]
        [string]$path,

        [Parameter()]
        [string]$filter = "*"

    )
    if ([string]::IsNullOrEmpty($path))
    {
        $path = (Get-Location).ProviderPath
    }

    ___start "rquery"
    try
    {
        ___debug "Parameters ~|
                path:$path
            filter:$filter"

        Invoke-FastQuery -Path $path -Filter $filter -Direction Upward
    } finally
    {
        $null = ___return $null
    }
}

<#
.SYNOPSIS
    Searches downward inside a directory for items matching a wildcard filter.

.DESCRIPTION
    Lists files and folders inside the specified directory (or the current working
    directory if none is provided) that match the given wildcard filter. Supports
    optional recursion, either unlimited or up to a specified subfolder depth, includes
    hidden and system items, and suppresses permission or path errors.

.PARAMETER path
    The starting directory path for the search. Defaults to the current location.

.PARAMETER filter
    A wildcard filter string (* and ? only, not regex) to match item names.

.PARAMETER recurse
    A switch that enables searching through subdirectories. Without it, only the immediate
    contents of the starting folder are searched.

.PARAMETER depth
    The maximum number of subdirectory levels to search when -recurse is used.
    Defaults to 0, which means unlimited. Ignored without -recurse.

.EXAMPLE
    vquery -filter "*.log" -recurse -depth 2
    Searches the current directory and up to 2 levels of subfolders for .log files,
    including hidden items.
#>
function vquery
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $path,

        [Parameter()]
        $filter,

        [Parameter()] [switch]
        $recurse,

        [Parameter()] [int]
        $depth = 0
    )
    if ($null -eq $path)
    {
        $path = (Get-Location).ProviderPath
    }

    ___start "vquery"
    try
    {
        ___debug "Parameters ~|
                path:$path
            filter:$filter
            recurse:$recurse
            depth:$depth"

        $effectiveDepth = if (-not $recurse)
        {
            1
        } elseif ($depth -le 0)
        {
            [int]::MaxValue
        } else
        {
            $depth + 1
        }

        Invoke-FastQuery -Path $path -Filter $filter -Direction BreadthFirst -MaxDepth $effectiveDepth
    } finally
    {
        $null = ___return $null
    }
}

<#
.SYNOPSIS
    Performs a level-by-level (breadth-first) downward search for items matching a wildcard filter.

.DESCRIPTION
    Searches inside a starting path (or the current directory if omitted) by querying one
    directory depth level at a time, starting at depth 0 and stepping down up to ($depth - 1).
    Accepts string paths as well as FileInfo or DirectoryInfo objects (automatically resolving
    a FileInfo object to its parent directory). Includes hidden/system items and
    suppresses access errors.

.PARAMETER path
    The starting target to search. Can be a string path, a DirectoryInfo object, or a
    FileInfo object (which uses the file's parent folder). Defaults to the current location.

.PARAMETER depth
    The number of depth levels to iterate through (0 to depth - 1). Defaults to 10.

.PARAMETER filter
    A wildcard filter string (* and ? only, not regex) to match item names.

.EXAMPLE
    hquery -path "C:\Projects" -depth 3 -filter "*.json"
    Searches C:\Projects level-by-level from depth 0 up to depth 2 for .json files.
#>
function hquery
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $path,

        [Parameter()]
        $depth,

        [Parameter()]
        $filter
    )
    if ($null -eq $depth)
    {
        $depth = 10
    }
    $depth = [int]$depth

    ___start "hquery"
    try
    {
        ___debug "Parameters ~|
                path:$path
            filter:$filter
            depth:$depth"

        if ($null -eq $path)
        {
            $path = (Get-Location).ProviderPath
        }
        if ($path -is [System.IO.FileInfo])
        {
            $path = $path.Directory.FullName
        }
        if ($path -is [System.IO.DirectoryInfo])
        {
            $path = $path.FullName
        }
        if ($path -isnot [string])
        {
            Write-Host "Argument type $($path.GetType()) is not a valid type" -ForegroundColor Red
            return
        }

        Invoke-FastQuery -Path $path -Filter $filter -Direction BreadthFirst -MaxDepth $depth
    } finally
    {
        $null = ___return $null
    }
}

function Start-BenchMark
{
    [CmdletBinding()]
    param (
        [Parameter()]
        [string]
        $action
    )
    if ($action -eq "START")
    {
        $global:stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    } elseif ($action -eq "STOP")
    {
        $global:stopwatch.stop()
    }
}

function Get-PastCommand
{
    [CmdletBinding()]
    param (
        [int]$i = -1,
        [switch]$last,
        [string]$search,
        $depth
    )

    ___start Get-PastCommand
    ___debug "i:$i last:$last search:$search depth:$depth"

    if ($null -ne $depth)
    {
        $global:commandSearchDepth = if ("$depth" -match '^def')
        { 100
        } else
        { [Math]::Max(1, [int]$depth)
        }
        ___debug "commandSearchDepth:$($global:commandSearchDepth)"
    } elseif ($null -eq $global:commandSearchDepth)
    {
        $global:commandSearchDepth = 100
    }

    $histPath = $null
    if (Get-Command Get-PSReadLineOption -ErrorAction SilentlyContinue)
    {
        $histPath = (Get-PSReadLineOption).HistorySavePath
    }
    if (-not $histPath -or -not (Test-Path -LiteralPath $histPath))
    {
        $envHist = [Environment]::GetEnvironmentVariable('HISTFILE')
        if ($envHist -and (Test-Path -LiteralPath $envHist))
        { $histPath = $envHist
        } else
        {
            $homeDir = [Environment]::GetFolderPath('UserProfile')
            $candidates = @(
                (Join-Path $homeDir '.bash_history'),
                (Join-Path $homeDir '.zsh_history')
            )
            $histPath = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        }
    }
    ___debug "histPath:$histPath"

    $commands = @()
    if ($histPath)
    {
        $commands = @(Get-Content -LiteralPath $histPath -ErrorAction SilentlyContinue | ForEach-Object {
                if ($_ -match '^:\s*\d+:\d+;(.*)$')
                { $Matches[1]
                } else
                { $_
                }
            })
    }
    if (-not $commands.Count -and (Get-Command Get-History -ErrorAction SilentlyContinue))
    {
        $commands = @(Get-History | ForEach-Object { $_.CommandLine })
    }

    $len = $commands.Count
    ___debug "len:$len"
    if ($len -eq 0)
    { return ___return @()
    }

    if ($last)
    {
        $res = if (Get-Command ati -ErrorAction SilentlyContinue)
        {
            ati $commands -last -offset 2
        } else
        {
            $idx = [Math]::Max(0, $len - 2)
            $commands[$idx]
        }
        return ___return $res
    }

    if ($i -ne -1)
    {
        if ($i -lt 0)
        { $i = $len + $i
        }
        if ($i -lt 0 -or $i -ge $len)
        { return ___return $null
        }
        return ___return $commands[$i]
    }

    $start = [Math]::Max(0, $len - [int]$global:commandSearchDepth)
    $slice = if (Get-Command __truncate -ErrorAction SilentlyContinue)
    {
        @(__truncate $commands -fromStart $start)
    } else
    {
        @($commands[$start..($len - 1)])
    }

    if ($search)
    {
        return ___return @($slice | Select-String -SimpleMatch $search)
    }
    return ___return $slice
}
New-Alias -Name pastcmd -Value get-pastcommand -Scope Global -Force

function Get-Block ($command)
{
    try
    {
        $ErrorActionPreference = 'Stop'
        $res = (Get-Command $command).ScriptBlock
        if($null -eq $res)
        { $res = (Get-Command $command).Definition
        }
        $ErrorActionPreference = 'Continue'
        return $res
    } catch
    {
        $ErrorActionPreference = 'Stop'
        $res = (Get-Command $command).Definition
        $ErrorActionPreference = 'Continue'
        return $res
    }

}
New-Alias -Name gtb -Value Get-Block -Scope Global -Force

function Convert-Units
{
    [CmdletBinding()]
    param (
        [Parameter(Position = 0, Mandatory = $true)]
        [double]$Value,
        [Parameter(Position = 1, Mandatory = $true)]
        [string]$FromUnit,
        [Parameter(Position = 2, Mandatory = $true)]
        [string]$ToUnit,
        [int]$Round = -1
    )

    ___start Convert-Units
    ___debug "Value:$Value FromUnit:$FromUnit ToUnit:$ToUnit Round:$Round"

    $normalize = {
        param([string]$u)
        $k = $u.Trim().ToLowerInvariant() -replace '[\s_-]+', ''
        switch ($k)
        {
            { $_ -in @('nm', 'nanometer', 'nanometers') }
            { 'nm'; break
            }
            { $_ -in @('um', 'micron', 'micrometer', 'micrometers') }
            { 'um'; break
            }
            { $_ -in @('mm', 'millimeter', 'millimeters') }
            { 'mm'; break
            }
            { $_ -in @('cm', 'centimeter', 'centimeters') }
            { 'cm'; break
            }
            { $_ -in @('m', 'meter', 'meters') }
            { 'm';  break
            }
            { $_ -in @('km', 'kilometer', 'kilometers') }
            { 'km'; break
            }
            { $_ -in @('in', 'inch', 'inches', '"') }
            { 'in'; break
            }
            { $_ -in @('ft', 'foot', 'feet', "'") }
            { 'ft'; break
            }
            { $_ -in @('yd', 'yard', 'yards') }
            { 'yd'; break
            }
            { $_ -in @('mi', 'mile', 'miles') }
            { 'mi'; break
            }

            { $_ -in @('mg', 'milligram', 'milligrams') }
            { 'mg'; break
            }
            { $_ -in @('g', 'gram', 'grams') }
            { 'g';  break
            }
            { $_ -in @('kg', 'kilogram', 'kilograms') }
            { 'kg'; break
            }
            { $_ -in @('oz', 'ounce', 'ounces') }
            { 'oz'; break
            }
            { $_ -in @('lb', 'lbs', 'pound', 'pounds') }
            { 'lb'; break
            }
            { $_ -in @('st', 'stone', 'stones') }
            { 'st'; break
            }

            { $_ -in @('ml', 'milliliter', 'milliliters') }
            { 'ml';   break
            }
            { $_ -in @('l', 'liter', 'liters', 'litre', 'litres') }
            { 'l';    break
            }
            { $_ -in @('floz', 'fluidounce', 'fluidounces') }
            { 'floz'; break
            }
            { $_ -in @('cup', 'cups') }
            { 'cup';  break
            }
            { $_ -in @('pt', 'pint', 'pints') }
            { 'pt';   break
            }
            { $_ -in @('qt', 'quart', 'quarts') }
            { 'qt';   break
            }
            { $_ -in @('gal', 'gallon', 'gallons') }
            { 'gal';  break
            }

            { $_ -in @('c', 'celsius', 'degc') }
            { 'c'; break
            }
            { $_ -in @('f', 'fahrenheit', 'degf') }
            { 'f'; break
            }
            { $_ -in @('k', 'kelvin') }
            { 'k'; break
            }

            default
            { $k
            }
        }
    }

    $from = & $normalize $FromUnit
    $to   = & $normalize $ToUnit
    ___debug "norm:$from -> $to"

    $finish = {
        param([double]$v)
        if ($Round -ge 0)
        { return [Math]::Round($v, $Round)
        }
        return $v
    }

    if ($from -eq $to)
    {
        return ___return (& $finish $Value)
    }

    # Temperature (affine; requires explicit handling)
    $temps = @('c', 'f', 'k')
    if (($from -in $temps) -or ($to -in $temps))
    {
        if (-not (($from -in $temps) -and ($to -in $temps)))
        {
            Write-Error "Convert-Units: cannot convert temperature ($from) to ($to)."
            return ___return $null
        }
        $c = switch ($from)
        {
            'c'
            { $Value
            }
            'f'
            { ($Value - 32.0) * 5.0 / 9.0
            }
            'k'
            { $Value - 273.15
            }
        }
        $out = switch ($to)
        {
            'c'
            { $c
            }
            'f'
            { ($c * 9.0 / 5.0) + 32.0
            }
            'k'
            { $c + 273.15
            }
        }
        return ___return (& $finish $out)
    }

    # Ratio tables (factor to base SI-ish unit per domain)
    $domains = @{
        length = @{
            base  = 'm'
            units = @{
                nm = 1e-9; um = 1e-6; mm = 1e-3; cm = 1e-2; m = 1.0; km = 1e3
                in = 0.0254; ft = 0.3048; yd = 0.9144; mi = 1609.344
            }
        }
        mass = @{
            base  = 'kg'
            units = @{
                mg = 1e-6; g = 1e-3; kg = 1.0
                oz = 0.028349523125; lb = 0.45359237; st = 6.35029318
            }
        }
        volume = @{
            base  = 'l'
            units = @{
                ml = 1e-3; l = 1.0
                floz = 0.0295735295625; cup = 0.2365882365
                pt = 0.473176473; qt = 0.946352946; gal = 3.785411784
            }
        }
    }

    foreach ($dom in $domains.Values)
    {
        if ($dom.units.ContainsKey($from) -and $dom.units.ContainsKey($to))
        {
            $baseVal = $Value * $dom.units[$from]
            $out     = $baseVal / $dom.units[$to]
            ___debug "domain-convert:$baseVal -> $out"
            return ___return (& $finish $out)
        }
    }

    Write-Error "Conversion from $FromUnit to $ToUnit is not supported."
    return ___return $null
}

<#
.SYNOPSIS
    Prints a directory tree that follows the same rules as Invoke-Query.

.DESCRIPTION
    Uses Invoke-Query to find items, then draws them as a tree with the full root path on
    the first line. Folders holding a '.not' file are listed but not opened. When -filter,
    -name or -content is used, only matching items and their parent folders are shown.

    Output is plain text on the pipeline, so it can be copied or saved.

.PARAMETER path
    (Position 0) The starting directory. A file uses its parent folder. Defaults to the
    current location.

.PARAMETER filter
    (Position 1) Wildcard filter, same as Invoke-Query. "router" becomes "*router*".

.PARAMETER depth
    Number of levels to show, where 1 is the starting folder only. Defaults to 10.

.PARAMETER name
    Regular expression matched against file and directory names.

.PARAMETER content
    Regular expression matched against each line of file contents.

.PARAMETER tags
    Adds size, last modified date and attributes to each item. Directory counts and sizes
    cover only the items listed in the tree.

.EXAMPLE
    itree C:\dev\project -tags | Set-Clipboard
    Copies a tagged project tree to the clipboard.

.EXAMPLE
    itree -filter "*.psm1" -depth 4
    Shows .psm1 files up to 4 levels deep, with their parent folders.
#>
function Invoke-Tree
{
    [CmdletBinding()]
    param (
        [Parameter(Position = 0)]
        $path,

        [Parameter(Position = 1)]
        [string]$filter,

        [Parameter()]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$depth = 10,

        [Parameter()]
        [string]$name,

        [Parameter()]
        [string]$content,

        [Parameter()]
        [switch]$tags
    )

    ___start "Invoke-Tree"
    try
    {
        ___debug "Parameters ~|
            path:$path
            filter:$filter
            depth:$depth
            name:$name
            content:$content
            tags:$tags"

        # 1. Resolve the root folder
        if ($null -eq $path)
        {
            $root = (Get-Location).ProviderPath
        } elseif ($path -is [System.IO.FileSystemInfo])
        {
            $root = $path.FullName
        } else
        {
            $root = $PSCmdlet.GetUnresolvedProviderPathFromPSPath([string]$path)
        }

        $root = [System.IO.Path]::GetFullPath($root)
        if ([System.IO.File]::Exists($root))
        {
            $root = [System.IO.Path]::GetDirectoryName($root)
        }
        $root = [System.IO.Path]::TrimEndingDirectorySeparator($root)
        ___debug "root:$root"

        if (-not [System.IO.Directory]::Exists($root))
        {
            Write-Host "Path not found: $root" -ForegroundColor Red
            return
        }
        if ([System.IO.File]::Exists([System.IO.Path]::Combine($root, '.not')))
        {
            Write-Host "Skipped, folder contains a .not file: $root" -ForegroundColor Yellow
            return
        }

        # 2. Let Invoke-Query apply its own search rules
        $queryParams = @{ path = $root; depth = $depth }
        foreach ($key in 'filter', 'name', 'content')
        {
            if (-not [string]::IsNullOrEmpty($PSBoundParameters[$key]))
            {
                $queryParams[$key] = $PSBoundParameters[$key]
            }
        }
        $found = @(Invoke-Query @queryParams)
        ___debug "found:$($found.Count)"

        # 3. Group items by parent folder, adding any parents the filters left out
        $comparer  = [System.StringComparer]::OrdinalIgnoreCase
        $children  = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.List[object]]]::new($comparer)
        $known     = [System.Collections.Generic.HashSet[string]]::new($comparer)
        $dirCount  = 0
        $fileCount = 0

        foreach ($entry in $found)
        {
            $node = $entry
            while ($null -ne $node -and $node.FullName -ne $root -and $known.Add($node.FullName))
            {
                $parent = [System.IO.Path]::GetDirectoryName($node.FullName)
                if ([string]::IsNullOrEmpty($parent))
                { break
                }
                if (-not $children.ContainsKey($parent))
                {
                    $children[$parent] = [System.Collections.Generic.List[object]]::new()
                }
                $children[$parent].Add($node)

                if ($node -is [System.IO.DirectoryInfo])
                { $dirCount++
                } else
                { $fileCount++
                }
                $node = [System.IO.DirectoryInfo]::new($parent)
            }
        }
        ___debug "nodes:$($known.Count) dirs:$dirCount files:$fileCount"

        # 4. Add up directory totals, only needed for tags
        $stats = [System.Collections.Generic.Dictionary[string, object]]::new($comparer)
        if ($tags)
        {
            foreach ($list in $children.Values)
            {
                foreach ($node in $list)
                {
                    $isDir    = $node -is [System.IO.DirectoryInfo]
                    $ancestor = [System.IO.Path]::GetDirectoryName($node.FullName)
                    while (-not [string]::IsNullOrEmpty($ancestor))
                    {
                        if (-not $stats.ContainsKey($ancestor))
                        {
                            $stats[$ancestor] = [PSCustomObject]@{ Dirs = 0; Files = 0; Bytes = [int64]0 }
                        }
                        if ($isDir)
                        {
                            $stats[$ancestor].Dirs++
                        } else
                        {
                            $stats[$ancestor].Files++
                            $stats[$ancestor].Bytes += $node.Length
                        }
                        if ($ancestor -eq $root)
                        { break
                        }
                        $ancestor = [System.IO.Path]::GetDirectoryName($ancestor)
                    }
                }
            }
            ___debug "stats:totals for $($stats.Count) directories"
        }

        # Explains why a folder's contents are missing, so it is not mistaken for empty
        $getNote = {
            param($item, [int]$level)

            if ($item -isnot [System.IO.DirectoryInfo])
            { return ''
            }
            if ([System.IO.File]::Exists([System.IO.Path]::Combine($item.FullName, '.not')))
            { return 'skipped: .not'
            }
            if ($level -ge $depth)
            {
                try
                {
                    foreach ($child in [System.IO.Directory]::EnumerateFileSystemEntries($item.FullName))
                    { return 'not expanded: depth limit'
                    }
                } catch
                { return 'not accessible'
                }
            }
            return ''
        }

        $getTag = {
            param($item, [string]$note)

            $parts = [System.Collections.Generic.List[string]]::new()
            if ($note)
            { $parts.Add($note)
            }

            if ($tags)
            {
                if ($item -is [System.IO.DirectoryInfo])
                {
                    # Totals would be misleading for a folder that was not opened
                    if (-not $note)
                    {
                        $total = if ($stats.ContainsKey($item.FullName))
                        { $stats[$item.FullName]
                        } else
                        { [PSCustomObject]@{ Dirs = 0; Files = 0; Bytes = [int64]0 }
                        }
                        $parts.Add("$($total.Dirs) dirs, $($total.Files) files")
                        $parts.Add((ConvertTo-BytesString $total.Bytes))
                    }
                } else
                {
                    $parts.Add((ConvertTo-BytesString $item.Length))
                }

                $parts.Add($item.LastWriteTime.ToString('yyyy-MM-dd HH:mm'))

                foreach ($flag in 'Hidden', 'System', 'ReadOnly')
                {
                    if ($item.Attributes.HasFlag([System.IO.FileAttributes]$flag))
                    { $parts.Add($flag.ToLowerInvariant())
                    }
                }
            }

            if ($parts.Count -eq 0)
            { return ''
            }
            return "  [$($parts -join ' | ')]"
        }

        # 5. Draw the tree, directories first
        $lines = [System.Collections.Generic.List[string]]::new()

        $render = {
            param([string]$folder, [string]$prefix, [int]$level)

            if (-not $children.ContainsKey($folder))
            { return
            }

            $items = @($children[$folder] | Sort-Object { $_ -is [System.IO.FileInfo] }, Name)
            for ($i = 0; $i -lt $items.Count; $i++)
            {
                $item   = $items[$i]
                $isLast = $i -eq ($items.Count - 1)
                $isDir  = $item -is [System.IO.DirectoryInfo]
                $branch = if ($isLast)
                { '└── '
                } else
                { '├── '
                }
                $suffix = if ($isDir)
                { [string][System.IO.Path]::DirectorySeparatorChar
                } else
                { ''
                }

                $note = & $getNote $item $level
                $tag  = & $getTag $item $note
                $lines.Add("$prefix$branch$($item.Name)$suffix$tag")

                if ($isDir)
                {
                    $nextPrefix = if ($isLast)
                    { "$prefix    "
                    } else
                    { "$prefix│   "
                    }
                    & $render $item.FullName $nextPrefix ($level + 1)
                }
            }
        }

        $rootTag = & $getTag ([System.IO.DirectoryInfo]::new($root)) ''
        $lines.Add("$root$rootTag")
        & $render $root '' 1

        # The summary records the limits used, so a partial tree is not read as complete
        $limits = @("depth: $depth")
        foreach ($key in 'filter', 'name', 'content')
        {
            if ($queryParams.ContainsKey($key))
            { $limits += "${key}: $($queryParams[$key])"
            }
        }
        $lines.Add('')
        $lines.Add("$dirCount directories, $fileCount files ($($limits -join ', '))")
        ___debug "lines:$($lines.Count)"

        $lines
    } finally
    {
        # Close the ___start trace without adding anything to the output
        $null = ___return $null
    }
}
New-Alias -Name itree -Value Invoke-Tree -Scope Global -Force
