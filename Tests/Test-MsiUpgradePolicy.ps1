param ([Parameter(Mandatory)][string]$MsiPath)

$ErrorActionPreference = 'Stop'
$directory = Join-Path ([IO.Path]::GetTempPath()) ('dat-msi-policy-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $directory | Out-Null
$copy = Join-Path $directory 'test.msi'
$installer = New-Object -ComObject WindowsInstaller.Installer

function Get-MsiValues {
    param ([string]$Path, [string]$Sql, [int]$Columns)
    $database = $installer.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $installer, @($Path, 0))
    try {
        $view = $database.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $database, @($Sql))
        try {
            [void]$view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null)
            $record = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)
            if ($null -eq $record) { throw "Expected MSI row not found: $Sql" }
            try {
                for ($index = 1; $index -le $Columns; $index++) {
                    $record.GetType().InvokeMember('StringData', 'GetProperty', $null, $record, @($index))
                }
                $next = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)
                if ($null -ne $next) {
                    [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($next)
                    throw "Multiple MSI rows found: $Sql"
                }
            } finally {
                [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($record)
            }
        } finally {
            [void]$view.GetType().InvokeMember('Close', 'InvokeMethod', $null, $view, $null)
            [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($view)
        }
    } finally {
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($database)
    }
}

function Get-MsiPackageCode {
    param ([string]$Path)
    $summary = $installer.GetType().InvokeMember('SummaryInformation', 'GetProperty', $null, $installer, @($Path, 0))
    try {
        return $summary.GetType().InvokeMember('Property', 'GetProperty', $null, $summary, @(9))
    } finally {
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($summary)
    }
}

try {
    Copy-Item -LiteralPath $MsiPath -Destination $copy
    $upgradeQuery = "SELECT ``UpgradeCode``, ``VersionMin``, ``VersionMax``, ``Language``, ``Attributes``, ``Remove``, ``ActionProperty`` FROM ``Upgrade`` WHERE ``ActionProperty`` = 'NEWERPRODUCTFOUND'"
    $productQuery = "SELECT ``Value`` FROM ``Property`` WHERE ``Property`` = 'ProductCode'"
    $sequenceQuery = "SELECT ``Sequence`` FROM ``InstallExecuteSequence`` WHERE ``Action`` = 'RemoveExistingProducts'"
    $originalUpgrade = @(Get-MsiValues -Path $copy -Sql $upgradeQuery -Columns 7)
    $originalProduct = @(Get-MsiValues -Path $copy -Sql $productQuery -Columns 1)
    $originalPackage = Get-MsiPackageCode -Path $copy
    & (Join-Path (Split-Path -Parent $PSScriptRoot) 'installer\Set-MsiUpgradePolicy.ps1') -MsiPath $copy
    $updatedUpgrade = @(Get-MsiValues -Path $copy -Sql $upgradeQuery -Columns 7)
    for ($index = 0; $index -lt 7; $index++) {
        $expected = $originalUpgrade[$index]
        if ($index -eq 4) { $expected = '258' }
        if ($updatedUpgrade[$index] -ne $expected) { throw "Unexpected Upgrade table value at field $index." }
    }
    if ((Get-MsiValues -Path $copy -Sql $sequenceQuery -Columns 1) -ne '1501' -or
        (Get-MsiValues -Path $copy -Sql $productQuery -Columns 1) -ne $originalProduct[0] -or
        (Get-MsiPackageCode -Path $copy) -eq $originalPackage) {
        throw 'MSI upgrade sequence or package identity is incorrect.'
    }
    $hash = (Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash
    $rejected = $false
    try {
        & (Join-Path (Split-Path -Parent $PSScriptRoot) 'installer\Set-MsiUpgradePolicy.ps1') -MsiPath $copy
    } catch {
        $rejected = $true
    }
    if (-not $rejected -or (Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash -ne $hash) {
        throw 'Unexpected MSI input was not rejected without modification.'
    }
    Write-Host 'MSI upgrade policy table and identity checks passed.'
} finally {
    [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($installer)
    Remove-Item -LiteralPath $directory -Recurse -Force
}
