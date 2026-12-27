#Requires -Version 5.1

$ErrorActionPreference = 'Stop'

foreach ($taskName in @('Scheduled Package Build', 'BIOS Restart Deadline', 'User Toast Notification')) {
    try {
        $task = Get-ScheduledTask -TaskPath '\Driver Automation Tool\' -TaskName $taskName -ErrorAction Stop
        if ($null -ne $task) {
            Unregister-ScheduledTask -TaskPath '\Driver Automation Tool\' -TaskName $taskName -Confirm:$false -ErrorAction Stop
        }
    } catch {
        continue
    }
}

Remove-Item -LiteralPath 'HKLM:\SOFTWARE\DriverAutomationTool' -Recurse -Force -ErrorAction SilentlyContinue

if (-not [string]::IsNullOrWhiteSpace($env:ProgramData)) {
    Remove-Item -LiteralPath (Join-Path $env:ProgramData 'DriverAutomationTool') -Recurse -Force -ErrorAction SilentlyContinue
}
