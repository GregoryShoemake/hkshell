#Requires -Version 7.0
# Procure: points at where things live on this machine. It changes nothing.

function pc_row([string]$Item, [string]$Look, [string]$Use)
{
    $here = if (-not $Look)
    { '-' 
    } elseif ($Look -match '[\\/]')
    { (Test-Path $Look) ? 'yes' : 'no' 
    } else
    { (Get-Command $Look -ErrorAction Ignore) ? 'yes' : 'no' 
    }
    # Show the full path for files, so you can copy it
    if ($Look -match '[\\/]')
    { $Use = "$Look`n$Use" 
    }
    [pscustomobject]@{ Item = $Item; Here = $here; Use = $Use }
}

# Like pc_row, but Here shows the service's state
function pc_service([string]$Item, [string]$Name, [string]$Use)
{
    if ($IsWindows)
    {
        $service = Get-Service -Name $Name -ErrorAction Ignore
        $here = $service ? "$($service.Status)".ToLower() : 'no'
    } elseif (Get-Command systemctl -ErrorAction Ignore)
    {
        systemctl cat $Name *> $null
        $here = $LASTEXITCODE -eq 0 ? "$(systemctl is-active $Name)" : 'no'
    } else
    {
        $here = '-'
    }
    [pscustomobject]@{ Item = $Item; Here = $here; Use = $Use }
}

function pc_config
{
    if ($IsWindows)
    {
        pc_row 'ps profile'     $PROFILE 'Runs when PowerShell starts'
        pc_row 'ssh client'     "$HOME\.ssh\config" 'Host nicknames, users, keys'
        pc_row 'ssh server'     "$env:ProgramData\ssh\sshd_config" 'Who can log in to this box, and how'
        pc_row 'terminal'       "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json" 'Windows Terminal tabs, colors, keys'
        pc_row 'hosts'          "$env:SystemRoot\System32\drivers\etc\hosts" 'Manual name-to-IP entries'
        pc_row 'git'            "$HOME\.gitconfig" 'Git identity and aliases'
    } else
    {
        pc_row 'bash rc'        "$HOME/.bashrc" 'Runs for interactive bash shells'
        pc_row 'zsh rc'         "$HOME/.zshrc" 'Runs for interactive zsh shells'
        pc_row 'ps profile'     $PROFILE 'Runs when PowerShell starts'
        pc_row 'ssh client'     "$HOME/.ssh/config" 'Host nicknames, users, keys'
        pc_row 'ssh server'     '/etc/ssh/sshd_config' 'Who can log in to this box, and how'
        pc_row 'firewall'       '/etc/nftables.conf' 'Rules loaded by nftables.service'
        pc_row 'pacman'         '/etc/pacman.conf' 'Package repositories and options'
        pc_row 'mounts'         '/etc/fstab' 'What gets mounted at boot'
        pc_row 'user apps'      "$HOME/.config" 'Most per-user app settings'
    }
}

function pc_net
{
    pc_row 'public IP' '' 'Invoke-RestMethod https://api.ipify.org   (asks an outside service)'
    pc_row 'tailscale' 'tailscale' 'tailscale status'
    if ($IsWindows)
    {
        pc_row 'local IP'   '' 'Get-NetIPAddress -AddressFamily IPv4'
        pc_row 'ssh server' '' 'Get-Service sshd'
        pc_row 'listening'  '' 'Get-NetTCPConnection -State Listen'
        pc_service 'Wi-Fi'      'WlanSvc'  'netsh wlan show interfaces; netsh wlan show profiles'
        pc_service 'DHCP'       'Dhcp'     'ipconfig /all   (shows leases and DHCP server)'
        pc_service 'DNS client' 'Dnscache' 'Get-DnsClientServerAddress; Clear-DnsClientCache'
        pc_row 'adapters' '' 'Get-NetAdapter; ncpa.cpl opens the settings window'
    } else
    {
        pc_row 'local IP'   'ip' 'ip -br addr'
        pc_row 'ssh server' 'sshd' 'systemctl status sshd'
        pc_row 'listening'  'ss' 'sudo ss -tlnp'
        pc_service 'NetworkManager'   'NetworkManager'   "nmcli device status; nmtui`n/etc/NetworkManager/"
        pc_service 'systemd-networkd' 'systemd-networkd' "networkctl status`n/etc/systemd/network/"
        pc_service 'iwd'              'iwd'              "iwctl station list`n/etc/iwd/main.conf"
        pc_service 'wpa_supplicant'   'wpa_supplicant'   "wpa_cli status`n/etc/wpa_supplicant/"
        pc_service 'dhcpcd'           'dhcpcd'           '/etc/dhcpcd.conf'
        pc_service 'resolved (DNS)'   'systemd-resolved' "resolvectl status`n/etc/systemd/resolved.conf"
    }
}

function pc_schedule
{
    if ($IsWindows)
    {
        pc_row 'list' '' 'Get-ScheduledTask | Where-Object TaskPath -notlike ''\Microsoft\*'''
        pc_row 'add'  '' 'Register-ScheduledTask -TaskName MyJob -Action (New-ScheduledTaskAction -Execute pwsh -Argument ''-File C:\path\job.ps1'') -Trigger (New-ScheduledTaskTrigger -Daily -At 9am)'
    } else
    {
        pc_row 'list' 'systemctl' 'systemctl list-timers --all; systemctl --user list-timers --all'
        pc_row 'add'  '' "1. Write myjob.service and myjob.timer (OnCalendar=daily) in ~/.config/systemd/user/`n2. systemctl --user daemon-reload`n3. systemctl --user enable --now myjob.timer"
        pc_row 'logged out' '' 'loginctl enable-linger   (lets user timers run without a login)'
    }
}

function pc_secrets
{
    pc_row '1Password' 'op' 'op run --env-file=.env -- <command>   (.env holds op:// references)'
    pc_row 'Bitwarden' 'bw' 'bw unlock, then: bw get password <name>'
    pc_row 'ssh keys'  "$HOME/.ssh" 'Private keys stay on their machine; share only .pub'
}

function pc_firewall
{
    if ($IsWindows)
    {
        pc_row 'status'    '' 'Get-NetFirewallProfile | Select-Object Name, Enabled'
        pc_row 'rules'     '' 'Get-NetFirewallRule -Enabled True -Direction Inbound'
        pc_row 'open port' '' 'New-NetFirewallRule -DisplayName SSH -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow   (admin)'
    } else
    {
        pc_row 'loaded'  'nft' 'sudo nft list ruleset'
        pc_row 'check'   '/etc/nftables.conf' 'sudo nft -c -f /etc/nftables.conf'
        pc_row 'apply'   '' 'sudo systemctl reload nftables   (over SSH, a bad rule can lock you out)'
    }
}

function pc_toolchains
{
    $tools = 'python', 'python3', 'java', 'javac', 'dotnet', 'gcc', 'g++', 'clang', 'cl', 'rustc', 'go', 'node'
    foreach ($name in $tools)
    {
        foreach ($cmd in Get-Command $name -All -CommandType Application -ErrorAction Ignore)
        {
            $flag = switch ($name)
            {
                { $_ -in 'java', 'javac' }
                { '-version' 
                }
                'go'
                { 'version' 
                }
                'cl'
                { $null 
                }
                default
                { '--version' 
                }
            }
            $version = try
            { "$(& $cmd.Source $flag 2>&1 | Select-Object -First 1)" 
            } catch
            { 'failed to run' 
            }
            [pscustomobject]@{ Item = $name; Here = $version; Use = $cmd.Source }
        }
    }
    pc_row '.NET SDKs' 'dotnet' 'dotnet --list-sdks; dotnet --list-runtimes'
    if ($IsWindows)
    {
        pc_row 'all pythons' 'py' 'py -0p'
        pc_row 'MSVC' '' 'cl is only on PATH inside a Developer PowerShell'
    } else
    {
        pc_row 'all javas' 'archlinux-java' 'archlinux-java status'
    }
}

function Get-Procure
{
    param(
        [ValidateSet('config', 'net', 'schedule', 'secrets', 'firewall', 'toolchains')]
        [string]$Topic,
        [switch]$Raw
    )
    if (-not ($IsWindows -or $IsLinux))
    { Write-Warning 'Only Windows and Linux so far.'; return 
    }
    if (-not $Topic)
    {
        'procure config      where are the config files, and what do they do'
        'procure net         how do I reach this box, and what manages its network'
        'procure schedule    how do I run something regularly'
        'procure secrets     where do keys and tokens go'
        'procure firewall    what is blocking me'
        'procure toolchains  which versions are installed'
        return
    }
    $rows = & "pc_$Topic"
    if ($Raw)
    { $rows 
    } else
    { $rows | Format-Table -Wrap 
    }
}

Set-Alias procure Get-Procure
Export-ModuleMember -Function Get-Procure -Alias procure
