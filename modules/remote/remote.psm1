importhks persist
importhks net
function r_debug ($message, $messageColor, $meta)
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
function r_debug_function ($function, $messageColor , $meta)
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

<#
.SYNOPSIS
Tests whether a TCP port is open.
.EXAMPLE
Test-Port 192.168.1.41 22
#>
function Test-Port
{
    [CmdletBinding()]
    param([string]$Target, [int]$Port, [int]$Timeout = 1000, [switch]$Help)
    ___start Test-Port
    if ($Help)
    { return ___return (Get-Help Test-Port -Full) 
    }
    ___debug "Target:$Target Port:$Port Timeout:$Timeout"

    $client = [Net.Sockets.TcpClient]::new()
    $open = $false
    try
    { $open = $client.ConnectAsync($Target, $Port).Wait($Timeout) -and $client.Connected 
    } catch
    { ___debug "connect failed: $_" 
    } finally
    { $client.Dispose() 
    }

    return ___return ([pscustomobject]@{ Target = $Target; Port = $Port; Open = $open })
}

<#
.SYNOPSIS
Opens ssh or sftp to an IP or a persist entry.
.DESCRIPTION
Entry fields: local, public, user, and optionally keyFiles (user -> file in ~/.ssh).
#>
function Connect-PersistHost
{
    [CmdletBinding()]
    param([string]$Program, [string]$Target, [string]$User, [switch]$Help)
    ___start Connect-PersistHost
    if ($Help)
    { return ___return (Get-Help Connect-PersistHost -Full) 
    }
    ___debug "Program:$Program Target:$Target User:$User"

    if ($Target -match '^(\d{1,3}\.){3}\d{1,3}$')
    {
        $addresses = @($Target)
        $login = $User
        $entry = $null
    } else
    {
        $entry = Get-Persist $Target
        if (-not $entry)
        {
            Write-Host "No persist entry: $Target" -ForegroundColor Red
            return ___return
        }
        $addresses = @($entry.local, $entry.public) | Where-Object { $_ }
        $login = if ($User)
        { $User 
        } else
        { $entry.user 
        }
    }

    $options = @()
    $key = if ($entry -and $login)
    { $entry.keyFiles.$login 
    }
    if ($key)
    { $options = '-i', (Join-Path $HOME ".ssh/$key") 
    }

    foreach ($ip in $addresses)
    {
        ___debug "testing $ip"
        if (-not (Test-Port -Target $ip -Port 22 -Timeout 1000).Open)
        { continue 
        }
        $destination = if ($login)
        { "$login@$ip" 
        } else
        { $ip 
        }
        & $Program @options $destination
        return ___return
    }

    Write-Host "Could not reach $Target on port 22" -ForegroundColor Red
    return ___return
}

<#
.SYNOPSIS
SSH to a persist entry or IP (alias: resh).
.EXAMPLE
resh hkscenter root
#>
function Open-SSHConnection
{
    [CmdletBinding()]
    param([string]$Target, [string]$User, [switch]$Help)
    ___start Open-SSHConnection
    if ($Help)
    { return ___return (Get-Help Open-SSHConnection -Full) 
    }

    Connect-PersistHost ssh $Target $User
    return ___return
}

<#
.SYNOPSIS
SFTP to a persist entry or IP (alias: resftp).
.EXAMPLE
resftp hkscenter
#>
function Open-SFTPConnection
{
    [CmdletBinding()]
    param([string]$Target, [string]$User, [switch]$Help)
    ___start Open-SFTPConnection
    if ($Help)
    { return ___return (Get-Help Open-SFTPConnection -Full) 
    }

    Connect-PersistHost sftp $Target $User
    return ___return
}

Set-Alias -Name resh -Value Open-SSHConnection
Set-Alias -Name resftp -Value Open-SFTPConnection

function Copy-SFTP
{
    # No positional parameters, so "source -> destination" still lands in $args
    param([switch]$help, [switch]$confirm)

    ___start 'Copy-SFTP'
    $command = ($args -join " ").Trim()
    ___debug "initial:command:$command"
    ___debug "initial:help:$help"
    ___debug "initial:confirm:$confirm"

    if($help -or $command -match '^(h|help)$')
    {
        ___debug "help:showing"
        ___end
        return @'
### NAME
Copy-SFTP - Copy files and directories to or from a remote server using sftp.

### SYNOPSIS
Copy-SFTP source -> destination [-confirm] [-help]

### PARAMETERS
source        Local path, or remote [user@]host:path
destination   Local path, or remote [user@]host:path
-confirm      Asks y/N before transferring.
-help         Shows this text. "Copy-SFTP help" also works.

One side must be local and the other remote. Directories are copied
recursively. Existing files are overwritten.

### EXAMPLES
Copy-SFTP C:\data\file.txt -> hks@hkscenter:/home/hks/
Copy-SFTP "hks@hkscenter:/home/hks/file.txt -> C:\data\"

### NOTES
Requires sftp on PATH. Password prompts still work.

### AUTHOR
Atypic - Chill Hipster Coder Master

### SEE ALSO
sftp(1), scp(1)
'@
    }

    $split = @($command -split '\s*->\s*')
    if($split.Count -ne 2 -or -not $split[0] -or -not $split[1])
    {
        Write-Error "Copy-SFTP: expected 'source -> destination'. See Copy-SFTP -help."
        ___end
        return
    }
    $source, $destination = $split
    ___debug "source:$source"
    ___debug "destination:$destination"

    if(-not (Get-Command sftp -ErrorAction SilentlyContinue))
    {
        Write-Error "Copy-SFTP: sftp was not found on PATH."
        ___end
        return
    }

    # user@host: is always remote. Otherwise, whichever side exists locally is local.
    $remote = '^[^\\/:]+@[^\\/:]+:'
    $upload = $null
    if($source -match $remote -and $destination -notmatch $remote)
    { $upload = $false
    } elseif($destination -match $remote -and $source -notmatch $remote)
    { $upload = $true
    } elseif($source -notmatch $remote)
    {
        $p = Get-Path $source
        if($p -and (Test-Path $p))
        { $upload = $true
        } else
        {
            $p = Get-Path $destination
            if($p -and (Test-Path $p))
            { $upload = $false
            }
        }
    }
    ___debug "upload:$upload"

    if($null -eq $upload)
    {
        Write-Error "Copy-SFTP: one side must be local and the other remote: $command"
        ___end
        return
    }

    if($upload)
    { $local = $source; $spec = $destination
    } else
    { $local = $destination; $spec = $source
    }

    $resolved = Get-Path $local
    if($resolved)
    { $local = "$resolved" 
    }

    # Split on the first colon only
    $userHost, $remotePath = $spec -split ':', 2
    if(-not $userHost -or $null -eq $remotePath)
    {
        Write-Error "Copy-SFTP: remote side must be [user@]host:path, got '$spec'"
        ___end
        return
    }
    if(-not $remotePath)
    { $remotePath = "." 
    }
    ___debug "local:$local"
    ___debug "host:$userHost remotePath:$remotePath"

    if($upload -and -not (Test-Path -LiteralPath $local))
    {
        Write-Error "Copy-SFTP: local source not found: $local"
        ___end
        return
    }

    # Forward slashes and quotes keep Windows paths and spaces intact
    $localArg = $local -replace '\\', '/'
    $batch = if($upload)
    {
        $recurse = if(Test-Path -LiteralPath $local -PathType Container)
        { " -R" 
        } else
        { "" 
        }
        "put$recurse `"$localArg`" `"$remotePath`""
    } else
    {
        # -R also works when the remote item is a single file
        "get -R `"$remotePath`" `"$localArg`""
    }
    ___debug "batch:$batch"

    if($confirm)
    {
        $answer = Read-Host "Run '$batch' on $userHost [y/N]"
        ___debug "confirm:answer:$answer"
        if($answer -notmatch '^\s*y(es)?\s*$')
        {
            ___debug "confirm:skipped"
            ___end
            return
        }
    }

    # -b makes failures set the exit code; BatchMode=no (first) keeps password prompts
    $batch | sftp -oBatchMode=no -b - $userHost
    ___debug "sftp:exit:$LASTEXITCODE"
    if($LASTEXITCODE -ne 0)
    {
        Write-Error "Copy-SFTP: transfer failed ($LASTEXITCODE): $command"
    }

    ___end
}
