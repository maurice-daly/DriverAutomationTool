<#
    Tests for "Temporary storage cleanup" (Keep, Clean on exit, Clean after each model): the choice
    is read as before from CleanTempOnExit when it was never made (Get-DATTempCleanupMode), only
    "Clean after each model" clears each model's working folders during a build
    (Test-DATCleanTempEachModel), and Clear-DATModelTempStorage removes only the model's own folders.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\CleanTempPerModel.Tests.ps1
    Works in a folder of its own under the system temp folder and touches nothing else.
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($f.Name -in @('Clear-DATModelTempStorage', 'Test-DATCleanTempEachModel', 'Get-DATTempCleanupMode', 'ConvertTo-DATSafePathSegment')) {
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

# The registry: a stand-in, so the test runs anywhere
$script:RegValues = $null
function Get-ItemProperty { param($Path, $Name, $ErrorAction) if ($null -eq $script:RegValues) { return $null } [pscustomobject]$script:RegValues }
$reg = 'HKLM:\SOFTWARE\DriverAutomationTool'

Write-Host 'The choice, and the old setting when the choice was never made'
$script:RegValues = $null
Assert-That ((Get-DATTempCleanupMode -RegPath $reg) -eq 'OnExit') 'nothing set: Clean on exit, the default as before'
$script:RegValues = @{ CleanTempOnExit = 0 }
Assert-That ((Get-DATTempCleanupMode -RegPath $reg) -eq 'Keep') 'the old toggle off: Keep temporary files'
$script:RegValues = @{ CleanTempOnExit = 1 }
Assert-That ((Get-DATTempCleanupMode -RegPath $reg) -eq 'OnExit') 'the old toggle on: Clean on exit'
$script:RegValues = @{ CleanTempOnExit = 1; TempCleanupMode = 'AfterEachModel' }
Assert-That ((Get-DATTempCleanupMode -RegPath $reg) -eq 'AfterEachModel') 'the choice wins over the old toggle'
$script:RegValues = @{ CleanTempOnExit = 0; TempCleanupMode = 'Sometimes' }
Assert-That ((Get-DATTempCleanupMode -RegPath $reg) -eq 'Keep') 'an unknown choice falls back to the old toggle'

Write-Host 'Which builds clean after each model'
$script:RegValues = $null
Assert-That ((Test-DATCleanTempEachModel -RegPath $reg -RunningMode 'Configuration Manager') -eq $false) 'not by default: Clean on exit cleans only at the end, as before'
Assert-That ((Test-DATCleanTempEachModel -RegPath $reg -RunningMode 'Configuration Manager' -Mode 'AfterEachModel') -eq $true) 'Clean after each model passed by the caller'
Assert-That ((Test-DATCleanTempEachModel -RegPath $reg -RunningMode 'Configuration Manager' -Mode 'OnExit') -eq $false) 'not Clean on exit passed by the caller'
$script:RegValues = @{ TempCleanupMode = 'AfterEachModel' }
Assert-That ((Test-DATCleanTempEachModel -RegPath $reg -RunningMode 'Intune') -eq $true) 'Clean after each model in the registry'
Assert-That ((Test-DATCleanTempEachModel -RegPath $reg -RunningMode 'Download Only' -Mode 'AfterEachModel') -eq $false) 'never in Download Only'

Write-Host 'The window and scheduled builds'
$root = Join-Path $PSScriptRoot '..\Driver Automation Tool'
[xml]$xaml = Get-Content -Raw -LiteralPath (Join-Path $root 'UI\MainWindow.xaml')
$combo = $xaml.SelectNodes('//*') | Where-Object { $_.Name -eq 'cmb_TempCleanupMode' }
$tags = @($combo.ChildNodes | ForEach-Object { $_.Tag })
Assert-That (($tags -join ',') -eq 'Keep,OnExit,AfterEachModel') 'the menu has the three choices'
Assert-That ((@($combo.ChildNodes | Where-Object { $_.IsSelected -eq 'True' }).Tag) -eq 'OnExit') 'Clean on exit is selected until a choice is restored'
Assert-That (@($xaml.SelectNodes('//*') | Where-Object { $_.Name -eq 'chk_CleanTempOnExit' }).Count -eq 0) 'the old toggle is gone'
$ui = Get-Content -Raw -LiteralPath (Join-Path $root 'UI\MainApplication.ps1')
Assert-That ($ui -match 'Set-DATRegistryValue -Name "CleanTempOnExit" -Value \$\(if \(\$mode -eq ''Keep''\) \{ 0 \} else \{ 1 \}\)') 'the window still writes CleanTempOnExit with the choice'
Assert-That ($ui -match '-CleanTempOnExit \$schedCleanTemp -TempCleanupMode \$schedCleanupMode') 'a scheduled build gets both'
$headless = Get-Content -Raw -LiteralPath (Join-Path $root 'Start-DATHeadlessBuild.ps1')
$line = [regex]::Match($headless, "\`$processingParams\['TempCleanupMode'\] = (.+)").Groups[1].Value
foreach ($case in @(
        @{ Config = [pscustomobject]@{ CleanTempOnExit = $true }; Want = 'OnExit'; What = 'a scheduled build made before the choice cleans at the end only' },
        @{ Config = [pscustomobject]@{ CleanTempOnExit = $false }; Want = 'Keep'; What = 'or keeps the files' },
        @{ Config = [pscustomobject]@{ CleanTempOnExit = $true; TempCleanupMode = 'AfterEachModel' }; Want = 'AfterEachModel'; What = 'a new one follows the choice' })) {
    $config = $case.Config
    Assert-That ((Invoke-Expression $line) -eq $case.Want) $case.What
}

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
