Set-Location "C:/Users/grego/.hks/hkshell/modules/persist"
zig build -Doptimize=ReleaseSafe
if ($LASTEXITCODE -eq 0)
{
    Stop-ScheduledTask -TaskName HKShellPersist
    Get-Process hkshell-persist -ErrorAction SilentlyContinue | Stop-Process -Force -PassThru | Wait-Process
    Copy-Item .\zig-out\bin\hkshell-persist.exe "$env:LOCALAPPDATA\HKShell\" -Force
    Start-ScheduledTask -TaskName HKShellPersist
}
