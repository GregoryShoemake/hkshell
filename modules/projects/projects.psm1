$userDir = "~/.hkshell/projects"
if (-not (Test-Path -LiteralPath $userDir))
{
    $null = New-Item -Path $userDir -ItemType Directory -Force
}

$null = importhks nav

if ($null -eq $global:_projects_module_location)
{
    $global:_projects_module_location = if ($PSVersionTable.PSVersion.Major -ge 3)
    {
        $PSScriptRoot
    } else
    {
        Split-Path -Parent $MyInvocation.MyCommand.Definition
    }
}

$conf_path = Join-Path $userDir "projects.conf"
if (-not (Test-Path -LiteralPath $conf_path))
{
    $null = New-Item -Path $conf_path -ItemType File -Force
}
$confLines = @(Get-Content -LiteralPath $conf_path -ErrorAction SilentlyContinue)

$projectsRootRaw = ($confLines | Where-Object { $_ -match '^projects-root\s*=' } | Select-Object -First 1) -replace '^[^=]+=\s*', ''
$global:projectsPath = if ($projectsRootRaw)
{ Get-Path $projectsRootRaw 
} else
{ Join-Path $userDir "projects" 
}

$global:originalPath = $ENV:PATH

$editorRaw = ($confLines | Where-Object { $_ -match '^default-editor\s*=' } | Select-Object -First 1) -replace '^[^=]+=\s*', ''
$global:editor = if ($editorRaw)
{ $editorRaw.Trim() 
} else
{ 'nvim' 
}

function Read-ProjectConfig ([string]$Path)
{
    $raw = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop
    $data = Invoke-Expression $raw
    if ($data -is [hashtable])
    { return $data 
    }
    $ht = @{}
    foreach ($p in $data.PSObject.Properties)
    { $ht[$p.Name] = $p.Value 
    }
    return $ht
}

function Write-ProjectConfig ([string]$Path, [hashtable]$Config)
{
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('@{')
    foreach ($k in ($Config.Keys | Sort-Object))
    {
        $val = $Config[$k]
        if ($null -eq $val)
        {
            $lines.Add("    $k = `$null")
        } elseif ($val -is [bool])
        {
            $lines.Add("    $k = `$$val")
        } elseif ($val -is [System.Array])
        {
            $escapedItems = ($val | ForEach-Object { "'" + (([string]$_) -replace "'", "''") + "'" }) -join ', '
            $lines.Add("    $k = @($escapedItems)")
        } else
        {
            $escaped = ([string]$val) -replace "'", "''"
            $lines.Add("    $k = '$escaped'")
        }
    }
    $lines.Add('}')
    Set-Content -LiteralPath $Path -Value ($lines -join [Environment]::NewLine) -Force
}

function New-Project ([string]$name)
{
    ___start New-Project

    if ($null -ne $global:project)
    {
        Write-Host "$($global:project.Name) is currently active. Run Exit-Project (eprj) to start a new project" -ForegroundColor Yellow
        return ___return
    }

    ___debug "name:$name pwd:$PWD"
    if ([string]::IsNullOrWhiteSpace($name))
    {
        $name = Read-Host "Project Name"
    }
    if ([string]::IsNullOrWhiteSpace($name))
    {
        Write-Warning "Project name cannot be empty."
        return ___return
    }

    $projDir = Join-Path $global:projectsPath $name
    $null = New-Item -Path $projDir -ItemType Directory -Force
    Set-Location -LiteralPath $projDir

    $cfgPath = Join-Path $projDir "project.cfg"
    $cfg = @{
        Name          = $name
        Path          = $projDir
        Description   = 'a new project'
        LastDirectory = $projDir
        LastFile      = $cfgPath
        RunLoop       = 'True'
    }
    Write-ProjectConfig -Path $cfgPath -Config $cfg
    ___debug (Get-Content -LiteralPath $cfgPath -Raw)

    $templatePs1 = Join-Path $global:_projects_module_location "project.ps1"
    if (Test-Path -LiteralPath $templatePs1)
    {
        Copy-Item -LiteralPath $templatePs1 -Destination $projDir -Force
    }

    if (Invoke-Git -Path $projDir -Action Initialize)
    {
        if (__choice "Start project now?")
        {
            Start-Project $name
        }
    }
    ___end
}

function Get-Project ($get = "all")
{
    ___start Get-Project
    ___debug "get:$get"
    if ($null -ne $global:project)
    {
        switch -Regex ($get.ToLowerInvariant())
        {
            '^all$'
            { return ___return $global:project 
            }
            '^desc'
            { return ___return $global:project.Description 
            }
            default
            { return ___return $global:project[$get] 
            }
        }
    }
    $null = importhks nav
    n_dir @(Get-ChildItem -LiteralPath $global:projectsPath -Depth 1 -Force -ErrorAction SilentlyContinue)
    ___end
}
New-Alias -name gprj -value Get-Project -Scope Global -Force

function Set-TabColor  
{
    param(
        [Parameter(Position = 0)]
        [string]$Color,

        [Parameter(Position = 1)]
        [string]$Title
    )

    ___start Set-TabColor
    ___debug "Color:$Color Title:$Title"

    $Palette = [ordered]@{
        "Obsidian"        = "0f172a"; "Charcoal"        = "18181b"; "Catppuccin Base" = "1e1e2e"
        "Dracula Dark"    = "282a36"; "Nord Polar"      = "2e3440"; "Slate Gray"      = "475569"
        "Blood Red"       = "991b1b"; "Crimson"         = "dc2626"; "Coral Red"       = "f43f5e"
        "Hot Pink"        = "db2777"; "Neon Pink"       = "ec4899"; "Rosewater"       = "f5e0dc"
        "Burnt Orange"    = "c2410c"; "Tangerine"       = "f97316"; "Peach"           = "fab387"
        "Amber Gold"      = "f59e0b"; "Sunflower"       = "eab308"; "Soft Yellow"     = "f9e2af"
        "Forest Green"    = "15803d"; "Emerald"         = "10b981"; "Lime Green"      = "84cc16"
        "Pastel Mint"     = "a6e3a1"; "Deep Teal"       = "0f766e"; "Cyan"            = "06b6d4"
        "Midnight Blue"   = "1e3a8a"; "Cobalt Blue"     = "1d4ed8"; "Ocean Blue"      = "2563eb"
        "Dodger Blue"     = "3b82f6"; "Sky Blue"        = "0ea5e9"; "Pastel Sky"      = "89dceb"
        "Deep Indigo"     = "3730a3"; "Indigo"          = "4f46e5"; "Royal Purple"    = "7c3aed"
        "Vivid Violet"    = "9333ea"; "Orchid"          = "c084fc"; "Lavender"        = "b4befe"
    }

    function Convert-HexToRgb([string]$Hex)
    {
        $Clean = $Hex.TrimStart('#')
        if ($Clean -notmatch '^[0-9a-fA-F]{6}$')
        { return $null 
        }
        return @{
            RHex = $Clean.Substring(0, 2); GHex = $Clean.Substring(2, 2); BHex = $Clean.Substring(4, 2)
            R    = [Convert]::ToInt32($Clean.Substring(0, 2), 16)
            G    = [Convert]::ToInt32($Clean.Substring(2, 2), 16)
            B    = [Convert]::ToInt32($Clean.Substring(4, 2), 16)
        }
    }

    $SelectedHex = $null
    $ResetToDefault = $false

    if (-not [string]::IsNullOrWhiteSpace($Color))
    {
        switch ($Color.ToLowerInvariant())
        {
            { $_ -in @('default', 'reset') }
            { $ResetToDefault = $true 
            }
            'random'
            { $SelectedHex = $Palette[($Palette.Keys | Get-Random)] 
            }
            default
            {
                if ($Palette.Contains($Color))
                {
                    $SelectedHex = $Palette[$Color]
                } elseif ($Color -match '^#?([0-9a-fA-F]{6}|[0-9a-fA-F]{3})$')
                {
                    $Hex = $Matches[1]
                    if ($Hex.Length -eq 3)
                    {
                        $Hex = "$($Hex[0])$($Hex[0])$($Hex[1])$($Hex[1])$($Hex[2])$($Hex[2])"
                    }
                    $SelectedHex = $Hex
                } else
                {
                    $SelectedHex = $Color.TrimStart('#')
                }
            }
        }
    } else
    {
        $Keys = @($Palette.Keys)
        $RandomIndex = $Keys.Count
        $DefaultIndex = $Keys.Count + 1
        $Items = [System.Collections.Generic.List[hashtable]]::new()

        for ($i = 0; $i -lt $Keys.Count; $i++)
        {
            $Name = $Keys[$i]
            $Rgb = Convert-HexToRgb $Palette[$Name]
            $Plain = "[{0,2}] ■ {1}" -f $i, $Name
            $Ansi = "[{0,2}] `e[38;2;$($Rgb.R);$($Rgb.G);$($Rgb.B)m■ {1}`e[0m" -f $i, $Name
            $Items.Add(@{ Plain = $Plain; Ansi = $Ansi })
        }
        $Items.Add(@{ Plain = "[{0,2}] 🎲 Random" -f $RandomIndex; Ansi = "[{0,2}] `e[35m🎲 Random`e[0m" -f $RandomIndex })
        $Items.Add(@{ Plain = "[{0,2}] ↺  Default (Reset)" -f $DefaultIndex; Ansi = "[{0,2}] `e[90m↺  Default (Reset)`e[0m" -f $DefaultIndex })

        $Cols = 3; $ColWidth = 26
        $Rows = [Math]::Ceiling($Items.Count / $Cols)
        Write-Host "`nSelect a tab color:" -ForegroundColor Cyan
        for ($r = 0; $r -lt $Rows; $r++)
        {
            $Line = "  "
            for ($c = 0; $c -lt $Cols; $c++)
            {
                $Idx = ($c * $Rows) + $r
                if ($Idx -lt $Items.Count)
                {
                    $Item = $Items[$Idx]
                    $Line += $Item.Ansi + (" " * [Math]::Max(1, ($ColWidth - $Item.Plain.Length)))
                }
            }
            Write-Host $Line
        }

        $Choice = Read-Host "`nEnter index"
        if ($Choice -match '^\d+$')
        {
            $Idx = [int]$Choice
            if ($Idx -ge 0 -and $Idx -lt $Keys.Count)
            { $SelectedHex = $Palette[$Keys[$Idx]] 
            } elseif ($Idx -eq $RandomIndex)
            { $SelectedHex = $Palette[($Keys | Get-Random)] 
            } elseif ($Idx -eq $DefaultIndex)
            { $ResetToDefault = $true 
            }
        }
        if (-not $SelectedHex -and -not $ResetToDefault)
        {
            Write-Warning "Invalid selection."
            ___end
            return
        }
    }

    if ($ResetToDefault)
    {
        if ($null -ne $global:project)
        { $global:project['TabColor'] = $null 
        }
        Write-Host "`e]104;264`a" -NoNewline
    } else
    {
        $FinalRgb = Convert-HexToRgb $SelectedHex
        if (-not $FinalRgb)
        {
            Write-Warning "Invalid hex color '$SelectedHex'. Use a 6-digit hex code like #1e1e2e."
            ___end
            return
        }
        if ($null -ne $global:project)
        { $global:project['TabColor'] = $SelectedHex 
        }
        Write-Host "`e]4;264;rgb:$($FinalRgb.RHex)/$($FinalRgb.GHex)/$($FinalRgb.BHex)`a" -NoNewline
    }

    if (-not [string]::IsNullOrWhiteSpace($Title))
    {
        $Host.UI.RawUI.WindowTitle = $Title
    }
    ___end
} 
New-Alias -Name stc -Value Set-TabColor -Scope Global -Force -ErrorAction SilentlyContinue

function Start-Project ([string]$name)
{
    ___start Start-Project
    $name = $name -replace '\\', '/'
    ___debug "name:$name"

    if ([string]::IsNullOrWhiteSpace($name))
    {
        $projects = @(Get-ChildItem -LiteralPath $global:projectsPath -ErrorAction SilentlyContinue)
        $pick = __choose_item $projects
        if ($null -eq $pick -or $pick -lt 0 -or $pick -ge $projects.Count)
        { return ___return $pick
        }
        $name = $projects[$pick].Name
    }

    if ($name -eq "last")
    {
        $null = importhks persist
        return ___return (Start-Project (persist project))
    }

    Invoke-Persist -> user
    $subName = $null
    $baseName = $name
    if ($name -match '/')
    {
        $split = $name -split '/', 2
        $baseName = $split[0]
        $subName = $split[1]
        ___debug "baseName:$baseName subName:$subName"
    }

    $projDir = Join-Path $global:projectsPath $baseName
    if (-not (Test-Path -LiteralPath $projDir))
    {
        ___debug "Project $baseName not found"
        if (__choice "Project $baseName not found, create project in $($global:projectsPath)?")
        {
            New-Project $baseName
        } else
        {
            Write-Host "Project $baseName does not exist" -ForegroundColor Yellow
        }
        return ___return
    }

    $targetDir = if ($subName)
    { Join-Path $projDir $subName 
    } else
    { $projDir 
    }
    $cfgPath = Join-Path $targetDir "project.cfg"
    if (-not (Test-Path -LiteralPath $cfgPath))
    {
        $cfgPath = Join-Path $projDir "project.cfg"
    }
    if (-not (Test-Path -LiteralPath $cfgPath))
    {
        return ___return (New-Project $name)
    }

    $null = importhks nav
    $null = importhks query
    $null = importhks persist

    $global:project = Read-ProjectConfig -Path $cfgPath
    $global:project['LastUpdated'] = "$(Get-Date)"
    Invoke-PushWrapper Invoke-Persist default>_project:$name

    $pathDelim = if (__isWindows)
    { ';' 
    } else
    { ':' 
    }
    $ENV:PATH = "$($ENV:PATH)$pathDelim$targetDir"

    $startDir = if ($global:project['LastDirectory'] -and (Test-Path -LiteralPath $global:project['LastDirectory']))
    {
        $global:project['LastDirectory']
    } else
    {
        $global:project['Path']
    }

    try
    {
        Invoke-Go $startDir -ErrorAction Stop
    } catch
    {
        Write-Host "!!Failed to enter project directory`n`n$_`n" -ForegroundColor Red -BackgroundColor DarkGray
        return ___return
    }

    if (-not $subName -and $global:project['LastFile'] -and (__choice "Open last file [$($global:project['LastFile'])]"))
    {
        Start-Edit $global:project['LastFile']
    }

    $prjpth = ([string]$global:project['Path']) -replace '\\', '/'
    $loopScript = Join-Path $prjpth "project.ps1"
    if ((Test-Path -LiteralPath $loopScript) -and ($global:project['RunLoop'] -eq 'True'))
    {
        ___debug "running project loop script"
        $script:projectLoop = Start-Process pwsh -WindowStyle Hidden -ArgumentList "-noprofile -file `"$loopScript`"" -PassThru
    }

    $shortcutConf = Get-Path (Join-Path $global:project['Path'] "shortcuts.conf")
    if ($shortcutConf)
    { Import-Shortcuts -confPath $shortcutConf 
    }

    $Host.UI.RawUI.WindowTitle = "$($global:project['Name'])"
    if ($global:project['TabColor'])
    {
        Set-TabColor -Color $global:project['TabColor']
    }
    ___end
}
New-Alias -name sprj -value Start-Project -Scope Global -Force

function Format-ProjectConfigurationString
{
    ___start Format-ProjectConfigurationString
    if ($null -eq $global:project)
    { return ___return '@{ }' 
    }
    $pairs = foreach ($k in ($global:project.Keys | Sort-Object))
    {
        $val = ([string]$global:project[$k]) -replace "'", "''"
        " $k='$val'"
    }
    return ___return ('@{' + ($pairs -join ';') + ' }')
}

function Invoke-PushProjectConfiguration
{
    ___start Invoke-PushProjectConfiguration
    if ($null -eq $global:project)
    { return ___return 
    }
    $name = $global:project['Name']
    ___debug "name:$name"
    $global:project['LastUpdated'] = "$(Get-Date)"
    $cfgPath = Join-Path (Join-Path $global:projectsPath $name) "project.cfg"
    if (Test-Path -LiteralPath $cfgPath)
    {
        Write-ProjectConfig -Path $cfgPath -Config $global:project
    }
    ___end
}
New-Alias -Name prjcfg -Value Invoke-PushProjectConfiguration -Scope Global -Force -ErrorAction SilentlyContinue

function Exit-Project
{
    ___start Exit-Project
    $null = importhks nav
    if ($null -eq $global:project)
    {
        Write-Host "`nNo project is currently loaded`n" -ForegroundColor Yellow
        return ___return
    }

    Use-Scope Instance Invoke-Persist [boolean] EndProject = True
    Set-Location -LiteralPath (Get-Path $global:project['Path'])
    $global:project['GitExitAction'] = __default $global:project['GitExitAction'] "prompt"
    ___debug "GitExitAction:$($global:project['GitExitAction'])"
    Invoke-PushProjectConfiguration
    git diff

    switch -Regex ($global:project['GitExitAction'].ToLowerInvariant())
    {
        '^(prompt|ask|request)$'
        { if (__choice "Add, Commit, and Push changes to Master?")
            { Invoke-Git -Action Save 
            } 
        }
        '^add$'
        { Invoke-Git -Action Add 
        }
        '^commit$'
        { Invoke-Git -Action Commit 
        }
        '^push$'
        { Invoke-Git -Action Push 
        }
        '^savedefault$'
        { Invoke-Git -Action Save -DefaultMessage 
        }
        '^save$'
        { Invoke-Git -Action Save 
        }
    }

    $Host.UI.RawUI.WindowTitle = ""
    Set-TabColor -Color default
    $global:project = $null
    $ENV:PATH = $global:originalPath
    Import-Shortcuts
    ___end
}
New-Alias -name eprj -value Exit-Project -Scope Global -Force

function Invoke-Git ([string]$path, [string]$action = "status", [switch]$defaultMessage)
{
    ___start Invoke-Git
    ___debug "path:$path action:$action defaultMessage:$defaultMessage"

    $resolvedPath = if ([string]::IsNullOrWhiteSpace($path))
    {
        __default (Get-Path $global:project['Path']) "$PWD"
    } else
    {
        Get-Path $path
    }

    if (-not $resolvedPath -or -not (Test-Path -LiteralPath $resolvedPath))
    {
        Write-Host "!_Path does not exist: $resolvedPath_____!`n" -ForegroundColor Red
        return ___return
    }

    $findGitRoot = {
        param([string]$start)
        $cur = $start
        while ($cur -and -not (Test-Path -LiteralPath (Join-Path $cur '.git')))
        {
            $parent = Split-Path -Parent $cur
            if (-not $parent -or $parent -eq $cur)
            { return $null 
            }
            $cur = $parent
        }
        if ($cur -and (Test-Path -LiteralPath (Join-Path $cur '.git')))
        { return $cur 
        }
        return $null
    }

    switch ($action.ToLowerInvariant())
    {
        'exists'
        { return ___return ([bool](& $findGitRoot $resolvedPath)) 
        }
        'notexists'
        { return ___return (-not (& $findGitRoot $resolvedPath)) 
        }
        'remote-test'
        {
            $root = & $findGitRoot $resolvedPath
            if (-not $root)
            { return ___return $false 
            }
            Push-Location -LiteralPath $root
            try
            {
                $remotes = @(git remote 2>$null)
                return ___return ($remotes.Count -gt 0)
            } finally
            { Pop-Location 
            }
        }
        'remote'
        { return ___return (Invoke-Git -Path $resolvedPath -Action REMOTE-TEST) 
        }
        'notremote'
        { return ___return (-not (Invoke-Git -Path $resolvedPath -Action REMOTE-TEST)) 
        }
        'initialize'
        {
            if (& $findGitRoot $resolvedPath)
            {
                Write-Host "Existing git repository already exists!" -ForegroundColor Red
                return ___return $false
            }
            Push-Location -LiteralPath $resolvedPath
            try
            {
                git init
                git config --global --add safe.directory ./
                git add .
                git commit -a -m "Initial Commit $(Get-Date)"
                if (__choice "Push to a remote repository?")
                {
                    $url = Read-Host "Input URL to remote repository"
                    if (-not [string]::IsNullOrWhiteSpace($url))
                    {
                        git remote add origin $url
                        git push -u origin master
                    }
                }
                return ___return $true
            } finally
            { Pop-Location 
            }
        }
        'save'
        {
            $root = & $findGitRoot $resolvedPath
            if (-not $root)
            { Write-Host "Git repository at $resolvedPath doesn't exist!" -ForegroundColor Red; return ___return 
            }
            Push-Location -LiteralPath $root
            try
            {
                $msg = if ($defaultMessage)
                { "$(Get-Date) - save" 
                } else
                { __default (Read-Host 'Input message') "$(Get-Date) - save" 
                }
                git add -A
                git commit -m $msg
                if (Invoke-Git -Path $root -Action Remote)
                {
                    if ($defaultMessage)
                    { $null = git push 
                    } else
                    { git push 
                    }
                }
            } finally
            { Pop-Location 
            }
        }
        'add'
        {
            $root = & $findGitRoot $resolvedPath
            if (-not $root)
            { Write-Host "Git repository at $resolvedPath doesn't exist!" -ForegroundColor Red; return ___return 
            }
            Push-Location -LiteralPath $root
            try
            { git add -A 
            } finally
            { Pop-Location 
            }
        }
        'commit'
        {
            $root = & $findGitRoot $resolvedPath
            if (-not $root)
            { Write-Host "Git repository at $resolvedPath doesn't exist!" -ForegroundColor Red; return ___return 
            }
            Push-Location -LiteralPath $root
            try
            {
                $msg = if ($defaultMessage)
                { "$(Get-Date) - commit" 
                } else
                { __default (Read-Host 'Input message') "$(Get-Date) - commit" 
                }
                git commit -m $msg
            } finally
            { Pop-Location 
            }
        }
        'push'
        {
            $root = & $findGitRoot $resolvedPath
            if (-not $root)
            { Write-Host "Git repository at $resolvedPath doesn't exist!" -ForegroundColor Red; return ___return 
            }
            if (-not (Invoke-Git -Path $root -Action Remote))
            { Write-Host "No remote repository configured!" -ForegroundColor Red; return ___return 
            }
            Push-Location -LiteralPath $root
            try
            { git push 
            } finally
            { Pop-Location 
            }
        }
        'pull'
        {
            $root = & $findGitRoot $resolvedPath
            if (-not $root)
            { Write-Host "Git repository at $resolvedPath doesn't exist!" -ForegroundColor Red; return ___return 
            }
            if (-not (Invoke-Git -Path $root -Action Remote))
            { Write-Host "No remote repository configured!" -ForegroundColor Red; return ___return 
            }
            Push-Location -LiteralPath $root
            try
            { git pull 
            } finally
            { Pop-Location 
            }
        }
        default
        {
            $root = & $findGitRoot $resolvedPath
            if ($root)
            { Push-Location -LiteralPath $root; try
                { git status 
                } finally
                { Pop-Location 
                } 
            } else
            { git status 
            }
        }
    }
    ___end
}
New-Alias -name igit -Value Invoke-Git -Scope Global -Force

function Get-NvimFiles($projectPath) 
{
    ___start Get-NvimFiles
    ___debug "projectPath:$projectPath"
    $key = (([string]$projectPath) -replace '\\', '/').TrimEnd('/').ToLowerInvariant() -replace '[^a-z0-9]', '_'
    $dataHome = if ($env:XDG_DATA_HOME)
    {
        $env:XDG_DATA_HOME
    } elseif ($IsLinux -or $IsMacOS)
    {
        Join-Path $HOME ".local/share"
    } else
    {
        [Environment]::GetFolderPath('LocalApplicationData')
    }
    $f = Join-Path $dataHome "nvim/lastfiles/$key.txt"
    if (-not (Test-Path -LiteralPath $f))
    {
        $f = Join-Path $dataHome "nvim-data\lastfiles\$key.txt"
    }
    ___debug "f:$f"
    if (Test-Path -LiteralPath $f)
    {
        return ___return (Get-Content -LiteralPath $f)
    }
    ___end
}

<#
.SYNOPSIS
Opens a file in $global:editor by path, search or last-edited record.

.DESCRIPTION
  Start-Edit <file>               Open a file
  Start-Edit a.txt,b.txt          Pick one from a list
  Start-Edit <name> -find         Search under the current directory
  Start-Edit -content <text>      Search file contents
  Start-Edit <name> -find -quick  Open the first match
  Start-Edit -last                Reopen the last file (project first, else global)
  Start-Edit <file> -leftSplit    Resolve from the left pane (or -rightSplit)

.PARAMETER item
File, path or array of choices.
.PARAMETER find
Search by name.
.PARAMETER content
Search by content.
.PARAMETER quick
Take the first search match.
.PARAMETER last
Reopen the last edited file.
.PARAMETER leftSplit
Work from the left pane.
.PARAMETER rightSplit
Work from the right pane.
.PARAMETER help
Show this manual.
.EXAMPLE
Start-Edit profile -find -quick
#>
function Start-Edit
{
    [CmdletBinding()]
    param (
        [Parameter(Position = 0)] $item,
        [switch]$find,
        [string]$content,
        [switch]$quick,
        [switch]$last,
        [switch]$leftSplit,
        [switch]$rightSplit,
        [switch]$help
    )

    ___start Start-Edit
    if ($help)
    { return ___return (Get-Help Start-Edit -Full) 
    }
    ___debug "item:$item find:$find content:$content quick:$quick last:$last"

    $pop = $false
    try
    {
        if ($item -is [array])
        {
            $i = __choose_item $item -prop $null
            $PSBoundParameters['item'] = $item[$i]
            Start-Edit @PSBoundParameters
            return ___return
        }

        $pane = if ($leftSplit)
        { $global:PWDLeftSplit 
        } elseif ($rightSplit)
        { $global:PWDRightSplit 
        }
        if ($pane)
        { Push-Location -LiteralPath $pane -ErrorAction Stop; $pop = $true 
        }

        if ($last)
        {
            $target = if ($null -ne $global:project)
            { $global:project['LastFile'] 
            } else
            { $global:_last_edit_ 
            }
            ___debug "last:$target"
            if ($target -isnot [string] -or [string]::IsNullOrWhiteSpace($target) -or
                -not (Test-Path -LiteralPath $target -PathType Leaf))
            {
                Write-Host "No usable previous file: '$target'" -ForegroundColor Yellow
                return ___return
            }
            $item = Get-Item -LiteralPath $target -Force
            $find = $false
            $content = ''
        }

        $path = $null
        $hasContent = -not [string]::IsNullOrWhiteSpace($content)

        if ($find -or $hasContent)
        {
            $query = @{ path = (Get-Location).ProviderPath }
            if (-not [string]::IsNullOrWhiteSpace([string]$item))
            { $query.name = [string]$item 
            }
            if ($hasContent)
            { $query.content = $content 
            }

            $found = @(Invoke-Query @query | Where-Object { -not $_.PSIsContainer })
            if (-not $found.Count)
            {
                Write-Host "No files matched (name: '$item', content: '$content')." -ForegroundColor Yellow
                return ___return
            }
            $selected = if ($found.Count -eq 1 -or $quick)
            { $found[0] 
            } else
            { $found[(__choose_item $found -property FullName -substringLeft)] 
            }
            if ($null -eq $selected)
            { return ___return 
            }
            $path = Get-Path $selected -dos:($selected.FullName -match ' ')
        } elseif ($null -ne $item)
        {
            $full = if ($item -is [IO.FileSystemInfo])
            { $item.FullName 
            } else
            { [string]$item 
            }
            $path = Get-Path $item -dos:($full -match ' ')
        }

        if ([string]::IsNullOrWhiteSpace($path))
        {
            Write-Host "No target file specified." -ForegroundColor Yellow
            return ___return
        }

        $normalized = if ($path -notmatch '^([a-zA-Z]:[/\\]|[/\\])')
        {
            Join-Path (Get-Location).ProviderPath $path
        } else
        { $path 
        }

        if ($null -ne $global:project)
        { $global:project['LastFile'] = $normalized 
        } else
        { $global:_last_edit_ = $normalized 
        }

        ___debug "opening .$path. with .$($global:editor)."
        & $global:editor $path

        ___debug "editor closed; reading recent files"
        $projectPath = if ($null -ne $global:project)
        { $global:project['Path'] 
        }
        $files = @(Get-NvimFiles $projectPath |
                ForEach-Object { if ($_ -is [IO.FileSystemInfo])
                    { $_.FullName 
                    } else
                    { "$_" 
                    } } |
                Where-Object { $_ -and $_ -notmatch '^\w{2,}://' })

        if ($files.Count)
        {
            if ($null -ne $global:project)
            {
                $global:project['LastFile'] = $files[0]
                $global:project['RecentFiles'] = $files
            } else
            {
                $global:_last_edit_ = $files[0]
                $global:_recent_files = $files
            }
        }
        return ___return
    } catch
    {
        ___end
        throw
    } finally
    {
        if ($pop)
        { Pop-Location 
        }
    }
}
New-Alias -Name ed -Value Start-Edit -Scope Global -Force -ErrorAction SilentlyContinue
function edl
{ Start-Edit -last 
}
