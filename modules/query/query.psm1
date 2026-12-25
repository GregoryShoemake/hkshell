function q_debug ($message, $messageColor, $meta)
{
    if (!$global:_debug_)
    { return 
    }
    if ($null -eq $messageColor)
    { $messageColor = "Gray" 
    }
    Write-Host "    \\$message" -ForegroundColor $messageColor
    if ($null -ne $meta)
    {
        write-Host -NoNewline " $meta " -ForegroundColor Yellow
    }
}
function q_debug_function ($function, $functionColor, $meta)
{
    if (!$global:_debug_)
    { return 
    }
    if ($null -eq $messageColor)
    { $messageColor = "Gray" 
    }
    Write-Host ">_ $function" -ForegroundColor $functionColor
    if ($null -ne $meta)
    {
        write-Host -NoNewline " $meta " -ForegroundColor Yellow
    }
}

function q_isnot ($obj, $class)
{
    if ($null -eq $obj)
    { return $null -ne $class 
    }
    if ($null -eq $class)
    { return $true 
    }
    if ($class -is [System.Array])
    {
        foreach ($c in $class)
        {
            if ($obj -is $c)
            { return $false 
            }
        }
        return $true
    }
    return $obj -isnot [type](__replace $class @("\[", "]"))
}


function q_parseString ($stringable)
{
    if ($stringable -is [string])
    { return $stringable 
    }
    if ($null -eq $stringable)
    { return "" 
    }
    if ($PSVersionTable.PSVersion.Major -ge 3)
    {
        return Out-String -InputObject $stringable -Width 100
    } elseif ($stringable -is [System.Array])
    {
        return $stringable -join "`n"
    } else
    { return "$stringable" 
    }
}

function q_convert_bytes_string ($bytes)
{
    if ($bytes / 1PB -gt 1)
    {
        return "$([Math]::Round($bytes / 1PB, 3)) PB"
    }
    if ($bytes / 1TB -gt 1)
    {
        return "$([Math]::Round($bytes / 1TB, 3)) TB"
    }
    if ($bytes / 1GB -gt 1)
    {
        return "$([Math]::Round($bytes / 1GB, 3)) GB"
    }
    if ($bytes / 1MB -gt 1)
    {
        return "$([Math]::Round($bytes / 1MB, 3)) MB"
    }
    if ($bytes / 1KB -gt 1)
    {
        return "$([Math]::Round($bytes / 1KB, 3)) KB"
    }
    return "$bytes bytes"
}

function Get-Resolution ([switch] $hashtable)
{
    $res = Get-CimInstance CIM_VideoController | Where-Object { $_.CurrentHorizontalResolution } | Select-Object SystemName, CurrentHorizontalResolution, CurrentVerticalResolution | Foreach-Object { return @($_.CurrentHorizontalResolution, $_.CurrentVerticalResolution) }
    if($hashtable)
    {
        return @{HorizontalResolution = $res[0]; VerticalResolution = $res[1] }
    } else
    {
        return $res
    }
}

function Get-DirectorySum
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $directory,
        [Parameter()] [switch]
        $ls,
        [Parameter()] [switch]
        $string
    )
    if ($null -eq $directory)
    {
        if ($global:prolix)
        { Write-Host Measuring current directory -ForegroundColor DarkRed 
        }
        $directory = "$(Get-Location)"
    }
    if ($ls)
    {
        $directory = Get-ChildItem $directory
    }
    if ($directory -isnot [string])
    {
        if ($directory -is [System.IO.FileInfo])
        {
            $directory = $directory.parent.fullname
        } elseif ($directory -is [System.IO.DirectoryInfo])
        {
            $directory = $directory.fullname
        } elseif ($directory -is [System.Array])
        {
            foreach ($d in $directory)
            {
                $s = dirsum $d
                if ($string)
                { $s = q_convert_bytes_string $s 
                }
                $n = $d.name
                while ($n.length -lt 25)
                {
                    if ($n.length % 2 -eq 1)
                    {
                        $n += " "
                    } else
                    {
                        $n += "."
                    }
                }
                if ($n.Length -gt 25)
                {
                    $n = $n.Substring(0, 25)
                }
                write-host "$n $s"
            }
            return
        } else
        {
            Write-Host Argument type $($directory.GetType()) is not a valid type -ForegroundColor Red
            return
        }
    }
    $sum = Get-ChildItem $directory -Recurse -Force -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum -ErrorAction SilentlyContinue | Select-Object -expand sum -ErrorAction SilentlyContinue
    if ($string)
    {
        return q_convert_bytes_string $sum
    }
    return $sum
}
New-Alias -Name dirsum -Value Get-DirectorySum -Scope Global -Force
function q_between ($val, $min, $max)
{
    if ($val -lt $min)
    { return $false 
    }
    return $val -lt $max
}

function q_get_ext ($filename)
{
    if ($filename -is [System.IO.FileInfo])
    {
        $filename = $filename.name
    }
    if ($filename -isnot [string])
    {
        Write-Host Argument type $($filename.GetType()) is not a valid type -ForegroundColor Red
        return
    }
    $d = -1
    $l = $filename.length
    $ext = ""
    for ($i = $l - 1; q_between $i -1 $l; $i += $d)
    {
        if ($d -ne -1)
        {
            $ext += $filename[$i]
        }
        if ($d -eq 0)
        { $d ++ 
        }
        if (($filename[$i] -eq ".") -and ($ext.length -eq 0))
        { $d = 0 
        }
    }
    return $ext
}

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
        $i =
        '
.SYNOPSIS
    Attempts to return a list of all volumes that are fixed and have assinged drive letters with Get-Volume

    If the instance of powershell does not have that command it tries Get-WmiObject and returns a list of all volumes that are NTFS, FAT32, or EXFAT and have assigned drive letters

    return value is in the form of a hash of format:
    $hash = @{ Function = "Get-Volume"; Volumes = $volumes } or
    $hash = @{ Function = "Get-WmiObject"; Volumes = $volumes }

.PARAMS
    [Parameter()]
    [switch]
    $forceWMI

    -forceWMI can be passed to force the usage of Get-WmiObject
        '
        OutInfo $i
        return
    }
    
    if($IsLinux)
    {
        return Get-ChildItem /dev | Where-Object { $_.name -match "^s.+?[0-9]+" -and $_.group -eq "disk" }
    }
    
    if ($forceWMI)
    {
        $volumes = Get-WmiObject Win32_Volume | Where-Object { ($_.driveLetter -match "[A-Z]") -and (@("NTFS", "FAT32", "EXFAT") -contains $_.FileSystem) }
        $hash = @{ Function = "Get-WmiObject"; Volumes = $volumes }
        if($expand.toLower() -match "v(ol(ume(s)?)?)?")
        { return $hash.Volumes 
        } elseif ($expand.toLower() -match "f((un|n)(c(tion)?)?)?")
        { return $hash.Function 
        } elseif ($expand -ne "")
        { Write-Host "Unrecognized argument for -expand: $expand" 
        }
        return $hash
    }
    try
    {
        $volumes = Get-Volume | Where-Object { ($_.driveLetter -match "[A-Z]") -and ($_.DriveType -match "Fixed|Removable") }
        $hash = @{ Function = "Get-Volume"; Volumes = $volumes }
        if($expand.toLower() -match "v(s)?$|vol(s)?$|volume(s)?$")
        { return $hash.Volumes 
        } elseif ($expand.toLower() -match "f$|fn$|fun$|func$|foo$|function$")
        { return $hash.Function 
        } elseif ($expand -ne "")
        { Write-Host "Unrecognized argument for -expand: $expand" 
        }
        return $hash
    } catch [System.Management.Automation.CommandNotFoundException]
    {
        $volumes = Get-WmiObject Win32_Volume | Where-Object { ($_.driveLetter -match "[A-Z]") -and (@("NTFS", "FAT32", "EXFAT") -contains $_.FileSystem) }
        $hash = @{ Function = "Get-WmiObject"; Volumes = $volumes }
        if($expand.toLower() -match "v(ol(ume(s)?)?)?")
        { return $hash.Volumes 
        } elseif ($expand.toLower() -match "f((un|n)(c(tion)?)?)?")
        { return $hash.Function 
        } elseif ($expand -ne "")
        { Write-Host "Unrecognized argument for -expand: $expand" 
        }
        return $hash
    }
}
New-Alias -Name allvol -Value Get-AllVolumes -Scope Global -Force



<#
.SYNOPSIS
    Unified filesystem query engine supporting horizontal (breadth-first), vertical (depth-first),
    and reverse (upward) searches with regex name/content filtering and .not directory pruning.

.DESCRIPTION
    Invoke-Query (alias: query) dispatches searches across three directional engines powered by
    Invoke-FastQuery:
      - Horizontal (Default): Level-by-level breadth-first downward search via hquery.
      - Vertical (-vertical): Standard downward search via vquery.
      - Reverse (-reverse): Upward parent-directory traversal via rquery.

    Any directory containing a '.not' marker file is automatically skipped and pruned.
    Supports regex matching against item names (-name, Position 0) and file contents (-content),
    using AND logic when both are supplied. Also supports pipeline input, result caching
    ($global:QueryResult), and custom formatting via Format-ChildItem.

.PARAMETER filter
    (Position 0 )Fast filesystem wildcard filter (* and ? only, e.g., "*.rs") applied at the OS enumeration level.

.PARAMETER path
    (Position 1) The starting directory (or FileInfo/DirectoryInfo object). Defaults to the
    current location.

.PARAMETER name
    Regular expression pattern matched against file and directory names.

.PARAMETER help
    Displays this detailed explanation and usage examples in the console.

.PARAMETER vertical
    Uses vertical downward search (vquery) instead of the default horizontal breadth-first search.
    Cannot be combined with -reverse.

.PARAMETER reverse
    Searches upward through parent directories to the drive root (rquery).
    Cannot be combined with -vertical.

.PARAMETER pipe
    Accepts piped filesystem objects or paths to filter directly without re-scanning the disk.


.PARAMETER recurse
    Enables subdirectory recursion when using -vertical.

.PARAMETER depth
    Maximum directory depth to traverse. Defaults to 10 in horizontal mode, or 0 in vertical mode.

.PARAMETER content
    Regular expression pattern matched against file contents (files only; skips directories).
    When combined with -name, both patterns must match.

.PARAMETER cache
    Stores all matched objects in $global:QueryResult for later inspection.

.PARAMETER format
    Formats the output using Format-ChildItem (imports 'nav' via importhks).

.EXAMPLE
    query router
    Searches breadth-first from the current directory for files or folders matching regex "router".

.EXAMPLE
    query router /home/hks/prj
    Searches /home/hks/prj breadth-first for items matching regex "router".

.EXAMPLE
    query "\.rs$" -content "Invoke-FastQuery"
    Searches breadth-first for .rs files that also contain "Invoke-FastQuery".

.EXAMPLE
    query -reverse "^\.git$"
    Walks upward through parent folders to find the nearest .git directory.

.EXAMPLE
    query -vertical -recurse -filter "*.log" "error|fatal" -cache -format
    Recursively finds .log files matching "error|fatal", caches them in $global:QueryResult,
    and formats the output.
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
        if ($help)
        {
            Get-Help $MyInvocation.MyCommand.Name -Detailed
            return
        }

        if ($vertical -and $reverse)
        {
            Write-Host "Cannot accept -vertical and -reverse switches together" -ForegroundColor Red
            $script:abortQuery = $true
            return
        }
        $script:abortQuery = $false

        $global:QueryResult = $null
        $pipedItems = [System.Collections.Generic.List[object]]::new()

        # Pre-compile regexes once for maximum speed across large file sets
        $nameRegex    = if ($null -ne $name)
        { [regex]::new([string]$name, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) 
        } else
        { $null 
        }
        $contentRegex = if ($null -ne $content)
        { [regex]::new([string]$content, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) 
        } else
        { $null 
        }
    }

    process
    {
        if ($help -or $script:abortQuery)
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
        if ($help -or $script:abortQuery)
        { return 
        }

        if ($null -eq $path)
        {
            $path = (Get-Location).ProviderPath
        } elseif ($path -is [System.IO.FileInfo])
        {
            $path = $path.Directory.FullName
        } elseif ($path -is [System.IO.DirectoryInfo])
        {
            $path = $path.FullName
        }

        q_debug_function "Invoke-Query" DarkCyan
        q_debug "Parameters ~|
            vertical:$vertical
            reverse:$reverse
            path:$path 
            pipedCount:$($pipedItems.Count)
            filter:$filter
            recurse:$recurse
            depth:$depth
            name:$name
            content:$content" DarkGray

        if($filter -notmatch "\*")
        {
            q_debug "[Parameter()]filter missing wildcards, appending... result: $filter"
            $filter = "*$filter*"
        }

        # 1. Resolve the candidate set (either from pipeline input or directional query engine)
        $candidates = if ($pipedItems.Count -gt 0)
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

        # 2. Apply regex filtering, deduplication, and caching
        $seenPaths   = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $cacheList   = if ($cache)
        { [System.Collections.Generic.List[object]]::new() 
        } else
        { $null 
        }
        $hasCriteria = ($null -ne $nameRegex) -or ($null -ne $contentRegex)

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
            if (-not $seenPaths.Add($fullName))
            { continue 
            }

            $matched = $false

            if (-not $hasCriteria)
            {
                $matched = $true
            } else
            {
                # Check filename regex first (cheap metadata check avoids reading file content when possible)
                if ($null -ne $nameRegex -and $nameRegex.IsMatch($entry.Name))
                {
                    $matched = $true
                }

                # Check file content regex only if not already matched and entry is a file
                if (-not $matched -and $null -ne $contentRegex -and -not $entry.PSIsContainer)
                {
                    try
                    {
                        # Stream lines lazily so large files stop reading on the very first matching line
                        foreach ($line in [System.IO.File]::ReadLines($fullName))
                        {
                            if ($contentRegex.IsMatch($line))
                            {
                                $matched = $true
                                break
                            }
                        }
                    } catch
                    {
                        # Ignore locked or binary access errors
                    }
                }
            }

            if ($matched)
            {
                if ($cache)
                { $cacheList.Add($entry) 
                }
                $entry
            }
        }

        if ($cache -and $cacheList.Count -gt 0)
        {
            $global:QueryResult = $cacheList.ToArray()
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
            # Stop/skip if this directory contains a .not file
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

    q_debug_function "rquery" DarkCyan
    q_debug "Parameters ~|
                path:$path 
            filter:$filter"

    Invoke-FastQuery -Path $path -Filter $filter -Direction Upward
}

<#
.SYNOPSIS
    Searches downward inside a directory for items matching a wildcard filter.

.DESCRIPTION
    Lists files and folders inside the specified directory (or the current working
    directory if none is provided) that match the given wildcard filter. Supports
    optional recursion up to a specified subfolder depth, includes hidden and
    system items (-Force), and suppresses permission or path errors.

.PARAMETER path
    The starting directory path for the search. Defaults to the current location.

.PARAMETER filter
    A wildcard filter string (* and ? only, not regex) to match item names.

.PARAMETER recurse
    A switch that enables searching through subdirectories.

.PARAMETER depth
    The maximum number of subdirectory levels to search when -recurse is used.
    Defaults to 0 (searches only the immediate contents of the starting folder).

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

    q_debug_function "vquery" DarkCyan
    q_debug "Parameters ~|
                path:$path 
            filter:$filter
            recurse:$recurse
            depth:$depth" DarkGray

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
}

<#
.SYNOPSIS
    Performs a level-by-level (breadth-first) downward search for items matching a wildcard filter.

.DESCRIPTION
    Searches inside a starting path (or the current directory if omitted) by querying one
    directory depth level at a time, starting at depth 0 and stepping down up to ($depth - 1).
    Accepts string paths as well as FileInfo or DirectoryInfo objects (automatically resolving
    a FileInfo object to its parent directory). Includes hidden/system items (-Force) and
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

    q_debug_function "hquery" DarkCyan
    q_debug "Parameters ~|
                path:$path 
            filter:$filter
            depth:$depth" DarkGray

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


function Get-MsiDatabaseVersion
{
    param (
        [string] $fn
    )

    try
    {
        $FullPath = (Resolve-Path $fn).Path
        $windowsInstaller = New-Object -com WindowsInstaller.Installer

        $database = $windowsInstaller.GetType().InvokeMember(
            "OpenDatabase", "InvokeMethod", $Null, 
            $windowsInstaller, @($FullPath, 0)
        )

        $q = "SELECT Value FROM Property WHERE Property = 'ProductVersion'"
        $View = $database.GetType().InvokeMember(
            "OpenView", "InvokeMethod", $Null, $database, ($q)
        )

        $View.GetType().InvokeMember("Execute", "InvokeMethod", $Null, $View, $Null)

        $record = $View.GetType().InvokeMember(
            "Fetch", "InvokeMethod", $Null, $View, $Null
        )

        $productVersion = $record.GetType().InvokeMember(
            "StringData", "GetProperty", $Null, $record, 1
        )

        $View.GetType().InvokeMember("Close", "InvokeMethod", $Null, $View, $Null)

        return $productVersion

    } catch
    {
        throw "Failed to get MSI file version the error was: {0}." -f $_
    }
}
function q_version
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $app
    )
    if ($global:prolix)
    { Write-Host "`n~~~~~~~~~~~~~~~~~~~~~~~~~~~~~`nRetrieving $app file version`n~~~~~~~~~~~~~~~~~~~~~~~~~~~~~`n" -ForegroundColor DarkRed 
    }
    if ($null -eq $app)
    { 
        Write-Host NullPointerException, passed argument app $app is null -ForegroundColor Red
        return  
    }
    if ($app -is [string])
    {
        try
        {
            $app = get-item $app
        } catch [System.Management.Automation.ItemNotFoundException]
        {
            Write-Host NullPointerException, item at $app not found -ForegroundColor Red
            return
        }
    }
    if ($app -isnot [System.IO.FileInfo])
    {
        Write-Host Argument type $($path.GetType()) is not a valid type -ForegroundColor Red
        return
    }

    if ($app.name -match "\.exe$")
    {
        return $app.VersionInfo.FileVersion
    } elseif ($app.Name -match "\.msi$")
    {
        return Get-MsiDatabaseVersion $app
    }
}

function Test-Installed
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $app,
        [Parameter()] [switch]
        $allDrives,
        [Parameter()] [switch]
        $deep,
        [Parameter()] [switch]
        $exact,
        [Parameter()]
        $filter = "*.exe"
    )
    if ($app -is [System.Array])
    {
        return Test-InstalledBulk $app -allDrives:$allDrives -deep:$deep -exact:$exact -filter $filter
    }
    if ($app -is [System.IO.FileInfo])
    {
        $app = $app.name
    } elseif ($app -is [System.IO.DirectoryInfo])
    {
        $app = $app.name
    }
    if ($app -isnot [string])
    {
        Write-Host Argument type $($filename.GetType()) is not a valid type -ForegroundColor Red
        return
    }
    if ($global:prolix)
    { Write-Host "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~`nChecking if $app is installed`n~~~~~~~~~~~~~~~~~~~~~~~~~~~~~" -ForegroundColor DarkRed 
    }

    $standardLocations = @(
        "\Program Files"
        "\Program Files (x86)"
        "\Users\$ENV:USERNAME\Appdata\Roaming"
        "\Users\$ENV:USERNAME\Appdata\Local"
    )

    if ($allDrives)
    {
        $drives = (Get-AllVolumes).volumes.driveLetter | ForEach-Object { return "$($_[0]):" }
    } else
    { $drives = @("C:") 
    }



    $paths = $ENV:PATH -split ";"

    if ($global:prolix)
    { Write-Host "-------------------`n  > Querying ENV PATH" -ForegroundColor DarkCyan 
    }
    foreach ($p in $paths)
    {
        $appName = $app -replace $(q_get_ext $app), ""
        if ($p -notmatch $appName)
        { continue 
        }
        if ($global:prolix)
        { Write-Host "`n    < Querying $p >" -ForegroundColor DarkGray 
        }
        $res = hquery $p -ErrorAction SilentlyContinue -filter $filter | Where-Object { ($exact -and ($_.name -match "^$appName\.[a-zA-Z]+$") ) -or ( !$exact -and ($_.name -match $appName)) } | Select-Object -First 1
        if ($null -ne $res)
        {
            return $res
        }
    }

    $i = 5
    foreach ($d in $drives)
    {
        if ($global:prolix)
        { Write-Host "-------------------`n  > Querying $d - Shallow Sweeep" -ForegroundColor DarkCyan 
        }
        if ($global:prolix)
        { Write-Host "`n    < Depth $i >" -ForegroundColor DarkGray 
        }
        $res = hquery "$d" -depth $i -ErrorAction SilentlyContinue -filter $filter | Where-Object { ($exact -and ($_.name -match "^$app\.[a-zA-Z]+$") ) -or ( !$exact -and ($_.name -match $app)) } | Select-Object -First 1
        if ($null -ne $res)
        {
            return $res
        }
    }

    foreach ($d in $drives)
    {
        if ($global:prolix)
        { Write-Host "-------------------`n  > Querying $d - Mid Focused sweep" -ForegroundColor DarkCyan 
        }
        foreach ($l in $standardLocations)
        {
            if (!(Test-Path "$d$l") )
            {
                Write-Host "`n    < $l does not exist in $d >" -ForegroundColor DarkYellow
                continue
            }
            if ($global:prolix)
            { Write-Host "`n    < Depth $i : Searching $d$l >" -ForegroundColor DarkGray 
            }
            $res = hquery "$d$l" -depth $i -ErrorAction SilentlyContinue -filter $filter | Where-Object { ($exact -and ($_.name -match "^$app\.[a-zA-Z]+$") ) -or ( !$exact -and ($_.name -match $app)) } | Select-Object -First 1
            if ($null -ne $res)
            {
                return $res
            }
        }
    }

    if ($deep)
    {
        $i = 20
        foreach ($d in $drives)
        {
            if ($global:prolix)
            { Write-Host "-------------------`n  > Querying $d - Deep Unfocused sweep" -ForegroundColor DarkCyan 
            }
            if ($global:prolix)
            { Write-Host "`n    < Depth $i >" -ForegroundColor DarkGray 
            }
            $res = hquery "$d" -depth $i -ErrorAction SilentlyContinue -filter $filter | Where-Object { ($exact -and ($_.name -match "^$app\.[a-zA-Z]+$") ) -or ( !$exact -and ($_.name -match $app)) } | Select-Object -First 1
            if ($null -ne $res)
            {
                return $res
            }
        }
    }
}

function Test-InstalledBulk
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $app,
        [Parameter()] [switch]
        $allDrives,
        [Parameter()] [switch]
        $deep,
        [Parameter()] [switch]
        $exact,
        [Parameter()]
        $filter = "*.exe"
    )
    if ($app -isnot [System.Array])
    {
        Write-Host Argument type $($filename.GetType()) is not a valid type -ForegroundColor Red
        return
    }
    if ($global:prolix)
    { Write-Host "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~`nChecking if any of: $app is installed`n~~~~~~~~~~~~~~~~~~~~~~~~~~~~~" -ForegroundColor DarkRed 
    }

    $standardLocations = @(
        "\Program Files"
        "\Program Files (x86)"
        "\Users\$ENV:USERNAME\Appdata\Roaming"
        "\Users\$ENV:USERNAME\Appdata\Local"
    )

    if ($allDrives)
    {
        $drives = (Get-AllVolumes).volumes.driveLetter | ForEach-Object { return "$($_[0]):" }
    } else
    { $drives = @("C:") 
    }



    $paths = $ENV:PATH -split ";"

    if ($global:prolix)
    { Write-Host "-------------------`n  > Querying ENV PATH" -ForegroundColor DarkCyan 
    }
    foreach ($p in $paths)
    {
        foreach ($a in $app)
        {
            $appName = $a -replace $(q_get_ext $a), ""
            if ($p -notmatch $appName)
            { continue 
            }
            if ($global:prolix)
            { Write-Host "`n    < Querying $p >" -ForegroundColor DarkGray 
            }
            $res = hquery $p -ErrorAction SilentlyContinue -filter $filter | Where-Object { ($exact -and ($_.name -match "^$appName\.[a-zA-Z]+$") ) -or ( !$exact -and ($_.name -match $appName)) } | Select-Object -First 1
            if ($null -ne $res)
            {
                return $res
            }
        }
    }

    $i = 5
    foreach ($d in $drives)
    {
        if ($global:prolix)
        { Write-Host "-------------------`n  > Querying $d - Shallow Sweeep" -ForegroundColor DarkCyan 
        }
        if ($global:prolix)
        { Write-Host "`n    < Depth $i >" -ForegroundColor DarkGray 
        }
        $res = hquery "$d" -depth $i -ErrorAction SilentlyContinue -filter $filter | ForEach-Object {
            if ($exact)
            {
                foreach ($a in $app)
                {
                    if ($_.name -match "^$a\.[a-zA-Z]+$")
                    {
                        return $_
                    }
                }
            } else
            {
                foreach ($a in $app)
                {
                    if ($_.name -match $app)
                    {
                        return $_
                    }
                }
            } } | Select-Object -First 1
        if ($null -ne $res)
        {
            return $res
        }
    }

    foreach ($d in $drives)
    {
        if ($global:prolix)
        { Write-Host "-------------------`n  > Querying $d - Mid Focused sweep" -ForegroundColor DarkCyan 
        }
        foreach ($l in $standardLocations)
        {
            if (!(Test-Path "$d$l") )
            {
                Write-Host "`n    < $l does not exist in $d >" -ForegroundColor DarkYellow
                continue
            }
            if ($global:prolix)
            { Write-Host "`n    < Depth $i : Searching $d$l >" -ForegroundColor DarkGray 
            }
            $res = hquery "$d$l" -depth $i -ErrorAction SilentlyContinue -filter $filter | ForEach-Object {
                if ($exact)
                {
                    foreach ($a in $app)
                    {
                        if ($_.name -match "^$a\.[a-zA-Z]+$")
                        {
                            return $_
                        }
                    }
                } else
                {
                    foreach ($a in $app)
                    {
                        if ($_.name -match $app)
                        {
                            return $_
                        }
                    }
                } } | Select-Object -First 1
            if ($null -ne $res)
            {
                return $res
            }
        }
    }

    $i = 20
    if ($deep)
    {
        foreach ($d in $drives)
        {
            if ($global:prolix)
            { Write-Host "-------------------`n  > Querying $d - Deep Unfocused sweep" -ForegroundColor DarkCyan 
            }
            if ($global:prolix)
            { Write-Host "`n    < Depth $i >" -ForegroundColor DarkGray 
            }
            $res = hquery "$d" -depth $i -ErrorAction SilentlyContinue -filter $filter | ForEach-Object {
                if ($exact)
                {
                    foreach ($a in $app)
                    {
                        if ($_.name -match "^$a\.[a-zA-Z]+$")
                        {
                            return $_
                        }
                    }
                } else
                {
                    foreach ($a in $app)
                    {
                        if ($_.name -match $app)
                        {
                            return $_
                        }
                    }
                } } | Select-Object -First 1
            if ($null -ne $res)
            {
                return $res
            }
        }
    }
}

function Get-InstalledVersion
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $app,
        [Parameter()] [switch]
        $allDrives,
        [Parameter()] [switch]
        $deep,
        [Parameter()] [switch]
        $exact,
        [Parameter()]
        $filter = "*.exe"
    )
    
    $found = Test-Installed $app -allDrives:$allDrives -deep:$deep -exact:$exact -filter $filter
    if ($null -ne $found)
    {
        return q_version $found
    }
}

function ValueAtIndex
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $indexable,
        # Index
        [Parameter()]
        [int]
        $i,
        [Parameter()]
        [switch]
        $last,
        # Index
        [Parameter()]
        [int]
        $offset = 1
    )
    if (q_isnot $indexable @([string], [System.Array]))
    {
        Write-Host Argument type $($indexable.GetType()) is not a valid type -ForegroundColor Red
        return
    }
    $last = $last -or ($i -ge ($indexable.length))
    if ($last)
    {
        return $indexable[$indexable.length - $offset]
    } else
    {
        return $indexable[$i]
    }
}
New-Alias -Name ati -Value ValueAtIndex -Scope Global -Force

function get-pastcommand
{
    [CmdletBinding()]
    param (
        [Parameter()]
        [int]
        $i = -1,
        [Parameter()]
        [switch]
        $last,
        [Parameter()]
        [string]
        $search,
        [Parameter()]
        $depth
    )
    if ($null -ne $depth)
    {
        if ($depth -match "def")
        {
            $global:commandSearchDepth = 100
        } else
        {
            $global:commandSearchDepth = $depth
        }
    }
    $commands = Get-Content (Get-PSReadlineOption).HistorySavePath
    $len = $commands.length
    if ($last)
    {
        return ati $commands -last -offset 2
    } elseif ($i -eq -1)
    {
        if ($null -eq $global:commandSearchDepth)
        { $global:commandSearchDepth = 100 
        }
        #$commands = $command[($len - $global:commandSearchDepth)..($len - 1)]
        $commands = __truncate $commands -fromStart ($len - $global:commandSearchDepth)
        return $commands | Select-String $search
    } else
    {
        return $commands[$i]
    }
    
}
New-Alias -Name pastcmd -Value get-pastcommand -Scope Global -Force

function q_get_sysinfo
{

    [CmdletBinding()]
    param (
        [Parameter()]
        [switch]
        $quick = $false,
        [Parameter()]
        [switch]
        $out
    )

    $ErrorActionPreference = 'STOP'
    if ($prolix)
    { Write-Host "Logging System Information" -ForegroundColor DarkCyan 
    } 
  
    $select = @("OS name", "Version", "Registered Owner", "Original Install Date", "System", "Physical Memory")
    if ($null -eq $global:systeminfo)
    { $global:systemInfo = SystemInfo 
    }
    $osversion = ([string]($global:systemInfo | Select-String "OS Version")[0])
    $length = $osversion.length
    $versionNumber = $osversion.substring(($length - 5), 5)
    $versionInfo = $versionNumber
    if ($prolix)
    { Write-Host "    << Version Build: $VersionInfo >>" -ForegroundColor DarkGray 
    } 

    $qsysInfo = $global:systemInfo | Select-String $select
    $qsysInfo = q_parseString $qsysInfo
    $userInfo = net users
    $userInfo = q_parseString $userInfo 
    $selectn = @("DNS Suffix Search List", "IPv4 Address", "Physical Address", "Connection-specific DNS Suffix", "adapter", "Media State", "lmco.com")
    if ($prolix)
    { Write-Host "~~~~~~~~~~~~~~~~~~~~~~~~~`n    Getting Network Info >>" -ForegroundColor DarkGray 
    } 
    $networkInfo = ipconfig /all 
    $qnetworkInfo = $networkInfo | Select-String $selectn
    $qnetworkInfo = q_parseString $qnetworkInfo 
    if ($prolix)
    { Write-Host "~~~~~~~~~~~~~~~~~~~~~~~~~`n    Getting CPU Info >>" -ForegroundColor DarkGray 
    } 
    $cpuinfo = GET-wmiobject -class Win32_Processor | Select-Object *
    $qcpuinfo = $cpuinfo | Select-Object MaxClockSpeed, Name, NumberOfCores
    $qcpuinfo = q_parseString $qcpuinfo 
    if ($prolix)
    { Write-Host "~~~~~~~~~~~~~~~~~~~~~~~~~`n    Getting Disk Info >>" -ForegroundColor DarkGray 
    } 
    try
    {
        $diskInfo = Get-Partition | Where-Object { $_.DriveLetter -match "[a-zA-Z]" } | `
                Where-Object { $_.DiskID -NotMatch "apricorn" } | `
                Select-Object DriveLetter, @{n = "Capacity [GB]"; e = { [math]::Round($_.size / 1GB, 3) } }
        $diskInfo = q_parseString $diskInfo 
        $sumItems = Get-Partition | Where-Object { $_.DriveLetter -match "[a-zA-Z]" } | `
                Where-Object { $_.DiskID -NotMatch "apricorn" }
        [long]$sum = 0
        if ($PSVersionTable.PSVersion.Major -ge 3)
        {
            try
            {
                foreach ($item in $sumItems)
                { [long]$sum += [long]$item.size 
                }
            } catch
            {
                Write-Host 'q_get_sysinfo ! System does not support automated conversion from int64 to int32' -ForegroundColor Red
            }
        }
    } catch
    {
        $diskItems = Get-WmiObject -class win32_diskdrive | Where-Object { $_.Model -NotMatch "apricorn" }
        $diskInfo = $diskItems | Select-Object DeviceId, Model, @{n = "Capacity [GB]"; e = { [math]::Round($_.size / 1GB, 3) } }
        $diskInfo = q_parseString $diskInfo 
        [long]$sum = 0
        foreach ($item in $diskItems)
        { 
            try
            {
                $itemSum = $item | Select-Object -expand size
                [long]$sum += [long]$itemSum 
            } catch
            {
            }
        }
    }
    
  
    $quickInfo = "
            $($qsysInfo)
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            Friendly Version Name :: $($versionInfo)
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            $($userInfo)
            $($qnetworkInfo)
            $($qcpuinfo)
            $($diskInfo)

            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~    
            Sum Capacity For All Disks :: $([math]::Round(($sum / 1GB), 3)) GB
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            From global.cfg :: 
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

            //TODO

            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            System Notes ::
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

            //TODO

            "

    if ($quick)
    {
        $ErrorActionPreference = 'Continue'
        return $quickInfo
    }
  
    if ($prolix)
    { Write-Host "~~~~~~~~~~~~~~~~~~~~~~~~~`n    Getting Detailed Info >>" -ForegroundColor DarkGray 
    } 
    $sysInfo = q_parseString $sysInfo 
    $networkInfo = q_parseString $networkInfo 
    $cpuinfo = q_parseString $cpuinfo 
    $userInfo = Get-WmiObject win32_UserAccount -Filter { LocalAccount="True" } | Select-Object *
    $userInfo = q_parseString $userInfo 
    $boardinfo = Get-WmiObject win32_baseboard  | Select-Object *
    $boardinfo = q_parseString $boardinfo 
    try
    {
        $volInfo = Get-Partition | `
                Where-Object { $_.DiskID -NotMatch "apricorn" } | `
                Select-Object `
                DriveLetter, `
                Type, `
            @{n = "Capacity [GB]"; e = { [math]::Round($_.size / 1GB, 3) } }, `
                DiskId
    } catch
    {
        $volInfo = Get-WmiObject -class win32_volume | `
                Where-Object { $_.Label -notmatch "apricorn" } | `
                Select-Object `
                Name, `
                Label, `
                FileSystem, `
            @{n = "Capacity [GB]"; e = { [math]::Round($_.capacity / 1GB, 3) } }, `
            @{n = "Freespace [GB]"; e = { [math]::Round($_.freespace / 1GB, 3) } }
    }
    $ErrorActionPreference = 'Continue'
    $volInfo = q_parseString $volInfo 0
    $driveInfo = "`n ~ DISK INFO ~`n"
    $driveInfo += $diskInfo
    $driveInfo += "`n ~ VOLUME INFO ~"
    $driveInfo += $volInfo
    $peripheralInfo = Get-WMIObject -Class Win32_PnPEntity | Select-Object Name, Status, PNPClass
    $peripheralInfo = q_parseString $peripheralInfo 
    
  
    $content = 
    "
            $(Get-Date)

            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            // QUICK INFO: $($env:ComputerName) //////////////////////////////////////////////////////////////////////
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

            $($quickInfo)

            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            // SYSINFO: $($env:ComputerName) //////////////////////////////////////////////////////////////////////
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

            $($sysInfo)

            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            // LOCAL USER INFO: $($env:ComputerName) //////////////////////////////////////////////////////////////
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

            $($userInfo)

            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            // NETINFO: $($env:ComputerName) //////////////////////////////////////////////////////////////////////
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

            $($networkInfo)

            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            // DISK/VOLUME INFO: $($env:ComputerName) /////////////////////////////////////////////////////////////
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

            $($driveInfo)

            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            // PROCESSOR INFO: $($env:ComputerName) ///////////////////////////////////////////////////////////////
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

            $($cpuinfo)

            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            // MOTHERBOARD INFO: $($env:ComputerName) /////////////////////////////////////////////////////////////
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

            $($boardinfo)

            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
            // PERIPHERAL INFO: $($env:ComputerName) //////////////////////////////////////////////////////////////
            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

            $($peripheralInfo)
            "

    if ($out)
    {
        $paths = @(
            "C:\Users\$ENV:USERNAME\.Powershell"
        )

        $date = (Get-Date).toString('ddMMMyyyy')
        $logdate = "sysinfo-$date.log"

        foreach ($p in $paths)
        {
            $logDir = "$p\$ENV:COMPUTERNAME"
            $log = new-item "$logDir\$logdate" -ErrorAction SilentlyContinue -force
            if ($null -eq $log)
            { $log = get-item  "$logDir\$logdate" 
            }
        }
    }

    $ErrorActionPreference = 'Continue'
    if (!$prolix)
    {
        $global:logsys = $content
        return
    }
  
    return $content
}
New-Alias -Name logsys -Value q_get_sysinfo -Scope Global -Force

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
    param (
        [double]$Value,
        [string]$FromUnit,
        [string]$ToUnit
    )

    switch ("$FromUnit-$ToUnit")
    {
        "nm-cm"
        { return $Value / 10000000 
        }
        "cm-nm"
        { return $Value * 10000000 
        }
        "inches-mm"
        { return $Value * 25.4 
        }
        "mm-inches"
        { return $Value / 25.4 
        }
        "kg-lb"
        { return $Value * 2.20462 
        }
        "lb-kg"
        { return $Value / 2.20462 
        }
        "ml-floz"
        { return $Value * 0.033814 
        }
        "floz-ml"
        { return $Value / 0.033814 
        }
        "cm-inches"
        { return $Value / 2.54 
        }
        "inches-cm"
        { return $Value * 2.54 
        }
        "meters-feet"
        { return $Value * 3.28084 
        }
        "feet-meters"
        { return $Value / 3.28084 
        }
        "liters-gallons"
        { return $Value * 0.264172 
        }
        "gallons-liters"
        { return $Value / 0.264172 
        }
        default
        {
            Write-Error "Conversion from $FromUnit to $ToUnit is not supported."
            return $null
        }
    }
}
