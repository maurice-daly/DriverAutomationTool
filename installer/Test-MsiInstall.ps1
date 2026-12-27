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

$installDirectory = Join-Path $env:ProgramFiles 'Driver Automation Tool'
if (Test-Path -LiteralPath $installDirectory) {
    throw "Refusing to overwrite an existing installation directory: $installDirectory"
}

$installer = New-Object -ComObject WindowsInstaller.Installer
$database = $null
$view = $null
$record = $null
try {
    $database = $installer.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $installer, @($packages[0].FullName, 0))
    $query = "SELECT ``Value`` FROM ``Property`` WHERE ``Property`` = 'ProductCode'"
    $view = $database.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $database, @($query))
    [void]$view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null)
    $record = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)
    if ($null -eq $record) {
        throw 'MSI ProductCode is missing.'
    }
    $rawProductCode = $record.GetType().InvokeMember('StringData', 'GetProperty', $null, $record, @(1))
} finally {
    if ($null -ne $view) {
        [void]$view.GetType().InvokeMember('Close', 'InvokeMethod', $null, $view, $null)
    }
    foreach ($object in @($record, $view, $database)) {
        if ($null -ne $object) {
            [void][System.Runtime.InteropServices.Marshal]::FinalReleaseComObject($object)
        }
    }
}

$guid = [guid]::Empty
if (-not [guid]::TryParse($rawProductCode, [ref]$guid) -or $guid -eq [guid]::Empty) {
    throw "MSI ProductCode is invalid: $rawProductCode"
}
$productCode = $guid.ToString('B').ToUpperInvariant()

function Get-MsiProductState {
    return $installer.GetType().InvokeMember('ProductState', 'GetProperty', $null, $installer, @($productCode))
}

if ((Get-MsiProductState) -ne -1) {
    throw "Refusing to modify an existing MSI product: $productCode"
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
    Invoke-MsiExec -Operation 'MSI install' -Arguments @(
        '/i', ('"{0}"' -f $packages[0].FullName), '/qn', '/norestart',
        '/l*v', ('"{0}"' -f (Join-Path $env:RUNNER_TEMP 'dat-msi-install.log'))
    )
    if ((Get-MsiProductState) -ne 5) {
        throw "MSI product $productCode is not installed."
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

    Invoke-MsiExec -Operation 'MSI uninstall' -Arguments @(
        '/x', $productCode, '/qn', '/norestart',
        '/l*v', ('"{0}"' -f (Join-Path $env:RUNNER_TEMP 'dat-msi-uninstall.log'))
    )
    if ((Get-MsiProductState) -ne -1 -or (Test-Path -LiteralPath $installDirectory)) {
        throw "MSI uninstall verification failed for $productCode or $installDirectory."
    }
    $uninstallVerified = $true
    Write-Host "MSI install and uninstall verified for $productCode."
} catch {
    $failure = $_
} finally {
    if ($installAttempted -and -not $uninstallVerified) {
        try {
            if ((Get-MsiProductState) -ne -1) {
                Invoke-MsiExec -Operation 'MSI cleanup' -Arguments @('/x', $productCode, '/qn', '/norestart')
                if ((Get-MsiProductState) -ne -1) {
                    throw "MSI product remains registered: $productCode"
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
