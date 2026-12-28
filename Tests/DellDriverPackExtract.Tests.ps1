<#
    Tests for the extraction of a model's driver pack with the support page on: Expand-DATDellDriverPack
    runs the pack through Invoke-DATLatestDriverExtract (Dell's log, a second pass through a short
    working folder, 7-Zip), says why when nothing extracted, and the build counts a pack that could
    not be read as an incomplete build.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\DellDriverPackExtract.Tests.ps1
    Nothing is downloaded or run: the download, the signature check and the extraction are stand-ins.
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($f.Name -eq 'Expand-DATDellDriverPack') { . ([scriptblock]::Create($f.Extent.Text)) }
}
$buildText = ($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-DATDellLatestDriverPackage' }, $false) | Select-Object -First 1).Extent.Text

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}
$script:Log = [System.Collections.Generic.List[string]]::new()
function Write-DATLogEntry { param($Value, $Severity, [switch]$UpdateUI) $script:Log.Add("$Value") }
function Test-DATFileSignature { param($FilePath, $AllowedPublishers, $Context) $true }
$script:DATDellFlashPublishers = @('Dell*')

$root = Join-Path ([IO.Path]::GetTempPath()) ("dat-pack-" + [guid]::NewGuid())
$packDir = Join-Path $root 'DriverPack'
New-Item -Path $packDir -ItemType Directory -Force | Out-Null
$packName = 'PB14250-CP3D4_Win11_1.0_A09.exe'
# The download: writes the pack file
function Invoke-DATContentDownload { param($DownloadURL, $DownloadDestination) [IO.File]::WriteAllText((Join-Path $DownloadDestination $packName), 'pack') }
$md5 = [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('pack'))) -replace '-', ''
$pack = [pscustomobject]@{ Identifier = 'CP3D4'; Version = 'A09'; Date = [datetime]'2026-10-01'; Path = "FOLDER1/1/$packName"; MD5 = $md5 }

$script:Extract = $null
$script:ExtractArgs = $null
function Invoke-DATLatestDriverExtract {
    param($OEM, $PackagePath, $Destination, $ArgumentTemplate, $LogPath, [switch]$SevenZipFallback)
    $script:ExtractArgs = [pscustomobject]@{ Template = $ArgumentTemplate; LogPath = $LogPath; SevenZip = [bool]$SevenZipFallback; Package = $PackagePath }
    $script:Extract
}

Write-Host 'The pack extracts on the first pass'
$script:Extract = [pscustomobject]@{ InfCount = 120; ExitCode = 0; FallbackMethod = ''; Reason = '' }
$script:Log.Clear()
Expand-DATDellDriverPack -Pack $pack -Url 'https://downloads.dell.com/x' -PackDirectory $packDir -Destination (Join-Path $root 'Extracted')
Assert-That ($script:ExtractArgs.Template -eq '/s /e="{TARGET}" /l="{LOG}"') 'it runs with Dell''s extract switches and a log'
Assert-That ($script:ExtractArgs.LogPath -eq (Join-Path $packDir 'PB14250-CP3D4_Win11_1.0_A09.packlog.txt')) 'Dell''s log lands beside the pack'
Assert-That ($script:ExtractArgs.SevenZip) 'the 7-Zip fallback is on'
Assert-That (@($script:Log | Where-Object { $_ -like '*second pass*' -or $_ -like '*7-Zip*' }).Count -eq 0) 'nothing is logged about a fallback'

Write-Host 'The pack extracts on the second pass'
$script:Extract = [pscustomobject]@{ InfCount = 120; ExitCode = 1; FallbackMethod = 'ShortPath'; Reason = '' }
$script:Log.Clear()
Expand-DATDellDriverPack -Pack $pack -Url 'https://downloads.dell.com/x' -PackDirectory $packDir -Destination (Join-Path $root 'Extracted')
Assert-That (@($script:Log | Where-Object { $_ -like '*CP3D4 extracted on the second pass*exit code of the first pass 1*' }).Count -eq 1) 'the log says it took the second pass and the first exit code'
$script:Extract = [pscustomobject]@{ InfCount = 120; ExitCode = 1; FallbackMethod = '7Zip'; Reason = '' }
$script:Log.Clear()
Expand-DATDellDriverPack -Pack $pack -Url 'https://downloads.dell.com/x' -PackDirectory $packDir -Destination (Join-Path $root 'Extracted')
Assert-That (@($script:Log | Where-Object { $_ -like '*CP3D4 extracted with 7-Zip*' }).Count -eq 1) 'or 7-Zip'

Write-Host 'Nothing extracts'
$script:Extract = [pscustomobject]@{ InfCount = 0; ExitCode = 1; FallbackMethod = ''; Reason = 'package log: Error 5 access denied' }
$err = $null
try { Expand-DATDellDriverPack -Pack $pack -Url 'https://downloads.dell.com/x' -PackDirectory $packDir -Destination (Join-Path $root 'Extracted') } catch { $err = $_.Exception.Message }
Assert-That ($err -like 'the driver pack CP3D4 did not extract (exit code 1): package log: Error 5 access denied*') 'it throws with the exit code and the reason'
Assert-That ($err -like '*Dell''s log: *packlog.txt') 'and names Dell''s log'

Write-Host 'A pack that could not be read makes the build incomplete'
Assert-That ($buildText -match '\$packReadFailed = \$false') 'the flag starts off'
Assert-That ($buildText -match '(?s)catch \{.{0,400}\$packReadFailed = \$true.{0,600}Add-DATDriverDownloadFailure') 'a failed read sets it and is listed in View Failures'
Assert-That ($buildText -match 'if \(\$packReadFailed\) \{ \$failedComponents = .*\+ 1; \$total\+\+ \}') 'and counts as a component that staged no drivers'
$iFlag = $buildText.IndexOf('if ($packReadFailed)'); $iGlobal = $buildText.IndexOf('$global:DATLatestBuildIncomplete = [Math]::Max(0, [int]$failedComponents)')
Assert-That ($iFlag -gt 0 -and $iFlag -lt $iGlobal) 'before the build reports how many components failed'

Remove-Item -LiteralPath $root -Recurse -Force
Write-Host ''
if ($script:failed -gt 0) { Write-Host "$script:failed check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All checks passed'
