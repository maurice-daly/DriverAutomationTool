$ErrorActionPreference = 'Stop'

$launcher = Join-Path $PSScriptRoot 'Start-DriverAutomationTool.ps1'
Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -Verb RunAs `
    -WorkingDirectory $PSScriptRoot `
    -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -NoShortcut' -f $launcher)
