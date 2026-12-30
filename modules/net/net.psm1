if ($null -eq $global:_net_module_location )
{
    if ($PSVersionTable.PSVersion.Major -ge 3)
    {
        $global:_net_module_location = $PSScriptRoot
    } else
    {
        $global:_net_module_location = Split-Path -Parent $MyInvocation.MyCommand.Definition
    }
}
function n_debug ($message, $messageColor, $meta)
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
function n_debug_function ($function, $messageColor, $meta)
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
function n_debug_return
{
    if (!$global:_debug_)
    { return 
    }
    Write-Host "#return# $($args -join " ")" -ForegroundColor Black -BackgroundColor DarkGray
    return
}

<<<<<<< Updated upstream
function Test-Ping ($target="google.com", $wait = 1000, [switch]$not)
{
=======
function Test-Ping ($target="google.com", $wait = 1000, [switch]$not) {
>>>>>>> Stashed changes

    return [boolean]((ping -n 1 -w $wait $target) -match "Received = 1") -xor $not
}
New-Alias -Name boing -Value Test-Ping -Scope Global -Force

function Invoke-WaitConnect ([string]$waitMessage= " Waiting to connect...", [string]$failMessage = " Failed to connect: Timed out", [string]$ip = "8.8.8.8",[Int]$timeout = -1)
{
    $timeoutCounter = 0
    while(Test-Ping $ip -not)
    {
        if($timeout -ge 0)
        {
            $timeoutCounterString = "$($timeoutCounter)s passed"
            if($timeoutCounter -ge $timeout)
            {
                Write-Host "`n"
                Write-HostLoading $FailMessage -Seconds 2
                return $false
            }
        }
        $global:reconnecting = $true;
        Write-HostLoading "$waitMessage$timeoutCounterString" -Seconds 2
        $timeoutCounter += 2
    }
    $global:reconnecting = $false
    return $true
}
New-Alias -Name wc -Value Invoke-WaitConnect -Scope Global -Force

function Test-Request ($target = "google.com", $wait = 1000)
{
    return (Invoke-WebRequest $target -TimeoutSec ($wait / 1000)).statuscode -eq 200
}
New-Alias -Name bocurl -Value Test-Request -Scope Global -Force
function monitor($target, [float]$wait = 200, [float]$duration = [float]::MaxValue, [float]$frequency = 1, [switch] $curl)
{
    $duration__ = $duration
    if($IsWindows)
    {
        $logPath = "C:\Users\$ENV:USERNAME\.powershell\~logs\$target.log"
    } elseif ($IsLinux)
    {
        $logPath = "/Home/$(whoami)/.powershell/~logs/$target.log"
    }
    Write-Host "Monitoring: $target | From: INT[$(gip)] EXT[$(gpip)] | Wait: $wait ms | Log Location: $logPath"
    $null = New-Item $logPath -ItemType File -Force
    [float]$disconnectedDuration = 0
    [int]$Tcounter = 0
    [int]$Tfailure = 0
    [int]$counter = 0
    $inital = $true
    while ($duration -gt 0)
    {
        $connected = if ($curl)
        { Test-Request $target -wait $wait 
        } else
        { Test-Ping $target -wait $wait 
        }
        if ($connected)
        {
            if ($disconnected -or $inital)
            {
                $msg = "Connection Successful: $target | At: $(Get-Date) | Disconnected Duration: $disconnectedDuration seconds"
                Write-Host $msg -ForegroundColor Green
                Add-Content $logPath -Value $msg
                $disconnectedDuration = 0
                $disconnected = $false
            }
            Start-Sleep $frequency
            $counter++
        } else
        {
            if (!$disconnected -or $inital)
            {
                $disconnected = $true
                $msg = "Connection Failed: $target | At: $(Get-Date) | Failure Ratio: 1/$counter"
                Write-Host $msg -ForegroundColor Red
                Add-Content $logPath -Value $msg
                $counter = 0
            }
            Start-Sleep $frequency
            $disconnectedDuration += $frequency + ($wait / 1000)
            $Tfailure++
        }
        $inital = $false
        $duration -= $frequency
        $Tcounter ++
    }
    $msg = "Finished Monitoring: $target | Total Monitor Duration: $duration__ seconds | Failure Ratio: $Tfailure/$Tcounter | Log Location: $logPath"
    Write-Host $msg
    Add-Content $logPath -Value $msg
}
function Get-IP
{
    [CmdletBinding()]
    param ([switch]$interface)

    ___start Get-IP
    ___debug "interface:$interface"

    $results = [System.Collections.Generic.List[string]]::new()

    if (__isLinux)
    {
        $raw = (ip -o -4 addr show 2>$null)
        if (-not $raw)
        { $raw = (ip addr show 2>$null) -join "`n" 
        }
        foreach ($line in @($raw))
        {
            if ($line -match '^\d+:\s+([^:\s]+).*?inet\s+(\d{1,3}(?:\.\d{1,3}){3})')
            {
                $iface, $ip = $Matches[1], $Matches[2]
                if ($ip -ne '127.0.0.1')
                {
                    $results.Add($(if ($interface)
                            { "$iface $ip" 
                            } else
                            { $ip 
                            }))
                }
            }
        }
    } elseif (Get-Command Get-NetIPAddress -ErrorAction SilentlyContinue)
    {
        $addrs = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object { $_.IPAddress -ne '127.0.0.1' -and -not $_.IPAddress.StartsWith('169.254.') }
        foreach ($a in $addrs)
        {
            $results.Add($(if ($interface)
                    { "$($a.InterfaceAlias) $($a.IPAddress)" 
                    } else
                    { $a.IPAddress 
                    }))
        }
    } else
    {
        $blocks = ((ipconfig 2>$null) -join "`n") -split '(?m)^(?=\S)'
        foreach ($b in $blocks)
        {
            if ($b -match 'IPv4[^:]*:\s*(\d{1,3}(?:\.\d{1,3}){3})')
            {
                $ip = $Matches[1]
                $adapter = (($b -split "`n")[0] -replace 'adapter\s*', '').Trim(':')
                $results.Add($(if ($interface)
                        { "$adapter $ip" 
                        } else
                        { $ip 
                        }))
            }
        }
    }

    $out = @($results | Select-Object -Unique)
    ___debug "count:$($out.Count)"
    return ___return $(if ($out.Count -eq 1)
        { $out[0] 
        } else
        { $out 
        })
}
New-Alias -Name gip -Value Get-IP -Scope Global -Force

function Get-PublicAddress
{
    [CmdletBinding()]
    param ([int]$TimeoutSec = 3)

    ___start Get-PublicAddress
    ___debug "TimeoutSec:$TimeoutSec"

    $ipRx = '\b(?:\d{1,3}\.){3}\d{1,3}\b'

    # 1. Fast DNS lookup (OpenDNS / Cloudflare)
    if (Get-Command Resolve-DnsName -ErrorAction SilentlyContinue)
    {
        try
        {
            $dns = Resolve-DnsName -Name 'myip.opendns.com' -Server '208.67.222.220' -ErrorAction Stop |
                Where-Object { $_.IPAddress -match $ipRx } | Select-Object -First 1 -ExpandProperty IPAddress
            if ($dns)
            { return ___return $dns 
            }
        } catch
        { ___debug "dns-failed:$_" 
        }
    } elseif (Get-Command nslookup -ErrorAction SilentlyContinue)
    {
        $nsLines = @(& nslookup myip.opendns.com 208.67.222.220 2>$null)
        $addrLine = ($nsLines | Where-Object { $_ -match '^Address:\s*' } | Select-Object -Last 1)
        if ($addrLine -match $ipRx)
        { return ___return $Matches[0] 
        }
    }

    # 2. HTTP fallback (stops at first valid IPv4)
    $urls = @('https://api.ipify.org', 'https://ifconfig.me/ip', 'https://icanhazip.com', 'https://ident.me')

    foreach ($url in $urls)
    {
        try
        {
            $resp = Invoke-RestMethod -Uri $url -TimeoutSec $TimeoutSec -ErrorAction Stop
            if ("$resp" -match $ipRx)
            {
                ___debug "matched:$url -> $($Matches[0])"
                return ___return $Matches[0]
            }
        } catch
        {
            ___debug "http-failed:$url : $_"
            if ($global:prolix)
            { Write-Host "$url failed" -ForegroundColor Red 
            }
        }
    }

    return ___return $null
}
New-Alias -Name gpip -Value Get-PublicAddress -Scope Global -Force
