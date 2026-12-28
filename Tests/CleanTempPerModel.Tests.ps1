<#
    Tests for the cleanup of each model's working folders during a build, when "Clean temporary
    storage on exit" is on: Test-DATCleanTempEachModel decides, Clear-DATModelTempStorage removes
    only the model's own folders under temporary storage.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\CleanTempPerModel.Tests.ps1
    Works in a folder of its own under the system temp folder and touches nothing else.
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($f.Name -in @('Clear-DATModelTempStorage', 'Test-DATCleanTempEachModel', 'ConvertTo-DATSafePathSegment')) {
        . ([scriptblock]::Create($f.Extent.Text))
    }
}

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}
$script:Log = [System.Collections.Generic.List[string]]::new()
function Write-DATLogEntry { param($Value, $Severity) $script:Log.Add("$Value") }

$temp = Join-Path ([IO.Path]::GetTempPath()) ("dat-clean-" + [guid]::NewGuid())
function New-File([string[]]$Segments, [int]$Bytes = 1024) {
    $path = $temp
    foreach ($s in $Segments) { $path = Join-Path $path $s }
    New-Item -Path (Split-Path $path -Parent) -ItemType Directory -Force | Out-Null
    [IO.File]::WriteAllBytes($path, (New-Object byte[] $Bytes))
    $path
}
function Test-Here([string[]]$Segments) {
    $path = $temp
    foreach ($s in $Segments) { $path = Join-Path $path $s }
    Test-Path -LiteralPath $path
}

Write-Host 'Which builds clean after each model'
$reg = 'TestRegistry:\DoesNotExist'
Assert-That ((Test-DATCleanTempEachModel -RegPath $reg -RunningMode 'Configuration Manager' -Setting $true) -eq $true) 'on when the caller passes on'
Assert-That ((Test-DATCleanTempEachModel -RegPath $reg -RunningMode 'Configuration Manager' -Setting $false) -eq $false) 'off when the caller passes off'
Assert-That ((Test-DATCleanTempEachModel -RegPath $reg -RunningMode 'Intune') -eq $true) 'on by default when the setting is missing'
Assert-That ((Test-DATCleanTempEachModel -RegPath $reg -RunningMode 'Download Only' -Setting $true) -eq $false) 'never in Download Only'

# One build's temporary storage: two Dell models, a Lenovo model, catalogs and an offline export
$dell = @(
    @('Dell', 'Latitude 5450', 'driverpack.exe'),
    @('Build', 'Dell', 'Latitude 5450', 'Extracted', 'a.inf'),
    @('Packaged', 'Dell', 'Latitude 5450', 'Windows 11', 'DriverPackage.wim'),
    @('BIOSBuild', 'Dell', 'Latitude 5450', 'bios.exe'),
    @('BIOSExtract', 'Dell', 'Latitude 5450', 'bios.bin'),
    @('DellLatest', 'Latitude 5450', 'Windows11', 'DUPs', 'dup.exe'),
    @('DellLatest', 'Latitude 5450', 'Windows11', 'Catalog', 'DriverPack', 'pack.exe')
)
foreach ($d in $dell) { $null = New-File $d 2048 }
$keep = @(
    @('Dell', 'Latitude 5440', 'driverpack.exe'),
    @('Build', 'Dell', 'Latitude 5440', 'Extracted', 'a.inf'),
    @('DellLatest', 'Latitude 5440', 'Windows11', 'DUPs', 'dup.exe'),
    @('DellLatest', 'Latitude 5450x', 'Windows11', 'DUPs', 'dup.exe'),
    @('LenovoLatest', 'Latitude 5450', 'x.exe'),
    @('Lenovo', 'ThinkPad T14', 'pack.exe'),
    @('ConfigMgr Offline', 'Dell', 'Latitude 5450', 'DriverPackage.wim'),
    @('CatalogPC.xml'),
    @('DATBiosCatalog.json')
)
foreach ($k in $keep) { $null = New-File $k }

Write-Host 'Dell Latitude 5450 is done'
$freed = Clear-DATModelTempStorage -TempDirectory $temp -OEM 'Dell' -Model 'Latitude 5450'
foreach ($d in $dell) { Assert-That (-not (Test-Here $d)) "removed: $($d -join '\')" }
foreach ($k in $keep) { Assert-That (Test-Here $k) "kept: $($k -join '\')" }
Assert-That ($freed -eq (2048 * $dell.Count)) "the bytes freed are reported ($freed)"
Assert-That (@($script:Log | Where-Object { $_.StartsWith('[Cleanup] Removed ') }).Count -eq 6) 'each removed folder is logged'

Write-Host 'Nothing left to remove'
Assert-That ((Clear-DATModelTempStorage -TempDirectory $temp -OEM 'Dell' -Model 'Latitude 5450') -eq 0) 'a second run frees nothing'
Assert-That ((Clear-DATModelTempStorage -TempDirectory '' -OEM 'Dell' -Model 'Latitude 5450') -eq 0) 'no temporary storage: nothing is done'
Assert-That ((Clear-DATModelTempStorage -TempDirectory (Join-Path $temp 'missing') -OEM 'Dell' -Model 'X') -eq 0) 'a missing folder: nothing is done'

Write-Host 'A model name that tries to leave temporary storage'
$outside = Join-Path ([IO.Path]::GetTempPath()) ("dat-outside-" + [guid]::NewGuid())
New-Item -Path $outside -ItemType Directory | Out-Null
$null = Clear-DATModelTempStorage -TempDirectory $temp -OEM '..' -Model (Split-Path $outside -Leaf)
Assert-That (Test-Path -LiteralPath $outside) 'a folder outside temporary storage is not removed'
Remove-Item -LiteralPath $outside -Recurse -Force

Remove-Item -LiteralPath $temp -Recurse -Force
Write-Host ''
if ($script:failed -gt 0) { Write-Host "$script:failed check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All checks passed'
