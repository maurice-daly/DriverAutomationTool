<#
    Tests for the exit code of Start-DATHeadlessBuild.ps1: a build where a model fails ends with a
    code other than 0 and the same count as the window. Plain PowerShell, no Pester needed. Runs in
    Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\HeadlessExitCode.Tests.ps1
    The script runs as it is, in a process of its own, from a temporary folder where a stand-in
    replaces the core module: no model is built, and the registry and the scheduler are not touched.
#>
$ErrorActionPreference = 'Stop'
$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

$root = Join-Path ([System.IO.Path]::GetTempPath()) "dat-headless-$([guid]::NewGuid())"
$moduleDir = Join-Path $root 'Modules/DriverAutomationToolCore'
New-Item -ItemType Directory -Path $moduleDir -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $PSScriptRoot '../Driver Automation Tool/Start-DATHeadlessBuild.ps1') -Destination $root
Set-Content -LiteralPath (Join-Path $moduleDir 'DriverAutomationToolCore.psd1') -Value "@{ RootModule = 'DriverAutomationToolCore.psm1'; ModuleVersion = '1.0' }"
Set-Content -LiteralPath (Join-Path $moduleDir 'DriverAutomationToolCore.psm1') -Value @'
$global:RegPath = 'HKLM:\SOFTWARE\DatHeadlessTest'
$global:ProductName = 'Test'
$global:LogDirectory = $env:DAT_TEST_ROOT
function Get-DATApplicationPath { [pscustomobject]@{ SettingsDirectory = $env:DAT_TEST_ROOT; PackagesDirectory = "$env:DAT_TEST_ROOT/packages"; TempDirectory = "$env:DAT_TEST_ROOT/temp" } }
function Import-DATBuildConfig { [pscustomobject]@{ Platform = 'Download Only'; PackageType = 'Drivers'; Models = @(1..[int]$env:DAT_TEST_TOTAL) } }
function Start-DATModelProcessing { if ($env:DAT_TEST_THROW) { throw 'stand-in failure' } }
# The registry holds text, as the module writes it
function Get-ItemProperty { [pscustomobject]@{ TotalJobs = $env:DAT_TEST_TOTAL; CompletedJobs = $env:DAT_TEST_COMPLETED } }
function Write-DATLogEntry { param($Value, $Severity) Write-Host "LOG $Severity $Value" }
function Get-ScheduledTask { }
function Get-DATInterruptedRunReport { }
function Set-DATRunState { param($State, $Detail) Write-Host "STATE $State $Detail" }
function Get-DATUpgradeRequiredState { }
function Send-DATSummaryReport { }
'@

$shell = (Get-Process -Id $PID).Path
function Invoke-Headless([int]$Total, [int]$Completed, [string]$Throw = '') {
    $env:DAT_TEST_ROOT = $root
    $env:DAT_TEST_TOTAL = "$Total"
    $env:DAT_TEST_COMPLETED = "$Completed"
    $env:DAT_TEST_THROW = $Throw
    $ErrorActionPreference = 'Continue'
    $output = & $shell -NoProfile -File (Join-Path $root 'Start-DATHeadlessBuild.ps1') 2>&1 | Out-String
    [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $output }
}

try {
    $run = Invoke-Headless -Total 2 -Completed 2
    Assert-That ($run.ExitCode -eq 0) "every model succeeded: exit code 0 (got $($run.ExitCode))"
    Assert-That ($run.Output -match 'Build completed successfully') 'every model succeeded: the log says so'

    $run = Invoke-Headless -Total 2 -Completed 1
    Assert-That ($run.ExitCode -eq 3) "one of two failed: exit code 3 (got $($run.ExitCode))"
    Assert-That ($run.Output -match 'Completed with errors: 1 of 2 succeeded, 1 failed') 'one of two failed: the summary of the window'
    Assert-That ($run.Output -notmatch 'Build completed successfully') 'one of two failed: not reported as successful'
    Assert-That ($run.Output -match 'STATE Failed Exit code 3') 'one of two failed: the run is recorded as failed'

    $run = Invoke-Headless -Total 2 -Completed 0
    Assert-That ($run.ExitCode -eq 4) "both failed: exit code 4 (got $($run.ExitCode))"

    $run = Invoke-Headless -Total 2 -Completed 0 -Throw '1'
    Assert-That ($run.ExitCode -eq 1) "the build stopped with an error: exit code 1 (got $($run.ExitCode))"
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failed) { Write-Host "$script:failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All tests passed'
