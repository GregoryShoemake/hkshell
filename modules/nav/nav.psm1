$userDir = "~/.hkshell/nav"
if(!(Test-Path $userDir))
{ mkdir $userDir
}

importhks paths -force | Out-Null

<#
.SYNOPSIS
Parses shortcut lines into Path, IsGlobal and Source objects.
.DESCRIPTION
Skips blank and # lines. Mark globals with a leading [g] or [global], or a trailing #global.
#>
function ConvertFrom-ShortcutLines
{
    [CmdletBinding()]
    param([string[]]$Lines, [string]$Source = '', [switch]$Help)
    ___start ConvertFrom-ShortcutLines
    if ($Help)
    { return ___return (Get-Help ConvertFrom-ShortcutLines -Full) 
    }

    $entries = [Collections.Generic.List[pscustomobject]]::new()
    foreach ($line in $Lines)
    {
        if ([string]::IsNullOrWhiteSpace($line))
        { continue 
        }
        $path = $line.Trim()
        if ($path.StartsWith('#'))
        { continue 
        }

        $isGlobal = $false
        if ($path -match '\s#global\b')
        {
            $isGlobal = $true
            $path = ($path -replace '\s+#global\b.*$', '').Trim()
        }
        if ($path -match '^\[(?:g|global)\]\s*(.+)$')
        {
            $isGlobal = $true
            $path = $Matches[1].Trim()
        }
        $entries.Add([pscustomobject]@{ Path = $path; IsGlobal = $isGlobal; Source = $Source })
    }
    return ___return $entries.ToArray()
}

<#
.SYNOPSIS
Loads shortcuts into $global:shortcuts.
.DESCRIPTION
  Import-Shortcuts                          General shortcuts
  Import-Shortcuts <conf> -IncludeGlobal    Project plus global shortcuts
#>
function Import-Shortcuts
{
    [CmdletBinding()]
    param([string]$confPath = '', [switch]$IncludeGlobal, [switch]$Help)
    ___start Import-Shortcuts
    if ($Help)
    { return ___return (Get-Help Import-Shortcuts -Full) 
    }
    ___debug "confPath:$confPath IncludeGlobal:$IncludeGlobal"

    $generalPath = Join-Path $userDir 'nav.shortcuts.conf'
    if (-not (Test-Path -LiteralPath $generalPath))
    { $null = New-Item -Path $generalPath -ItemType File -Force 
    }
    $general = @(ConvertFrom-ShortcutLines (Get-Content -LiteralPath $generalPath) $generalPath | ForEach-Object { $_ })

    $global:generalShortcuts = @($general | ForEach-Object Path)
    $global:globalShortcuts = @($general | Where-Object IsGlobal | ForEach-Object Path)
    $entries = $general

    if ($confPath -and $confPath -ne $generalPath)
    {
        if (-not (Test-Path -LiteralPath $confPath))
        { $null = New-Item -Path $confPath -ItemType File -Force 
        }
        $candidates = @(
            if ($IncludeGlobal)
            { $general | Where-Object IsGlobal 
            }
            ConvertFrom-ShortcutLines (Get-Content -LiteralPath $confPath) $confPath | ForEach-Object { $_ }
        )
        $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $entries = @($candidates | Where-Object { $seen.Add($_.Path) })
    }

    $global:shortcutEntries = $entries
    $global:shortcuts = @($entries | ForEach-Object Path)
    ___debug "loaded:$($global:shortcuts.Count)"
    return ___return
}

Import-Shortcuts

<#
.SYNOPSIS
Adds a shortcut to the project list, or the general list.
.DESCRIPTION
  Add-Shortcut .              Add the current directory
  Add-Shortcut <path> -Global Add to general, visible in all projects
#>
function Add-Shortcut
{
    [CmdletBinding()]
    param([string]$shortcut, [string]$confPath = '', [switch]$Global, [switch]$Help)
    ___start Add-Shortcut
    if ($Help)
    { return ___return (Get-Help Add-Shortcut -Full) 
    }
    ___debug "shortcut:$shortcut confPath:$confPath Global:$Global"

    $generalPath = Join-Path $userDir 'nav.shortcuts.conf'
    if (-not $confPath)
    {
        $confPath = if ($Global -or $null -eq $global:project)
        { $generalPath 
        } else
        { Join-Path $global:project.Path 'shortcuts.conf' 
        }
    }

    if (-not $shortcut)
    { $shortcut = Read-Host 'Input new shortcut' 
    }
    if ($shortcut -eq '.')
    { $shortcut = "$PWD" 
    }

    $test = try
    { Get-Path $shortcut 
    } catch
    { $null 
    }
    if (-not $test -or -not (Test-Path -LiteralPath $test))
    {
        Write-Host "Invalid shortcut path: $shortcut" -ForegroundColor Red
        return ___return
    }

    $line = if ($Global -and $confPath -eq $generalPath)
    { "$test #global" 
    } else
    { "$test" 
    }
    Add-Content -LiteralPath $confPath -Value $line

    if ($global:project)
    {
        Import-Shortcuts (Join-Path $global:project.Path 'shortcuts.conf') -IncludeGlobal
    } else
    { Import-Shortcuts 
    }

    if (Get-Command Get-Shortcuts -ErrorAction SilentlyContinue)
    { Get-Shortcuts | Out-Host 
    }
    return ___return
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
    $globals = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($g in $global:globalShortcuts)
    {
        if ($g)
        { $null = $globals.Add([IO.Path]::GetFullPath($g).TrimEnd('\', '/')) 
        }
    }
    $isGlobal = { param($e) $e.PSIsContainer -and $e.FullName -and $globals.Contains($e.FullName.TrimEnd('\', '/')) }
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
        $color = if (& $isGlobal $item)
        { 'Yellow' 
        } else
        { & $col (& $acc $item) $sh 
        }
        & $wh $nm $color (-not $nl); $i++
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
                $cc = if (& $isGlobal $c)
                { 'Yellow' 
                } else
                { & $col (& $acc $c) ([bool]($c.Attributes -band $global:hidden_or_system)) 
                }
                & $wh "$(if($cs){'l'}elseif($c.PSIsContainer){'d'}else{'f'}) .. $($c.Name)$(if($cs){" -> $($c.ResolvedTarget)"})" $cc 0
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
<#
.SYNOPSIS
Lists a directory, or both panes when split mode is on.
.DESCRIPTION
  Show-Directories           Current location, or both panes
  Show-Directories <path>    Only that path; split state is unchanged
  Show-Directories -D        Directories only (shows files if there are none)
  Show-Directories -Single   Current location only, even when split
.EXAMPLE
Show-Directories -D -Tree
#>
function Show-Directories
{
    [CmdletBinding()]
    param (
        $path,
        [switch]$D,
        [switch]$Tree,
        [int]$dep = 0,
        [switch]$Single,
        [switch]$Help
    )
    ___start Show-Directories
    if ($Help)
    { return ___return (Get-Help Show-Directories -Full) 
    }
    ___debug "path:$path D:$D Tree:$Tree dep:$dep Single:$Single"

    if ($path -is [array])
    {
        foreach ($p in $path)
        {
            if ($null -ne $p)
            { Show-Directories $p -D:$D -Tree:$Tree -dep $dep 
            }
        }
        return ___return
    }

    $list = {
        param($target)
        $resolved = if ($target)
        { Get-Path $target 
        }
        if (-not $resolved)
        { Write-Host "Not found: $target" -ForegroundColor Yellow; return 
        }
        $all = @(Get-ChildItem -LiteralPath $resolved -Force -Depth $dep -ErrorAction SilentlyContinue)
        $shown = @($all | Where-Object { -not $D -or $_.PSIsContainer })
        if ($shown.Count)
        { $shown 
        } else
        { $all 
        }
    }

    $split = $global:GoSplit
    if ($null -eq $path -and -not $Single -and $split -and $split.Enabled)
    {
        $items = @( @(& $list $split.Left.Path), @(& $list $split.Right.Path) )
    } else
    {
        if ($null -eq $path)
        { $path = "$(Get-Location)" 
        }
        $items = @(& $list $path)
    }

    Format-ChildItem $items -Tree:$Tree
    Write-Host "`n"
    return ___return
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

function Initialize-GoSplitState
{
    [CmdletBinding()]
    param([switch]$Reset)

    if ($Reset -or -not $global:GoSplit)
    {
        $global:GoSplit = [ordered]@{
            Enabled = $false
            Active  = 'Left' # 'Left' | 'Right'
            Left    = @{ Path = $null; Last = $null; First = $null; History = @{}; Index = 0; Navigating = $false }
            Right   = @{ Path = $null; Last = $null; First = $null; History = @{}; Index = 0; Navigating = $false }
        }
    }
    $global:GoSplit
}

function Sync-GoSplitLegacyVars
{
    $s = Initialize-GoSplitState
    $global:PWDLeftSplit  = $s.Left.Path
    $global:PWDRightSplit = $s.Right.Path
    $global:PWDL          = $s.Left.Path
    $global:PWDR          = $s.Right.Path
}

<#
.SYNOPSIS
Navigate directories, with history, shortcuts, indexes and a two-pane split.

.DESCRIPTION
BASICS
  Invoke-Go <path>        Go to a path and list it
  Invoke-Go               List the current location
  Invoke-Go ..            Go up one level
  Invoke-Go <name> -C     Create the directory if missing, then enter it

HISTORY AND PARENTS
  Invoke-Go '.<'          Back (repeat the symbol or add a number: '.<2')
  Invoke-Go '.>'          Forward
  Invoke-Go '.^'          Parent ('.^3' goes up three)
  Going somewhere new discards the forward history.

INDEXES
  Invoke-Go 2             Enter child directory 2 (zero-based)
  Invoke-Go 2b            Enter item b inside directory 2
  With $QueryResult set, indexes and name filters search those results.

SHORTCUTS
  A name that is not a path is matched against $global:shortcuts.

SPLIT MODE
  Invoke-Go -LeftSplit <path>    Set and focus the left pane
  Invoke-Go -RightSplit <path>   Set and focus the right pane
  Invoke-Go <path>               Navigate the focused pane; the shell follows
  Invoke-Go -Focus l             Focus left (l, left, r, right)
  Invoke-Go -Swap                Toggle focus; paths stay where they are
  Invoke-Go -ClearSplit          Leave split mode

  If both panes are set at once, right gets focus. -Swap or -Focus overrides.
  Each pane keeps its own history.

.PARAMETER in
Path, index, history token, shortcut or filter.
.PARAMETER C
Create a missing directory.
.PARAMETER A
List all item types, not only directories.
.PARAMETER tree
Show listings as a tree.
.PARAMETER passthru
Also return the destination (in split mode, returns it instead of the listing).
.PARAMETER Until
Search recursively for a directory name (exact, then regex) and go there.
.PARAMETER LeftSplit
Left pane directory.
.PARAMETER RightSplit
Right pane directory.
.PARAMETER ClearSplit
Close split mode.
.PARAMETER Swap
Toggle the focused pane.
.PARAMETER Focus
Pane to focus.
.PARAMETER reset
Clear history and split state.
.PARAMETER Help
Show this manual.
.EXAMPLE
Invoke-Go -LeftSplit C:\src -RightSplit C:\temp
.EXAMPLE
Invoke-Go -Until modules
#>
function Invoke-Go
{
    [CmdletBinding()]
    param (
        $in,
        [switch]$C,
        [switch]$A,
        [switch]$tree,
        [switch]$passthru,
        $Until,
        $LeftSplit,
        $RightSplit,
        [switch]$ClearSplit,
        [switch]$Swap,
        [string]$Focus,
        [switch]$reset,
        [switch]$Help,
        [Parameter(DontShow)][switch]$_SplitInner
    )

    ___start Invoke-Go
    if ($Help)
    { return ___return (Get-Help Invoke-Go -Full) 
    }
    ___debug ("args:" + (($PSBoundParameters.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join '; '))

    if ($Focus -and $Focus -notmatch '^(l(eft)?|r(ight)?)$')
    {
        Write-Host "Invalid -Focus '$Focus'. Expected l(eft) or r(ight)." -ForegroundColor Red
        return ___return
    }

    $split = Initialize-GoSplitState
    $D = -not $A

    $SetLastDir = {
        param($p)
        if ($global:project)
        {
            if ($null -eq $global:project.LastDirectory)
            { $global:project.Add('LastDirectory', $p) 
            } else
            { $global:project.LastDirectory = $p 
            }
        }
    }

    $RecordPaneHistory = {
        param($pane, [string]$prevPwd, [string]$newPwd)
        if (-not $pane.History.Count)
        { $pane.Index = 0; $pane.History[0] = $prevPwd 
        }
        $pane.Index += 1
        $pane.History[$pane.Index] = $newPwd
        @($pane.History.Keys) | Where-Object { $_ -gt $pane.Index } | ForEach-Object { $pane.History.Remove($_) }
        $pane.Last = $prevPwd
        $first = Get-ChildItem -LiteralPath $newPwd -Force -ErrorAction SilentlyContinue | Select-Object -First 1
        $pane.First = if ($first -and $first.PSProvider.Name -eq 'Registry')
        { $first.Name 
        } else
        { $first.FullName 
        }
    }

    $SetPanePath = {
        param([ValidateSet('Left','Right')]$Side, $RawPath)
        $pane = $split[$Side]
        $prev = if ($pane.Path)
        { $pane.Path 
        } else
        { "$PWD" 
        }
        $resolved = $null
        $pushed = $false
        try
        {
            Push-Location -LiteralPath $prev -ErrorAction Stop
            $pushed = $true
            $resolved = Get-Path $RawPath
            if (-not $resolved)
            { $resolved = (Resolve-Path -LiteralPath $RawPath -ErrorAction Stop).Path 
            }
            if (-not (Test-Path -LiteralPath $resolved -PathType Container))
            { $resolved = $null 
            }
        } catch
        { $resolved = $null 
        } finally
        { if ($pushed)
            { Pop-Location 
            } 
        }

        if (-not $resolved)
        {
            $hits = @($global:shortcuts | Where-Object {
                    $_ -match (__stringify_regex $RawPath) -and (Test-Path -LiteralPath $_ -PathType Container)
                })
            if ($hits.Count -eq 1)
            { $resolved = $hits[0] 
            } elseif ($hits.Count -gt 1)
            { $resolved = $hits[(__choose_item $hits $null -substringLeft)] 
            }
        }

        if (-not $resolved)
        {
            Write-Host "$Side pane: '$RawPath' is not a reachable directory" -ForegroundColor Red
            return $false
        }
        $pane.Path = $resolved
        & $RecordPaneHistory $pane $prev $resolved
        $split.Enabled = $true
        Sync-GoSplitLegacyVars
        return $true
    }

    if ($reset -or $ClearSplit)
    {
        if ($reset)
        { $global:history = $null; $global:history_index = $null 
        }
        $global:GoSplit = $null
        Sync-GoSplitLegacyVars
        $split = Initialize-GoSplitState
        ___debug "split cleared"
        if ($null -eq $in -and $null -eq $LeftSplit -and $null -eq $RightSplit)
        {
            ___end
            return
        }
    }

    $token = '^(\.\.|\.[<>^][.<>^0-9]*)$'
    if ("$LeftSplit" -match $token)
    {
        $in = $LeftSplit; $LeftSplit = $null; $Focus = 'l'
    } elseif ("$RightSplit" -match $token)
    {
        $in = $RightSplit; $RightSplit = $null; $Focus = 'r'
    }

    $splitChanged = $false
    if ($null -ne $LeftSplit)
    {
        if (-not (& $SetPanePath 'Left' $LeftSplit))
        { return ___return 
        }
        if (-not $split.Right.Path)
        { $split.Right.Path = "$PWD"; Sync-GoSplitLegacyVars 
        }
        $split.Active = 'Left'
        $splitChanged = $true
    }
    if ($null -ne $RightSplit)
    {
        if (-not (& $SetPanePath 'Right' $RightSplit))
        { return ___return 
        }
        if (-not $split.Left.Path)
        { $split.Left.Path = "$PWD"; Sync-GoSplitLegacyVars 
        }
        $split.Active = 'Right'
        $splitChanged = $true
    }

    if ($Swap -and $split.Enabled)
    {
        $split.Active = if ($split.Active -eq 'Right')
        { 'Left' 
        } else
        { 'Right' 
        }
        $splitChanged = $true
    } elseif ($Focus)
    {
        $split.Active = if ($Focus -match '^r')
        { 'Right' 
        } else
        { 'Left' 
        }
        $splitChanged = $true
    }

    if ($split.Enabled -and -not $_SplitInner)
    {
        $activePane = $split[$split.Active]
        $targetLoc  = if ($activePane.Path)
        { $activePane.Path 
        } else
        { "$PWD" 
        }
        if (-not $activePane.History.Count)
        { $activePane.History[0] = $targetLoc; $activePane.Index = 0 
        }
        $global:history = $activePane.History
        $global:history_index = $activePane.Index
        $global:last = $activePane.Last
        $global:first = $activePane.First

        $innerResult = $null
        if (($null -ne $in) -or ($null -ne $Until) -or $C)
        {
            try
            { Push-Location -LiteralPath $targetLoc -ErrorAction Stop 
            } catch
            { Write-Host "Pane directory is gone: $targetLoc" -ForegroundColor Red; return ___return 
            }
            try
            {
                $innerResult = Invoke-Go -in $in -C:$C -A:$A -tree:$tree -passthru:$passthru -Until $Until -_SplitInner
                $activePane.Path = "$PWD"
                $activePane.History = $global:history
                $activePane.Index = $global:history_index
                $activePane.Last = $global:last
                $activePane.First = $global:first
                Sync-GoSplitLegacyVars
            } finally
            {
                Pop-Location
            }
            Set-Location -LiteralPath $activePane.Path
        } elseif ($splitChanged)
        {
            Set-Location -LiteralPath $targetLoc
        }

        ___debug "split active=$($split.Active) left=$($split.Left.Path) right=$($split.Right.Path)"
        if ($passthru)
        { return ___return $innerResult 
        }

        $items = @(
            @(Get-ChildItem -LiteralPath $split.Left.Path -Force -ErrorAction SilentlyContinue | Where-Object { $A -or $_.PSIsContainer }),
            @(Get-ChildItem -LiteralPath $split.Right.Path -Force -ErrorAction SilentlyContinue | Where-Object { $A -or $_.PSIsContainer })
        )
        return ___return (Format-ChildItem $items -tree:$tree)
    }

    if ((Get-Module persist) -and (Invoke-Persist clearHostOnInvokeGo?))
    { Clear-Host 
    }

    if ($null -ne $Until)
    {
        $dirs = Get-ChildItem -Force -Recurse (Get-Location) -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer }
        $dirs = $dirs | Where-Object { $_.FullName -notmatch '[\\/](bin|obj)([\\/]|$)' }
        $res = @($dirs | Where-Object { $_.Name -eq $Until })
        if (-not $res.Count)
        { $res = @($dirs | Where-Object { $_.Name -match $Until }) 
        }
        if (-not $res.Count)
        { Write-Host "Directory matching $Until not found" -ForegroundColor Yellow; return ___return 
        }
        if ($res.Count -gt 1)
        {
            Write-Host "Multiple matches for $Until" -ForegroundColor Yellow
            Format-ChildItem $res -tree:$tree | Out-Host
            $pick = Read-Host 'Input index of desired directory'
            if ($pick -notmatch '^(\d+|f)([a-z]+)?$')
            {
                Write-Host "Invalid index: $pick" -ForegroundColor Red
                return ___return
            }
            $idx = if ($Matches[1] -eq 'f')
            { 0 
            } else
            { [int]$Matches[1] 
            }
            $sub = $Matches[2]
            $target = $res[$idx]
            if ($target -and $sub)
            {
                $children = @(Get-ChildItem -LiteralPath $target.FullName -Force)
                $target = $children[[int](n_convert_index $sub)]
            }
            if (-not $target.PSIsContainer)
            {
                Write-Host "No directory at: $pick" -ForegroundColor Red
                return ___return
            }
            $res = @($target)
        }
        $dest = $res[0].FullName; ___debug " -> $dest"
        Invoke-Go $dest -A:$A -C:$C -tree:$tree -_SplitInner:$_SplitInner
        return ___return $(if ($passthru)
            { $dest 
            })
    }

    if ($null -eq $in)
    { $in = "$(Get-Location)" 
    }
    $navigating = $false

    if ($in -match '\.<|\.>|\.\^')
    {
        $tok = if ($in -match '\.<')
        { '<' 
        } elseif ($in -match '\.>')
        { '>' 
        } else
        { '^' 
        }
        $num = if ($in -match '[0-9]+')
        { [int]($(__match $in '[1-9]([0-9]+)?' -Get) -replace '^$', '1') 
        } else
        { ([regex]::Matches($in, [regex]::Escape($tok))).Count 
        }
        if ($tok -eq '^')
        {
            $in = "$PWD"
            for ($i = 0; $i -lt $num; $i++)
            { $in = Split-Path $in 
            }
        } elseif ($global:history -is [hashtable] -and $global:history.Count)
        {
            $dir = if ($tok -eq '<')
            { -1 
            } else
            { 1 
            }
            $maxIdx = $global:history.Count - 1
            $global:history_index = [Math]::Clamp([int]($global:history_index + $dir * $num), 0, $maxIdx)
            $in = $global:history[$global:history_index]
            $navigating = $true
        } else
        {
            Write-Host "No history yet" -ForegroundColor Yellow
            return ___return
        }
    }

    ___debug "GO => $in | Create Missing Path? $C | Show All Item Types? $A"

    if ($in -eq '..')
    {
        $up = Split-Path "$PWD"
        $in = if ($up)
        { $up 
        } else
        { "$PWD" 
        }
    } elseif ($null -ne $global:QueryResult -and -not [IO.Path]::IsPathRooted("$in"))
    {
        ___debug 'Parsing Query Results'
        if ($in -match '^([0-9]+|f)([a-zA-Z]+)?$')
        {
            $subIdx = $null; $idx = if ($in -eq 'f')
            { 0 
            } else
            { [int](__match $in '[0-9]+' -Get) 
            }
            if ($in -match '[a-zA-Z]+' -and $in -ne 'f')
            { $subIdx = [int](n_convert_index (__match $in '[a-zA-Z]+' -Get)) 
            }
            if ($global:QueryResult.Length -le $idx)
            { Write-Host "Out of index for QueryResults: $idx out of $($global:QueryResult.Length)" -ForegroundColor Red; return ___return 
            }
            $target = $global:QueryResult[$idx]
            $dest = if ($null -ne $subIdx)
            { (Get-ChildItem -LiteralPath $target.FullName -Force -ErrorAction SilentlyContinue)[$subIdx].FullName 
            } else
            { $target.FullName 
            }
            ___debug " -> $dest"; Invoke-Go $dest -C:$C -A:$A -tree:$tree -_SplitInner:$_SplitInner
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
            $in = $arr[[int](Read-Host 'Pick index of desired path')].FullName
        }
    }

    $resolvedPath = try
    { Get-Path $in 
    } catch
    { $null 
    }
    $exists = $resolvedPath -and (Test-Path -LiteralPath $resolvedPath)

    if (-not $exists -and $C)
    {
        try
        {
            $resolvedPath = (New-Item -Path $in -ItemType Directory -Force -ErrorAction Stop).FullName
            $exists = $true
        } catch
        { Write-Error $_; return ___return 
        }
    }

    if ($exists)
    {
        $in = $resolvedPath; & $SetLastDir $in; $global:last = "$PWD"
        if ($null -eq $global:history)
        { $global:history_index = 0; $global:history = @{ 0 = $global:last } 
        }
        Set-Location -LiteralPath "$in"
        if (-not $navigating)
        {
            $global:history_index += 1
            $global:history[$global:history_index] = "$PWD"
            @($global:history.Keys) | Where-Object { $_ -gt $global:history_index } | ForEach-Object { $global:history.Remove($_) }
        }
        $first = Get-ChildItem -LiteralPath "$PWD" -Force -ErrorAction SilentlyContinue | Select-Object -First 1
        $global:first = if ($first -and $first.PSProvider.Name -eq 'Registry')
        { $first.Name 
        } else
        { $first.FullName 
        }
        if (-not $_SplitInner)
        { Show-Directories -D:$D -tree:$tree 
        }
        if ($passthru)
        { return ___return "$PWD" 
        }
    } else
    {
        ___debug ("Shortcuts:`n" + (($global:shortcuts | ForEach-Object { "  $_" }) -join "`n"))
        $arr = @()
        foreach ($s in $global:shortcuts)
        {
            if (-not (Test-Path -LiteralPath "$s"))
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
            $null = Invoke-Go $dest -C:$C -A:$A -tree:$tree -passthru -_SplitInner:$_SplitInner
            return ___return $(if ($passthru)
                { $dest 
                })
        }
        if ($in -match '^([0-9]+|f)?([a-zA-Z]+)?$' -and $in.Length -le 2)
        {
            $subIdx = $null; $idx = 0
            if ($in -match '[a-zA-Z]+' -and $in -ne 'f')
            {
                $letters = __match $in '[a-zA-Z]+' -Get
                if ($in -notmatch '[0-9]+|f')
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
                { [int](__match $in '[0-9]+' -Get) 
                }
            } elseif ($in -match '^[0-9]+$')
            { $idx = [int]$in 
            }
            $cin = @(Get-ChildItem -LiteralPath (Get-Location) -Force | Where-Object { $_.PSIsContainer })[$idx]
            if (-not $cin)
            { Write-Host "No directory at index $idx" -ForegroundColor Red; return ___return 
            }
            $path = Get-Path $(if ($cin.PSProvider.Name -eq 'Registry')
                { $cin.Name 
                } else
                { $cin.FullName 
                })
            $dest = if ($null -ne $subIdx)
            { (Get-ChildItem -LiteralPath $path -Force -ErrorAction SilentlyContinue)[$subIdx].FullName 
            } else
            { $path 
            }
            ___debug " -> $dest"; Invoke-Go $dest -C:$C -A:$A -tree:$tree -_SplitInner:$_SplitInner
            return ___return $(if ($passthru)
                { $dest 
                })
        }
        Write-Host "Path :  '$in'  : does not exist in this context" -ForegroundColor Red
    }
    ___end
}


. "$PSScriptRoot/nav.helpers.ps1"
