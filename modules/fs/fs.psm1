if ($null -eq $global:_modify_module_location )
{
    if ($PSVersionTable.PSVersion.Major -ge 3)
    {
        $global:_modify_module_location = $PSScriptRoot
    } else
    {
        $global:_modify_module_location = Split-Path -Parent $MyInvocation.MyCommand.Definition
    }
}

$null = importhks nav

function New-Symlink ($RealTarget, [string]$NewSymPath)
{
    ___start "New-Symlink"
    ___debug "realTarget:$RealTarget"
    ___debug "newSymPath:$NewSymPath"
    $RealTarget = Get-Path $RealTarget
    if($NewSymPath -eq "")
    {
        $name = Get-Item $RealTarget | Select-Object -ExpandProperty Name
        $NewSymPath = "$pwd\$name"
    }
    if($RealTarget -eq $NewSymPath)
    {
        Write-Host "The real target:$RealTarget `nexists at the path provided:$NewSymPath" -ForegroundColor Yellow
        return ___return
    }
    if(__isLinux)
    {
        ln -s $RealTarget $NewSymPath
    } elseif (__isWindows)
    {
        New-Item -ItemType SymbolicLink -Path $NewSymPath -Value $RealTarget -Force
    }
    ___end
}

function New-Tunnel ($targetDirectory)
{
    ___start New-Tunnel
    if($targetDirectory -is [System.IO.DirectoryInfo])
    {
        $targetDirectory = $targetDirectory.FullName
    }
    ___debug "targetDirectory:$targetDirectory"
    if($targetDirectory -is [String])
    {
        try
        {
            $current = Get-Item "$pwd" -ErrorAction Stop
            $target = Get-Item $targetDirectory -ErrorAction Stop
            $a = "$($current.FullName)\$($target.Name)"
            $b = "$($target.FullName)\$($current.Name)"
            New-Item -ItemType SymbolicLink -Path $a -Value $target.Fullname -Force -ErrorAction Stop
            New-Item -ItemType SymbolicLink -Path $b -Value $current.FullName -Force -ErrorAction Stop
        } catch
        {
            Write-Host "!_Failed to create tunnelmod_modmod_!`n`n$_`n" -ForegroundColor Red
            return ___return
        }
    } else
    {
        Write-Host "!_target_directory_type_: $($targetDirectory.GetType) :_is_invalidmod_modmod_!`n`n$_`n" -ForegroundColor Red
        return ___return
    }
    ___end
}

function Invoke-NewDir ($path, [switch]$passthru, $left, $right)
{
    ___start Invoke-NewDir
    ___debug "initial:path:$path"
    ___debug "switch:passthru:$passthru"

    if($null -ne $left)
    {
        $pop = $true
        Push-Location $global:LeftSplitPWD
    } elseif ($null -ne $right)
    {
        $pop = $false
        Push-Location $global:RightSplitPWD
    }

    $path = Get-Path $path
    ___debug "path:$path"
    if(Test-Path $path)
    {
    } else
    {
        mkdir $path
    }

    if($pop)
    {
        Pop-Location
    }

    if($passthru)
    {
        return ___return $(Get-Item $path -Force)
    }
    ___end
}

function Invoke-NewItem ($path, [switch]$passthru, $left, $right)
{
    ___start Invoke-NewItem
    ___debug "initial:path:$path"
    ___debug "switch:passthru:$passthru"

    if($null -ne $left)
    {
        $pop = $true
        Push-Location $global:LeftSplitPWD
    } elseif ($null -ne $right)
    {
        $pop = $false
        Push-Location $global:RightSplitPWD
    }

    $path = Get-Path $path
    ___debug "path:$path"
    $parent = Split-Path $path
    ___debug "parent:$parent"
    if(Test-Path $parent)
    {
    } else
    {
        mkdir $parent
    }

    try
    {
        $res = Get-Item $path -Force -ErrorAction Stop
    } catch
    {
        $res = New-Item $path -Force -ItemType File
    }

    if($pop)
    {
        Pop-Location
    }

    if($passthru)
    {
        return ___return $res
    }
    ___end
}

function m_robocopy
{
    param([string]$source, [string]$destination, [switch]$mirror, [switch]$help, [switch]$confirm)

    ___start m_robocopy
    ___debug "initial:source:$source"
    ___debug "initial:destination:$destination"
    ___debug "initial:mirror:$mirror"
    ___debug "initial:help:$help"
    ___debug "initial:confirm:$confirm"

    if($help -or "$args" -eq "help" -or ($source -eq "help" -and -not $destination))
    {
        ___debug "help:showing"
        ___end
        return @'
## NAME
m_robocopy - Copy the CONTENTS of a directory, on Windows or Linux.

## SYNOPSIS
m_robocopy [-source] <string> [-destination] <string> [-mirror] [-confirm] [-help]

## PARAMETERS
-source       Directory to copy from.
-destination  Directory to copy into. Created if missing.
-mirror       Make destination match source.
              WARNING: DELETES files in destination that are not in source.
-confirm      Asks y/N before copying.
-help         Shows this text. "m_robocopy help" also works.

## TOOLS USED
Windows       Robocopy /E or /MIR
Linux         cp -a, or rsync -a --delete with -mirror

## EXAMPLES
m_robocopy C:\src D:\backup
m_robocopy /home/hks/src /mnt/backup -mirror -confirm
'@
    }

    if(-not $source -or -not $destination)
    {
        Write-Error "m_robocopy: -source and -destination are required."
        ___end
        return
    }

    if(-not (Test-Path -LiteralPath $source -PathType Container))
    {
        Write-Error "m_robocopy: source is not a directory: $source"
        ___end
        return
    }

    if($confirm)
    {
        $warning = if($mirror)
        { " (MIRROR: may delete files in the destination)" 
        } else
        { "" 
        }
        $answer = Read-Host "Copy '$source' -> '$destination'$warning [y/N]"
        ___debug "confirm:answer:$answer"
        if($answer -notmatch '^\s*y(es)?\s*$')
        {
            ___debug "confirm:skipped"
            ___end
            return
        }
    }

    if(__isWindows)
    {
        $mode = if($mirror)
        { '/MIR' 
        } else
        { '/E' 
        }
        ___debug "windows:Robocopy mode:$mode"
        $null = Robocopy $source $destination /MT $mode /NFL /NDL /NJH /NJS /NC /NS
        $code = $LASTEXITCODE
        ___debug "windows:exit:$code"
        if($code -ge 8)
        { Write-Error "m_robocopy: Robocopy failed ($code): $source -> $destination"
        } else
        { $global:LASTEXITCODE = 0
        }
    } elseif(__isLinux)
    {
        if($mirror -and -not (Get-Command rsync -ErrorAction SilentlyContinue))
        {
            Write-Error "m_robocopy: rsync is required for -mirror."
            ___end
            return
        }

        try
        {
            ___debug "linux:ensuring destination:$destination"
            $null = New-Item -ItemType Directory -Path $destination -Force -ErrorAction Stop

            if($mirror)
            {
                ___debug "linux:rsync -a --delete"
                rsync -a --delete "$source/" "$destination/"
            } else
            {
                # "/." copies the contents, matching Robocopy /E
                ___debug "linux:cp -a"
                cp -a "$source/." "$destination"
            }
            ___debug "linux:exit:$LASTEXITCODE"
            if($LASTEXITCODE -ne 0)
            { Write-Error "m_robocopy: copy failed ($LASTEXITCODE): $source -> $destination"
            }
        } catch
        {
            ___debug "error:$($_.Exception.Message)"
            Write-Error $_
        }
    } else
    {
        Write-Error "m_robocopy: unsupported platform."
    }

    ___end
}

function m_copy
{
    param($path, $destination, [switch]$mirror, [switch]$passthru, [switch]$help, [switch]$confirm)

    ___start m_copy
    ___debug "initial:path:$path"
    ___debug "initial:destination:$destination"
    ___debug "initial:mirror:$mirror"
    ___debug "initial:passthru:$passthru"
    ___debug "initial:help:$help"
    ___debug "initial:confirm:$confirm"
    ___debug "initial:args:$args"

    # "m_copy help" binds "help" to $path, so check that too
    if($help -or "$args" -eq "help" -or ("$path" -eq "help" -and -not $destination))
    {
        ___debug "help:showing"
        ___end
        return @'
## NAME
m_copy - Copy files and directories, locally or over SFTP.

## SYNOPSIS
m_copy [-path] <string[]> [-destination] <string[]> [-mirror] [-passthru] [-confirm] [-help]

## PARAMETERS
-path         Source(s). Wildcards allowed. user@host:path is treated as remote.
-destination  Target(s). Every source is copied to every destination.
-mirror       Directories only. Makes <destination>/<name> match the source.
              WARNING: DELETES files in the target that are not in the source.
-passthru     Returns the copied item(s). Local copies only.
-confirm      Asks y/N before each source/destination pair.
-help         Shows this text. "m_copy help" also works.

## BEHAVIOR
Directory       Copied INTO the destination as <destination>/<name>.
                Robocopy on Windows, LinuxRobocopy on Linux.
File            Copy-Item -Force (overwrites). A destination ending in / or \
                is created if missing. -mirror is ignored.
Remote (SFTP)   Uses Copy-SFTP. -mirror and -passthru are ignored.

## EXAMPLES
m_copy C:\source\file.txt C:\destination\
m_copy C:\source\dir D:\backup -mirror -confirm
m_copy a.txt, b.txt D:\one, D:\two
$item = m_copy C:\source\file.txt C:\destination\ -passthru
m_copy C:\source\file.txt hks@hkscenter://home/hks/

## ERRORS
Missing arguments, missing sources and Robocopy exit codes of 8 or higher
are reported with Write-Error.

## AUTHOR
Atypic, your chill hipster coder master.

## SEE ALSO
Copy-Item, Robocopy, Copy-SFTP
'@
    }

    if(-not $path -or -not $destination)
    {
        Write-Error "m_copy: -path and -destination are required. See m_copy -help."
        ___end
        return
    }

    # Fan out arrays, then stop so the arrays are not processed again
    if($path -is [System.Array] -or $destination -is [System.Array])
    {
        ___debug "fanout:sources:$(@($path).Count) destinations:$(@($destination).Count)"
        foreach ($p_ in @($path))
        {
            foreach ($d_ in @($destination))
            {
                ___debug "fanout:$p_ -> $d_"
                m_copy -path $p_ -destination $d_ -mirror:$mirror -passthru:$passthru -confirm:$confirm
            }
        }
        ___end
        return
    }

    $remote = '^[^\\/:]+@[^\\/:]+:'
    $srcRemote = "$path" -match $remote
    $dstRemote = "$destination" -match $remote
    ___debug "remote:source:$srcRemote destination:$dstRemote"

    # Do not run remote specs through Get-Path
    if(-not $srcRemote)
    {
        $resolved = Get-Path $path
        if($resolved)
        { $path = $resolved 
        }
    }
    if(-not $dstRemote)
    {
        $resolved = Get-Path $destination
        if($resolved)
        { $destination = $resolved 
        }
    }
    ___debug "path:$path"
    ___debug "destination:$destination"

    if($confirm)
    {
        $warning = if($mirror)
        { " (MIRROR: may delete files in the target)" 
        } else
        { "" 
        }
        $answer = Read-Host "Copy '$path' -> '$destination'$warning [y/N]"
        ___debug "confirm:answer:$answer"
        if($answer -notmatch '^\s*y(es)?\s*$')
        {
            ___debug "confirm:skipped"
            ___end
            return
        }
    }

    $results = @()
    try
    {
        if($srcRemote -or $dstRemote)
        {
            ___debug "sftp:start"
            $null = Import-HKShell remote
            Copy-SFTP $path -> $destination
            ___debug "sftp:returned"
        } else
        {
            foreach ($i in @(Get-Item $path -Force -ErrorAction Stop))
            {
                ___debug "item:$($i.FullName) container:$($i.PSIsContainer)"
                if($i.PSIsContainer)
                {
                    $target = Join-Path $destination $i.Name
                    ___debug "dir:target:$target"
                    m_robocopy -source $i.FullName -destination $target -mirror:$mirror
                } else
                {
                    if("$destination" -match '[\\/]$' -and -not (Test-Path -LiteralPath $destination))
                    {
                        ___debug "file:creating:$destination"
                        $null = New-Item -ItemType Directory -Path $destination -Force -ErrorAction Stop
                    }
                    $target = if(Test-Path -LiteralPath $destination -PathType Container)
                    { Join-Path $destination $i.Name
                    } else
                    { $destination
                    }
                    ___debug "file:target:$target"
                    $parent = Split-Path $target -Parent
                    if($parent -and -not (Test-Path -LiteralPath $parent))
                    {
                        ___debug "file:creating parent:$parent"
                        $null = New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop
                    }
                    Copy-Item -LiteralPath $i.FullName -Destination $target -Force -ErrorAction Stop
                }

                ___debug "copied:$($i.FullName) -> $target"
                if($passthru)
                { $results += Get-Item -LiteralPath $target -Force -ErrorAction Stop
                }
            }
        }
    } catch
    {
        ___debug "error:$($_.Exception.Message)"
        Write-Error $_
    }

    if($passthru -and $results)
    {
        ___debug "return:count:$($results.Count)"
        return ___return $results
    }
    ___end
}

function Invoke-GetItem ($item, [switch]$all)
{
    ___start Invoke-GetItem
    if($null -eq $global:clip)
    { $global:clip = @() 
    }
    if($all)
    {
        return ___return $(Get-ChildItem "$PWD" | ForEach-Object {
                Invoke-GetItem $_.FullName
            })
    }
    if($item -is [System.Array])
    {
        return ___return $($item | ForEach-Object {
                Invoke-GetItem $_
            })
    }
    $global:clip += Get-Path $item
    $null = $global:clip ## To remove debug message
    ___end
}

[int]$global:KEBAB = 0
[int]$global:CAMEL = 1
[int]$global:SNAKE = 2

function ConvertTo-NameFormat ([string]$inputObject, [int]$from = 1, [int]$to = 0)
{

    ___start ConvertTo-NameFormat

    ___debug "initial:inputObject:$inputObject"
    ___debug "from:$from"
    ___debug "to:$to"
    ___debug 'Note:
[int]$global:KEBAB = 0
[int]$global:CAMEL = 1
[int]$global:SNAKE = 2
    '

    if($from -eq $global:KEBAB)
    {

        if($to -eq $global:CAMEL)
        {
            $words = $inputObject -split "-"
            $newWords = @()
            for ($i = 0; $i -lt $words.Count; $i++)
            {
                if($i -eq 0)
                {
                    $newWords += $words[0]
                    continue
                }
                [string]$word = $words[$i]
                [string]$newWord = "$($word[0])".toUpper() + $word.Substring(1)
                $newWords += $newWord
            }
            [string]$camel = $newWords -join ""
            return ___return $camel
        }

        if($to -eq $global:SNAKE)
        {
            return ___return $($inputObject -replace "-","_")
        }

    }

    if($to -eq $global:KEBAB)
    {

        if($from -eq $global:CAMEL)
        {
            for ($i = 0; $i -lt $inputObject.Length; $i++)
            {
                if($i -eq 0)
                {
                    [string]$kebab = "$($inputObject[0])"
                    continue
                }

                if($inputObject[$i] -match "(?-i)[A-Z]")
                {
                    $kebab += "-" + "$($inputObject[$i])".ToLower()
                } else
                {
                    $kebab += $inputObject[$i]
                }
            }
        }

        elseif($from -eq $global:SNAKE)
        {
            for ($i = 0; $i -lt $inputObject.Length; $i++)
            {
                if($i -eq 0)
                {
                    [string]$kebab = "$($inputObject[0])"
                    continue
                }

                if($inputObject[$i] -match "(?-i)[A-Z]")
                {
                    $kebab += "$($inputObject[$i])".ToLower()
                } elseif ($inputObject[$i] -eq "_")
                {
                    $kebab += "-"
                } else
                {
                    $kebab += $inputObject[$i]
                }
            }
        }

        return ___return $kebab
    }

    if($from -eq $global:CAMEL)
    {
        
        if($to -eq $global:SNAKE)
        {
            [string]$kebab = ConvertTo-NameFormat $inputObject -from $global:CAMEL -to $global:KEBAB
            return ___return $(ConvertTo-NameFormat $kebab -from $global:KEBAB -to $global:SNAKE)
        }

    } elseif ($from -eq $global:SNAKE)
    {
        
        if($to -eq $global:CAMEL)
        {
            [string]$kebab = ConvertTo-NameFormat $inputObject -from $global:SNAKE -to $global:KEBAB
            return ___return $(ConvertTo-NameFormat $kebab -from $global:KEBAB -to $global:CAMEL)
        }

    }

    ___end

}

function fs_rename_cargo_kebab ($InputObject)
{
    
    ___start fs_rename_cargo_kebab
    ___debug "InputObject:$InputObject"

    switch ($InputObject.GetType())
    {
        [string]
        { $InputObject = Get-Item $InputObject 
        }
        Default
        {
        }
    }
    ___debug "InputObject:$InputObject"

    $newname = ConvertTo-NameFormat $InputObject.Name -from $global:CAMEL -to $global:KEBAB 

    Rename-Item -Path $InputObject.FullName -NewName $newname -Force -Verbose:$global:_debug_

    ___end
    
}

function Edit-ItemName
{
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, ValueFromPipeline, Position = 0)]
        [object[]]$From,

        [Parameter(Mandatory, Position = 1)]
        [AllowEmptyString()]
        [string]$To,

        [switch]$Exact,

        # Retained for compatibility; it did not do anything in Invoke-Rename.
        [switch]$Cargo
    )

    process
    {
        foreach ($item in $From)
        {
            try
            {
                if ($null -eq $item)
                {
                    throw 'An input item is null.'
                }

                # Accept FileInfo/DirectoryInfo objects, strings and integers.
                if ($item -is [System.IO.FileSystemInfo])
                {
                    $fromPath = $item.FullName
                } elseif ($item -is [string] -or $item -is [int])
                {
                    $fromPath = [string]$item

                    if ($fromPath -match '^[0-9]+$')
                    {
                        ___debug "Resolving numeric selector: $fromPath"

                        $lookup = @(Get-Path $fromPath)
                        if ($lookup.Count -ne 1 -or $null -eq $lookup[0])
                        {
                            throw "Numeric selector '$fromPath' did not resolve to exactly one item."
                        }

                        if ($lookup[0] -is [System.IO.FileSystemInfo])
                        {
                            $fromPath = $lookup[0].FullName
                        } else
                        {
                            $fromPath = [string]$lookup[0]
                        }
                    }
                } else
                {
                    throw "Unsupported input type: $($item.GetType().FullName)"
                }

                ___debug "from_STRING:$fromPath"
                ___debug "to:$To"
                ___debug "exact:$Exact"
                ___debug "cargo:$Cargo"

                $resolved = Get-Item -LiteralPath $fromPath -Force -ErrorAction Stop

                if ($resolved -isnot [System.IO.FileSystemInfo])
                {
                    throw "Input is not a filesystem file or directory: $fromPath"
                }

                $oldName = $resolved.Name
                $isDirectory = $resolved -is [System.IO.DirectoryInfo]

                ___debug "from_LEAF:$oldName"
                ___debug "isDirectory:$isDirectory"

                if ($isDirectory)
                {
                    # Directory names are always taken verbatim.
                    $final = $To
                    ___debug 'operation:directory rename'
                } elseif ($Exact)
                {
                    # Preserve the original function's explicit full-name mode.
                    $final = $To
                    ___debug 'operation:exact file rename'
                } else
                {
                    # The final dot separates the extension. A leading dot
                    # by itself is treated as part of the base name.
                    $dotIndex = $oldName.LastIndexOf('.')
                    $fromName = $oldName
                    $fromExt = ''

                    if ($dotIndex -gt 0 -and $dotIndex -lt ($oldName.Length - 1))
                    {
                        $fromName = $oldName.Substring(0, $dotIndex)
                        $fromExt = $oldName.Substring($dotIndex)
                    }

                    ___debug "from_NAME:$fromName"
                    ___debug "from_EXT:$fromExt"

                    if ($To.StartsWith('.'))
                    {
                        $final = $fromName + $To
                        ___debug 'operation:change file extension'
                    } else
                    {
                        $final = $To + $fromExt
                        ___debug 'operation:change file base name'
                    }
                }

                ___debug "final:$final"

                # Apply Windows-compatible safeguards on every platform.
                # Check both the request and result so, for example, a lone
                # apostrophe cannot become an apparently valid "'.htm".
                foreach ($name in @($To, $final))
                {
                    if ([string]::IsNullOrWhiteSpace($name))
                    {
                        throw 'A name cannot be empty or whitespace only.'
                    }

                    if ($name -in @('.', '..'))
                    {
                        throw "Reserved directory reference: '$name'"
                    }

                    if ($name -match '[<>:"/\\|?*\p{Cc}]')
                    {
                        throw "Name contains invalid or unsafe characters: '$name'"
                    }

                    if ($name -match '\A\s|\s\z')
                    {
                        throw "A name cannot start or end with whitespace: '$name'"
                    }

                    if ($name.EndsWith('.'))
                    {
                        throw "A name cannot end with a period: '$name'"
                    }

                    if ($name -match '\A[\s\x27\u2018\u2019]+\z')
                    {
                        throw 'A name cannot consist only of apostrophes.'
                    }

                    if ($name -match '\A(?:CON|PRN|AUX|NUL|(?:COM|LPT)[1-9\u00B9\u00B2\u00B3]) *(?:\.|\z)')
                    {
                        throw "Reserved Windows device name: '$name'"
                    }
                }

                ___debug "validated final:$final"

                if ([string]::Equals(
                        $oldName,
                        $final,
                        [System.StringComparison]::Ordinal
                    ))
                {
                    ___debug 'Name is unchanged; skipping.'
                    continue
                }

                # Reject an existing destination rather than trying to replace it.
                $parent = [System.IO.Path]::GetDirectoryName($resolved.FullName)
                $destination = Join-Path -Path $parent -ChildPath $final

                ___debug "destination:$destination"

                if (Test-Path -LiteralPath $destination)
                {
                    throw "Destination already exists: $destination"
                }

                if ($PSCmdlet.ShouldProcess(
                        $resolved.FullName,
                        "Rename to '$final'"
                    ))
                {
                    ___debug "Renaming '$($resolved.FullName)' to '$final'"

                    Rename-Item -LiteralPath $resolved.FullName `
                        -NewName $final `
                        -Confirm:$false `
                        -ErrorAction Stop
                }
            } catch
            {
                Write-Error -ErrorRecord $_
            }
        }
    }
}

Set-Alias -Name eimn -Value Edit-ItemName
Set-Alias -Name Invoke-Rename -Value Edit-ItemName

function Invoke-MoveItem ([string]$path, [int]$index = -1, [switch]$force, [switch] $all,[switch] $removeItemFromClip)
{
    ___start Invoke-MoveItem
    if ($all)
    {
        $n = $clip.count
        for ($i = $n - 1; $i -ge 1; $i--)
        {
            Invoke-MoveItem -index $i -force:$force -removeItemFromClip:$removeItemFromClip -path $path
        }
        Invoke-MoveItem -index 0 -force:$force -removeItemFromClip:$removeItemFromClip -path $path
        return ___return
    }
    if($index -eq -1)
    { $index = $global:clip.Count - 1 
    }
    if($path -eq "")
    {
        $path = "$pwd"
    }
    $path = Get-Path $path
    $src = (Get-Item $global:clip[$index] -Force).FullName
    $target = Join-Path $path (Split-Path $src -Leaf)
    if($target -eq $src -or $target.StartsWith("$src$([IO.Path]::DirectorySeparatorChar)"))
    {
        Write-Error "Cannot move '$src' onto or into itself"
        ___end
        return
    }
    $errorBefore = $Error[0]
    m_copy $src $path
    if($Error[0] -ne $errorBefore -or -not (Test-Path -LiteralPath $target))
    {
        ___end
        return
    }
    Remove-Item -LiteralPath $src -Force -Recurse
    if($removeItemFromClip)
    {
        if($global:clip.count -eq 1)
        {
            $global:clip = $null
            return ___return
        }
        if($global:clip.count -eq 2)
        {
            $global:clip = @($global:clip[1-$index])
            return ___return
        }
        $global:clip = __truncate -array $global:clip -indexAndDepth @($index, 1)
    } else
    {
        $global:clip[$index] = $path
    }
    ___end
}

function Invoke-LinkItem ([string]$path, [int]$index = -1, [switch]$force, [switch]$all, [switch] $removeItemFromClip)
{
    ___start Invoke-LinkItem
    if ($all)
    {
        $n = $clip.count
        for ($i = $n - 1; $i -ge 1; $i--)
        {
            Invoke-LinkItem -index $i -force:$force -removeItemFromClip:$removeItemFromClip -path $path
        }
        Invoke-LinkItem -index 0 -force:$force -removeItemFromClip:$removeItemFromClip -path $path
        return ___return
    }
    if($index -eq -1)
    { $index = $global:clip.Count - 1 
    }
    if($path -eq "")
    {
        $path = "$pwd"
    }
    $path = Get-Path $path
    $errorBefore = $Error[0]
    New-Symlink $global:clip[$index] (Join-Path $path (Split-Path $global:clip[$index] -Leaf))
    if($Error[0] -ne $errorBefore)
    {
        ___end
        return
    }

    if($removeItemFromClip)
    {
        if($global:clip.count -eq 1)
        {
            $global:clip = $null
            return ___return
        }
        if($global:clip.count -eq 2)
        {
            $global:clip = @($global:clip[1-$index])
            return ___return
        }
        $global:clip = __truncate -array $global:clip -indexAndDepth @($index, 1)
    }
    ___end
}

function Invoke-CopyItem ([string]$path, [int]$index = -1, [switch]$force, [switch]$all, [switch] $removeItemFromClip)
{
    ___start Invoke-CopyItem
    if ($all)
    {
        $n = $clip.count
        for ($i = $n - 1; $i -ge 1; $i--)
        {
            Invoke-CopyItem -index $i -force:$force -removeItemFromClip:$removeItemFromClip -path $path
        }
        Invoke-CopyItem -index 0 -force:$force -removeItemFromClip:$removeItemFromClip -path $path
        return ___return
    }
    if($index -eq -1)
    { $index = $global:clip.Count - 1 
    }
    if($path -eq "")
    {
        $path = "$pwd"
    }
    $path = Get-Path $path
    $src = (Get-Item $global:clip[$index] -Force).FullName
    $target = Join-Path $path (Split-Path $src -Leaf)
    if($target -eq $src -or $target.StartsWith("$src$([IO.Path]::DirectorySeparatorChar)"))
    {
        Write-Error "Cannot copy '$src' onto or into itself"
        ___end
        return
    }
    $errorBefore = $Error[0]
    m_copy $src $path
    if($Error[0] -ne $errorBefore)
    {
        ___end
        return
    }
    ___end
}

function Invoke-Extract([string]$archive,[string]$destination,[string]$extractor)
{
    ___start Invoke-Extract
    if($extractor -eq "")
    {

        $7z = "$((Get-ItemProperty HKLM:\SOFTWARE\7-Zip).path64)7z.exe"        
        $7za = "$((Get-ItemProperty HKLM:\SOFTWARE\7-Zip).path64)7za.exe"
        if(Test-Path $7z)
        {
            $extractor = $7z
        } elseif (Test-Path $7za)
        {
            $extractor = $7za
        } else
        {
            Write-Host "failed - could not find valid executable 7z or 7za: $extractor" -ForegroundColor Red
            return ___return 1
        }
    }
    while(!( Test-Path $archive ))
    {
        $archive = Read-Host "Input full or relative path to a valid target archive file, or press <Ctrl-c> to cancel"
    }
    if($extractor -match "7za")
    {
        $argument = "e"
    } elseif ($extractor -match "7z")
    {
        $argument = "x"
    } else
    {
        Write-Host "failed - invalid extraction executable: $extractor" -ForegroundColor Red
        return ___return 2
    }
     
    $destination = if($destination -ne "")
    { " -o'$destination'" 
    } else
    { "" 
    }
    Start-Process -NoNewWindow -Wait -FilePath $extractor -ArgumentList "$argument $('"')$archive$('"')$destination"
    ___end
}

function Get-Environment ([string]$var)
{
    ___start Get-Environment
    ___debug "var:$var"
    if($var -eq "")
    {
        return ___return $([System.Environment]::GetEnvironmentVariables())
    } else
    {
        return ___return $([System.Environment]::GetEnvironmentVariable($var))
    }
}

function Set-Environment ([string]$variable,[string]$value,[string]$scope = 'Machine')
{
    ___Start Set-Environment
    ___debug "variable:$variable"
    ___debug "value:$value"
    ___debug "scope:$scope"
    return ___return $([System.Environment]::SetEnvironmentVariable($variable,$value, $scope))
}

<#
.SYNOPSIS
    Safely removes files, directories, symlinks, or indexed items with confirmation and tracing.

.DESCRIPTION
    Invoke-RemoveItem (aliased as `rem`) accepts single values, arrays, or pipeline input
    (strings, paths, indices, or FileSystemInfo objects with FullName/Path/LiteralPath).
    When given no target ($null), it queues the current directory's children in reverse
    index order. Numeric indices are processed descending, while non-numeric targets are
    reversed to preserve prior batch semantics.

    Each resolved item is checked via Get-Path -IgnoreSymlink and Get-Item -Force,
    prompted for confirmation unless -NoConfirm is supplied, and deleted with
    Remove-Item -Force -Recurse under ShouldProcess (-WhatIf / -Confirm support).
    Tracing hooks (___start, ___debug, ___end) record execution flow.

.PARAMETER Target
    Path string, numeric index, array, or piped object/FileSystemInfo to remove.

.PARAMETER NoConfirm
    Skips the interactive Read-Host confirmation prompt.

.PARAMETER help
    Outputs this comment-based manual text and exits without removing anything.

.EXAMPLE
    rem 0
    Removes item at index 0 after confirmation.

.EXAMPLE
    Get-ChildItem .\temp* | rem -NoConfirm
    Pipes matching items directly into removal without prompting.

.EXAMPLE
    rem -help
    Prints the full manual text.
#>
function Invoke-RemoveItem
{
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param (
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName', 'Path', 'LiteralPath')]
        $Target,
        [switch]$NoConfirm,
        [switch]$help
    )

    begin
    {
        ___start Invoke-RemoveItem
        foreach ($k in 'Target','NoConfirm','help')
        { ___debug "initial:${k}:$(Get-Variable $k -ValueOnly)" 
        }

        if ($help)
        {
            $ast = $MyInvocation.MyCommand.ScriptBlock.Ast
            $doc = $ast.Extent.Text -replace '(?s)^.*?<#(.*?)#>\s*function\s+Invoke-RemoveItem.*$', '$1'
            if ($doc -eq $ast.Extent.Text)
            {
                $doc = (Get-Help Invoke-RemoveItem -Full | Out-String).Trim()
            } else
            {
                $doc = ($doc -split "`r?`n" | ForEach-Object { $_ -replace '^\s{0,4}', '' }) -join "`n"
                $doc = $doc.Trim()
            }
            Write-Output $doc
            ___end
            return
        }

        $queue = [System.Collections.Generic.List[object]]::new()
    }

    process
    {
        if ($help)
        { return 
        }
        ___debug "process:Target:$Target"
        if ($null -eq $Target)
        {
            $children = @(Get-ChildItem -LiteralPath $PWD -Force -ErrorAction SilentlyContinue)
            if ($children.Count -gt 0)
            {
                foreach ($idx in ($children.Count - 1)..0)
                { $queue.Add($idx) 
                }
            }
            return
        }

        if ($Target -is [System.Array])
        {
            foreach ($entry in $Target)
            { $queue.Add($entry) 
            }
        } else
        {
            $queue.Add($Target)
        }
    }

    end
    {
        if ($help)
        { return 
        }
        if ($queue.Count -eq 0)
        { ___debug "queue empty"; ___end; return 
        }

        # Preserve descending order for numeric indices; keep objects/strings in reverse pipeline order without re-sorting mixed types fatally
        $numeric = @($queue | Where-Object { $_ -is [int] -or $_ -is [long] } | Sort-Object -Descending)
        $other   = @($queue | Where-Object { $_ -isnot [int] -and $_ -isnot [long] })
        [array]::Reverse($other)
        $ordered = @($numeric + $other)
        ___debug "ordered count:$($ordered.Count)"

        foreach ($entry in $ordered)
        {
            if ($null -eq $entry)
            { continue 
            }

            $rawTarget = if ($entry -is [System.IO.FileSystemInfo])
            { $entry.FullName 
            } else
            { $entry 
            }
            ___debug "entry:$entry rawTarget:$rawTarget"

            $path = try
            {
                Get-Path $rawTarget -IgnoreSymlink
            } catch
            {
                Write-Warning "Failed to resolve path for '$rawTarget': $_"
                continue
            }
            if ($null -eq $path)
            { ___debug "resolved null path for:$rawTarget"; continue 
            }

            $item = try
            {
                Get-Item -LiteralPath $path -Force -ErrorAction Stop
            } catch
            {
                Write-Warning "Item not found or inaccessible: '$path' ($_)"
                continue
            }

            $kind = if (Test-IsSymLink $item)
            { 'Symlink' 
            } elseif ($item.PSIsContainer)
            { 'Directory' 
            } else
            { 'File' 
            }

            if (-not $NoConfirm)
            {
                $prompt = Read-Host "Remove ${kind}: $path ?"
                if ($prompt -notmatch '^(yes|y)$')
                { ___debug "skipped by prompt:$path"; continue 
                }
            }

            $targetForRemove = if ($item.PSProvider.Name -eq 'FileSystem')
            { $item.FullName 
            } else
            { $path 
            }
            if ($PSCmdlet.ShouldProcess($targetForRemove, "Remove $kind"))
            {
                try
                {
                    Remove-Item -LiteralPath $targetForRemove -Force -Recurse -ErrorAction Stop
                    ___debug "removed:$targetForRemove"
                } catch [System.UnauthorizedAccessException]
                {
                    Write-Error "Access denied removing '$targetForRemove': $_"
                } catch
                {
                    Write-Error "Failed to remove '$targetForRemove': $_"
                }
            }
        }
        ___end
    }
}

# Re-assert alias in case profile load order or built-in alias shadowing interferes
New-Alias -Name rem -Value Invoke-RemoveItem -Scope Global -Force -ErrorAction SilentlyContinue

function Invoke-Compress ( $files, [string]$destination, [string]$level = "Fastest")
{
    ___start Invoke-Compress
    if($files -isnot [System.Array])
    {
        if($files -is [System.IO.FileSystemInfo])
        {
            $files =  @($files)
        } else
        {
            Write-Host "!_Files input is invalid type: $($files.GetType())_____!`n`n$_`n" -ForegroundColor Red
            return
        }
    }
    if($destination -eq "")
    {
        $destination = "$pwd"
    }
    ___debug "files:$files"
    ___debug "destination:$destination"
    ___debug "level/speed:$level"
    Compress-Archive -Path $files -CompressionLevel $level -DestinationPath $destination -Force
    ___end
}

function Get-RelativePath ($Directory, $File)
{
    ___start Get-RelativePath
    if($Directory -is [System.IO.DirectoryInfo])
    {
        $Directory = $Directory.FullName
    }
    if($Directory -isnot [string])
    {
        Write-Host "!_Directory is not a valid type, Expected string, found: $($Directory.GetType())_____!`n`n$_`n" -ForegroundColor Red
        return ___return
    }
    if($File -is [System.IO.FileInfo])
    {
        $File = $File.FullName
    }
    if($File -isnot [string])
    {
        Write-Host "!_File is not a valid type, Expected string, found: $($File.GetType())_____!`n`n$_`n" -ForegroundColor Red
        return ___return
    }

    ___debug "Directory:$Directory"
    ___debug "File:$File"

    $File = $File -replace "\\","/"
    $Directory = $Directory -replace "\\","/"

    ___debug "Directory(After Replace):$Directory"
    ___debug "File(After Replace):$File"

    if($File -notmatch $Directory)
    {
        Write-Host "!_File $File is not in Directory $Directory_____!`n`n$_`n" -ForegroundColor Red
        return ___return $File
    }

    return ___return $($File -replace "$Directory","")

}

function Invoke-SyncDirectories ([System.Array]$Directories, [switch]$MirrorLatestDirectoryAfter)
{

    if("$args" -eq "help")
    {
        return '
NAME
    Invoke-SyncDirectories - Synchronize directories by copying the latest files between them.

SYNOPSIS
    Invoke-SyncDirectories [[-Directories] <System.Array>] [[-MirrorLatestDirectoryAfter] <switch>]

DESCRIPTION
    The Invoke-SyncDirectories function synchronizes a list of directories by ensuring each directory contains the most up-to-date versions of files found within both directories. Optionally, it can mirror the structure and contents of the latest directory to all others.

PARAMETERS
    -Directories <System.Array>
        Specifies an array of directories to be synchronized.
        Each element in the array can be either a directory path in string format or a directory object.

    -MirrorLatestDirectoryAfter <switch>
        A switch parameter that, when specified, will mirror the latest directory`s structure and contents to all specified directories after the synchronization process.

NOTES
    This function relies on the following:
    - The directories are compared based on the LastWriteTime property to determine the "latest" directory.
    - If a directory path is provided as a string, it is converted to a directory object using Get-Item.
    - The function uses internal debug logging to trace file states and operations.
    - Uses a helper function Get-RelativePath to compute file paths relative to the directory.

EXAMPLES
    EXAMPLE 1
    Invoke-SyncDirectories -Directories @(`C:\Dir1`, `C:\Dir2`, `C:\Dir3`)

    Synchronizes files between the directories C:\Dir1, C:\Dir2, and C:\Dir3, ensuring all have the latest files.

    EXAMPLE 2
    Invoke-SyncDirectories -Directories @(`C:\Dir1`, `C:\Dir2`, `C:\Dir3`) -MirrorLatestDirectoryAfter

    Synchronizes and then mirrors the contents of the latest directory to C:\Dir1, C:\Dir2, and C:\Dir3.

SEE ALSO
    Copy-Item, Get-Item, Get-ChildItem, Split-Path

AUTHOR
    Atypic, the chill hipster coder master
```

### Additional Insights:
- **Error Handling**: The script uses `-ErrorAction` and `try/catch` blocks to manage errors, ensuring the process continues even if specific file operations fail. This enhances its robustness.

- **Performance Considerations**: For large directories, the recursive nature of the `Get-ChildItem` command and the multiple checks within loops may impact performance. It might benefit from parallel processing if PowerShell`s `ForEach-Object -Parallel` is used.

- **Debugging**: The script includes debug statements (e.g., `___debug`) to aid in troubleshooting and understanding the process flow. This is especially useful when dealing with complex directory structures or when integrating with larger systems.
'
    }

    ___start Invoke-SyncDirectories

    ___debug "directories:$Directories"

    $latestDirectory = $Directories[0]
    if($latestDirectory -is [string])
    { $latestDirectory = Get-Item -Force $latestDirectory 
    }
    foreach ($directory in $Directories)
    {
        if($directory -is [string])
        { $directory = Get-Item -Force $directory 
        }
        if($directory.LastWriteTime -gt $latestDirectory.LastWriteTime)
        {
            $latestDirectory = $directory
        }
    }

    ___debug "latestDirectory:$latestDirectory"

    $latestDirectoryItems = Get-ChildItem -Path $latestDirectory.FullName -Recurse -Force | Where-Object { !$_.PSIsContainer}

    foreach ($file in $latestDirectoryItems)
    {

        ___debug "currentFileBeforeTrim:$($file.FullName)"

        $relativePath = Get-RelativePath -Directory $latestDirectory -File $file

        $latest = $file

        ___debug "currentFile:$latest"

        foreach ($curDir in $Directories)
        {
            if($curDir -is [string])
            { $curDir = Get-Item -Force $curDir 
            }
            $curDirRespFilePath = "$($curDir.FullName)$relativePath"
            try
            {
                $curDirRespFile = Get-Item -Force $curDirRespFilePath -ErrorAction Stop
            } catch
            {
                continue
            }
            if($curDirRespFile.LastWriteTime -gt $latest.LastWriteTime)
            {
                $latest = $curDirRespFile
            }
        }

        ___debug "mostCurrentFile:$latest"

        foreach ($curDir in $Directories)
        {

            ___debug "curDir:$curDir"

            if($curDir -is [string])
            { $curDir = Get-Item -Force $curDir 
            }

            if($curDir.FullName -eq $latest.FullName)
            { continue 
            }

            $curDirRelPath = Split-Path "$($curDir.FullName)$relativePath"
            Copy-Item -Path $latest.FullName -Destination $curDirRelPath -Force -ErrorAction SilentlyContinue
        }

    }

    if($MirrorLatestDirectoryAfter)
    {
        foreach ($curDir in $Directories)
        {

            if($curDir -is [string])
            { $curDir = Get-Item -Force $curDir 
            }

            if($curDir.FullName -eq $latest.FullName)
            { continue 
            }

            m_copy -Path $latestDirectory.FullName -destination $curDir.Fullname -Mirror
        }
    }

    ___end
}
