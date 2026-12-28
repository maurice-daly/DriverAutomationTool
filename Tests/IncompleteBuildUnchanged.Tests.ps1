<#
    Tests for the check that skips an unchanged driver set in the Dell and Lenovo Latest Drivers
    builds (Test-DATLatestSetUnchanged): an incomplete build is never taken as current.
    Plain PowerShell, no Pester needed. Runs offline in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\IncompleteBuildUnchanged.Tests.ps1
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
$needed = 'Test-DATLatestSetUnchanged'
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($needed -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

$fp = '069ae6d2'
Assert-That (Test-DATLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = $fp; incompleteCount = 0 }) -Fingerprint $fp) 'a complete build with the same fingerprint is current'
Assert-That (-not (Test-DATLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = $fp; incompleteCount = 1 }) -Fingerprint $fp)) 'an incomplete build with the same fingerprint is rebuilt'
Assert-That (-not (Test-DATLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = 'other'; incompleteCount = 0 }) -Fingerprint $fp)) 'another fingerprint is rebuilt'
Assert-That (Test-DATLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = $fp }) -Fingerprint $fp) 'an entry from before incompleteCount existed counts as complete'
Assert-That (-not (Test-DATLatestSetUnchanged -Entry $null -Fingerprint $fp)) 'no entry is rebuilt'
Assert-That (-not (Test-DATLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = '' }) -Fingerprint '')) 'an empty fingerprint is rebuilt'

# Both builds use the check, and neither compares the fingerprint on its own
foreach ($name in 'Invoke-DATDellLatestDriverPackage', 'Invoke-DATLenovoLatestDriverPackage') {
    $build = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $false) | Select-Object -First 1
    Assert-That ($build -and $build.Extent.Text.Contains('$listUnchanged = Test-DATLatestSetUnchanged')) "$name uses it"
}

if ($script:failed -gt 0) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
