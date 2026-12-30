function Get-EpochBase36
{
    param(
        [datetimeoffset]$Date = [datetimeoffset]::UtcNow
    )

    # Get Unix epoch seconds (64-bit integer)
    [long]$epochSeconds = $Date.ToUnixTimeSeconds()

    # Convert to Base36
    $chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    $result = ""

    while ($epochSeconds -gt 0)
    {
        $result = $chars[$epochSeconds % 36] + $result
        $epochSeconds = [math]::Floor($epochSeconds / 36)
    }

    return $result.PadLeft(6, '0')
}

function Start-Async
{
    param(
        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock,

        [string]$Name = "Async_$(Get-EpochBase36)"
    )

    $jobName = "Async_$(Get-EpochBase36)"
    
    $job = Start-ThreadJob -Name $jobName -InitializationScript { $script:async = $true } -ArgumentList $PROFILE, $ScriptBlock -ScriptBlock {
        param($ProfilePath, $UserCode)
        
        if ($ProfilePath -and (Test-Path $ProfilePath))
        {
            . $ProfilePath
        }
        
        & $UserCode
    }

    Register-ObjectEvent -InputObject $job -EventName StateChanged -Action {
        $j = $Event.Sender
        if ($j.State -in 'Completed', 'Failed', 'Stopped')
        {
            # Receive output & errors and write directly to the console host
            $results = Receive-Job -Job $j -ErrorAction Continue 2>&1
            if ($results)
            {
                $results | Out-String | Write-Host
            }

            # Clean up the job and this event subscriber
            Remove-Job -Job $j -Force -ErrorAction SilentlyContinue
            Unregister-Event -SubscriptionId $EventSubscriber.SubscriptionId -ErrorAction SilentlyContinue
            Remove-Job -Id $EventSubscriber.Action.Id -Force -ErrorAction SilentlyContinue
        }
    } | Out-Null

    Write-Host "Started '$($job.Name)' in background..." -ForegroundColor DarkGray
}
New-Alias -Name async -Value Start-Async -Scope Global -Force -ErrorAction SilentlyContinue
