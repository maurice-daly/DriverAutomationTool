<#
    Tests for the integrity check of a Dell DUP (Invoke-DATDellLatestComponent): a DUP without a
    hash to check against is only extracted when Dell signed it. The signature check and the
    extraction are replaced by stand-ins, so the test starts no program.
    Plain PowerShell, no Pester needed. Runs offline in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\DellDupSignature.Tests.ps1
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
$needed = 'Invoke-DATDellLatestComponent'
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($needed -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

$script:DATDellFlashPublishers = @('Dell Technologies Inc*', 'Dell Inc*', 'Dell Computer Corporation')
function Write-DATLogEntry { param($Value, $Severity, [switch]$UpdateUI) }
$script:SignatureChecks = [System.Collections.Generic.List[string]]::new()
function Test-DATFileSignature {
    param ($FilePath, $AllowedPublishers, $Context, [switch]$Quiet)
    $script:SignatureChecks.Add([IO.Path]::GetFileName($FilePath))
    $script:Signed
}

$work = Join-Path ([IO.Path]::GetTempPath()) ("DATDellSignature-" + [guid]::NewGuid().ToString('N'))
try {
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
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failed -gt 0) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
