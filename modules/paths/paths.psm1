function Test-IsSymLink ($InputObject)
{
    ___start Test-IsSymLink
    if(__is $InputObject @("System.IO.FileInfo","System.IO.DirectoryInfo"))
    {
        $input_PATH = $InputObject.FullName
    } elseif($InputObject -is [Microsoft.Win32.RegistryKey])
    {
        return ___return $false
    } elseif(!$(__is $InputObject  @([string],[int])))
    {
        Write-Host "!_Expected type System.IO or string or int, Found: $($InputObject.GetType())_____!`n`n$_`n" -ForegroundColor Red
        return ___return
    } else
    {
        $input_PATH = $InputObject
    }

    try
    {
        $input_ITEM = Get-Item $input_PATH -Force -ErrorAction Stop
    } catch
    {
        Write-Host "!_Failed to get item: $_ _____!`n`n$_`n" -ForegroundColor Red
        return ___return
    }

    return ___return $($input_ITEM.FullName -ne $input_ITEM.ResolvedTarget -and "$($input_ITEM.ResolvedTarget)" -ne "")

}

function Get-ParentDirectory
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $path,
        [Parameter()]
        $until,
        [Parameter()]
        [int]$count = 0
    )
    if (__nullemptystr $path)
    {
        $path = Get-Location
    }
    if (__is $path  @([System.IO.FileInfo], [System.IO.DirectoryInfo]))
    {
        $path = $path.fullname
    }
    if ($count -gt 0)
    {
        $path = Split-Path $path
        $count--
        return Get-ParentDirectory $path -count $count
    }
    return split-path $path
}
New-Alias -Name ".." -Value Get-ParentDirectory -Scope Global -Force

function Get-PathDepth ($path)
{
    $split = $path -split "/"
    for ($i = 0; $i -lt $split.length; $i++)
    {
        if (__nullemptystr $split[$i])
        {
            $split = __truncate $split -indexAndDepth @($i, 1)
        }
    }
    return $split.length
}

function Format-Path ([string]$path, [int]$lengthLimit)
{
    ___start Format-Path
    ___debug "initial:path:$path"
    ___debug "initial:lengthLimit:$lengthLimit"
    if($path.Length -lt $lengthLimit)
    {
        return ___return $path
    }

    $path = Get-Path $path

    $root = Get-Root $path

    $leaf = Split-Path $path -Leaf

    $parent = Split-Path $(Split-Path $path) -Leaf

    $withParent = "$root.../$parent/$leaf"

    if($withParent.Length -lt $lengthLimit)
    {
        return ___return $withParent
    }

    return ___return "$root.../$leaf"
}

function ConvertTo-LixuxPathDelimiter ($path, [switch]$help)
{
    ___start 'ConvertTo-LixuxPathDelimiter'
    ___debug "initial:path:$path"

    if($help)
    {
        ___end
        return "ConvertTo-LixuxPathDelimiter [-path] <string[]> [-help]`nReplaces every \ with /. Accepts one path or an array."
    }

    $result = $path -replace "\\","/"
    ___debug "result:$result"
    return ___return $result
}

function Set-ExtensionLowercase
{
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $dir  = [System.IO.Path]::GetDirectoryName($Path)
    $name = [System.IO.Path]::GetFileNameWithoutExtension($Path)
    $ext  = [System.IO.Path]::GetExtension($Path)

    if ([string]::IsNullOrEmpty($ext))
    {
        # No extension, just return original
        return $Path
    }

    $newName = $name + $ext.ToLowerInvariant()

    if ([string]::IsNullOrEmpty($dir))
    {
        return $newName
    } else
    {
        return [System.IO.Path]::Combine($dir, $newName)
    }
}

function Get-Root ($inputObject)
{
    ___start Get-Root
    ___debug "init:inputObject:$inputObject"

    if($null -eq $inputObject)
    { $inputObject = "$(Get-Location)"
    }
    if($inputObject -is [string])
    {
        $inputObject = $inputObject -replace ".+?::\\\\","\\"

        $d = if($inputObject -match "\\")
        {"\\"
        } else
        {"/"
        }

        if($inputObject -match "^[A-Z]:")
        {
            return ___return $(__match $inputObject "(^[A-Z]:$d)" -Get -Index 1)
        } elseif($inputObject -match "^$d$d.+?")
        {
            return ___return $(__match $inputObject "(^$d$d.+?$d)" -Get -Index 1)
        }
    }
    ___end
}




function Get-DosPath
{
    param (
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    ___start Get-DosPath
    ___debug "initial:FilePath:$FilePath"

    if(-not (__isWindows))
    {
        ___end
        Write-Error "Get-DosPath: DOS short paths only exist on Windows."
        return
    }

    try
    {
        if(-not (Test-Path -LiteralPath $FilePath))
        { throw "File or directory not found: $FilePath"
        }
        # .NET and Win32 don't follow PowerShell's current location
        $full = (Resolve-Path -LiteralPath $FilePath).ProviderPath
        ___debug "full:$full"

        $signature = @"
[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Auto)]
public static extern int GetShortPathName(
    string lpszLongPath,
    System.Text.StringBuilder lpszShortPath,
    int cchBuffer);
"@
        Add-Type -MemberDefinition $signature -Name Win32Utils -Namespace Win32

        $shortPath = New-Object System.Text.StringBuilder 260
        $length = [Win32.Win32Utils]::GetShortPathName($full, $shortPath, $shortPath.Capacity)
        if($length -gt $shortPath.Capacity)
        {
            ___debug "buffer:growing to $length"
            $shortPath = New-Object System.Text.StringBuilder $length
            $length = [Win32.Win32Utils]::GetShortPathName($full, $shortPath, $shortPath.Capacity)
        }
        if($length -eq 0)
        { throw "Could not retrieve short path name for: $full"
        }

        $result = (Set-ExtensionLowercase $shortPath.ToString()).Replace("\", "/")
        ___debug "result:$result"
        ___end
        return $result
    } catch
    {
        ___end
        Write-Error $_.Exception.Message
    }
}


function Get-PathPipe
{
    [CmdletBinding()]
    param (
        [Parameter(ValueFromPipeline)]
        $pipe
    )
    ___start 'Get-PathPipe'

    return ___return $(Get-Path $pipe)
}

function Get-Path 
{
    [CmdletBinding()]
    param (
        [switch]$exists,
        [switch]$notexists,
        [Alias('c')]
        [switch]$clip,
        [switch]$ignoreSymlink,
        [switch]$dosFormat,
        [switch]$extension,
        [switch]$help,
        [switch]$confirm,
        [Parameter(ValueFromRemainingArguments)]
        $a_
    )

    ___start Get-Path
    $resolve = !$ignoreSymlink
    # Remaining arguments arrive as a List, so flatten to a real array
    $paths = @($a_ | ForEach-Object { $_ })
    ___debug "exists:$exists notexists:$notexists clip:$clip extension:$extension"
    ___debug "resolve:$resolve dosFormat:$dosFormat confirm:$confirm help:$help"
    ___debug "count:$($paths.Count) a_:.$paths."

    if($help -or ($paths.Count -eq 1 -and "$($paths[0])" -eq "help" -and -not (Test-Path help)))
    {
        ___debug "help:showing"
        ___end
        return @'
## NAME
Get-Path - Resolve a path, index, query result or volume spec to a full path.

## SYNOPSIS
Get-Path [[-a_] <object[]>] [-exists|-notexists] [-clip] [-ignoreSymlink]
         [-dosFormat] [-extension] [-confirm] [-help]

## INPUT
(nothing)        Pick a folder in the current directory.
path             Existing paths resolve to full paths. Others are normalized.
file/dir object  Its full path.
3 or f           Item by index (f = first) from QueryResult or current directory.
text             Name match against QueryResult, if set.
m:<regex>        Matching names in the current directory, joined by ";".
vol::LABEL::path Path on the volume with that label.

## PARAMETERS
-exists          Returns True/False.
-notexists       Returns True/False, inverted.
-clip, -c        Copies the result to the clipboard instead of returning it.
-ignoreSymlink   Returns the link itself, not its target.
-dosFormat       Windows path format (Windows only).
-extension       Returns only the file extension ("\" or "/" for directories).
-confirm         Asks y/N before overwriting the clipboard.
-help            Shows this text.
'@
    }

    if($exists -and $notexists)
    {
        Write-Error "Get-Path: -exists and -notexists cannot be used together."
        ___end
        return
    }

    if($paths.Count -eq 0 -or ($paths.Count -eq 1 -and "$($paths[0])" -eq ""))
    {
        ___debug "choose:prompting"
        $items = @(Get-ChildItem -Path "$PWD" -Force | Where-Object { $_.PSIsContainer })
        $index = if($items)
        { __choose_item $items -substringLeft
        }
        ___debug "choose:index:$index"
        if($null -eq $index -or $index -lt 0 -or $index -ge $items.Count)
        {
            ___debug "choose:nothing selected"
            ___end
            return
        }
        $paths = @($items[$index].FullName)
    }

    $result = $null
    $convert = $true

    if($paths.Count -gt 1)
    {
        ___debug "multi:resolving each"
        $result = @($paths | ForEach-Object {
                Get-Path -exists:$exists -notexists:$notexists -ignoreSymlink:$ignoreSymlink -dosFormat:$dosFormat -extension:$extension -a_ $_
            })
        # Items are already converted
        $convert = $false
    } elseif($exists -or $notexists)
    {
        $found = [bool](Test-Path $paths[0])
        ___debug "test:found:$found"
        return ___return ($found -ne [bool]$notexists)
    } else
    {
        $in = $paths[0]
        $l_ = "$(Get-Location)"
        ___debug "l_:$l_"

        switch ($in)
        {
            { $_ -is [System.IO.FileSystemInfo] }
            {
                ___debug "case:System.IO object"
                $result = if($resolve -and (Test-IsSymLink $_) -and $_.ResolvedTarget)
                { $_.ResolvedTarget
                } else
                { $_.FullName
                }
                break
            }
            { Test-Path $_ }
            {
                ___debug "case:existing path:$_"
                try
                {
                    # Literal first, so names with [ ] work
                    $found = if(Test-Path -LiteralPath $_)
                    { @(Get-Item -LiteralPath $_ -Force -ErrorAction Stop)
                    } else
                    { @(Get-Item $_ -Force -ErrorAction Stop)
                    }
                } catch
                {
                    Write-Error "Get-Path: path exists but cannot be read: $_"
                    break
                }
                $result = @(foreach($item in $found)
                    {
                        $isSym = Test-IsSymLink $item
                        $isReg = $item.PSProvider.Name -eq "Registry"
                        ___debug "item:$item isSym:$isSym isReg:$isReg"
                        $res = if($isSym -and $resolve)
                        { $item.ResolvedTarget
                        } elseif($isReg)
                        { $item.Name
                        } else
                        { $item.FullName
                        }
                        if(-not $res)
                        { $res = $item.Name
                        }
                        $res -replace "HKEY_LOCAL_MACHINE", "HKLM:" -replace "HKEY_CURRENT_USER", "HKCU:"
                    })
                break
            }
            { $null -ne $global:QueryResult }
            {
                $query = @($global:QueryResult)
                ___debug "case:query results:count:$($query.Count)"
                if($_ -match "^([0-9]+|f)$")
                {
                    $i = if($_ -eq "f")
                    { 0
                    } else
                    { [int]"$_"
                    }
                    ___debug "query:index:$i"
                    if($i -ge $query.Count)
                    {
                        Write-Error "Get-Path: index $i out of range for $($query.Count) query results."
                        break
                    }
                    $result = $query[$i].FullName
                    $global:QueryResult = $null
                    break
                }
                # Fall back to a literal match if the input is not valid regex
                $pattern = "$_"
                try
                { $null = [regex]::new($pattern)
                } catch
                { $pattern = [regex]::Escape($pattern)
                }
                $found = @($query | Where-Object { $_.Name -match $pattern })
                ___debug "query:pattern:$pattern matches:$($found.Count)"
                if($found.Count -eq 1)
                {
                    $result = $found[0].FullName
                } elseif($found.Count -gt 1)
                {
                    Write-Host "`nMultiple matches found:"
                    for($i = 0; $i -lt $found.Count; $i++)
                    { Write-Host "[$i] $($found[$i].FullName)"
                    }
                    $pick = Read-Host "Pick index of desired path"
                    ___debug "query:pick:$pick"
                    if($pick -notmatch '^\d+$' -or [int]$pick -ge $found.Count)
                    {
                        Write-Error "Get-Path: invalid selection '$pick'."
                        break
                    }
                    $result = $found[[int]$pick].FullName
                }
                if($result)
                {
                    $global:QueryResult = $null
                    break
                }
                # No match: let the cases below try
            }
            { $_ -match "^m:.+$" }
            {
                $regex = ($_ -split ":", 2)[1]
                ___debug "case:name regex:$regex"
                $names = @(Get-ChildItem -LiteralPath $l_ -Force | Where-Object { $_.Name -match $regex } | ForEach-Object { $_.FullName })
                ___debug "regex:matches:$($names.Count)"
                if($names)
                { $result = $names -join ";"
                }
                break
            }
            { $_ -match "^([0-9]+|f)$" }
            {
                $i = if($_ -eq "f")
                { 0
                } else
                { [int]"$_"
                }
                $children = @(Get-ChildItem -LiteralPath $l_ -Force)
                ___debug "case:index:$i of $($children.Count)"
                if($i -ge $children.Count)
                {
                    Write-Error "Get-Path: index $i out of range for current directory."
                    break
                }
                $item = $children[$i]
                $result = if($resolve -and (Test-IsSymLink $item) -and $item.ResolvedTarget)
                { $item.ResolvedTarget
                } else
                { $item.FullName
                }
                break
            }
            { $_ -match "vol::(.+)::(.+)" }
            {
                ___debug "case:volume:$_"
                $vol = __match $_ "vol::(.+)::(.+)" -getMatch -index 1
                $rest = __match $_ "vol::(.+)::(.+)" -getMatch -index 2
                $letter = Get-Volume | Where-Object { $_.FileSystemLabel -eq $vol } | Select-Object -First 1 -ExpandProperty DriveLetter
                ___debug "volume:label:$vol letter:$letter"
                if(-not $letter)
                {
                    Write-Error "Get-Path: no drive letter for volume '$vol'."
                    break
                }
                $result = "${letter}:$rest" -replace "(?!^)\\\\","\" -replace "\\","/"
                $convert = $false
                break
            }
            Default
            {
                ___debug "case:unresolved path:$_"
                $result = $_ -replace "(?!^)\\\\","\" -replace "\\","/" -replace "HKEY_LOCAL_MACHINE", "HKLM:" -replace "HKEY_CURRENT_USER", "HKCU:"
            }
        }
    }

    if($null -eq $result -or "$result" -eq "")
    {
        ___debug "result:none"
        ___end
        return
    }

    if($convert)
    { $result = @($result | ForEach-Object { ConvertTo-LixuxPathDelimiter $_ })
    }

    # Multiple inputs were already DOS formatted one by one
    if($dosFormat -and (__IsWindows) -and $paths.Count -eq 1)
    {
        ___debug "dos:converting"
        $result = @($result | ForEach-Object { Get-DosPath $_ })
    }

    if($extension)
    {
        ___debug "extension:extracting"
        $dirSep = if(__IsWindows)
        { '\' 
        } else
        { '/' 
        }
        $result = @($result | ForEach-Object {
                $p = "$_"
                if(Test-Path -LiteralPath $p -PathType Container)
                { $dirSep
                } else
                { [System.IO.Path]::GetExtension($p)
                }
            })
    }

    # A single item is returned as a scalar, as before
    if(@($result).Count -eq 1)
    { $result = @($result)[0]
    }
    ___debug "result:$result"

    if($clip)
    {
        if($confirm)
        {
            $answer = Read-Host "Replace clipboard with '$result' [y/N]"
            ___debug "confirm:answer:$answer"
            if($answer -notmatch '^\s*y(es)?\s*$')
            {
                ___end
                return
            }
        }
        Set-Clipboard $result
        ___end
        return
    }

    return ___return $result
}
New-Alias -Name gtp -Value Get-Path -Scope Global -Force
