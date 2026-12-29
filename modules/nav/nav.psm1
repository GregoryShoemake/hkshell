$userDir = "~/.hkshell/nav"
if(!(Test-Path $userDir))
{ mkdir $userDir
}

importhks paths -force | Out-Null

function Import-Shortcuts ($confPath = "")
{
    ___start Import-Shortcuts
    ___debug "init:confPath:$confPath"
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
    ___start Add-Shortcut
    ___debug "init:shortcut:$shortcut"
    ___debug "init:confPath:$confPath"

    if($null -ne $global:project)
    {
        $confPath = "$($global:project.Path)/shortcuts.conf"
        ___debug "mod:confPath:$confPath"
    } elseif($confPath -eq "")
    {
        $confPath = "$userDir/nav.shortcuts.conf"
        ___debug "mod:confPath:$confPath"
    }


    if($shortcut -eq "")
    {
        $shortcut = Read-Host "Input new shortcut"
        ___debug "mod:shortcut:$shortcut"
    } elseif ($shortcut -eq ".")
    {
        $shortcut = "$pwd"
        ___debug "mod:shortcut:$shortcut"
    }


    $test = Get-Path $shortcut


    if(!(Test-Path $test))
    {
        Write-Host "!_Shortcut Path Is Invalid: $shortcut :_____!`n`n$_`n" -ForegroundColor Red
        ___end
        return
    }
    Add-Content -Path $confPath -Value $shortcut
    Import-Shortcuts $confPath
    Get-Shortcuts
    ___end
}

$global:hidden_or_system = [System.IO.FileAttributes]::Hidden -bor [System.IO.FileAttributes]::System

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

function Format-ChildItem ($items, [switch]$cache, [switch]$clearCache, [switch]$tree, [int]$columns = -1)
{
    ___start Format-ChildItem
    'items','cache','clearCache','tree','columns' | % { ___debug "initial:${_}:$(gv $_ -ValueOnly)" }
    if ($cache)
    { $items = $global:QueryResult; if ($clearCache)
        { $global:QueryResult = $null
        }
    }
    $split = $false; $sb = ""; $wv = $false
    if ($items.Count -eq 2 -and (__is $items[0] @([Array],[string])))
    {
        $split = $true; $sb = ' ' * 18; $columns = 2
        0..1 | % { if ($items[$_] -is [string])
            { $items[$_] = Get-ChildItem (Get-Path $items[$_]) -Force
            } }
        ___debug "splitting directories [$PWDLeftSplit] | [$PWDRightSplit]"
        $len = 2 * [Math]::Max($items[0].Count, $items[1].Count) + ($(if ($items[0].Count -eq 0)
                { 2
                } else
                { 0
                }))
        $sp = New-Object object[] $len
        for ($k = 0; $k -lt $len; $k++)
        { $v = if ($k % 2 -eq 0)
            { $items[0][[int]($k/2)]
            } else
            { $items[1][[int](($k-1)/2)]
            }; if ($null -ne $v)
            { $sp[$k] = $v
            }
        }
        $items = $sp
    }
    $columns = if ($columns -eq -1)
    { [int][Math]::Clamp($items.Count/35,1,4)
    } elseif ($columns -gt 4)
    { Write-Host "Column count must be between 1 and 4, defaulting to 1" -f Yellow; 1
    } else
    { $columns
    }
    $acc = { param($e) if (-not $e -or -not $e.FullName)
        { $false
        } elseif ($e.PSIsContainer)
        { Test-Access $e.FullName
        } else
        { try
            { $f=[IO.File]::Open($e.FullName,3,1,3); $f.Close(); $true
            } catch
            { $false
            }
        } }
    $col = { param($ok,$h) if ($ok -and -not $h)
        { 'Gray'
        } elseif ($ok)
        { 'DarkGray'
        } elseif (-not $h)
        { 'Red'
        } else
        { 'DarkRed'
        } }
    $wh = { param($t,$c,$n) if ($n)
        { Write-Host -NoNewline $t -f $c
        } else
        { Write-Host $t -f $c
        } }
    $hdr = { param($a,$b) & $wh $a DarkGray 0; & $wh $b DarkGray 0 }
    $Script:lastParent = $null; $i = 0
    if ($items.Count -eq 0)
    { & $wh "`n            $PWD`n" DarkYellow 0; & $hdr "│ INDEX │  TYPE   │     LAST WRITE TIME     │  NAME" "├───────┼─────────┼─────────────────────────┼──────"; n_write_virtual_dirs 1 80; & $wh "`n          Empty" Red 0
    }
    foreach ($item in $items)
    {
        ___debug "i:$i"; ___debug "item:$item"
        $r = $item -and "$($item.PSProvider.Name)" -eq 'Registry'; $d = $item -and $item.PSIsContainer
        $s = if ($item)
        { Test-IsSymLink $item
        } else
        { $false
        }; $res = if ($s)
        { $item.ResolvedTarget
        }
        $p = if (-not $item)
        { 'null parent'
        } elseif ($r)
        { ($item | Select-Object -Expand Name | Split-Path | Split-Path -Leaf)
        } elseif ($d)
        { $item.Parent.FullName
        } else
        { $item.Directory.FullName
        }
        if (-not $p)
        { $p = 'null parent'
        }
        if (($Script:lastParent -ne $p -and (-not $split -or -not $Script:lastParent)) -or ($i -eq 0 -and $p -eq 'null parent'))
        {
            if (-not $split)
            { & $wh "`n            $p`n" DarkYellow 0
            } else
            { & $wh "`nPWD: $PWD" Green 0; & $wh "`n$(__pad $global:PWDLeftSplit 89 ' ')$(__pad $global:PWDRightSplit 89 ' ')`n" DarkYellow 0
            }
            $Script:lastParent = $p
            switch ($columns)
            {
                2
                { $w = 52 + ($(if ($split)
                            { 18
                            } else
                            { 0
                            })); & $hdr "│ INDEX │  TYPE   │  NAME$((' '*46))$sb│ INDEX │  TYPE   │  NAME" "├───────┼─────────┼$(('─'*51)) $sb├───────┼─────────┼──────"
                }
                3
                { $w = 39; $seg = "│ INDEX │  TYPE   │  NAME$(' '*33)"; & $hdr "$seg$seg│ INDEX │  TYPE   │  NAME" "├───────┼─────────┼$('─'*38) ├───────┼─────────┼$('─'*38) ├───────┼─────────┼──────"
                }
                4
                { $w = 34; $seg = "│ INDEX │  NAME$(' '*28)"; & $hdr "$seg$seg$seg│ INDEX │  NAME" "├───────┼$('─'*33) ├───────┼$('─'*33) ├───────┼$('─'*33) ├───────┼──────"
                }
                default
                { $w = 80; & $hdr "│ INDEX │  TYPE   │     LAST WRITE TIME     │  NAME" "├───────┼─────────┼─────────────────────────┼──────"
                }
            }
        }
        $global:virtual_offset = 0
        if (-not $wv -and -not $split)
        { n_write_virtual_dirs $columns $w; $wv = $true
        }
        $idx = if ($split)
        { [int][Math]::Floor($i/2)
        } else
        { $i
        }
        $ix = __pad $(if ($item)
            { "[$idx]"
            } else
            { ''
            }) 7 ' '
        $ty = __pad $(if (-not $item)
            { ''
            } elseif ($r)
            { '[reg]'
            } elseif ($s)
            { if ($d)
                { '[tun]'
                } else
                { '[link]'
                }
            } elseif ($d)
            { '[dir]'
            } else
            { '[file]'
            }) 9 ' '
        $lw = __pad "$(if ($item) { $item.LastWriteTime }) " 25 ' '
        $nm = if (-not $item)
        { ''
        } elseif ($columns -eq 4 -and $d)
        { "/$($item.Name)/"
        } elseif ($r)
        { "$($item.Name)" | Split-Path -Leaf
        } else
        { "$($item.Name) "
        }
        if ($s)
        { $nm += " -> $res"
        }; $nm = __pad $nm $w ' ' -substringLeft
        $sh = if ($item)
        { [bool]($item.Attributes -band $global:hidden_or_system)
        } else
        { $false
        }
        & $wh '│' DarkBlue 1; & $wh $ix DarkGray 1; & $wh '│' DarkGray 1
        if ($columns -lt 4)
        {
            $tc = if ($r)
            { 'Red'
            } elseif ($s)
            { if ($d)
                { 'Magenta'
                } else
                { 'DarkMagenta'
                }
            } elseif ($d)
            { 'Cyan'
            } else
            { 'DarkCyan'
            }
            & $wh $ty $tc 1; & $wh '│' DarkGray 1
            if ($columns -lt 2)
            { & $wh $lw DarkGray 1; & $wh '│' DarkGray 1
            }
        }
        $nl = (($i + 1 + $global:virtual_offset) % $columns) -eq 0
        & $wh $nm (& $col (& $acc $item) $sh) (-not $nl); $i++
        if ($d -and $tree -and $columns -eq 1)
        {
            $ch = @(Get-ChildItem $item.FullName -Force -ea 0)
            for ($j = 0; $j -lt $ch.Count; $j++)
            {
                $c = $ch[$j]; if ($c.Name -eq '...break')
                { break
                }
                & $wh (__pad "[$(n_convert_index $j)]$(if ($j -eq $ch.Count-1){'└── '}else{'├── '})" 47 ' ' -Left) DarkGray 1
                $cs = Test-IsSymLink $c
                & $wh "$(if($cs){'l'}elseif($c.PSIsContainer){'d'}else{'f'}) .. $($c.Name)$(if($cs){" -> $($c.ResolvedTarget)"})" (& $col (& $acc $c) [bool]($c.Attributes -band $global:hidden_or_system)) 0
            }
        }
    }
    try
    { $t = Get-Item "$PWD" -Force -ea Stop; if ("$($t.PSProvider)" -eq 'Microsoft.PowerShell.Core\Registry')
        { $sk = Get-RegistryKeyPropertiesAndValues -Path "$PWD"
        }
    } catch
    { Write-Error $_; return ___return $_
    }
    if ($null -ne $sk)
    {
        $m = [bool]($sk.name.Count -gt 1)
        for ($k = 0; $k -lt $sk.name.Count; $k++)
        {
            $sn = if ($m)
            {$sk.name[$k]
            } else
            {$sk.name
            }; $sv = if ($m)
            {$sk.value[$k]
            } else
            {$sk.value
            }
            & $wh "|$(__pad ' n/a' 7 ' ')|" DarkGray 1; & $wh (__pad '[subkey]' 8 ' ') DarkRed 1; & $wh "|$(__pad ' n/a' 25 ' ')|" DarkGray 1; & $wh (__pad "$sn -> $sv" 80 ' ') DarkGray 0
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
    param ($in, [switch]$C, [switch]$A, [switch]$tree, [switch]$passthru, $Until, $LeftSplit, $RightSplit, [switch]$ClearSplit, [switch]$Swap, [string]$Focus, [switch]$reset)
    ___start Invoke-Go
    foreach ($k in 'in','C','A','tree','passthru','Until','LeftSplit','RightSplit','ClearSplit','Swap','Focus','reset')
    { ___debug "${k}:$(Get-Variable $k -ValueOnly)"
    }

    $SetLastDir = { param($p) if ($global:project)
        { if ($null -eq $global:project.LastDirectory)
            { $global:project.add("LastDirectory",$p)
            } else
            { $global:project.LastDirectory = $p
            }
        } }
    $MoveSplit = { param($side, $path)
        $isL = $side -eq 'L'; $cur = if ($isL)
        { $global:PWDLeftSplit
        } else
        { $global:PWDRightSplit
        }
        if ($cur)
        { Push-Location $cur
        }
        $resolved = Get-Path $path
        if ($isL)
        { $global:PWDLeftSplit = $resolved; $global:PWDL = $resolved
        } else
        { $global:PWDRightSplit = $resolved; $global:PWDR = $resolved
        }
        if ($cur)
        { Pop-Location
        }
    }

    if ($Swap)
    { Set-Location $(if ("$PWD" -eq "$global:PWDRightSplit")
            { "$global:PWDLeftSplit"
            } else
            { "$global:PWDRightSplit"
            })
    } elseif ($Focus)
    {
        if (__match $Focus.ToLower() "r(ight)?")
        { Set-Location "$global:PWDRightSplit"
        } elseif (__match $Focus.ToLower() "l(eft)?")
        { Set-Location "$global:PWDLeftSplit"
        } else
        { Write-Host "!_Invalid input:  $Focus  ... Expected l(eft) or r(ight)_____!`n`n$Focus`n" -ForegroundColor Red
        }
    }

    if ($reset)
    { $ClearSplit = $true; $global:history = $null; $global:history_index = $null
    }
    if ($ClearSplit)
    { $global:PWDRightSplit = $null; $global:PWDLeftSplit = $null; Invoke-Go ./; return ___return
    }

    if (($global:PWDLeftSplit -or $global:PWDRightSplit) -and ($null -eq $LeftSplit -and $null -eq $RightSplit))
    { $LeftSplit = $global:PWDLeftSplit
    }
    if ($null -ne $LeftSplit)
    { & $MoveSplit 'L' $LeftSplit; if (-not $global:PWDRightSplit)
        { $global:PWDRightSplit = "$PWD"
        }
    }
    if ($null -ne $RightSplit)
    { & $MoveSplit 'R' $RightSplit; if (-not $global:PWDLeftSplit -and $null -ne $LeftSplit)
        { $global:PWDLeftSplit = "$PWD"
        }
    }

    if ($global:PWDLeftSplit -or $global:PWDRightSplit)
    {
        $items = @(@(Get-ChildItem $global:PWDLeftSplit -Force -ErrorAction SilentlyContinue), @(Get-ChildItem $global:PWDRightSplit -Force -ErrorAction SilentlyContinue))
        ___debug "items:`n$($items[0])`n`n$($items[1])"
        return ___return (Format-ChildItem $items)
    }

    if ((Get-Module persist) -and (Invoke-Persist clearHostOnInvokeGo?))
    { Clear-Host
    }

    if ($null -ne $Until)
    {
        $dirs = Get-ChildItem -Force -Recurse (Get-Location) -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer }
        $res = @($dirs | Where-Object { $_.Name -eq $Until })
        if (-not $res.Count)
        { $res = @($dirs | Where-Object { $_.Name -match $Until })
        }
        if (-not $res.Count)
        { Write-Host "Directory matching $Until not found" -ForegroundColor Yellow; return ___return
        }
        if ($res.Count -gt 1)
        { Write-Host "Multiple matches for $Until" -ForegroundColor Yellow; Format-ChildItem $res; $res = @($res[[int](Read-Host "Input index of desired directory: ")])
        }
        $dest = $res[0].FullName; ___debug " -> $dest"
        Invoke-Go $dest -A:$A -C:$C -tree:$tree
        return ___return $(if ($passthru)
            { $dest
            })
    }

    if ($null -eq $in)
    { $in = "$(Get-Location)"
    }
    $global:history_navigating = $false

    if ($in -match "\.<|\.>|\.\^")
    {
        $tok = if ($in -match "\.<")
        { '<'
        } elseif ($in -match "\.>")
        { '>'
        } else
        { '^'
        }
        $num = if ($in -match "[0-9]+")
        { [int]($(__match $in "[1-9]([0-9]+)?" -Get) -replace '^$', '1')
        } else
        { ([regex]::Matches($in, [regex]::Escape($tok))).Count
        }
        if ($tok -eq '^')
        { $in = "$PWD"; for ($i = 0; $i -lt $num; $i++)
            { $in = Split-Path $in
            }
        } else
        {
            $dir = if ($tok -eq '<')
            { -1
            } else
            { 1
            }
            $maxIdx = if ($global:history -is [hashtable])
            { [Math]::Max(0, $global:history.Keys.Count - 1)
            } else
            { 0
            }
            $global:history_index = [Math]::Clamp(($global:history_index + $dir * $num), 0, $maxIdx)
            $in = $global:history[$global:history_index]; $global:history_navigating = $true
        }
    }

    $D = -not $A
    if ($global:_debug_)
    { Write-Host " GO => $in`n  \ Create Missing Path? $C`n  \ Show All Item Types? $A" -ForegroundColor DarkGray
    }

    if ($in -eq "..")
    {
        $up = Split-Path "$PWD"
        $in = if ($up)
        { $up
        } else
        { "$PWD"
        }
    } elseif ($null -ne $global:QueryResult)
    {
        ___debug "Parsing Query Results"
        if ($in -match "^([0-9]+|f)([a-zA-Z]+)?$")
        {
            $subIdx = $null; $idx = if ($in -eq 'f')
            { 0
            } else
            { [int](__match $in "[0-9]+" -Get)
            }
            if ($in -match "[a-zA-Z]+" -and $in -ne 'f')
            { $subIdx = [int](n_convert_index (__match $in "[a-zA-Z]+" -Get))
            }
            if ($global:QueryResult.Length -le $idx)
            { Write-Host "Out of index for QueryResults: $idx out of $($global:QueryResult.Length)" -ForegroundColor Red; return ___return
            }
            $target = $global:QueryResult[$idx]
            $dest = if ($null -ne $subIdx)
            { (Get-ChildItem $target.FullName -Force -ErrorAction SilentlyContinue)[$subIdx].FullName
            } else
            { $target.FullName
            }
            ___debug " -> $dest"; Invoke-Go $dest -C:$C -A:$A -tree:$tree
            return ___return $(if ($passthru)
                { $dest
                })
        }
        $arr = @($global:QueryResult | Where-Object { $_.Name -match $in })
        if ($arr.Count -eq 1)
        { $in = $arr[0].FullName
        } elseif ($arr.Count -gt 1)
        {
            Write-Host "`nMultiple matches found:"
            for ($i = 0; $i -lt $arr.Count; $i++)
            { Write-Host "[$i] $($arr[$i].FullName)"
            }
            $in = $arr[[int](Read-Host "Pick index of desired path")].FullName
        }
    }

    # Resolved after the query check, because Get-Path can clear query results
    $resolvedPath = try
    { Get-Path $in
    } catch
    { $null
    }
    if ($resolvedPath -and (Test-Path $resolvedPath))
    {
        $in = $resolvedPath; & $SetLastDir $in; $global:last = "$PWD"
        if ($null -eq $global:history)
        { $global:history_index = 0; $global:history = @{ 0 = $global:last }
        }
        Set-Location "$in"
        if (-not $global:history_navigating)
        { $global:history_index += 1; $global:history[$global:history_index] = "$PWD"
        }
        $first = Get-ChildItem "$PWD" -Force -ErrorAction SilentlyContinue | Select-Object -First 1
        $global:first = if ($first -and $first.PSProvider.Name -eq "Registry")
        { $first.Name
        } else
        { $first.FullName
        }
        Show-Directories -D:$D -tree:$tree
    } elseif ($C)
    {
        try
        { New-Item $in -ItemType Directory -Force -ErrorAction Stop | Out-Null; Set-Location "$in" -ErrorAction Stop; Show-Directories -D:$D -tree:$tree; & $SetLastDir $in
        } catch
        { Write-Error $_
        }
    } else
    {
        if ($global:_debug_)
        { Write-Host "`n~~~~~~~~~~`nShortcuts:`n" -ForegroundColor DarkCyan; n_log -columns 3 $global:shortcuts -ForegroundColor DarkGray; Write-Host "`n~~~~~~~~~~    `n" -ForegroundColor DarkCyan
        }
        $arr = @()
        foreach ($s in $global:shortcuts)
        {
            if (-not (Test-Path "$s"))
            { Write-Host "`n!_   $s   __ LISTED SHORTCUT DOES NOT EXIST __!`n" -ForegroundColor Yellow; continue
            }
            if ($s -match (__stringify_regex $in))
            { $arr += $s
            }
        }
        if ($arr.Count)
        {
            $idx = if ($arr.Count -eq 1)
            { 0
            } else
            { Write-Host "`nMultiple matches found:"; __choose_item $arr $null -substringLeft
            }
            $dest = $arr[$idx]; ___debug " -> $dest"
            $null = Invoke-Go $dest -C:$C -A:$A -tree:$tree -passthru
            return ___return $(if ($passthru)
                { $dest
                })
        }
        if ($in -match "^([0-9]+|f)?([a-zA-Z]+)?$" -and $in.Length -le 2)
        {
            $subIdx = $null; $idx = 0
            if ($in -match "[a-zA-Z]+" -and $in -ne 'f')
            {
                $letters = __match $in "[a-zA-Z]+" -Get
                if ($in -notmatch "[0-9]+|f")
                { Write-Host "!_Invalid target format!    Expected [0-9|f]+[a-zA-Z]+   Found: $in _____!`n" -ForegroundColor Red; return ___return
                }
                $f_ = $letters.StartsWith('f') -and $letters.Length -gt 1
                $subIdx = [int](n_convert_index $(if ($f_)
                        { $letters.Substring(1)
                        } else
                        { $letters
                        }))
                $idx = if ($f_)
                { 0
                } else
                { [int](__match $in "[0-9]+" -Get)
                }
            } elseif ($in -match "^[0-9]+$")
            { $idx = [int]$in
            }
            $cin = @(Get-ChildItem (Get-Location) -Force | Where-Object { $_.PSIsContainer })[$idx]
            $path = Get-Path $(if ($cin.PSProvider.Name -eq "Registry")
                { $cin.Name
                } else
                { $cin.FullName
                })
            $dest = if ($null -ne $subIdx)
            { (Get-ChildItem $path -Force -ErrorAction SilentlyContinue)[$subIdx].FullName
            } else
            { $path
            }
            ___debug " -> $dest"; Invoke-Go $dest -C:$C -A:$A -tree:$tree
            return ___return $(if ($passthru)
                { $dest
                })
        }
        Write-Host "Path :  '$in'  : does not exist in this context" -ForegroundColor Red
    }
    ___end
}


. "$PSScriptRoot/nav.helpers.ps1"
