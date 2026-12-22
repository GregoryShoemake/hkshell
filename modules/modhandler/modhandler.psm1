$global:_module_location_modhandler = $(Split-Path -Parent $MyInvocation.MyCommand.Definition) -replace "\\","/"

if(!(Test-Path "~/.hkshell"))
{ mkdir "~/.hkshell" 
}
if(!(Test-Path "~/.hkshell/hkshell.conf"))
{ New-Item "~/.hkshell/hkshell.conf" -ItemType File -Force | Set-Content "enablehints=true" 
}

$global:_enable_hints_ = "$(Get-Item "~/.hkshell/hkshell.conf" -Force -ErrorAction SilentlyContinue | Get-Content)" -match "enablehints=true"

function Import-HKShell
{
    [CmdletBinding()]
    param (
        [Parameter()]
        [string]
        $module,

        [Parameter()]
        $moduleDirectory,

        [Parameter()]
        [switch]
        $force
    )

    function Write-HKShellDebug
    {
        param ([string] $Message)

        # Standard PowerShell debug stream, enabled with -Debug.
        Write-Debug $Message

        # Preserve the existing global debug-flag behavior.
        if ($global:_debug_)
        {
            Write-Host "[Import-HKShell] $Message" -ForegroundColor DarkMagenta
        }
    }

    $pop_location = $false

    Write-HKShellDebug "Starting. Module='$module'; moduleDirectory='$moduleDirectory'; force=$force"
    Write-HKShellDebug "Current location: $pwd"

    if ($null -eq $moduleDirectory)
    {
        $global:moduleDirectory = $(Split-Path $global:_module_location_modhandler) -replace "\\", "/"
        Write-HKShellDebug "Derived global module directory: $global:moduleDirectory"
    } else
    {
        Write-HKShellDebug "moduleDirectory was supplied. Existing global directory: $global:moduleDirectory"
    }

    $path_ = "$global:moduleDirectory/$module"
    Write-HKShellDebug "Resolved module path: $path_"

    if ($global:_debug_)
    {
        Write-Host "    \\ module:$path_" -ForegroundColor DarkMagenta
    }

    $provider = (Get-Item "$pwd").PSProvider.Name
    Write-HKShellDebug "Current location provider: $provider"

    if ($provider -eq "Registry")
    {
        Write-HKShellDebug "Current location is in the Registry provider; pushing location C:\"
        Push-Location C:\
        $pop_location = $true
    }

    if (Test-Path $path_)
    {
        Write-HKShellDebug "Module path exists."

        $moduleLoaded = ($global:loadedModules -contains $path_) -or
        ($null -ne (Get-Module | Where-Object { $_.Name -eq $module }))

        Write-HKShellDebug "Module loaded=$moduleLoaded; force=$force"

        if ($moduleLoaded -and !$force)
        {
            Write-HKShellDebug "Skipping import because the module is already loaded."

            if ($global:_debug_)
            {
                Write-Host "    \\ module:$path_ -- already imported" -ForegroundColor Red

                if ($pop_location)
                {
                    Write-HKShellDebug "Restoring original location."
                    Pop-Location
                }

                return
            } else
            {
                if ($pop_location)
                {
                    Write-HKShellDebug "Restoring original location."
                    Pop-Location
                }

                return "module $module is already imported"
            }
        }

        try
        {
            Write-HKShellDebug "Calling Import-Module for '$path_' with -Force and global scope."

            Import-Module $path_ -Force -Scope Global -ErrorAction Stop

            Write-HKShellDebug "Import-Module returned; adding path to global loadedModules."
            $global:loadedModules += $path_
        } catch
        {
            Write-HKShellDebug "Import exception: $($_.Exception.Message)"
            Write-HKShellDebug "Error category: $($_.CategoryInfo)"
            Write-HKShellDebug "Script stack trace: $($_.ScriptStackTrace)"
        }
    } else
    {
        Write-HKShellDebug "Module path does not exist: $path_"
        Write-Host "Path to module: $path_ :does not exist" -ForegroundColor Red
    }

    if ($pop_location)
    {
        Write-HKShellDebug "Restoring original location."
        Pop-Location
    }

    Write-HKShellDebug "Finished processing module '$module'."
}





New-Alias -Name importhks -Value Import-HKShell -Scope Global -Force

$global:loadedModules = @("$moduleDirectory/modhandler")


$null = Import-HKShell _ -ErrorAction SilentlyContinue
