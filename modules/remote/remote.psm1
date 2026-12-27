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
function Open-SSHConnection ($target, $user)
{
    $SCOPEbak = ($global:SCOPE -split "::")[0]
    persist -> SSH
    r_debug_function Open-SSHConnection DarkCyan
    r_debug "Target: $target" DarkGray
    r_debug "User: $user" DarkGray
    switch ($target)
    {
        { $_ -match "([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})" }
        { 
            $ip = $target
            if (($null -ne $ip) -and ($ip -match "([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})"))
            {
                r_debug "Connecting SSH remote shell to target: $target | With Ip: $ip | With User: $user" Blue 
                ssh $user@$ip
            }
        }
        Default
        {
            $consString = persist [string] $target
            $cons = $consString -split "::"
            $userOr = $user
            r_debug "Possible connections for: $target | `n$($cons)" Blue 
            foreach ($con in $cons)
            {
                r_debug " * testing: $con" Blue 
                $spl = $con -split ":"
                $ip = $spl[0]
                if ($null -ne $userOr)
                {
                    if($spl[1] -ne $userOr)
                    { continue 
                    }
                }
                r_debug " * testing: $($spl[1])@$($spl[0])" Blue 
                $user = $spl[1]
                if($null -eq $user)
                {
                    Write-Host "!_No user found for connection at $ip _____!`n`n$_`n" -ForegroundColor Red
                    continue
                }
                if($spl.length -eq 3)
                { $key = $spl[2] 
                }

                if (($null -ne $ip) -and ($ip -match "([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})"))
                {
                    r_debug "Connecting SSH remote shell to target: $target | With Ip: $ip | With User: $user" Blue 
                    
                    $port = Test-Port -Target $ip -Port 22 -Timeout 1000
                    r_debug "Connect result: $($port.Open)"
                    if($port.Open)
                    {
                        if($null -eq $key)
                        { ssh $user@$ip 
                        } else
                        { ssh -i ~/.ssh/$key $user@$ip 
                        }
                        return
                    }
                }
            }
        }
    }
    persist -> $SCOPEbak
} 
New-Alias -Name resh -Value Open-SSHConnection

function Open-SFTPConnection ($target, $user, $command)
{
    $SCOPEbak = ($SCOPE -split "::")[0]
    persist -> SSH
    r_debug_function Open-SFTPConnection DarkCyan
    r_debug "Target: $target" DarkGray
    r_debug "User: $user" DarkGray
    switch ($target)
    {
        { $_ -match "([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})" }
        { 
            $ip = $target
            if (($null -ne $ip) -and ($ip -match "([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})"))
            {
                r_debug "Connecting SFTP remote shell to target: $target | With Ip: $ip | With User: $user | Command: $command" Blue 
                sftp $user@$ip
            }
        }
        Default
        {
            $cons = persist $target
            $cons = $cons -split "::"
            $userOr = $user
            r_debug "Possible connections for: $target | `n$($cons)" Blue 
            foreach ($con in $cons)
            {
                $spl = $con -split ":"
                $ip = $spl[0]
                if ($null -ne $userOr)
                {
                    if($spl[1] -ne $userOr)
                    { continue 
                    }
                }
                $user = $spl[1]
                if($spl.length -eq 3)
                { $key = $spl[2] 
                }

                if (($null -ne $ip) -and ($ip -match "([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})\.([0-9]{1,2}|[0-9]{3})"))
                {
                    r_debug "Connecting SFTP remote shell to target: $target | With Ip: $ip | With User: $user | Command: $command" Blue 
                  
                    $port = Test-Port -Target $ip -Port 22 -Timeout 1000
                    r_debug "Connect result: $($port.Open)"
                    if($port.Open)
                    {
                        if($null -eq $key)
                        { sftp $user@$ip 
                        } else
                        { sftp -i ~/.ssh/$key $user@$ip 
                        }
                        return
                    }
                }
            }
        }
    }
    persist -> $SCOPEbak
} 
New-Alias -Name resftp -Value Open-SFTPConnection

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
