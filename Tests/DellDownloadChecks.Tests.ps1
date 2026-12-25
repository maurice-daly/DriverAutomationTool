<#
    Tests for the checks on Dell downloads of a support page build: the driver pack for the report
    goes through Invoke-DATContentDownload (so it follows the Download Engine setting), an .exe pack
    is only run when Dell signed it, a .cab pack needs the catalog's MD5, a DUP without a hash
    to check is only extracted when Dell signed it, and a file that is not an .exe is never run.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\DellDownloadChecks.Tests.ps1
    The downloads, the signature check and the extraction are replaced by stand-ins, so the test
    runs offline and starts no program.
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
$needed = 'Get-DATDellDriverPackContent', 'Expand-DATDellDriverPack', 'Invoke-DATDellLatestComponent'
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($needed -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
$script:DATDellFlashPublishers = @('Dell Technologies Inc*', 'Dell Inc*', 'Dell Computer Corporation')
function Write-DATLogEntry { param($Value, $Severity, [switch]$UpdateUI) }
# The toggle, Dell: latest versions from Dell's support page
$script:Source = 'SupportPage'
function Get-DATDellLatestDriverSource { $script:Source }
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

# Stand-ins: the download writes a file, the signature check answers $script:Signed
$script:Downloads = [System.Collections.Generic.List[string]]::new()
$script:SignatureChecks = [System.Collections.Generic.List[string]]::new()
$script:Signed = $true
function Invoke-DATContentDownload {
    param ($DownloadDestination, $DownloadURL)
    $script:Downloads.Add($DownloadURL)
    $leaf = [IO.Path]::GetFileName(([Uri]$DownloadURL).AbsolutePath)
    Set-Content -LiteralPath (Join-Path $DownloadDestination $leaf) -Value 'payload' -NoNewline
}
function Test-DATFileSignature {
    param ($FilePath, $AllowedPublishers, $Context, [switch]$Quiet)
    $script:SignatureChecks.Add([IO.Path]::GetFileName($FilePath))
    $script:Signed
}
# The real Start-Process is never reached in these cases; this one fails the test if it is
function Start-Process { $script:Started = $true; throw 'Start-Process was called' }

$payloadMd5 = [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::ASCII.GetBytes('payload'))) -replace '-', ''
function New-Catalog([string]$Path, [string]$Md5) {
    [xml]@"
<DriverPackManifest>
  <DriverPackage releaseID="ABCDE" dellVersion="A05" dateTime="2026-12-01T00:00:00" path="FOLDER1/1/$Path" hashMD5="$Md5" size="1">
    <SupportedSystems><Brand><Model name="Latitude 5440" systemID="0C00" /></Brand></SupportedSystems>
    <SupportedOperatingSystems><OperatingSystem osCode="Windows11" osArch="x64" /></SupportedOperatingSystems>
  </DriverPackage>
</DriverPackManifest>
"@
}
$work = Join-Path ([IO.Path]::GetTempPath()) ("DATDellChecks-" + [guid]::NewGuid().ToString('N'))
New-Item -Path $work -ItemType Directory -Force | Out-Null
$packArgs = @{ Model = 'Latitude 5440'; SystemSKUs = @('0C00'); WindowsVersion = 'Windows 11'; WorkDirectory = $work }

try {
    Write-Host 'Driver pack (.exe) not signed by Dell'
    $global:DellModelXML = New-Catalog 'Latitude-5440-ABCDE_A05.exe' $payloadMd5
    $script:Signed = $false; $script:Started = $false; $script:Downloads.Clear(); $script:SignatureChecks.Clear()
    $err = $null
    try { Get-DATDellDriverPackContent @packArgs | Out-Null } catch { $err = $_.Exception.Message }
    Assert-That ($err -like '*not signed by Dell*') 'the pack is refused'
    Assert-That (-not $script:Started) 'the pack is not run'
    Assert-That ($script:SignatureChecks -contains 'Latitude-5440-ABCDE_A05.exe') 'its signature was checked'
    Assert-That ($script:Downloads.Count -eq 1 -and $script:Downloads[0] -eq 'https://downloads.dell.com/FOLDER1/1/Latitude-5440-ABCDE_A05.exe') 'only the pack is downloaded, through Invoke-DATContentDownload'

    Write-Host 'The pack file is kept for the next build, and an older pack file is removed'
    $packDir = Join-Path $work 'DriverPack'
    Assert-That (Test-Path -LiteralPath (Join-Path $packDir 'Latitude-5440-ABCDE_A05.exe')) 'the pack file is kept in WorkDirectory\DriverPack'
    Set-Content -LiteralPath (Join-Path $packDir 'Latitude-5440-ABCDE_A04.exe') -Value 'old'
    try { Get-DATDellDriverPackContent @packArgs | Out-Null } catch { }
    Assert-That (-not (Test-Path -LiteralPath (Join-Path $packDir 'Latitude-5440-ABCDE_A04.exe'))) 'the older pack file is removed'

    Write-Host 'Driver pack whose MD5 does not match the catalog'
    $global:DellModelXML = New-Catalog 'Latitude-5440-ABCDE_A05.exe' ('0' * 32)
    $script:Signed = $true; $script:SignatureChecks.Clear()
    $err = $null
    try { Get-DATDellDriverPackContent @packArgs | Out-Null } catch { $err = $_.Exception.Message }
    Assert-That ($err -like "*MD5*does not match*") 'the pack is refused'
    Assert-That ($script:SignatureChecks.Count -eq 0) 'the MD5 is checked before anything else'
    Assert-That (-not (Test-Path -LiteralPath (Join-Path $packDir 'Latitude-5440-ABCDE_A05.exe'))) 'the file that failed the MD5 is removed, so it is not kept for the next build'

    Write-Host 'Driver pack (.cab) without an MD5 in the catalog'
    $global:DellModelXML = New-Catalog 'Latitude-5440-ABCDE_A05.cab' ''
    $err = $null
    try { Get-DATDellDriverPackContent @packArgs | Out-Null } catch { $err = $_.Exception.Message }
    Assert-That ($err -like '*no MD5*') 'the pack is refused, as a cab carries no signature to fall back on'

    Write-Host 'DUP checks'
    $dupDir = Join-Path $work 'dups'
    New-Item -Path $dupDir -ItemType Directory -Force | Out-Null
    $script:Failures = [System.Collections.Generic.List[string]]::new()
    $script:Extracted = [System.Collections.Generic.List[string]]::new()
    function Add-DATDriverDownloadFailure { param ($OEM, $Model, $Driver, $Reason) $script:Failures.Add("$Driver|$Reason") }
    function Get-DATVerificationHash { param ($FilePath, $Algorithm) if ($Algorithm -eq 'SHA256') { 'AA' } else { $null } }
    function Get-DATLatestStagingName { param ($FileName) [IO.Path]::GetFileNameWithoutExtension($FileName) }
    function Set-DATDriverPackExplorerStatus { param ($Message) }
    # Stops the component right after the checks; the extraction itself is not under test
    function Invoke-DATLatestDriverExtract { param ($OEM, $PackagePath) $script:Extracted.Add([IO.Path]::GetFileName($PackagePath)); throw 'extract reached' }
    $runDup = {
        param ($Dup)
        Set-Content -LiteralPath (Join-Path $dupDir $Dup.FileName) -Value 'x'
        try {
            Invoke-DATDellLatestComponent -dup $Dup -dupDir $dupDir -stagingDir $work -Model 'Latitude 5440' `
                -dellComponents $null -extractedIdentifiers $null -nonDriverIdentifiers $null
        } catch { if ($_.Exception.Message -ne 'extract reached') { throw } }
    }

    $script:Signed = $false; $script:SignatureChecks.Clear()
    & $runDup ([pscustomobject]@{ Name = 'No hash, unsigned'; FileName = 'A_NOHASH.EXE'; Hash = $null; HashAlgorithm = $null })
    Assert-That ($script:Extracted -notcontains 'A_NOHASH.EXE') 'an unsigned DUP without a hash is not extracted'
    Assert-That (@($script:Failures | Where-Object { $_ -like 'No hash, unsigned|*not signed by Dell*' }).Count -eq 1) 'and it is listed as a failure'
    Assert-That (-not (Test-Path -LiteralPath (Join-Path $dupDir 'A_NOHASH.EXE'))) 'and the file is removed'

    & $runDup ([pscustomobject]@{ Name = 'Hash not computed, unsigned'; FileName = 'B_MD5.EXE'; Hash = 'BB'; HashAlgorithm = 'MD5' })
    Assert-That ($script:Extracted -notcontains 'B_MD5.EXE') 'an unsigned DUP whose hash could not be computed is not extracted'

    $script:Signed = $true
    & $runDup ([pscustomobject]@{ Name = 'No hash, signed'; FileName = 'C_SIGNED.EXE'; Hash = $null; HashAlgorithm = $null })
    Assert-That ($script:Extracted -contains 'C_SIGNED.EXE') 'a DUP signed by Dell without a hash is extracted'

    $script:Signed = $false; $script:SignatureChecks.Clear()
    & $runDup ([pscustomobject]@{ Name = 'Hash matches'; FileName = 'D_HASH.EXE'; Hash = 'aa'; HashAlgorithm = 'SHA256' })
    Assert-That ($script:Extracted -contains 'D_HASH.EXE') 'a DUP whose hash matches is extracted'
    Assert-That ($script:SignatureChecks -notcontains 'D_HASH.EXE') 'without a signature check'

    & $runDup ([pscustomobject]@{ Name = 'Hash differs'; FileName = 'E_BAD.EXE'; Hash = 'FF'; HashAlgorithm = 'SHA256' })
    Assert-That ($script:Extracted -notcontains 'E_BAD.EXE') 'a DUP whose hash differs is not extracted'

    # The zipped DW5820e Customer Kit Tool (Latitude 5430) passed its hash check and was then run
    & $runDup ([pscustomobject]@{ Name = 'Customer Kit Tool'; FileName = 'DW5820e CUSTKIT TOOL V1.8.zip'; Hash = 'aa'; HashAlgorithm = 'SHA256' })
    Assert-That ($script:Extracted -notcontains 'DW5820e CUSTKIT TOOL V1.8.zip') 'a file that is not an .exe is not run, even when its hash matches'
    Assert-That (@($script:Failures | Where-Object { $_ -like 'Customer Kit Tool|*Not a Dell Update Package*' }).Count -eq 1) 'and it is listed as a failure'

    Write-Host 'With the toggle off'
    $script:Source = 'DCU'; $script:Extracted.Clear()
    & $runDup ([pscustomobject]@{ Name = 'Not an exe, hash matches'; FileName = 'F_TOOL.zip'; Hash = 'aa'; HashAlgorithm = 'SHA256' })
    Assert-That ($script:Extracted -contains 'F_TOOL.zip') 'a file whose hash matches is handled as upstream does, whatever its format'
    & $runDup ([pscustomobject]@{ Name = 'No hash, unsigned, toggle off'; FileName = 'G_NOHASH.EXE'; Hash = $null; HashAlgorithm = $null })
    Assert-That ($script:Extracted -notcontains 'G_NOHASH.EXE') 'an unsigned DUP without a hash is still not extracted (a fix, always on)'
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Variable -Name DellModelXML -Scope Global -ErrorAction SilentlyContinue
}

if ($script:failed -gt 0) { Write-Host "$script:failed failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
