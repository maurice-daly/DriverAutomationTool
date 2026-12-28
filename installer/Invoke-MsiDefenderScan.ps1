[CmdletBinding()]
param ([string]$MsiPath)

function Invoke-DefenderWmiSchemaRepair {
    if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
        throw 'Defender WMI schema repair is restricted to GitHub-hosted runners.'
    }

    $platformRoot = Join-Path $env:ProgramData 'Microsoft\Windows Defender\Platform'
    $mpCmdRun = $null
    if (Test-Path -LiteralPath $platformRoot -PathType Container) {
        $versions = @(Get-ChildItem -LiteralPath $platformRoot -Directory | Sort-Object Name -Descending)
        foreach ($version in $versions) {
            $candidate = Join-Path $version.FullName 'MpCmdRun.exe'
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                $mpCmdRun = $candidate
                break
            }
        }
    }
    if (-not $mpCmdRun) {
        $mpCmdRun = Join-Path $env:ProgramFiles 'Windows Defender\MpCmdRun.exe'
    }
    if (-not (Test-Path -LiteralPath $mpCmdRun -PathType Leaf)) {
        throw 'Microsoft Defender MpCmdRun.exe was not found in a documented location.'
    }

    $signature = Get-AuthenticodeSignature -LiteralPath $mpCmdRun -ErrorAction Stop
    if ($signature.Status -ne 'Valid' -or $null -eq $signature.SignerCertificate -or
        $signature.SignerCertificate.Subject -notmatch '(^|,\s*)O=Microsoft Corporation(,|$)') {
        throw "Microsoft Defender executable has an invalid or unexpected signature: $mpCmdRun"
    }

    Write-Host "Attempting Defender WMI schema registration using $mpCmdRun."
    & $mpCmdRun -RegisterWmiSchema
    if ($LASTEXITCODE -ne 0) {
        throw "Defender WMI schema registration failed with exit code $LASTEXITCODE."
    }
}

function Start-DefenderServiceAfterUnavailable {
    if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
        throw 'Defender service recovery is restricted to GitHub-hosted runners.'
    }

    $service = Get-Service -Name 'WinDefend' -ErrorAction Stop
    if ($service.Status -eq 'Running') {
        throw 'Defender reported its service unavailable even though WinDefend is running; refusing to restart it.'
    }
    if ($service.Status -ne 'Stopped') {
        throw "Cannot safely start WinDefend from state '$($service.Status)'."
    }

    Write-Warning 'WinDefend is stopped after a Defender service-unavailable error; attempting one start on the disposable hosted runner.'
    Start-Service -Name 'WinDefend' -ErrorAction Stop
    $service = Get-Service -Name 'WinDefend' -ErrorAction Stop
    if ($service.Status -ne 'Running') {
        throw "WinDefend did not reach Running state; current state is '$($service.Status)'."
    }
}

function Invoke-MsiDefenderScan {
    param ([Parameter(Mandatory)][string]$Path)

    $ErrorActionPreference = 'Stop'
    if (-not (Get-Command Start-MpScan -ErrorAction SilentlyContinue) -or
        -not (Get-MpComputerStatus -ErrorAction Stop).AntivirusEnabled) {
        throw 'Microsoft Defender is not available on this runner.'
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "MSI to scan was not found: $Path"
    }
    $Path = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    $originalHash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash
    $repairAttempted = $false
    try {
        Update-MpSignature -ErrorAction Stop
    } catch {
        $updateError = $_
        $errorDetails = "ID=$($updateError.FullyQualifiedErrorId); HRESULT=0x$('{0:X8}' -f $updateError.Exception.HResult)"
        $isProviderFailure = $updateError.FullyQualifiedErrorId -match '(?i)^HRESULT 0x(800706be|80041013),Update-MpSignature(?:,|$)'
        $isObservedRpcFailure = $updateError.Exception.Message.Trim() -eq 'The remote procedure call failed.'
        $isServiceUnavailable = $updateError.FullyQualifiedErrorId -match '(?i)^HRESULT 0x800106ba,Update-MpSignature(?:,|$)'
        if (-not ($isProviderFailure -or $isObservedRpcFailure -or $isServiceUnavailable)) {
            throw "Microsoft Defender signature update failed; schema repair was not attempted: $($updateError.Exception.Message) ($errorDetails)"
        }
        if ($isProviderFailure -or $isObservedRpcFailure) {
            Write-Warning "Defender signature update failed; attempting one schema repair: $($updateError.Exception.Message) ($errorDetails)"
            $repairAttempted = $true
            try {
                Invoke-DefenderWmiSchemaRepair
            } catch {
                throw "Defender schema repair after signature update failure failed: $($_.Exception.Message) (original update: $errorDetails)"
            }
        }
        if ($isServiceUnavailable) {
            try {
                Start-DefenderServiceAfterUnavailable
            } catch {
                throw "Defender service recovery failed after signature update failure: $($_.Exception.Message) (original update: $errorDetails)"
            }
        }
        try {
            Update-MpSignature -ErrorAction Stop
        } catch {
            $retryError = $_
            $retryDetails = "ID=$($retryError.FullyQualifiedErrorId); HRESULT=0x$('{0:X8}' -f $retryError.Exception.HResult)"
            $retryIsServiceUnavailable = $retryError.FullyQualifiedErrorId -match '(?i)^HRESULT 0x800106ba,Update-MpSignature(?:,|$)'
            if (-not $retryIsServiceUnavailable -or $isServiceUnavailable) {
                throw "Microsoft Defender signature update failed after recovery: $($retryError.Exception.Message) ($retryDetails; original update: $errorDetails)"
            }
            try {
                Start-DefenderServiceAfterUnavailable
                Update-MpSignature -ErrorAction Stop
            } catch {
                throw "Microsoft Defender signature update failed after service recovery: $($_.Exception.Message) (ID=$($_.FullyQualifiedErrorId); original update: $errorDetails)"
            }
        }
    }

    try {
        Start-MpScan -ScanType CustomScan -ScanPath $Path -ErrorAction Stop
    } catch {
        if ($repairAttempted) {
            throw "Defender scan failed after an earlier schema repair; no second repair attempted: $($_.Exception.Message) (ID=$($_.FullyQualifiedErrorId))"
        }
        if ($_.FullyQualifiedErrorId -notmatch '(?i)^HRESULT 0x80041013,Start-MpScan') {
            throw "Defender scan failed; schema repair was not attempted: $($_.Exception.Message)"
        }
        Write-Warning "Defender scan reported provider load failure; attempting one schema repair. $($_.Exception.Message)"
        $repairAttempted = $true
        Invoke-DefenderWmiSchemaRepair
        try {
            Start-MpScan -ScanType CustomScan -ScanPath $Path -ErrorAction Stop
        } catch {
            throw "Defender scan failed after schema repair: $($_.Exception.Message)"
        }
    }

    $threats = @(Get-MpThreatDetection -ErrorAction Stop | Where-Object { $_.Resources -match [regex]::Escape($Path) })
    if ($threats.Count -gt 0) {
        $threats | Format-List
        throw 'Microsoft Defender reported a threat in the MSI.'
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf) -or
        (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash -ne $originalHash) {
        throw 'MSI disappeared or changed during the Defender scan.'
    }
    Write-Host 'Microsoft Defender scan and threat-history check completed successfully.'
}

if ($MyInvocation.InvocationName -ne '.') {
    $ErrorActionPreference = 'Stop'
    if (-not $MsiPath) {
        $packages = @(Get-ChildItem -LiteralPath (Join-Path $env:GITHUB_WORKSPACE 'output') -Filter '*.msi' -File)
        if ($packages.Count -ne 1) {
            throw "Expected exactly one MSI to scan; found $($packages.Count)."
        }
        $MsiPath = $packages[0].FullName
    }
    Invoke-MsiDefenderScan -Path $MsiPath
}
