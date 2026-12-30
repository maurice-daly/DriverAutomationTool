<#
    Every module function that the window (UI\MainApplication.ps1) or the headless build
    (Start-DATHeadlessBuild.ps1) calls is exported by DriverAutomationToolCore.psd1. A function that
    is defined in the module but missing from FunctionsToExport is not found when the script calls
    it ("The term 'Get-DATTempCleanupMode' is not recognized"), although the module loads.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\ModuleExports.Tests.ps1
    Reads the files only. Calls are found in the scripts' syntax trees, so comments do not count.
#>
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\Driver Automation Tool'
$moduleDir = Join-Path $root 'Modules\DriverAutomationToolCore'

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}
function Get-Ast([string]$Path) { [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $Path), [ref]$null, [ref]$null) }

$moduleAst = Get-Ast (Join-Path $moduleDir 'DriverAutomationToolCore.psm1')
$defined = @($moduleAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false) | ForEach-Object { $_.Name })
$manifest = Import-PowerShellDataFile -Path (Join-Path $moduleDir 'DriverAutomationToolCore.psd1')
$exported = @($manifest.FunctionsToExport)

foreach ($script in @('UI\MainApplication.ps1', 'Start-DATHeadlessBuild.ps1')) {
    Write-Host $script
    $ast = Get-Ast (Join-Path $root $script)
    $local = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
    $called = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) |
        ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Sort-Object -Unique)
    $missing = @($called | Where-Object { $defined -contains $_ -and $exported -notcontains $_ -and $local -notcontains $_ })
    Assert-That ($missing.Count -eq 0) "every module function it calls is exported$(if ($missing.Count) { ': missing ' + ($missing -join ', ') })"
}

Write-Host ''
if ($script:failed -gt 0) { Write-Host "$script:failed check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All checks passed'
