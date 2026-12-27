$ErrorActionPreference = 'Stop'

if ($env:GITHUB_ACTIONS -ne 'true' -or
    $env:GITHUB_EVENT_NAME -ne 'pull_request' -or
    $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
    throw 'The MSI smoke test is restricted to GitHub-hosted pull request runners.'
}

$packages = @(Get-ChildItem -LiteralPath (Join-Path $env:GITHUB_WORKSPACE 'output') -Filter '*.msi' -File)
if ($packages.Count -ne 1) {
    throw "Expected exactly one MSI in output; found $($packages.Count)."
}
$upgradePackages = @(Get-ChildItem -LiteralPath (Join-Path $env:GITHUB_WORKSPACE 'output-upgrade') -Filter '*.msi' -File)
if ($upgradePackages.Count -ne 1) {
    throw "Expected exactly one upgrade fixture MSI in output-upgrade; found $($upgradePackages.Count)."
}

$installDirectory = Join-Path $env:ProgramFiles 'Driver Automation Tool'
if (Test-Path -LiteralPath $installDirectory) {
    throw "Refusing to overwrite an existing installation directory: $installDirectory"
}

$installer = New-Object -ComObject WindowsInstaller.Installer
function Get-MsiProductCode {
    param ([Parameter(Mandatory)][string]$MsiPath)
    $database = $null
    $view = $null
    $record = $null
    try {
        $database = $installer.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $installer, @($MsiPath, 0))
        $query = "SELECT ``Value`` FROM ``Property`` WHERE ``Property`` = 'ProductCode'"
        $view = $database.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $database, @($query))
        [void]$view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null)
        $record = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)
        if ($null -eq $record) { throw "MSI ProductCode is missing in $MsiPath." }
        $rawProductCode = $record.GetType().InvokeMember('StringData', 'GetProperty', $null, $record, @(1))
    } finally {
        if ($null -ne $view) { [void]$view.GetType().InvokeMember('Close', 'InvokeMethod', $null, $view, $null) }
        foreach ($object in @($record, $view, $database)) {
            if ($null -ne $object) { [void][System.Runtime.InteropServices.Marshal]::FinalReleaseComObject($object) }
        }
    }
    $guid = [guid]::Empty
    if (-not [guid]::TryParse($rawProductCode, [ref]$guid) -or $guid -eq [guid]::Empty) {
        throw "MSI ProductCode is invalid: $rawProductCode"
    }
    return $guid.ToString('B').ToUpperInvariant()
}

$currentProductCode = Get-MsiProductCode -MsiPath $packages[0].FullName
$upgradeProductCode = Get-MsiProductCode -MsiPath $upgradePackages[0].FullName

function Get-MsiProductState {
    param ([Parameter(Mandatory)][string]$ProductCode)
    return $installer.GetType().InvokeMember('ProductState', 'GetProperty', $null, $installer, @($ProductCode))
}

if ((Get-MsiProductState -ProductCode $currentProductCode) -ne -1 -or
    (Get-MsiProductState -ProductCode $upgradeProductCode) -ne -1) {
    throw 'Refusing to modify an existing MSI product.'
}

function Invoke-MsiExec {
    param ([string[]]$Arguments, [string]$Operation)

    $process = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\msiexec.exe') `
        -ArgumentList $Arguments -Wait -PassThru
    if ($process.ExitCode -ne 0) {
        throw "$Operation failed with msiexec exit code $($process.ExitCode)."
    }
}

$installAttempted = $false
$uninstallVerified = $false
$failure = $null
try {
    $installAttempted = $true
    Invoke-MsiExec -Operation 'upgrade fixture MSI install' -Arguments @(
        '/i', ('"{0}"' -f $upgradePackages[0].FullName), '/qn', '/norestart',
        '/l*v', ('"{0}"' -f (Join-Path $env:RUNNER_TEMP 'dat-msi-install.log'))
    )
    if ((Get-MsiProductState -ProductCode $upgradeProductCode) -ne 5) {
        throw "Upgrade fixture MSI product $upgradeProductCode is not installed."
    }

    New-Item -LiteralPath 'HKLM:\SOFTWARE\DriverAutomationTool' -Force | Out-Null
    Set-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\DriverAutomationTool' -Name 'UpgradeTestMarker' -Value 'PreserveDuringUpgrade'
    $programDataMarker = Join-Path $env:ProgramData 'DriverAutomationTool\UpgradeTestMarker.txt'
    New-Item -LiteralPath (Split-Path -Parent $programDataMarker) -ItemType Directory -Force | Out-Null
    Set-Content -LiteralPath $programDataMarker -Value 'PreserveDuringUpgrade'

    Invoke-MsiExec -Operation 'MSI upgrade' -Arguments @(
        '/i', ('"{0}"' -f $packages[0].FullName), '/qn', '/norestart',
        '/l*v', ('"{0}"' -f (Join-Path $env:RUNNER_TEMP 'dat-msi-upgrade.log'))
    )
    if ((Get-MsiProductState -ProductCode $upgradeProductCode) -ne -1) {
        throw "Upgrade fixture product $upgradeProductCode remains registered after upgrade."
    }
    if ((Get-MsiProductState -ProductCode $currentProductCode) -ne 5) {
        throw "Current MSI product $currentProductCode is not installed after upgrade."
    }
    foreach ($relative in @(
        'Start-DriverAutomationTool.ps1',
        'Modules\DriverAutomationToolCore\DriverAutomationToolCore.psd1',
        'UI\MainApplication.ps1'
    )) {
        if (-not (Test-Path -LiteralPath (Join-Path $installDirectory $relative) -PathType Leaf)) {
            throw "Installed file is missing: $relative"
        }
    }

    if ((Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\DriverAutomationTool' -Name 'UpgradeTestMarker').UpgradeTestMarker -ne 'PreserveDuringUpgrade') {
        throw 'DAT registry settings were not preserved during upgrade.'
    }
    if (-not (Test-Path -LiteralPath $programDataMarker -PathType Leaf)) {
        throw 'DAT ProgramData state was not preserved during upgrade.'
    }

    $launcherPath = Join-Path $installDirectory 'Start-DriverAutomationTool.ps1'
    Remove-Item -LiteralPath $launcherPath -Force
    Invoke-MsiExec -Operation 'MSI repair' -Arguments @(
        '/fa', ('"{0}"' -f $packages[0].FullName), '/qn', '/norestart',
        '/l*v', ('"{0}"' -f (Join-Path $env:RUNNER_TEMP 'dat-msi-repair.log'))
    )
    if (-not (Test-Path -LiteralPath $launcherPath -PathType Leaf)) {
        throw 'MSI repair did not restore the launcher entry point.'
    }

    $arpKey = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$currentProductCode"
    if (-not (Test-Path -LiteralPath $arpKey)) {
        throw "ARP uninstall entry $arpKey is missing."
    }
    $arp = Get-ItemProperty -LiteralPath $arpKey
    foreach ($name in @('DisplayName', 'DisplayVersion', 'Publisher', 'InstallLocation', 'HelpLink', 'URLInfoAbout', 'URLUpdateInfo')) {
        if ([string]::IsNullOrWhiteSpace([string]$arp.PSObject.Properties[$name].Value)) {
            throw "ARP entry is missing '$name'."
        }
    }

    Invoke-MsiExec -Operation 'MSI uninstall' -Arguments @(
        '/x', $currentProductCode, '/qn', '/norestart',
        '/l*v', ('"{0}"' -f (Join-Path $env:RUNNER_TEMP 'dat-msi-uninstall.log'))
    )
    if ((Get-MsiProductState -ProductCode $currentProductCode) -ne -1 -or
        (Test-Path -LiteralPath $installDirectory) -or
        (Test-Path -LiteralPath 'HKLM:\SOFTWARE\DriverAutomationTool') -or
        (Test-Path -LiteralPath (Join-Path $env:ProgramData 'DriverAutomationTool'))) {
        throw "MSI uninstall verification failed for $currentProductCode or DAT-owned state."
    }
    $uninstallVerified = $true
    Write-Host "MSI install, upgrade, repair, ARP detection, and uninstall verified."
} catch {
    $failure = $_
} finally {
    if ($installAttempted -and -not $uninstallVerified) {
        try {
            foreach ($registeredCode in @($upgradeProductCode, $currentProductCode)) {
                if ((Get-MsiProductState -ProductCode $registeredCode) -ne -1) {
                    Invoke-MsiExec -Operation 'MSI cleanup' -Arguments @('/x', $registeredCode, '/qn', '/norestart')
                    if ((Get-MsiProductState -ProductCode $registeredCode) -ne -1) {
                        throw "MSI product remains registered: $registeredCode"
                    }
                }
            }
        } catch {
            if ($null -ne $failure) { Write-Warning "Original smoke test failure: $($failure.Exception.Message)" }
            throw "MSI cleanup failed: $($_.Exception.Message)"
        }
    }
}
if ($null -ne $failure) {
    throw $failure
}
