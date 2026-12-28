$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Import-Module Microsoft.PowerShell.Utility
Import-Module Microsoft.PowerShell.Management
. (Join-Path $repoRoot 'installer\Invoke-MsiDefenderScan.ps1')
$actualRepair = ${function:Invoke-DefenderWmiSchemaRepair}
$actualServiceRecovery = ${function:Start-DefenderServiceAfterUnavailable}

function Get-MpComputerStatus { [CmdletBinding()]param() return [pscustomobject]@{ AntivirusEnabled = $script:enabled } }
function Update-MpSignature {
    [CmdletBinding()]param()
    $script:updateCalls++
    $failure = $script:updateErrors[$script:updateCalls - 1]
    if ($failure) {
        if ($script:serviceStopsOnUpdateRetry -and $script:updateCalls -eq 2) {
            $script:defenderServiceStatus = 'Stopped'
        }
        $errorRecord = [System.Management.Automation.ErrorRecord]::new(
            [System.Exception]::new($failure.Message), $failure.Id,
            [System.Management.Automation.ErrorCategory]::NotSpecified, $null
        )
        throw $errorRecord
    }
}
function Test-Path { [CmdletBinding()]param($LiteralPath, $PathType) return $script:fileExists }
function Resolve-Path {
    [CmdletBinding()]param($LiteralPath)
    if ($LiteralPath -notin @('C:\mock\package.msi', '.\output\package.msi')) { throw 'unexpected path to resolve' }
    return [pscustomobject]@{ ProviderPath = 'C:\mock\package.msi' }
}
function Get-FileHash {
    [CmdletBinding()]param($LiteralPath, $Algorithm)
    $script:hashCalls++
    if ($script:hashChanged -and $script:hashCalls -gt 1) { return [pscustomobject]@{ Hash = 'changed' } }
    return [pscustomobject]@{ Hash = 'original' }
}
function Start-MpScan {
    [CmdletBinding()]param($ScanType, $ScanPath)
    if ($ScanType -ne 'CustomScan' -or $ScanPath -ne 'C:\mock\package.msi') {
        throw 'unexpected scan target or type'
    }
    $script:scanCalls++
    $id = $script:scanErrors[$script:scanCalls - 1]
    if ($id) {
        $errorRecord = [System.Management.Automation.ErrorRecord]::new(
            [System.Exception]::new('simulated scan failure'), $id,
            [System.Management.Automation.ErrorCategory]::NotSpecified, $null
        )
        throw $errorRecord
    }
}
function Get-MpThreatDetection {
    [CmdletBinding()]param()
    $script:threatCalls++
    if ($script:threatFails) { throw 'threat query failed' }
    if ($script:detected) { return [pscustomobject]@{ Resources = @('file:C:\mock\package.msi') } }
}
function Get-Service {
    [CmdletBinding()]param([string]$Name)
    if ($Name -ne 'WinDefend') { throw "unexpected service: $Name" }
    return [pscustomobject]@{ Status = $script:defenderServiceStatus }
}
function Start-Service {
    [CmdletBinding()]param([string]$Name)
    if ($Name -ne 'WinDefend') { throw "unexpected service: $Name" }
    $script:defenderServiceStartCalls++
    if ($script:serviceStartFails) { throw 'service start failed' }
    $script:defenderServiceStatus = 'Running'
}
function Invoke-DefenderWmiSchemaRepair {
    $script:repairCalls++
    if ($script:repairFails) { throw 'schema repair failed' }
}
function Reset-Mocks {
    $script:enabled = $true
    $script:fileExists = $true
    $script:hashChanged = $false
    $script:updateErrors = @($null, $null, $null)
    $script:scanErrors = @('', '')
    $script:repairFails = $false
    $script:threatFails = $false
    $script:detected = $false
    $script:scanCalls = 0
    $script:updateCalls = 0
    $script:repairCalls = 0
    $script:threatCalls = 0
    $script:hashCalls = 0
    $script:defenderServiceStatus = 'Stopped'
    $script:defenderServiceStartCalls = 0
    $script:serviceStartFails = $false
    $script:serviceStopsOnUpdateRetry = $false
}
function Assert-Equal {
    param ($Actual, $Expected, [string]$Description)
    if ($Actual -ne $Expected) { throw "FAILED: $Description (expected '$Expected', got '$Actual')" }
    Write-Host "PASS: $Description"
}
function Assert-Failure {
    param ([scriptblock]$Action, [string]$Message, [string]$Description)
    try { & $Action | Out-Null } catch {
        if ($_.Exception.Message -notlike "*$Message*") { throw "FAILED: $Description ($($_.Exception.Message))" }
        Write-Host "PASS: $Description"
        return
    }
    throw "FAILED: $Description did not fail"
}

$path = 'C:\mock\package.msi'
$providerError = 'HRESULT 0x80041013,Start-MpScan'
$rpcError = @{ Id = 'rpc'; Message = 'The remote procedure call failed.' }
$otherUpdateError = @{ Id = 'other'; Message = 'signature update failed' }
$originalActions = $env:GITHUB_ACTIONS
$originalRunner = $env:RUNNER_ENVIRONMENT
$env:GITHUB_ACTIONS = 'true'
$env:RUNNER_ENVIRONMENT = 'github-hosted'
Reset-Mocks
Invoke-MsiDefenderScan -Path $path
Assert-Equal $script:scanCalls 1 'clean scan runs once'
Assert-Equal $script:repairCalls 0 'clean scan never repairs'
Assert-Equal $script:threatCalls 1 'clean scan requires threat history'

Reset-Mocks
$script:scanErrors = @($providerError, '')
Invoke-MsiDefenderScan -Path $path
Assert-Equal $script:scanCalls 2 'provider failure retries the scan once'
Assert-Equal $script:repairCalls 1 'provider failure attempts one repair'
Assert-Equal $script:threatCalls 1 'repaired scan still requires threat history'

Reset-Mocks
$script:scanErrors = @($providerError, '')
$script:detected = $true
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'reported a threat' 'repair cannot hide a detected threat'

Reset-Mocks
$script:scanErrors = @('different error', '')
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'repair was not attempted' 'other scan errors fail closed'
Assert-Equal $script:repairCalls 0 'other errors never trigger repair'
Assert-Equal $script:threatCalls 0 'failed scan cannot pass via threat history'

Reset-Mocks
$script:scanErrors = @($providerError, $providerError)
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'scan failed after schema repair' 'retry failure fails closed'
Assert-Equal $script:repairCalls 1 'retry failure never causes a second repair'
Assert-Equal $script:threatCalls 0 'failed retry never queries threat history as a substitute'

Reset-Mocks
$script:scanErrors = @($providerError, '')
$script:repairFails = $true
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'schema repair failed' 'repair error fails closed'
Assert-Equal $script:scanCalls 1 'repair failure does not allow retry or success'

Reset-Mocks
$script:detected = $true
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'reported a threat' 'detected malware fails closed'

Reset-Mocks
$script:detected = $true
Assert-Failure { Invoke-MsiDefenderScan -Path '.\output\package.msi' } 'reported a threat' 'relative MSI path matches absolute threat resources'

Reset-Mocks
$script:threatFails = $true
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'threat query failed' 'threat query failure fails closed'

Reset-Mocks
$script:hashChanged = $true
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'disappeared or changed' 'modified MSI fails closed'

Reset-Mocks
$script:updateErrors = @($otherUpdateError, $null)
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'signature update failed' 'signature update failure fails closed'
Assert-Equal $script:repairCalls 0 'unrelated update error does not trigger repair'
Assert-Equal $script:scanCalls 0 'signature update failure prevents scan'

Reset-Mocks
$script:updateErrors = @($rpcError, $null)
Invoke-MsiDefenderScan -Path $path
Assert-Equal $script:updateCalls 2 'observed RPC failure retries the update once'
Assert-Equal $script:repairCalls 1 'observed RPC failure attempts one repair'
Assert-Equal $script:scanCalls 1 'successful update retry still requires the scan'
Assert-Equal $script:threatCalls 1 'successful update retry still requires threat history'

Reset-Mocks
$script:updateErrors = @($rpcError, @{ Id = 'HRESULT 0x800106ba,Update-MpSignature'; Message = 'service unavailable' }, $null)
Invoke-MsiDefenderScan -Path $path
Assert-Equal $script:updateCalls 3 'service-unavailable result after schema repair gets one service recovery retry'
Assert-Equal $script:repairCalls 1 'combined RPC and service recovery uses only one schema repair'
Assert-Equal $script:defenderServiceStartCalls 1 'service recovery starts WinDefend once'
Assert-Equal $script:scanCalls 1 'service recovery still requires a successful scan'

Reset-Mocks
$script:updateErrors = @(@{ Id = 'HRESULT 0x800106ba,Update-MpSignature'; Message = 'service unavailable' }, $null)
Invoke-MsiDefenderScan -Path $path
Assert-Equal $script:updateCalls 2 'service-unavailable update retries once after service recovery'
Assert-Equal $script:repairCalls 0 'service-unavailable update does not trigger schema repair'
Assert-Equal $script:defenderServiceStartCalls 1 'service-unavailable update starts WinDefend once'

Reset-Mocks
$serviceUnavailableError = @{ Id = 'HRESULT 0x800106ba,Update-MpSignature'; Message = 'service unavailable' }
$script:updateErrors = @($serviceUnavailableError, $serviceUnavailableError, $null)
$script:serviceStopsOnUpdateRetry = $true
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'signature update failed after recovery' 'service stopping again after retry fails closed'
Assert-Equal $script:defenderServiceStartCalls 1 'service stopping again does not trigger a second start'
Assert-Equal $script:updateCalls 2 'service stopping again does not trigger a third update'
Assert-Equal $script:scanCalls 0 'failed service recovery retry prevents scan'

Reset-Mocks
$script:updateErrors = @(@{ Id = 'HRESULT 0x800106ba,Update-MpSignature'; Message = 'service unavailable' }, $null)
$script:serviceStartFails = $true
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'service recovery failed' 'failed Defender service start fails closed'
Assert-Equal $script:scanCalls 0 'failed service start prevents scan'

Reset-Mocks
$script:updateErrors = @(@{ Id = 'HRESULT 0x800706BE,Update-MpSignature'; Message = 'RPC error' }, $null)
Invoke-MsiDefenderScan -Path $path
Assert-Equal $script:repairCalls 1 'specific RPC HRESULT triggers one repair'

Reset-Mocks
$script:updateErrors = @(@{ Id = 'HRESULT 0x80041013,Update-MpSignature'; Message = 'provider failed' }, $null)
Invoke-MsiDefenderScan -Path $path
Assert-Equal $script:updateCalls 2 'specific WMI update failure is retried once'
Assert-Equal $script:repairCalls 1 'specific WMI update failure triggers one repair'

Reset-Mocks
$script:updateErrors = @(@{ Id = 'other'; Message = 'The remote procedure call failed. Extra detail.' }, $null)
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'repair was not attempted' 'other messages do not trigger repair'
Assert-Equal $script:repairCalls 0 'unrecognized update message does not trigger repair'

Reset-Mocks
$script:updateErrors = @($rpcError, $rpcError)
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'signature update failed after recovery' 'update retry failure fails closed'
Assert-Equal $script:updateCalls 2 'failed update is attempted no more than twice'
Assert-Equal $script:repairCalls 1 'failed update retry does not repeat repair'
Assert-Equal $script:scanCalls 0 'failed update retry prevents scan'
Assert-Equal $script:threatCalls 0 'failed update retry prevents threat query'

Reset-Mocks
$script:updateErrors = @($rpcError, $null)
$script:repairFails = $true
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'schema repair after signature update failure failed' 'update repair failure fails closed'
Assert-Equal $script:updateCalls 1 'failed repair prevents update retry'
Assert-Equal $script:scanCalls 0 'failed update repair prevents scan'

Reset-Mocks
$script:updateErrors = @($rpcError, $null)
$script:scanErrors = @($providerError, '')
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'no second repair attempted' 'scan failure after update repair fails closed'
Assert-Equal $script:repairCalls 1 'update and scan share one repair budget'
Assert-Equal $script:scanCalls 1 'scan is not retried after update repair'
Assert-Equal $script:threatCalls 0 'failed scan after update repair prevents threat query'

Reset-Mocks
$script:enabled = $false
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'not available' 'disabled antivirus fails closed'

Reset-Mocks
$script:fileExists = $false
Assert-Failure { Invoke-MsiDefenderScan -Path $path } 'MSI to scan was not found' 'missing MSI fails closed'
Assert-Equal $script:scanCalls 0 'missing MSI prevents scan'

Reset-Mocks
$previousActions = $env:GITHUB_ACTIONS
$previousRunner = $env:RUNNER_ENVIRONMENT
try {
    $env:GITHUB_ACTIONS = 'false'
    $env:RUNNER_ENVIRONMENT = 'self-hosted'
    Assert-Failure { & $actualRepair } 'restricted to GitHub-hosted' 'repair refuses a non-hosted environment'
    $env:GITHUB_ACTIONS = 'true'
    Assert-Failure { & $actualRepair } 'restricted to GitHub-hosted' 'repair refuses a self-hosted runner'
    $env:GITHUB_ACTIONS = 'false'
    $env:RUNNER_ENVIRONMENT = 'github-hosted'
    Assert-Failure { & $actualRepair } 'restricted to GitHub-hosted' 'repair refuses execution outside GitHub Actions'
    Assert-Failure { & $actualServiceRecovery } 'restricted to GitHub-hosted' 'service recovery refuses execution outside GitHub Actions'

    function Get-ChildItem {
        [CmdletBinding()]param($LiteralPath, [switch]$Directory)
        return [pscustomobject]@{ Name = '4.18.1.1'; FullName = 'C:\mock\4.18.1.1' }
    }
    function Get-AuthenticodeSignature {
        [CmdletBinding()]param($LiteralPath)
        return $script:signature
    }
    $env:GITHUB_ACTIONS = 'true'
    $env:RUNNER_ENVIRONMENT = 'github-hosted'
    $script:defenderServiceStatus = 'Stopped'
    $script:defenderServiceStartCalls = 0
    & $actualServiceRecovery
    Assert-Equal $script:defenderServiceStartCalls 1 'hosted recovery starts a stopped Defender service'
    $script:defenderServiceStatus = 'Running'
    Assert-Failure { & $actualServiceRecovery } 'refusing to restart it' 'service recovery refuses to restart a running Defender service'
    Assert-Equal $script:defenderServiceStartCalls 1 'running Defender service is never restarted'
    $script:signature = [pscustomobject]@{
        Status = 'NotSigned'
        SignerCertificate = $null
    }
    Assert-Failure { & $actualRepair } 'invalid or unexpected signature' 'repair refuses an unsigned executable'
    $script:signature = [pscustomobject]@{
        Status = 'Valid'
        SignerCertificate = [pscustomobject]@{ Subject = 'CN=Other Publisher, O=Other Company' }
    }
    Assert-Failure { & $actualRepair } 'invalid or unexpected signature' 'repair refuses a non-Microsoft signer'
} finally {
    $env:GITHUB_ACTIONS = $previousActions
    $env:RUNNER_ENVIRONMENT = $previousRunner
}

$workflow = Get-Content -LiteralPath (Join-Path $repoRoot '.github\workflows\build-installer.yml') -Raw
if (-not $workflow.Contains('run: .\installer\Invoke-MsiDefenderScan.ps1') -or
    $workflow.IndexOf('name: Scan MSI with Microsoft Defender') -ge $workflow.IndexOf('name: Smoke test MSI lifecycle')) {
    throw 'FAILED: smoke test must remain after the Defender scan gate'
}
$env:GITHUB_ACTIONS = $originalActions
$env:RUNNER_ENVIRONMENT = $originalRunner
Write-Host 'PASS: workflow retains the Defender gate before the smoke test'
Write-Host 'Defender scan regression harness completed without invoking Defender or changing its settings.'
