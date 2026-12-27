
if ($null -eq $global:_nav_module_location )
{
    if ($PSVersionTable.PSVersion.Major -ge 3)
    {
        $global:_nav_module_location = $PSScriptRoot
    } else
    {
        $global:_nav_module_location = Split-Path -Parent $MyInvocation.MyCommand.Definition
    }
}

<#
.PREFERENCES
#>


<#
.PREFERENCES
#>

$userDir = "~/.hkshell/nav"
if(!(Test-Path $userDir))
{ mkdir $userDir 
}



function Import-Shortcuts ($confPath = "")
{
    ___Start Import-Shortcut
    if($confPath -eq "")
    { $confPath = "$userDir/nav.shortcuts.conf" 
    }
    if(!(Test-Path $confPath))
    { $null = New-Item $confPath -ItemType File -Force 
    }
    $global:shortcuts = Get-Content $confPath
    $null = $global:shortcuts
    ___end
}
Import-Shortcuts

function Add-Shortcut ([string]$shortcut, [string]$confPath = "")
{
    ___Start Add-Shortcut
    ___Debug "init:shortcut:$shortcut"
    ___Debug "init:confPath:$confPath"

    if($null -ne $global:project)
    { 
        $confPath = "$($global:project.Path)/shortcuts.conf" 
        ___Debug "mod:confPath:$confPath"
    } elseif($confPath -eq "")
    { 
        $confPath = "$userDir/nav.shortcuts.conf" 
        ___Debug "mod:confPath:$confPath"
    }


    if($shortcut -eq "")
    {
        $shortcut = Read-Host "Input new shortcut"
        ___Debug "mod:shortcut:$shortcut"
    } elseif ($shortcut -eq ".")
    {
        $shortcut = "$pwd"
        ___Debug "mod:shortcut:$shortcut"
    }


    $test = Get-Path $shortcut


    if(!(Test-Path $test))
    {
        Write-Host "!_Shortcut Path Is Invalid: $shortcut :_____!`n`n$_`n" -ForegroundColor Red
        ___End
        return
    }
    Add-Content -Path $confPath -Value $shortcut
    Import-Shortcuts $confPath
    Get-Shortcuts
    ___End
}

function Get-Shortcuts ([switch]$Tree)
{
    foreach ($s in $global:shortcuts)
    {
        if(($null -eq $s) -or ($s -eq ""))
        { continue 
        }
        if($null -eq $items)
        { $items = @(Get-Item $s -Force -ErrorAction SilentlyContinue) 
        } else
        { $items += Get-item $s -Force -ErrorAction SilentlyContinue 
        }
    }
    Format-ChildItem $items -Tree:$Tree
}

$global:hidden_or_system = [System.IO.FileAttributes]::Hidden -bor [System.IO.FileAttributes]::System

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

function Test-Access($Path)
{
    try
    {
        $null = Get-ChildItem $path -ErrorAction Stop
        return $true
    } catch
    {
        return $false
    }
}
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
        return Get-ParentDirectory $path $count
    }
    return split-path $path
}
New-Alias -Name ".." -Value Get-ParentDirectory -Scope Global -Force
New-Alias -Name n_pad -Value __pad -Scope Global -Force -ErrorAction SilentlyContinue

Function Get-RegistryKeyPropertiesAndValues
{
    <#
    Get-RegistryKeyPropertiesAndValues -path 'HKCU:\Volatile Environment'
    Http://www.ScriptingGuys.com/blog
  #>

    Param(

        [Parameter(Mandatory=$true)]
        [string]$path)

    $path = Get-Path $path

    Push-Location
    Set-Location -Path "$($path)"
    Get-Item . | Select-Object -ExpandProperty property | ForEach-Object {
        $value = (Get-ItemProperty -Path .).$_
        $hash = @{Value="$value"; Name="$_"}
        return $hash
    }
    Pop-Location
} #end function Get-RegistryKeyPropertiesAndValues
New-Alias -Name rreg -Value Get-RegistryKeyPropertiesAndValues -Scope Global -Force -ErrorAction SilentlyContinue


function n_convert_index ($index)
{
    ___start n_convert_index
    ___debug "index:$index"
    $index_NEW = ""
    if("$index" -match "[0-9]+")
    {
        foreach ($number in [char[]]"$index")
        {
            switch($number)
            {
                1
                { $index_NEW += "a" 
                }
                2
                { $index_NEW += "b" 
                }
                3
                { $index_NEW += "c" 
                }
                4
                { $index_NEW += "d" 
                }
                5
                { $index_NEW += "e" 
                }
                6
                { $index_NEW += "f" 
                }
                7
                { $index_NEW += "g" 
                }
                8
                { $index_NEW += "h" 
                }
                9
                { $index_NEW += "i" 
                }
                0
                { $index_NEW += "z" 
                }
            }
        }
    } else
    {
        foreach ($letter in [char[]]"$index")
        {
            switch ($letter)
            {
                a
                { $index_NEW += "1" 
                }
                b
                { $index_NEW += "2" 
                }
                c
                { $index_NEW += "3" 
                }
                d
                { $index_NEW += "4" 
                }
                e
                { $index_NEW += "5" 
                }
                f
                { $index_NEW += "6" 
                }
                g
                { $index_NEW += "7" 
                }
                h
                { $index_NEW += "8" 
                }
                i
                { $index_NEW += "9" 
                }
                z
                { $index_NEW += "0" 
                }
            }
        }
    }
    return ___return $index_NEW
}

function Format-Path ([string]$path, [int]$lengthLimit)
{
    ___Start Format-Path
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

function n_write_virtual_dirs ([int]$columns = 1, $nameLength)
{
    ___start n_write_virtual_dirs
    ___debug "init:columns:$columns"
    ___debug "init:nameLength:$nameLength"

    try
    {
        $back = Get-Item $global:history[$global:history_index - 1] -Force -ErrorAction Stop
        if($null -eq $back)
        {
            throw "no backward item found"
        }
        $backward_skipped = $false
        write-host -nonewline "│" -ForegroundColor DarkBlue
        $index = n_pad "[.<ⁿ]" 7 " "
        write-host -nonewline $index
        write-host -nonewline "│" -ForegroundColor DarkGray
        if($columns -lt 4)
        {
            $type = n_pad "[back]" 9 " "
            write-host -nonewline $type -ForegroundColor Cyan
            write-host -nonewline "│" -ForegroundColor DarkGray
            if($columns -lt 2)
            {
                $lastWrite = n_pad "$($back.lastwritetime)" 25 " " 
                write-host -nonewline $lastWrite
                write-host -nonewline "│" -ForegroundColor DarkGray
            }
        }
        $name = n_pad $back.FullName $nameLength " "
        write-host -NoNewline:$($columns -gt 1) $name -ForegroundColor $("Gray")
    } catch
    {
        $backward_skipped = $true
        ___debug "$_   | >> backward_skipped:$backward_skipped"
    	
    }

    try
    {
        $forward = Get-Item $global:history[$global:history_index + 1] -Force -ErrorAction Stop
        if($null -eq $forward)
        {
            throw "no forward item found"
        }
        $forward_skipped = $false
        ___debug "forward_skipped:$forward_skipped"
        write-host -nonewline "│" -ForegroundColor DarkBlue
        $index = n_pad "[.>ⁿ]" 7 " "
        write-host -nonewline $index
        write-host -nonewline "│" -ForegroundColor DarkGray
        if($columns -lt 4)
        {
            $type = n_pad "[forward]" 9 " "
            write-host -nonewline $type -ForegroundColor Cyan
            write-host -nonewline "│" -ForegroundColor DarkGray
            if($columns -lt 2)
            {
                $lastWrite = n_pad "$($forward.lastwritetime)" 25 " " 
                write-host -nonewline $lastWrite
                write-host -nonewline "│" -ForegroundColor DarkGray
            }
        }
        $name = n_pad $forward.FullName $nameLength " "
        write-host -NoNewline:$($columns -gt 2) $name -ForegroundColor $("Gray")
    } catch
    {
        $forward_skipped = $true
        ___debug "$_   | >> forward_skipped:$forward_skipped"
    }

    try
    {
        $current = Get-Item "$pwd" -Force -ErrorAction Stop     
        $parent = Get-Item $current.Parent.FullName -Force -ErrorAction Stop
        if($null -eq $parent)
        {
            throw "parent not found"
        }
        $parent_skipped = $false
        write-host -nonewline "│" -ForegroundColor DarkBlue 
        $index = n_pad "[.^ⁿ]" 7 " "
        write-host -nonewline $index
        write-host -nonewline "│" -ForegroundColor DarkGray
        if($columns -lt 4)
        {
            $type = n_pad "[parent]" 9 " "
            write-host -nonewline $type -ForegroundColor Cyan
            write-host -nonewline "│" -ForegroundColor DarkGray
            if($columns -lt 2)
            {
                $lastWrite = n_pad "$($parent.LastWriteTime)" 25 " " 
                write-host -nonewline $lastWrite
                write-host -nonewline "│" -ForegroundColor DarkGray
            }
        }
        $name = n_pad $parent.Name $nameLength " "
        $nonewline = if($forward_skipped)
        { $columns -gt 2 
        } else
        { $columns % 2 -eq 0 -and $columns -ne 1 
        } 
        ___debug "parent_nonewline:$nonewline"
        write-host $name -NoNewline:$nonewline -ForegroundColor $("Gray")
    } catch
    {
        $parent_skipped = $true	
        ___debug "$_   | >> parent_skipped:$parent_skipped"
    }

    try
    {
        write-host -nonewline "│" -ForegroundColor DarkBlue 
        $index = n_pad "[.]" 7 " "
        write-host -nonewline $index
        write-host -nonewline "│" -ForegroundColor DarkGray
        if($columns -lt 4)
        {
            $type = n_pad "[current]" 9 " "
            write-host -nonewline $type -ForegroundColor Cyan
            write-host -nonewline "│" -ForegroundColor DarkGray
            if ($columns -lt 2)
            {
                $lastWrite = n_pad "$($current.lastwritetime)" 25 " " 
                write-host -nonewline $lastWrite
                write-host -nonewline "│" -ForegroundColor DarkGray
            }
        }
        $name = n_pad $current.Name $nameLength " "
        ___debug "current_nonewline:$nonewline"
        $nonewline = if($forward_skipped)
        { $columns -ne 3 -and $columns -ne 1 
        } else
        { $columns -eq 3 
        } 
        write-host $name -NoNewline:$nonewline -ForegroundColor $("Gray")
    } catch
    {
        <#Do this if a terminating exception happens#>
    }

    $global:virtual_offset = 1
    if(!$forward_skipped)
    {
        $global:virtual_offset ++
    }

    if(!$backward_skipped)
    {
        $global:virtual_offset ++
    }

    if(!$parent_skipped)
    {
        $global:virtual_offset ++
    }

    ___end

}

function Format-ChildItem ($items, [switch]$cache, [switch]$clearCache, [switch]$tree, [int]$columns = -1)
{
    ___start Format-ChildItem
    ___debug "initial:items:$items"
    ___debug "initial:cache:$cache"
    ___debug "initial:clearCache:$clearCache"
    ___debug "initial:tree:$tree"
    ___debug "initial:columns:$columns"

    if($cache)
    {
        $items = $global:QueryResult 
        if($clearCache)
        {
            $global:QueryResult = $null
        }
    }
    if($args -notcontains "-force")
    { $args += " -force" 
    }
    
    $splitBuffer = ""
    if($items.Count -eq 2 -and (__is $items[0] @([System.Array],[string])))
    {
        $splitBuffer = "                  "

        if($items[0] -is [string])
        {
            $items[0] = Get-ChildItem $(Get-Path $items[0]) -Force
        }

        if($items[1] -is [string])
        {
            $items[1] = Get-ChildItem $(Get-Path $items[1]) -Force
        }

        ___debug "splitting directories [$PWDLeftSplit] | [$PWDRightSplit]"
        $len = 2 * [Math]::Max($items[0].Count, $items[1].Count)
        if($items[0].Count -eq 0)
        {
            $len += 2
        }
        $split = $true
        $spliced = New-Object System.Object[] $len
        if($items[0].Count -eq 0)
        {
            $spliced[0] = $null
        }
        for ($k = 0; $k -lt $len; $k++)
        {
            if($k % 2 -eq 0)
            {
                $item = $items[0][$k/2]
                ___debug "spliced[$k] <- items[0][$($k/2)] <<< $item"
                if($null -ne $item)
                {
                    $spliced[$k] = $item
                }
            } else
            {
                $item = $items[1][($k - 1)/2]
                ___debug "spliced[$k] <- items[1][$($($k-1)/2)] <<< $item"
                if($null -ne $item)
                {
                    $spliced[$k] = $item
                }
            }
        }
        $items = $spliced
        $columns = 2
    }

    ___debug "items:$items"

    if($columns -eq -1)
    {
        $columns = [System.Math]::Clamp($items.Count / 35, 1, 4)
    }
    if($columns -gt 4)
    {
        Write-Host "Column count must be between 1 and 4, defaulting to 1" -ForegroundColor Yellow
        $columns = 1
    }

    ___debug "columns:$columns"

    $Script:lastParent = $null

    $i = 0

    if($items.Count -eq 0)
    {
        Write-Host "
            $PWD
" -ForegroundColor DarkYellow

        Write-host "│ INDEX │  TYPE   │     LAST WRITE TIME     │  NAME" -ForegroundColor DarkGray
        write-host "├───────┼─────────┼─────────────────────────┼──────" -ForegroundColor DarkGray

        n_write_virtual_dirs 1 80

        Write-Host $("`n" + " "*10 + "Empty") -ForegroundColor Red
    }

    foreach ($item in $items)
    {

        ___debug "i:$i"

        ___debug "item:$item"

        #if($item -is [string] -and (Test-Path $item)) {
        #try {
        #$item = Get-Item -Force -ErrorAction Stop
        #}
        #catch {
        #return
        #}
        #}



        $isReg = "$($item.PSProvider.Name)" -eq "Registry"
        $isDir = $item.psiscontainer
        if($null -ne $item)
        { $isSym = Test-IsSymLink $item 
        } else
        { $isSym = $null 
        }
        if($isSym)
        { $resolved = $item.ResolvedTarget 
        }
        $parent = if( $isReg )
        { $item | Select-Object -ExpandProperty Name | Split-Path | Split-Path -leaf 
        } elseif($isDir)
        { $item.parent.fullname 
        } else
        { $item.directory.fullname 
        }
        if($null -eq $parent)
        { $parent = "null parent" 
        }
        if(($script:lastParent -ne $parent -and (!$split -or $null -eq $Script:lastParent)) -or ($i -eq 0 -and  $null -eq $parent))
        {
            if(!$split)
            { 
                Write-Host "
            $parent
" -ForegroundColor DarkYellow 
            } else
            {
                Write-Host "`nPWD: $PWD" -ForegroundColor Green

                $leftParent = __pad $global:PWDLeftSplit 89 " "
                $rightParent = __pad $global:PWDRightSplit 89 " "
                Write-Host "`n$leftParent$rightParent`n" -ForegroundColor DarkYellow
            }
            $script:lastParent = $parent
            
            switch ($columns)
            {
                2
                { 
                    $nameLength = 52
                    if($split)
                    { $nameLength += 18 
                    }
                    write-host "│ INDEX │  TYPE   │  NAME                                              $splitBuffer│ INDEX │  TYPE   │  NAME" -ForegroundColor DarkGray
                    write-host "├───────┼─────────┼─────────────────────────────────────────────────── $splitBuffer├───────┼─────────┼──────" -ForegroundColor DarkGray
                }
                3
                { 
                    $nameLength = 39
                    write-host "│ INDEX │  TYPE   │  NAME                                 │ INDEX │  TYPE   │  NAME                                 │ INDEX │  TYPE   │  NAME" -ForegroundColor DarkGray #34
                    write-host "├───────┼─────────┼────────────────────────────────────── ├───────┼─────────┼────────────────────────────────────── ├───────┼─────────┼──────" -ForegroundColor DarkGray
                }
                4
                { 
                    $nameLength = 34
                    write-host "│ INDEX │  NAME                            │ INDEX │  NAME                            │ INDEX │  NAME                            │ INDEX │  NAME" -ForegroundColor DarkGray #29
                    write-host "├───────┼───────────────────────────────── ├───────┼───────────────────────────────── ├───────┼───────────────────────────────── ├───────┼──────" -ForegroundColor DarkGray
                }
                default
                {
                    $nameLength = 80
                    write-host "│ INDEX │  TYPE   │     LAST WRITE TIME     │  NAME" -ForegroundColor DarkGray
                    write-host "├───────┼─────────┼─────────────────────────┼──────" -ForegroundColor DarkGray
                }
            }
        }

        $global:virtual_offset = 0
        if(!$WrittenVirtuals -and !$split)
        {
            n_write_virtual_dirs $columns $nameLength
            $WrittenVirtuals = $true
        }

        $index = if($split)
        {
            if($i % 2 -eq 0)
            {
                $i / 2
            } else
            {
                $($i - 1) / 2
            }
        } else
        {
            $i
        }
        $index = n_pad $(if($null -eq $item)
            { "" 
            } else
            {"[$index]"
            }) 7 " "
        $type = n_pad $(if($null -eq $item)
            { "" 
            } elseif( $isReg )
            { "[reg]" 
            } elseif($isSym)
            { if($isDir)
                {"[tun]"
                } else
                {"[link]"
                } 
            } elseif($isDir)
            {"[dir]"
            } else
            {"[file]"
            }) 9 " "
        $lastWrite = n_pad "$($item.lastwritetime) " 25 " " 
        $name = if($columns -eq 4 -and $isDir)
        { "$("/" + $item.name)" + "/" 
        } else
        { "$($item.name) " 
        }
        if($isSym)
        {
            $name += " -> $resolved"
        } elseif($isReg)
        {
            $name = $name | Split-Path -Leaf
        }
        $name = n_pad $name $nameLength " "
        if($isDir)
        {
            $canAccess = Test-Access $item.fullname
        } else
        {
            try
            { [IO.File]::OpenWrite($item.fullname).close();$canAccess = $true 
            } catch
            { $canAccess = $false 
            }
        }
        $sysOrHid = $item.Attributes -band $global:hidden_or_system
        write-host -nonewline "│" -ForegroundColor DarkBlue
        write-host -nonewline $index
        write-host -nonewline "│" -ForegroundColor DarkGray
        if($columns -lt 4)
        {
            write-host -nonewline $type -ForegroundColor $(if( $isReg )
                { "Red" 
                } elseif($isSym)
                { if($isDir)
                    {"Magenta"
                    } else
                    {"DarkMagenta"
                    } 
                } elseif($isDir)
                {"Cyan"
                } else
                {"DarkCyan"
                })
            write-host -nonewline "│" -ForegroundColor DarkGray
            if($columns -lt 2)
            {
                write-host -nonewline $lastWrite
                write-host -nonewline "│" -ForegroundColor DarkGray
            }
        }
        write-host -nonewline:$(($i + 1 + $virtual_offset)%$columns -ne 0) $name -ForegroundColor $(if($canAccess -and !$sysOrHid)
            { "Gray" 
            } elseif ($canAccess -and $sysOrHidden)
            { "DarkGray" 
            } elseif (!$sysOrHidden -and !$canAccess)
            { "Red" 
            } else
            { "DarkRed" 
            })
        $i++

        if($isDir -and $tree -and $columns -eq 1)
        {
            $children = Get-ChildItem $item.FullName -Force -ErrorAction SilentlyContinue
            $children_COUNT = $children.Count
            $j = 0
            foreach ($child in $children)
            {
                if($child.name -eq "...break")
                { break 
                }
                if($j -eq $children_COUNT - 1)
                {
                    write-host -nonewline $(n_pad "[$(n_convert_index $j)]└── " 47 " " -Left) -ForegroundColor DarkGray
                } else
                {
                    write-host -nonewline $(n_pad "[$(n_convert_index $j)]├── " 47 " " -Left) -ForegroundColor DarkGray
                }

                $child_SYSORHID = $item.Attributes -band $global:hidden_or_system
                if($child.PSIsContainer)
                {
                    $child_CANACCESS = Test-Access $child.fullname
                } else
                {
                    try
                    { [IO.File]::OpenWrite($child.fullname).close();$child_CANACCESS = $true 
                    } catch
                    { $child_CANACCESS = $false 
                    }
                }
                $c_ISDIR = $child.PSIsContainer
                $c_ISSYM = Test-IsSymLink $child
                write-host "$(if($c_ISSYM){"l"} elseif($c_ISDIR) {"d"} else {"f"}) .. $($child.Name) $(if($c_ISSYM){"-> $($child.ResolvedTarget)"} else {''} )" -ForegroundColor $(if($child_CANACCESS -and !$child_SYSORHID)
                    { "Gray" 
                    } elseif ($child_CANACCESS -and $child_SYSORHID)
                    { "DarkGray" 
                    } elseif (!$child_SYSORHID -and !$child_CANACCESS)
                    { "Red" 
                    } else
                    { "DarkRed" 
                    })
                $j++
            }
        }
    }  
    try
    {
        $t = Get-Item "$pwd" -Force -ErrorAction Stop
        if("$($t.PSProvider)" -eq "Microsoft.PowerShell.Core\Registry")
        {
            $subkeys = Get-RegistryKeyPropertiesAndValues -Path "$pwd"
        }
    } catch
    {
        Write-Error $_
        return ___return $_
    }
    if($null -ne $subkeys)
    {
        [bool]$b_index = $subkeys.name.Count -gt 1
        for ($i = 0; $i -lt $subKeys.name.Count; $i++)
        {
            $index = n_pad " n/a" 7 " "
            $type = n_pad "[subkey]" 8 " "
            $lastWrite = n_pad " n/a" 25 " " 
            $name = $(if($b_index)
                {$subkeys.name[$i]
                } else
                {$subkeys.name
                })
            $name += $(if($b_index)
                { " -> $($subkeys.value[$i])"
                } else
                { " -> $($subkeys.value)"
                })
            $name = n_pad $name 80 " "
            write-host -nonewline "|" -ForegroundColor DarkGray
            write-host -nonewline $index
            write-host -nonewline "|" -ForegroundColor DarkGray
            write-host -nonewline $type -ForegroundColor DarkRed
            write-host -nonewline "|" -ForegroundColor DarkGray
            write-host -nonewline $lastWrite
            write-host -nonewline "|" -ForegroundColor DarkGray
            write-host $name -ForegroundColor DarkGray
        }
    }
    ___end 
}
New-Alias -Name n_dir -Value Format-ChildItem -Scope Global -Force
New-Alias -Name fchi -Value Format-ChildItem -Scope Global -Force
function Show-Directories
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $path,
        [Parameter()]
        [switch]
        $D,
        [Parameter()]
        [switch]
        $Tree,
        [Parameter()]
        [int]
        $dep = 0

    )
    ___start Show-Directories
    ___debug "D:$D"
    ___debug "Tree:$Tree"
    ___debug "dep:$dep"
    if ($null -eq $path)
    {
        $path = "$(Get-Location)"
    }
    ___debug "path:$path as $($path.GetType())"
    if($path -is [System.Array] -or $path.Count -gt 1)
    {
        foreach ($p in $path)
        {
            if($null -eq $p)
            { continue 
            }
            Show-Directories $p -D:$D -Tree:$Tree
        }
        return ___return
    }
    $path = Get-Path $path

    $res = Get-ChildItem -Force -Path $path -depth $dep -ErrorAction SilentlyContinue | Where-Object { ($_.psiscontainer -and $D) -or !$D }

    if($null -eq $res)
    { $res = Get-ChildItem -Force -Path $path -Depth $dep -ErrorAction SilentlyContinue 
    }

    Format-ChildItem $res -Tree:$Tree

    write-host "
    "
    ___end
}
New-Alias -Name 'sdir' -Value 'Show-Directories' -Scope Global -Force

function n_match
{
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $false, Position = 0)]
        $string,
        [Parameter(Mandatory = $false, Position = 1)]
        $regex,
        [Parameter()]
        [switch]
        $getMatch = $false,
        [Parameter()]
        $logic = "OR",
        [Parameter()]
        [int]$index = 0
    )
    if ($null -eq $string)
    {
        if ($getMatch)
        { return $null 
        }
        return $false
    }
    if ($null -eq $regex)
    {
        if ($getMatch)
        { return $null 
        }
        return $false
    }
    if (($string -is [System.Array]))
    {
        $string = $string -join "`n"
    }
    if ($regex -is [System.Array])
    {
        foreach ($r in $regex)
        {
            $f = g_match $string $r
            if (($logic -eq "OR") -and $f)
            { return $true 
            }
            if (($logic -eq "AND") -and !$f)
            { return $false 
            }
        }
        return ($logic -eq "AND")
    }
    $found = $string -match $regex
    if ($found)
    {
        if ($getMatch)
        {
            return $Matches[$index]
        }
        return $true
    }
    if ($getMatch)
    { return $null 
    }
    return $false
}

function n_log
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $variable,
        [Parameter()]
        [int]
        $columns = 1,
        [Parameter()]
        $ForegroundColor = "Gray"
    )
    if ($variable -is [System.Array])
    {
        for ($i = 1; $i -le $variable.length; $i++)
        {
            [int]$width = 130 / $columns
            $item = "$($variable[$i - 1])"
            while ($item.Length -lt $width)
            {
                $item += " "
            }
            $item = $item.Substring(0, $width)
            if ($i % $columns -eq 0)
            {
                Write-Host $item -ForegroundColor $ForegroundColor
            } else
            {
                Write-Host -NoNewline $item -ForegroundColor $ForegroundColor
            }
        }
    }
}

function Invoke-Go
{
    [CmdletBinding()]
    param (
        [Parameter()]
        $in,
        [Parameter()]
        [switch]
        $C,
        [Parameter()]
        [switch]
        $A,
        [Parameter()]
        [switch]
        $tree,
        [Parameter()]
        [switch]
        $passthru,
        [Parameter()]
        $Until,
        [Parameter()]
        $LeftSplit,
        [Parameter()]
        $RightSplit,
        [Parameter()]
        [switch]
        $ClearSplit,
        [Parameter()]
        [switch]
        $Swap,
        [Parameter()]
        [string]
        $Focus,
        [switch]
        $reset
    )
    ___start "Invoke-Go"
    ___debug "in:$in"
    ___debug "C:$C"
    ___debug "A:$A"
    ___debug "tree:$tree"
    ___debug "passthru:$passthru"
    ___debug "until:$until"
    ___debug "leftSplit:$LeftSplit"
    ___debug "rightSplit:$RightSplit"

    if($swap)
    {
        if("$pwd" -eq "$global:PWDRightSplit")
        {
            Set-Location "$($global:PWDLeftSplit)"
        } else
        {
            Set-Location "$($global:PWDRightSplit)"
        }
    } elseif($focus -ne "")
    {
        switch ($Focus)
        {
            { __match $_.ToLower() "r(ight)?" }
            { 
                Set-Location "$($global:PWDRightSplit)"
            }
            { __match $_.ToLower() "l(eft)?" }
            { 
                Set-Location "$($global:PWDLeftSplit)"
            }
            Default
            {
                Write-Host "!_Invalid input:  $_  ... Expected l(eft) or r(ight)_____!`n`n$_`n" -ForegroundColor Red
            }
        }
    }

    if($reset)
    {
        $ClearSplit = $true
        $global:history = $null
        $global:history_index = $null
    }

    if($ClearSplit)
    {
        $global:PWDRightSplit = $null
        $global:PWDLeftSplit = $null
        Invoke-Go ./
        return ___return 
    }

    if(($null -ne $global:PWDLeftSplit -or $null -ne $global:PWDRightSplit) -and ($($null -eq $leftSplit) -and $($null -eq $rightSplit)))
    {
        $LeftSplit = $global:PWDLeftSplit
    }
    
    if($null -ne $LeftSplit)
    {
        if($null -ne $global:PWDLeftSplit)
        {
            Push-Location $global:PWDLeftSplit
            $pop = $true
        }
        $global:PWDLeftSplit = Get-Path $LeftSplit
        $global:PWDL = $global:PWDLeftSplit
        $null = $global:PWDL
        if($pop)
        {
            Pop-Location
        }
        if($null -eq $global:PWDRightSplit)
        { $global:PWDRightSplit = "$PWD" 
        }
    }

    if($null -ne $RightSplit)
    {
        if($null -ne $global:PWDRightSplit)
        {
            Push-Location $global:PWDRightSplit
            $pop = $true
        }
        $global:PWDRightSplit = Get-Path $RightSplit
        $global:PWDR = $global:PWDRightSplit
        $null = $global:PWDR
        if($pop)
        {
            Pop-Location
        }
        if($null -eq $global:PWDLeftSplit -and $null -ne $LeftSplit)
        { $global:PWDLeftSplit = "$PWD" 
        }
    }

    if($global:PWDLeftSplit -or $global:PWDRightSplit)
    {
        $items = @($(Get-ChildItem $global:PWDLeftSplit -Force), $(Get-ChildItem $global:PWDRightSplit -Force))

        ___debug "items:`n$($items[0])`n`n$($items[1])"

        if($items[0] -isnot [System.Array])
        { $items[0] = @( if($items.Count -gt 0)
                { $items[0] 
                } else
                { @() 
                } ) 
        }
        if($items[1] -isnot [System.Array])
        { $items[1] = @( if($items.Count -gt 0)
                { $items[1] 
                } else
                { @() 
                } ) 
        }
        return ___return $(Format-ChildItem $items)
    }

    if($null -ne (Get-Module persist))
    {
        if(Invoke-Persist clearHostOnInvokeGo?)
        {
            Clear-Host
        }
    }
    
    if ($null -ne $Until)
    {

        $res = Get-ChildItem -Force -Recurse $(Get-Location) | Where-Object { $_.psiscontainer } | Where-Object { $_.name -eq $Until }
        if ($null -eq $res)
        {
            $res = Get-ChildItem -Force -Recurse $(Get-Location) | Where-Object { $_.psiscontainer } | Where-Object { $_.name -match $Until }
        }
        if ($null -eq $res)
        {
            Write-Host "Directory matching $Until not found" -ForegroundColor Yellow; 
            return ___return
        }
        if ($res.Count -gt 1)
        {
            Write-Host "Multiple matches for $Until" -ForegroundColor Yellow
            Format-ChildItem $res
            $index = Read-Host "Input index of desired directory: "
            $res = $res[$index]
        }
        ___debug " -> $($res.FullName)"
        Invoke-Go $res.FullName -A:$A -C:$C -Tree:$Tree
        if($passthru)
        {
            return ___return $($res.FullName)
        }
        return ___return 

    }

    if($null -eq $in)
    {$in = "$(Get-Location)"
    }

    $global:history_navigating = $false

    if($in -match "\.<")
    {
        if($in -match "[0-9]+")
        { 
            $num = __match $in "[1-9]([0-9]+)?" -Get
            if("$num" -eq "")
            {
                $num = 1
            }
        } else
        {
            $num = ([regex]::Matches($in, "<")).count
        }
        $global:history_index -= 1 * $num
        if($global:history_index -lt 0)
        {
            $global:history_index = 0
        }
        $in = $global:history[($global:history_index)]
        $global:history_navigating = $true
    } elseif($in -match "\.>")
    {
        if($in -match "[0-9]+")
        { 
            $num = __match $in "[1-9]([0-9]+)?" -Get
            if("$num" -eq "")
            {
                $num = 1
            }
        } else
        {
            $num = ([regex]::Matches($in, ">")).count
        }
        $global:history_index += 1 * $num
        if($global:history_index -gt $global:history.keys.count)
        {
            $global:history_index = $global:history.keys.count
        }
        $in = $global:history[($global:history_index)]
        $global:history_navigating = $true

    } elseif($in -match "\.\^")
    {
        $in = $in -replace "\."
        if($in -match "[0-9]+")
        { 
            $num = __match $in "[1-9]([0-9]+)?" -Get
            if("$num" -eq "")
            {
                $num = 1
            }
        } else
        {
            $num = ([regex]::Matches($in, "\^")).count
        }
        $in = "$pwd"
        for($i = 0; $i -lt $num; $i++)
        {
            $in = Split-Path $in
        }
    }

    $D = !$A
    if ($global:_debug_)
    { write-host " GO => $in`n  \ Create Missing Path? $C`n  \ Show All Item Types? $A" -ForegroundColor DarkGray 
    }
    if ($in -eq "..")
    {
        $in = Split-Path "$PWD"
    } elseif ($null -ne $global:QueryResult)
    {
        ___debug "Parsing Query Results"
        if($in -match "([0-9]+)?([a-zA-Z]+)?")
        {
            if($in -match "^f$")
            {$in = 0
            } elseif($in -match "[a-zA-Z]+")
            {
                if($in -notmatch "[0-9]+")
                {
                    Write-Host "!_Invalid target format!    Expected [0-9]+[a-zA-Z]+   Found: $in _____!`n`n$_`n" -ForegroundColor Red
                    return ___return
                }
                $in_ = n_convert_index $(__match $in "[a-zA-Z]+" -Get)
                $in = __match $in "[0-9]+" -Get
            }
            $in = $([int]$in) 
            if($global:QueryResult.length -le $in)
            { 
                Write-Host "Out of index for QueryResults: $in out of $(Query.Length)" -ForegroundColor Red
                return ___return
            }
            $in = $global:QueryResult[$in]
            if($null -ne $in_)
            {
                $dest = $(Get-ChildItem $in.FullName -Force -ErrorAction SilentlyContinue)[[int]$in_].FullName
            } else
            {
                $dest = $in.FullName
            }
            ___debug " -> $dest"
            Invoke-Go $dest -C:$C -A:$A -Tree:$Tree
            if($passthru)
            {
                return ___return $dest
            }
            return ___return
        }
        foreach ($s in $global:QueryResult)
        {
            $replaced = $s
            if ($replaced.name -match $in)
            {
                if ($null -eq $arr)
                { $arr = @($s) 
                } else
                { $arr += $s 
                }
                ___debug "   \ true"
            } else
            {
                ___debug "   \ false"
            }
        }
        if ($null -ne $arr)
        {
            if($arr.length -eq 1)
            { $in = $arr[0].fullname 
            } elseif ($arr.length -gt 1)
            {
                Write-Host `nMultiple matches found:
                $i = 0
                foreach ($p in $arr)
                {
                    Write-Host "[$i] $($p.fullname)"
                    $i++
                }
                $i = [int](Read-Host "Pick index of desired path")
                $in = $arr[$i].$fullname
            }
        }
    } elseif (Test-Path (Get-Path $in))
    {
        $in = Get-Path $in
        if($null -ne $global:project)
        {
            if($null -eq $global:project.LastDirectory)
            {
                $global:project.add("LastDirectory",$in)
            } else
            {
                $global:project.LastDirectory = $in
            }
        }
        $global:last = "$pwd"
        $null = $global:last

        if($null -eq $global:history)
        {
            $global:history_index = 0
            $global:history = @{ $global:history_index = $global:last }
        }

        Set-Location "$($in)"

        if(!$global:history_navigating)
        {
            $global:history_index += 1
            $global:history[$global:history_index] = "$pwd"
        }

        $first_item = Get-ChildItem "$pwd" -Force -ErrorAction SilentlyContinue | Select-Object -First 1
        if($first_item.PSProvider.Name -eq "Registry")
        {
            $global:first = $first_item.Name
        } else
        {
            $global:first = $first_item.FullName
        }
        $null = $global:first
        Show-Directories -D:$D -Tree:$Tree
    } elseif ($C)
    {
        try
        {
            New-Item $in -ItemType Directory -Force -ErrorAction Stop
            Set-Location "$($in)" -ErrorAction Stop
            Show-Directories -D:$D -Tree:$Tree
            if($null -ne $global:project)
            {
                if($null -eq $global:project.LastDirectory)
                {
                    $global:project.add("LastDirectory",$in)
                } else
                {
                    $global:project.LastDirectory = $in
                }
            }
        } catch
        {
            Write-Error $_
        }
    } elseif (!(test-path $in))
    {

        if ($global:_debug_)
        {
            write-host "`n~~~~~~~~~~`nShortcuts:`n" -ForegroundColor DarkCyan 
            n_log -columns 3 $global:shortcuts -ForegroundColor DarkGray 
            write-host "`n~~~~~~~~~~    `n" -ForegroundColor DarkCyan 
        }

        foreach ($s in $global:shortcuts)
        {
            ___debug "Checking shortcut: $s ~? $in"
            if(!(Test-Path "$($s)"))
            {
                Write-Host "`n!_   $s   __ LISTED SHORTCUT DOES NOT EXIST __!`n`n$_`n" -ForegroundColor Yellow
                continue
            }
            $in_regex = __stringify_regex $in
            if ($s -match $in_regex)
            {

                if ($null -eq $arr)
                { $arr = @($s) 
                } else
                { $arr += $s 
                }
                ___debug "   \ true"
            } else
            {
                ___debug "   \ false"
            }
        }

        if ($null -ne $arr)
        {
            if($arr.length -eq 1)
            { $i = 0 
            } elseif ($arr.length -gt 1)
            {
                Write-Host "`nMultiple matches found:"
                $i = __choose_item $arr $null -substringLeft
            }
            ___debug " -> $($arr[$i])"
            $null = Invoke-Go $arr[$i] -C:$C -A:$A -Tree:$Tree -PassThru
            if($passthru)
            {
                return ___return $arr[$i]
            }
            return ___return
        }

        if($in -match "^([0-9]+|f)?([a-zA-Z]+)?" -and $in.length -le 2)
        { 
            if($in -match "^f$")
            {$in = 0
            } elseif($in -match "[a-zA-Z]+")
            { 
                if($in -notmatch "[0-9]+|f")
                {
                    Write-Host "!_Invalid target format!    Expected [0-9|f]+[a-zA-Z]+   Found: $in _____!`n`n$_`n" -ForegroundColor Red
                    return ___return
                }
                $in_ = "$(__match $in "[a-zA-Z]+" -Get)"
                if($in_.StartsWith('f') -and $in_.Length -gt 1)
                {
                    $in_ = $in_.Substring(1)
                    $f_ = $true
                }
                $in_ = n_convert_index $in_
                if($f_)
                { $in = 0 
                } else
                { $in = __match $in "[0-9]+" -Get 
                }
            }

            ___debug "Parsing index: $in"
                    
            $children = Get-ChildItem $(Get-Location) -Force | Where-Object { $_.PSIsContainer }
            $in = $([int]$in) 
            $cin = $children[$in]
            $path = if("$($cin.PsProvider)" -eq "Microsoft.PowerShell.Core\Registry")
            { $cin.name 
            } else
            { $cin.FullName 
            }
            $path = Get-Path $path
            if($null -ne $in_)
            {
                $dest = $(Get-ChildItem $path -Force -ErrorAction SilentlyContinue)[[int]$in_].FullName 
            } else
            {
                $dest = $path
            }
            ___debug " -> $dest"
            Invoke-Go $dest -C:$C -A:$A -Tree:$Tree
            if($passthru)
            {
                return ___return $passthru
            }
            return ___return
        }
        Write-Host "Path :  '$in'  : does not exist in this context" -ForegroundColor Red
    }
    ___end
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
        [switch]$help,
        [switch]$confirm,
        [Parameter(ValueFromRemainingArguments)]
        $a_
    )

    ___start Get-Path
    $resolve = !$ignoreSymlink
    # Remaining arguments arrive as a List, so flatten to a real array
    $paths = @($a_ | ForEach-Object { $_ })
    ___debug "exists:$exists notexists:$notexists clip:$clip"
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
         [-dosFormat] [-confirm] [-help]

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
                Get-Path -exists:$exists -notexists:$notexists -ignoreSymlink:$ignoreSymlink -dosFormat:$dosFormat -a_ $_
            })
        # Items are already converted
        $convert = $false
    } elseif($exists -or $notexists)
    {
        $found = [bool](Test-Path $paths[0])
        ___debug "test:found:$found"
        ___end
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
                $vol = n_match $_ "vol::(.+)::(.+)" -getMatch -index 1
                $rest = n_match $_ "vol::(.+)::(.+)" -getMatch -index 2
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
function Get-Root ($inputObject)
{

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
            return __match $inputObject "(^[A-Z]:$d)" -Get -Index 1
        } elseif($inputObject -match "^$d$d.+?")
        {
            return __match $inputObject "(^$d$d.+?$d)" -Get -Index 1
        }
    }
}
