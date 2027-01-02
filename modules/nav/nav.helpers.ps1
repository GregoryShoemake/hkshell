function Get-Shortcuts ([switch]$Tree) 
{
    $items = @(foreach ($s in $global:shortcuts)
        {
            if($s)
            { Get-Item $s -Force -ErrorAction SilentlyContinue
            }
        })
    Format-ChildItem $items -Tree:$Tree
}

# Digits to letters (1=a ... 9=i, 0=z), or letters back to digits
function n_convert_index ($index)
{
    ___start n_convert_index
    ___debug "index:$index"
    $map = "zabcdefghi"    # position in the string is the digit
    $toLetters = "$index" -match "[0-9]+"
    $converted = -join $(foreach ($c in [char[]]"$index")
        {
            if($toLetters)
            {
                if("$c" -match "^[0-9]$")
                { $map[[int]"$c"]
                }
            } else
            {
                $n = $map.IndexOf([char]::ToLowerInvariant($c))
                if($n -ge 0)
                { $n
                }
            }
        })
    return ___return $converted
}

function n_write_virtual_row ($key, $type, $item, $name, [int]$columns, $nameLength, [bool]$noNewline, $typeColor = 'Cyan', $nameColor = 'Gray')
{
    Write-Host -NoNewline '│' -ForegroundColor DarkBlue
    Write-Host -NoNewline (__pad $key 7 ' ')
    Write-Host -NoNewline '│' -ForegroundColor DarkGray
    if($columns -lt 4)
    {
        Write-Host -NoNewline (__pad $type 9 ' ') -ForegroundColor $typeColor
        Write-Host -NoNewline '│' -ForegroundColor DarkGray
        if($columns -lt 2)
        {
            Write-Host -NoNewline (__pad "$($item.LastWriteTime) " 25 ' ')
            Write-Host -NoNewline '│' -ForegroundColor DarkGray
        }
    }
    Write-Host (__pad $name $nameLength ' ') -ForegroundColor $nameColor -NoNewline:$noNewline
}

function n_write_virtual_dirs ([int]$columns = 1, $nameLength)
{
    ___start n_write_virtual_dirs
    ___debug "init:columns:$columns"
    ___debug "init:nameLength:$nameLength"

    $tryItem = { param($p) try
        { Get-Item $p -Force -ErrorAction Stop 
        } catch
        { $null 
        } }
    $back    = if($global:history -and $global:history_index -gt 0)
    { & $tryItem $global:history[$global:history_index - 1] 
    }
    $forward = if($global:history)
    { & $tryItem $global:history[$global:history_index + 1] 
    }
    $current = & $tryItem "$PWD"
    $parent  = if($current -and $current.Parent)
    { & $tryItem $current.Parent.FullName 
    }
    ___debug "back:$back forward:$forward parent:$parent"

    $getAccess = { param($e) if(-not $e -or -not $e.FullName)
        { $false 
        } elseif($e.PSIsContainer)
        { Test-Access $e.FullName 
        } else
        { try
            { $fs=[IO.File]::Open($e.FullName,3,1,3); $fs.Close(); $true 
            } catch
            { $false 
            } 
        } }
    $getColor  = { param($e) $ok = & $getAccess $e; $h = [bool]($e.Attributes -band $global:hidden_or_system); if($ok -and -not $h)
        {'Gray'
        } elseif($ok)
        {'DarkGray'
        } elseif(-not $h)
        {'Red'
        } else
        {'DarkRed'
        } }

    $rows = @()
    if($back)
    { $rows += @{ Key='[.<ⁿ]'; Type='[back]';    Item=$back;    Name=$back.FullName; TypeColor='DarkCyan' } 
    }
    if($forward)
    { $rows += @{ Key='[.>ⁿ]'; Type='[forward]'; Item=$forward; Name=$forward.FullName; TypeColor='DarkCyan' } 
    }
    if($parent)
    { $rows += @{ Key='[.^ⁿ]'; Type='[parent]';  Item=$parent;  Name=$parent.Name; TypeColor='Cyan' } 
    }
    if($current)
    { $rows += @{ Key='[.]';   Type='[current]'; Item=$current; Name=$current.Name; TypeColor='Cyan' } 
    }

    for($i = 0; $i -lt $rows.Count; $i++)
    {
        $r = $rows[$i]
        $noNewline = (($i + 1) % $columns) -ne 0
        n_write_virtual_row $r.Key $r.Type $r.Item $r.Name $columns $nameLength $noNewline $r.TypeColor (& $getColor $r.Item)
    }

    $global:virtual_offset = $rows.Count
    ___end
}

Set-Alias -Name n_match -Value __match -Scope Global -Force
