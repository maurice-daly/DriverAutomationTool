<#
    Tests for Confirm-DATPackageDiskSpace, the disk space check before a WIM is built: in a build
    started from the UI, too little space pauses the build so the user can free space and resume,
    and the model is then packaged; a scheduled build fails at once, as before.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\PackageDiskSpace.Tests.ps1
    Nothing is paused for real: Wait-DATBuildPause and the free space are stand-ins.
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($f.Name -eq 'Confirm-DATPackageDiskSpace') { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

# Stand-ins for the tool around the check
$script:Log = [System.Collections.Generic.List[string]]::new()
$script:Reg = @{}
function Write-DATLogEntry { param($Value, $Severity, [switch]$UpdateUI) $script:Log.Add("$Value") }
function Set-DATRegistryValue { param($Name, $Value, $Type) $script:Reg[$Name] = $Value }
# The free space before and after Resume, in GB
$script:Free = [System.Collections.Generic.Queue[double]]::new()
function Get-DATPackageDriveFreeGB { param($Drive) $script:Free.Dequeue() }
$script:Pauses = 0
$script:AbortWhilePaused = $false
function Wait-DATBuildPause { param($Checkpoint) $script:Pauses++; $script:AbortWhilePaused }

# The extracted drivers: one file of 30 MB
$drivers = Join-Path ([IO.Path]::GetTempPath()) ("dat-space-" + [guid]::NewGuid())
New-Item -Path $drivers -ItemType Directory | Out-Null
[IO.File]::WriteAllBytes((Join-Path $drivers 'a.inf'), (New-Object byte[] (30MB)))
# 30 MB is 0.03 GB: free space of 0.01 GB is too little, 0.05 GB is enough

function Invoke-Check {
    param([double[]]$FreeGB, [string]$Mode = 'UI Interactive')
    $script:Free.Clear(); foreach ($g in $FreeGB) { $script:Free.Enqueue($g) }
    $script:Pauses = 0; $script:Reg = @{}; $script:Log.Clear()
    $global:ExecutionMode = $Mode
    try {
        Confirm-DATPackageDiskSpace -DriverFolder $drivers -WorkDirectory $drivers -OEM 'Dell' -Model 'Latitude 5450'
        return 'ok'
    } catch { return "threw: $($_.Exception.Message)" }
}

Write-Host 'Enough space'
$r = Invoke-Check -FreeGB 0.05
Assert-That ($r -eq 'ok') 'the model is packaged'
Assert-That ($script:Pauses -eq 0) 'the build is not paused'

Write-Host 'Too little space in the UI, space freed before Resume'
$r = Invoke-Check -FreeGB 0.01, 0.05
Assert-That ($r -eq 'ok') 'the model is packaged after Resume'
Assert-That ($script:Pauses -eq 1) 'the build paused once'
Assert-That ($script:Reg['BuildPauseReason'] -eq 'PackageSpace') 'the pause reason is PackageSpace'
Assert-That ($script:Reg['BuildPauseRequested'] -eq 1) 'a pause was requested'
Assert-That ($script:Reg['BuildPauseDetail'] -like '*0.01 GB free, 0.03 GB needed*') 'the message gives the free and needed space'
Assert-That (-not $script:Reg.ContainsKey('RunningState')) 'the build is not set to Error'

Write-Host 'Too little space in the UI, still too little after Resume'
$r = Invoke-Check -FreeGB 0.01, 0.02
Assert-That ($r -like 'threw: Insufficient disk space*') 'the model fails as before'
Assert-That ($script:Pauses -eq 1) 'the build paused once, not again'
Assert-That ($script:Reg['RunningState'] -eq 'Error') 'RunningState is Error, as before'

Write-Host 'Aborted while paused'
$script:AbortWhilePaused = $true
$r = Invoke-Check -FreeGB 0.01
$script:AbortWhilePaused = $false
Assert-That ($r -like 'threw: Build aborted while paused*') 'the abort stops the model'
Assert-That ($script:Free.Count -eq 0) 'the space is not checked again'

Write-Host 'Scheduled build'
$r = Invoke-Check -FreeGB 0.01 -Mode 'Scheduled Task'
Assert-That ($r -like 'threw: Insufficient disk space*') 'the model fails at once, as before'
Assert-That ($script:Pauses -eq 0) 'the build is not paused, as no one can resume it'
Assert-That (-not $script:Reg.ContainsKey('BuildPauseRequested')) 'no pause is requested'

Remove-Item -LiteralPath $drivers -Recurse -Force
Write-Host ''
if ($script:failed -gt 0) { Write-Host "$script:failed check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All checks passed'
