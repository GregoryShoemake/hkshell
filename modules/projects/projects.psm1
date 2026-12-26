<#
Stop-Process: Cannot bind argument to parameter 'InputObject' because it is null.
Set-Location: Cannot find path 'K:\nand2tetris\projects\03\:\nand2tetris' because it does not exist.

#>

$userDir = "~/.hkshell/projects"
if(!(Test-Path $userDir))
{ mkdir $userDir 
}




$null = importhks nav
function pr_debug ($message, $messageColor, $meta)
{
    if (!$global:_debug_)
    { return 
    }
    if ($null -eq $messageColor)
    { $messageColor = "DarkYellow" 
    }
    Write-Host "    \\$message" -ForegroundColor $messageColor
    if ($null -ne $meta)
    {
        write-Host -NoNewline " $meta " -ForegroundColor Yellow
    }
}
function pr_debug_function ($function, $messageColor, $meta)
{
    if (!$global:_debug_)
    { return 
    }
    if ($null -eq $messageColor)
    { $messageColor = "Yellow" 
    }
    Write-Host ">_ $function" -ForegroundColor $messageColor
    if ($null -ne $meta)
    {
        write-Host -NoNewline " $meta " -ForegroundColor Yellow
    }
}
function pr_debug_return
{
    if (!$global:_debug_)
    { return 
    }
    Write-Host "#return# $($args -join " ")" -ForegroundColor Black -BackgroundColor DarkGray
    return
}

if ($null -eq $global:_projects_module_location )
{
    if ($PSVersionTable.PSVersion.Major -ge 3)
    {
        $global:_projects_module_location = $PSScriptRoot
    } else
    {
        $global:_projects_module_location = Split-Path -Parent $MyInvocation.MyCommand.Definition
    }
}
pr_debug "Populating module PROJECTS global path variable ->
    global:_projects_module_location=$global:_projects_module_location"
function __int_equal
{
    [CmdletBinding()]
    param (
        [Parameter()]
        [int]
        $int,
        # single int or array of ints to compare
        [Parameter()]
        $ints
    )
    if ($null -eq $ints)
    { return $false 
    }
    foreach ($i in $ints)
    {
        if ($int -eq $i)
        { return $true 
        }
    }
    return $false
}


$conf_path = "$userDir/projects.conf"
if(!(Test-Path $conf_path))
{ New-Item $conf_path -ItemType File -Force 
}
$global:projectsPath = (((Get-Content $conf_path ) | Select-String "projects-root") -split "=")[1]
$global:projectsPath = Get-Path $global:projectsPath
pr_debug "Populating user PROJECTS global projects path variable ->
    global:projectsPath=$global:projectsPath"
$global:originalPath = $ENV:PATH

$global:editor = (((Get-Content "$userDir/projects.conf") | Select-String "default-editor") -split "=")[1]
pr_debug "Populated user defined preferred editor ->
    global:editor=$global:editor"




function New-Project ([string]$name)
{
    pr_debug_function "New-Project"
    
    if($null -ne $global:project)
    {
        Write-Host "$($global:project.name) is currently active. Run Exit-Project (eprj) to start a new project" -ForegroundColor Yellow
        return
    }
    pr_debug "args:$args"
    $null = importhks nav
    pr_debug "pwd:$pwd"
    Set-Location $global:projectsPath
    pr_debug "pwd:$pwd"
    if($null -eq $name)
    { $name = Read-Host "Project Name" 
    }
    mkdir "$global:projectsPath/$name" 
    Set-Location "./$name"
    pr_debug "pwd:$pwd"
    Set-Content -Path $(New-Item "$global:projectsPath/$name/project.cfg" -ItemType File -Force).FullName -Value "@{ Name='$name'; Path='$global:projectsPath/$name'; Description='a new project'; LastDirectory='$global:projectsPath/$name'; LastFile='$global:projectsPath/$name/project.cfg'; RunLoop='True' }"
    if($global:_debug_)
    {Write-Host "$(Get-Content "$global:projectsPath/$name/project.cfg")"
    }
    Copy-Item "$global:_projects_module_location/project.ps1" "$global:projectsPath/$name"
    if(Invoke-Git -Path "$global:projectsPath/$name" -Action Initialize)
    { 
        if(__choice "Start project now?")
        {
            Start-Project $name
        }
    }
}

function Get-Project ($get = "all")
{
    if($null -ne $global:project)
    {
        switch ($get)
        {
            all
            { return $global:project 
            }
            { $_.tolower() -match "desc"}
            { return $global:project.description 
            }
            Default
            { return Invoke-Expression $('$global:project.' + $get) 
            }
        }
    }
    $null = importhks nav
    n_dir $(Get-ChildItem $projectsPath -depth 1 -force -ErrorAction SilentlyContinue)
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

    # 36 Curated Colors (Ordered so indices stay consistent)
    $Palette = [ordered]@{
        # Dark & Neutrals
        "Obsidian"        = "0f172a"
        "Charcoal"        = "18181b"
        "Catppuccin Base" = "1e1e2e"
        "Dracula Dark"    = "282a36"
        "Nord Polar"      = "2e3440"
        "Slate Gray"      = "475569"

        # Reds & Pinks
        "Blood Red"       = "991b1b"
        "Crimson"         = "dc2626"
        "Coral Red"       = "f43f5e"
        "Hot Pink"        = "db2777"
        "Neon Pink"       = "ec4899"
        "Rosewater"       = "f5e0dc"

        # Oranges & Yellows
        "Burnt Orange"    = "c2410c"
        "Tangerine"       = "f97316"
        "Peach"           = "fab387"
        "Amber Gold"      = "f59e0b"
        "Sunflower"       = "eab308"
        "Soft Yellow"     = "f9e2af"

        # Greens & Teals
        "Forest Green"    = "15803d"
        "Emerald"         = "10b981"
        "Lime Green"      = "84cc16"
        "Pastel Mint"     = "a6e3a1"
        "Deep Teal"       = "0f766e"
        "Cyan"            = "06b6d4"

        # Blues
        "Midnight Blue"   = "1e3a8a"
        "Cobalt Blue"     = "1d4ed8"
        "Ocean Blue"      = "2563eb"
        "Dodger Blue"     = "3b82f6"
        "Sky Blue"        = "0ea5e9"
        "Pastel Sky"      = "89dceb"

        # Purples
        "Deep Indigo"     = "3730a3"
        "Indigo"          = "4f46e5"
        "Royal Purple"    = "7c3aed"
        "Vivid Violet"    = "9333ea"
        "Orchid"          = "c084fc"
        "Lavender"        = "b4befe"
    }

    # Helper to convert a 6-digit hex string into R, G, B integers
    function Convert-HexToRgb([string]$Hex)
    {
        $Clean = $Hex.TrimStart('#')
        if ($Clean -notmatch '^[0-9a-fA-F]{6}$')
        {
            return $null 
        }
        return @{
            RHex = $Clean.Substring(0, 2)
            GHex = $Clean.Substring(2, 2)
            BHex = $Clean.Substring(4, 2)
            R    = [Convert]::ToInt32($Clean.Substring(0, 2), 16)
            G    = [Convert]::ToInt32($Clean.Substring(2, 2), 16)
            B    = [Convert]::ToInt32($Clean.Substring(4, 2), 16)
        }
    }

    $SelectedHex = $null
    $ResetToDefault = $false

    # 1. If -Color was passed directly
    if (-not [string]::IsNullOrWhiteSpace($Color))
    {
        if ($Color -in @("default", "reset"))
        {
            $ResetToDefault = $true
        } elseif ($Color -eq "random")
        {
            $RandomKey = ($Palette.Keys | Get-Random)
            $SelectedHex = $Palette[$RandomKey]
        } elseif ($Palette.Contains($Color))
        {
            $SelectedHex = $Palette[$Color]
        } elseif ($Color -match '^#?([0-9a-fA-F]{6}|[0-9a-fA-F]{3})$')
        {
            $Hex = $Matches[1]
            # Expand 3-digit shorthand (e.g. "f0a" -> "ff00aa") if needed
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
    # 2. If no -Color was passed, show the interactive 3-column indexed menu
    else
    {
        $Keys         = @($Palette.Keys)
        $RandomIndex  = $Keys.Count
        $DefaultIndex = $Keys.Count + 1

        $Items = [System.Collections.Generic.List[hashtable]]::new()

        for ($i = 0; $i -lt $Keys.Count; $i++)
        {
            $Name  = $Keys[$i]
            $Rgb   = Convert-HexToRgb $Palette[$Name]
            $Plain = "[{0,2}] ■ {1}" -f $i, $Name
            $Ansi  = "[{0,2}] `e[38;2;$($Rgb.R);$($Rgb.G);$($Rgb.B)m■ {1}`e[0m" -f $i, $Name
            $Items.Add(@{ Plain = $Plain; Ansi = $Ansi })
        }

        $Items.Add(@{
                Plain = "[{0,2}] 🎲 Random" -f $RandomIndex
                Ansi  = "[{0,2}] `e[35m🎲 Random`e[0m" -f $RandomIndex
            })
        $Items.Add(@{
                Plain = "[{0,2}] ↺  Default (Reset)" -f $DefaultIndex
                Ansi  = "[{0,2}] `e[90m↺  Default (Reset)`e[0m" -f $DefaultIndex
            })

        $Cols     = 3
        $ColWidth = 26
        $Rows     = [Math]::Ceiling($Items.Count / $Cols)

        Write-Host "`nSelect a tab color:" -ForegroundColor Cyan

        for ($r = 0; $r -lt $Rows; $r++)
        {
            $Line = "  "
            for ($c = 0; $c -lt $Cols; $c++)
            {
                $Idx = ($c * $Rows) + $r
                if ($Idx -lt $Items.Count)
                {
                    $Item    = $Items[$Idx]
                    $Padding = " " * [Math]::Max(1, ($ColWidth - $Item.Plain.Length))
                    $Line   += $Item.Ansi + $Padding
                }
            }
            Write-Host $Line
        }

        $Choice = Read-Host "`nEnter index"
        if ($Choice -match '^\d+$')
        {
            $Idx = [int]$Choice
            if ($Idx -ge 0 -and $Idx -lt $Keys.Count)
            {
                $SelectedHex = $Palette[$Keys[$Idx]]
            } elseif ($Idx -eq $RandomIndex)
            {
                $SelectedHex = $Palette[($Keys | Get-Random)]
            } elseif ($Idx -eq $DefaultIndex)
            {
                $ResetToDefault = $true
            }
        }

        if (-not $SelectedHex -and -not $ResetToDefault)
        {
            Write-Warning "Invalid selection."
            return
        }
    }

    # Apply either the Default reset or the chosen hex color
    if ($ResetToDefault)
    {
        if ($Project)
        {
            $Project.TabColor = $null
        }
        Write-Host "`e]104;264`a" -NoNewline
    } else
    {
        $FinalRgb = Convert-HexToRgb $SelectedHex
        if (-not $FinalRgb)
        {
            Write-Warning "Invalid hex color '$SelectedHex'. Use a 6-digit hex code like #1e1e2e."
            return
        }
        if ($Project)
        {
            $Project.TabColor = $SelectedHex
        }
        Write-Host "`e]4;264;rgb:$($FinalRgb.RHex)/$($FinalRgb.GHex)/$($FinalRgb.BHex)`a" -NoNewline
    }

    # Optional: Also update the tab title if provided
    if (-not [string]::IsNullOrWhiteSpace($Title))
    {
        $Host.UI.RawUI.WindowTitle = $Title
    }
}
New-Alias -Name stc -Value Set-TabColor -Scope Global -Force -ErrorAction SilentlyContinue

function Start-Project ($name)
{

    $name = $name -replace "\\","/"
    pr_debug_function "Start-Project"
    pr_debug "args:$args"
    pr_debug "name:$name"

    if($name -eq "")
    {
        $projects = Get-ChildItem $projectsPath
        $name = $projects[$(__choose_item $projects)].Name
    }

    Invoke-Persist -> user
    if($name -match "/")
    {
        pr_debug "Split project '/' requested"
        $split = $name -split "/"
        $name = $split[0]
        $subName = $split[1]
        pr_debug "name:$name | subname:$subName"
    }
    if($name -eq "last")
    {
        $null = importhks persist
        Start-Project $(persist project)
    }
    $found = $false
    $pathDelim = if(__isWindows)
    {";"
    } elseif(__isLinux)
    {":"
    }
    Get-ChildItem $projectsPath | Foreach-Object {
        pr_debug "Comparing $($_.name) -> $name"
        if ($_.name -eq $name)
        {
            pr_debug "Project $name found. Starting ~"
            $found = $true
            $null = $found  #Keep getting powershell lint errors saying I don't use it
            if($null -ne $subName)
            { $name = "$name/$subName" 
            }
            $null = importhks nav
            $null = importhks query
            $null = importhks persist
            $prj_cfg_path = "$global:projectsPath/$name/project.cfg"
            if(!(Test-Path $prj_cfg_path))
            { return New-Project $name 
            }
            $global:project = Invoke-Expression (Get-Content "$global:projectsPath/$name/project.cfg")
            $global:project.LastedUpdated = "$(Get-Date)"
            Invoke-PushWrapper Invoke-Persist default>_project:$name; 
            if($null -eq $subName)
            {
                $ENV:PATH += "$($pathDelim)$($_.fullname)"
                $startDir = if($null -ne $global:project.LastDirectory)
                {"$($global:project.LastDirectory)"
                } else
                {"$global:projectsPath/$name"
                }
                if(!(Test-Path $startDir))
                { $startDir = $global:project.Path 
                }
                Invoke-Go $startDir
                If(__choice "Open last file [$($global:project.LastFile)]")
                {
                    Invoke-Expression $("$global:editor" + ' $global:project.LastFile')
                }
            } else
            { 
                pr_debug "adding project directory to env:path"
                $ENV:PATH += "$($pathDelim)$($_.fullname)/$subname"
                $startDir = if($null -ne $global:project.LastDirectory)
                {"$($global:project.LastDirectory)"
                } else
                {"$global:projectsPath/$name"
                }
                ___debug "initial:startDir:$startDir"
                if(!(Test-Path $startDir))
                { $startDir = $global:project.Path 
                }
                ___debug "startDir:$startDir"
                try
                {
                    Invoke-Go $startDir -ErrorAction Stop
                } catch
                {
                    Write-Host "!!Failed to enter project directory`n`n$_`n" -ForegroundColor Red -BackgroundColor DarkGray
                    return
                }
            }
            $prjpth = $global:project.Path -replace "(?!^)\\\\","\" -replace "\\$","" -replace "\\","/"
            if((Test-Path $prjpth/project.ps1) -and ($Project.RunLoop -eq "True"))
            {
                pr_debug "running project loop script"
                $script:projectLoop = Start-Process pwsh -WindowStyle Hidden -ArgumentList "-noprofile -file $prjpth/project.ps1" -Passthru
            }
            Import-Shortcuts -confPath $(Get-Path "$($global:project.Path)/shortcuts.conf")
            return
        }
    }
    if($found)
    { 
        $Host.UI.RawUI.WindowTitle = "$($global:project.Name)"
        if($Project.TabColor)
        {
            Set-TabColor -Color $Project.TabColor
        }
        return 
    }
    pr_debug "Project $name not found"
    $prompt =  "Project $name not found, create project in $global:projectsPath?"
    if(__choice $prompt)
    {
        mkdir "$global:projectsPath/$name"
        Set-Content -Path $(New-Item "$global:projectsPath/$name/project.cfg" -ItemType File -Force).FullName -Value "@{ Name='$name'; Path='$global:projectsPath/$name'; Description='a new project'; LastDirectory='$global:projectsPath/$name'; LastFile='$global:projectsPath/$name/project.cfg' }"
        Copy-Item "$global:_projects_module_location/project.ps1" "$global:projectsPath/$name"
        if(__choice "Start project $name now?")
        {
            Start-Project $name
        }
    } else
    {
        Write-Host "Project $name does not exist" -ForegroundColor Yellow
    }
}
New-Alias -name sprj -value Start-Project -Scope Global -Force
function Format-ProjectConfigurationString
{
    $stringBuilder = @()
    foreach ($k in $global:project.keys)
    {
        $val = Invoke-Expression ('$global:project.' + $k)
        $stringBuilder += " $k='$val'"
    }
    return '@{' + ($stringBuilder -join ";") + ' }'
}
function Invoke-PushProjectConfiguration
{
    $name = $project.Name
    $global:project.LastedUpdated = "$(Get-Date)"
    Set-Content -Path $(Get-Item "$global:projectsPath/$name/project.cfg" -Force).FullName -Value "$(Format-ProjectConfigurationString)"
}
New-Alias -Name prjcfg -Value Invoke-PushProjectConfiguration -Scope Global -Force -ErrorAction SilentlyContinue
function Exit-Project
{
    $null = importhks nav
    if($null -eq $global:project)
    {
        Write-Host "
No project is currently loaded
" -ForegroundColor Yellow
        return
    }
    Use-Scope Instance Invoke-Persist [boolean] EndProject = True
    Set-Location $(Get-Path $global:project.Path)
    $global:project.GitExitAction = __default $global:project.GitExitAction "prompt"
    Invoke-PushProjectConfiguration
    git diff
    switch ($global:project.GitExitAction)
    {
        {$_.toLower() -match "^(prompt|ask|request)$" }
        { 
            if(__choice "Add, Commit, and Push changes to Master?")
            {
                Invoke-Git -Action Save
            }
        }
        { $_.toLower() -match "^add$" }
        { Invoke-Git -Action Add 
        }
        { $_.toLower() -match "^commit$" }
        { Invoke-Git -Action Commit 
        }
        { $_.toLower() -match "^push$" }
        { Invoke-Git -Action Push 
        }
        { $_.toLower() -match "^savedefault$" }
        { Invoke-Git -Action Save -DefaultMessage 
        }
        { $_.toLower() -match "^save$" }
        { Invoke-Git -Action Save 
        }
    }
    $Host.UI.RawUI.WindowTitle = ""
    Set-TabColor -Color default
    $global:project = $null
    $ENV:PATH = $global:originalPath
    Import-Shortcuts
}
New-Alias -name eprj -value Exit-Project -Scope Global -Force

function Invoke-Git ([string]$path,[string]$action = "status",[switch]$defaultMessage)
{
    ___start Invoke-Git
    ___debug "path:$path"
    ___debug "action:$action"
    ___debug "defaultMessage:$defaultMessage"
    if($path -eq "")
    {
        $path = __default $(Get-Path $global:project.Path) "$pwd"
    } else
    {
        $path = Get-Path $path
    }
    if(!(Test-Path $path))
    {
        Write-Host "!_Path does not exist: $path_____!`n`n$_`n" -ForegroundColor Red
        return ___return
    }
    switch ($action.ToLower())
    {
        {$_ -match "^exists$"}
        {
            $p_ = $path
            pr_debug "Testing: $p_"
            while(($p_ -ne "") -and (!(Test-Path "$p_/.git")))
            {
                pr_debug "Testing: $p_"
                $p_ = Split-Path $p_
            }
            return ___return $(Test-Path "$p_/.git")
        }
        {$_ -match "^notexists$"}
        {
            return ___return $(!$(Invoke-Git -Path $path -Action Exists))
        }
        {$_ -eq "REMOTE-TEST"}
        {
            $p_ = $path
            pr_debug "Testing: $p_"
            while(($p_ -ne "") -and (!(Test-Path "$p_/.git")))
            {
                pr_debug "Testing: $p_"
                $p_ = Split-Path $p_
            }
            $exists = Test-Path "$p_/.git"   
            if(!$exists)
            { return ___return $false 
            }
            $res = $(git ls-remote)
            return ___return $($res -notmatch "No remote configured")
        }
        {$_ -match "^remote$"}
        {
            return ___return $(!$(!$(Invoke-Git -Path $path -Action REMOTE-TEST)))
        }
        {$_ -match "^notremote$"}
        {
            return ___return $(!$(Invoke-Git -Path $path -Action REMOTE-TEST))
        }
        {$_ -match "^initialize$"}
        {
            pr_debug "initializing git"
            pr_debug "pwd:$pwd"
            pr_debug "path:$path"
            Push-Location $path
            if(Invoke-Git -Path $path -Action Exists)
            { 
                Write-Host "Existing git repository already exists!" -ForegroundColor Red; return ___return $false
            }
            pr_debug "Initializing Git"
            git init
            pr_debug "Adding $(Get-Location) to safe directories"
            git config --global --add safe.directory ./
            pr_debug "Adding all files in project directory"
            git add .
            pr_debug "Commiting"
            git commit -a -m "Initial Commit $(Get-Date)"
            If(__choice "Push to a remote repository?")
            {
                git remote add origin "$(Read-Host "Input URL to remote repository")"
                git push -u origin master
            }
            Pop-Location
            return ___return $true
        }
        {$_ -match "^save$"}
        { 
            Push-Location $path
            if(Invoke-Git -Path $path -Action NotExists)
            { 
                Write-Host "Git repository at $path doesn't exist!" -ForegroundColor Red; git status; return ___return 
            }
            $msg = if($defaultMessage)
            { "$(Get-Date) - $(git status)" 
            } else
            { $(__default "$(Read-Host 'Input message (Default: ${current date} ${git status})')" "$(Get-Date) - $(git status)") 
            }
            if($defaultMessage)
            {
                $null = git rm -rf --cached .
                $null = git add .
                $null = git commit -a -m $msg
            } else
            {
                git rm -rf --cached .
                git add .
                git commit -a -m $msg
            }
            If(Invoke-Git -Path $path -Action Remote)
            {
                if($defaultMessage)
                {
                    $null = git push
                } else
                {
                    git push
                }
            }
            Pop-Location
        }
        {$_ -match "^(add)$"}
        { 
            Push-Location $path
            if(Invoke-Git -Path $path -Action NotExists)
            { 
                Write-Host "Git repository at $path doesn't exist!" -ForegroundColor Red; git status; return ___return
            }
            git add .
            Pop-Location
        }
        {$_ -match "^(commit)$"}
        { 
            Push-Location $path
            if(Invoke-Git -Path $path -Action NotExists)
            { 
                Write-Host "Git repository at $path doesn't exist!" -ForegroundColor Red; git status; return ___return
            }
            $msg = if($defaultMessage)
            { "$(Get-Date) - $(git status)" 
            } else
            { $(__default "$(Read-Host 'Input message (Default: ${current date} ${git status})')" "$(Get-Date) - $(git status)") 
            }
            git commit -a -m $msg
            Pop-Location
        }
        {$_ -match "^(push)$"}
        { 
            Push-Location $path
            if(Invoke-Git -Path $path -Action NotExists)
            { 
                Write-Host "Git repository at $path doesn't exist!" -ForegroundColor Red; git status; return ___return
            }
            if(Invoke-Git -Path $path -Action NotRemote)
            { 
                Write-Host "Git repository at $path does not have a remote repository!" -ForegroundColor Red; git status; return ___return
            }
            git push
            Pop-Location
        }
        {$_ -match "^(pull)$"}
        { 
            Push-Location $path
            if(Invoke-Git -Path $path -Action NotExists)
            { 
                Write-Host "Git repository at $path doesn't exist!" -ForegroundColor Red; git status; return ___return
            }
            if(Invoke-Git -Path $path -Action NotRemote)
            { 
                Write-Host "Git repository at $path does not have a remote repository!" -ForegroundColor Red; git status; return ___return
            }
            git pull
            Pop-Location
        }
        Default
        { git status 
        }
    }
    ___end
}
New-Alias -name igit -Value Invoke-Git -Scope Global -Force

function Get-NvimFiles($projectPath)
{
    $key = ($projectPath -replace '\\','/').TrimEnd('/').ToLower() -replace '[^a-z0-9]','_'
    $f = Join-Path "$([Environment]::GetFolderPath('LocalApplicationData'))" "nvim-data\lastfiles\$key.txt"
    if (Test-Path $f)
    { Get-Content $f 
    }
}

<#
.SYNOPSIS
    Opens a file in the configured editor ($global:editor), with fast breadth-first name/content
    search, split-pane directory targeting, and recent-file tracking.

.DESCRIPTION
    Resolves a target file path—either directly from $item, by searching filenames or file contents
    via Invoke-Query (-find / -content), or by recalling the most recently edited file (-last)—and
    opens it in $global:editor. Automatically skips directories containing a '.not' file during
    search, prioritizes shallower files first (breadth-first), and updates project or global edit
    history using Neovim buffer/file history.

.PARAMETER item
    A file path, FileInfo object, or filename regex pattern (when -find or -content is used).

.PARAMETER find
    Searches for files matching $item as a filename regex pattern using Invoke-Query
    (horizontal/breadth-first), automatically skipping '.not' directories.

.PARAMETER content
    Searches file contents for a regex pattern using Invoke-Query's lazy line-by-line scanner.
    Implicitly enables search mode even if -find is omitted, and can be combined with $item to
    filter by both filename and content.

.PARAMETER quick
    When search matches multiple files, automatically selects the first (shallowest) match
    instead of prompting with __choose_item.

.PARAMETER last
    Reopens the last edited file from $global:project.LastFile (if a project is active) or
    $global:_last_edit_.

.PARAMETER leftSplit
    Temporarily switches to $global:PWDLeftSplit before resolving and opening the file.

.PARAMETER rightSplit
    Temporarily switches to $global:PWDRightSplit before resolving and opening the file.

.PARAMETER help
    Displays this detailed help documentation.

.EXAMPLE
    Start-Edit "config.json" -find -quick
    Finds the shallowest file matching "config.json" (ignoring .not folders) and opens it immediately.

.EXAMPLE
    Start-Edit -content "Invoke-FastQuery"
    Finds files containing "Invoke-FastQuery" (ignoring .not folders) and lets you pick one to edit.

.EXAMPLE
    Start-Edit "\.ps1$" -content "TODO" -quick
    Finds the shallowest .ps1 file containing "TODO" and opens it immediately.
#>
function Start-Edit
{
    [CmdletBinding()]
    param (
        [Parameter(Position = 0)]
        $item,

        [Parameter()]
        [switch]$find,

        [Parameter()]
        [string]$content,

        [Parameter()]
        [switch]$quick,

        [Parameter()]
        [switch]$last,

        [Parameter()]
        [switch]$leftSplit,

        [Parameter()]
        [switch]$rightSplit,

        [Parameter()]
        [switch]$help
    )

    if ($help)
    {
        Get-Help $MyInvocation.MyCommand.Name -Detailed
        return
    }

    ___start Start-Edit
    ___debug "item:$item"
    ___debug "find:$find"
    ___debug "content:$content"
    ___debug "quick:$quick"
    ___debug "last:$last"
    ___debug "initial:leftSplit:$leftSplit"
    ___debug "initial:rightSplit:$rightSplit"

    $pop = $false

    try
    {
        if ($leftSplit)
        {
            Push-Location $global:PWDLeftSplit
            $pop = $true
        } elseif ($rightSplit)
        {
            Push-Location $global:PWDRightSplit
            $pop = $true
        }

        # 1. Handle -last shortcut early before resolving paths
        if ($last)
        {
            $lastTarget = if ($null -ne $global:project)
            { $global:project.LastFile 
            } else
            { $global:_last_edit_ 
            }
            if ([string]::IsNullOrWhiteSpace($lastTarget))
            {
                Write-Host "No previous file recorded." -ForegroundColor Yellow
                return
            }
            return Start-Edit -item $lastTarget
        }

        # 2. Resolve target path using Invoke-Query (-find / -content) or direct input
        $path = $null
        $hasContentSearch = -not [string]::IsNullOrWhiteSpace($content)

        if ($find -or $hasContentSearch)
        {
            $queryParams = @{
                path = (Get-Location).ProviderPath
            }
            if ($null -ne $item -and -not [string]::IsNullOrWhiteSpace([string]$item))
            {
                $queryParams['name'] = [string]$item
            }
            if ($hasContentSearch)
            {
                $queryParams['content'] = $content
            }

            # Uses hquery (horizontal/breadth-first) via Invoke-Query, skipping .not folders
            $matchedFiles = @(Invoke-Query @queryParams | Where-Object { -not $_.PSIsContainer })

            if ($matchedFiles.Count -eq 0)
            {
                Write-Host "No files matched criteria (name: '$item', content: '$content')." -ForegroundColor Yellow
                return
            } elseif ($matchedFiles.Count -eq 1 -or $quick)
            {
                $selected = $matchedFiles[0]
            } else
            {
                $selected = $matchedFiles[$(__choose_item $matchedFiles -property FullName -substringLeft)]
            }

            if ($null -eq $selected)
            { return 
            }
            $path = Get-Path $selected -dos:($selected.FullName -match ' ')
        } elseif ($null -ne $item)
        {
            $rawFullName = if ($item -is [System.IO.FileSystemInfo])
            { $item.FullName 
            } else
            { [string]$item 
            }
            $path = Get-Path $item -dos:($rawFullName -match ' ')
        }

        ___debug "path(after find):$path"

        if ([string]::IsNullOrWhiteSpace($path))
        {
            Write-Host "No target file specified." -ForegroundColor Yellow
            return
        }

        # 3. Normalize path and record pre-edit state
        $normalizedPath = if ($path -notmatch '([a-zA-Z]:[/\\]|//.+?/|\\\\.+?\\|^[/\\])')
        {
            Join-Path -Path (Get-Location).ProviderPath -ChildPath $path
        } else
        {
            $path
        }

        if ($null -ne $global:project)
        {
            $global:project['LastFile'] = $normalizedPath
        } else
        {
            $global:_last_edit_ = $normalizedPath
        }

        # 4. Launch editor
        ___debug "opening .$path. with .$($global:editor)."
        Invoke-Expression "$global:editor $path"

        # 5. Sync post-edit history from Neovim
        $projectPath = if ($null -ne $global:project)
        { $global:project.Path 
        } else
        { $null 
        }
        $files = Get-NvimFiles $projectPath

        if ($files)
        {
            $fileList = @($files)
            $last_    = $fileList[0]

            if ($null -ne $global:project)
            {
                if ($last_ -ne $global:project.LastFile)
                {
                    $global:project.LastFile = $last_
                }
                $global:project.RecentFiles = $fileList
            } else
            {
                if ($last_ -ne $global:_last_edit_)
                {
                    $global:_last_edit_ = $last_
                }
                $global:_recent_files = $fileList
            }
        }
    } finally
    {
        if ($pop)
        {
            Pop-Location
        }
        ___end
    }
}
New-Alias -Name ed -Value Start-Edit -Scope Global -Force -ErrorAction SilentlyContinue
function edl
{ Start-Edit -last 
}
















