[CmdletBinding(SupportsShouldProcess)]
param (
    [Parameter(Mandatory)]
    [string]$MsiPath
)

$ErrorActionPreference = 'Stop'
$file = Get-Item -LiteralPath $MsiPath
if ($file.Extension -ne '.msi' -or
    (Get-AuthenticodeSignature -LiteralPath $file.FullName).Status -ne 'NotSigned') {
    throw 'Upgrade policy requires an unsigned MSI, before scanning and signing.'
}
if (-not $PSCmdlet.ShouldProcess($file.FullName, 'Set MSI upgrade policy')) { return }

$installer = New-Object -ComObject WindowsInstaller.Installer
$database = $installer.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $installer, @($file.FullName, 1))

function Invoke-MsiQuery {
    param ([string]$Sql, [int]$Columns = 0)

    $view = $database.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $database, @($Sql))
    try {
        [void]$view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null)
        if ($Columns -gt 0) {
            $rows = @()
            while ($record = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)) {
                try {
                    $values = @(for ($index = 1; $index -le $Columns; $index++) {
                        $record.GetType().InvokeMember('StringData', 'GetProperty', $null, $record, @($index))
                    })
                    $rows += ,$values
                } finally {
                    [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($record)
                }
            }
            return $rows
        }
    } finally {
        [void]$view.GetType().InvokeMember('Close', 'InvokeMethod', $null, $view, $null)
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($view)
    }
}

try {
    $sequence = @(Invoke-MsiQuery -Columns 2 -Sql 'SELECT `Action`, `Sequence` FROM `InstallExecuteSequence`')
    $initialize = @($sequence | Where-Object { $_[0] -eq 'InstallInitialize' })
    $remove = @($sequence | Where-Object { $_[0] -eq 'RemoveExistingProducts' })
    $find = @($sequence | Where-Object { $_[0] -eq 'FindRelatedProducts' })
    if ($initialize.Count -ne 1 -or $initialize[0][1] -ne '1500' -or
        $remove.Count -ne 1 -or $remove[0][1] -ne '1499' -or
        $find.Count -ne 1 -or $find[0][1] -ne '300' -or
        @($sequence | Where-Object { $_[1] -eq '1501' }).Count -ne 0) {
        throw 'Unexpected MSI transaction sequence; refusing to modify the package.'
    }

    $upgrade = @(Invoke-MsiQuery -Columns 7 -Sql "SELECT ``ActionProperty``, ``Attributes``, ``UpgradeCode``, ``VersionMin``, ``VersionMax``, ``Language``, ``Remove`` FROM ``Upgrade`` WHERE ``ActionProperty`` = 'NEWERPRODUCTFOUND'")
    $version = @(Invoke-MsiQuery -Columns 1 -Sql "SELECT ``Value`` FROM ``Property`` WHERE ``Property`` = 'ProductVersion'")
    $code = @(Invoke-MsiQuery -Columns 1 -Sql "SELECT ``Value`` FROM ``Property`` WHERE ``Property`` = 'UpgradeCode'")
    $action = @(Invoke-MsiQuery -Columns 2 -Sql "SELECT ``Action``, ``Type`` FROM ``CustomAction`` WHERE ``Action`` = 'CA_NEWERPRODUCTFOUND'")
    $guard = @(Invoke-MsiQuery -Columns 2 -Sql "SELECT ``Condition``, ``Sequence`` FROM ``InstallExecuteSequence`` WHERE ``Action`` = 'CA_NEWERPRODUCTFOUND'")
    $secure = @(Invoke-MsiQuery -Columns 1 -Sql "SELECT ``Value`` FROM ``Property`` WHERE ``Property`` = 'SecureCustomProperties'")
    if ($upgrade.Count -ne 1 -or $upgrade[0][1] -ne '2' -or
        $version.Count -ne 1 -or $code.Count -ne 1 -or
        $upgrade[0][2] -ne $code[0][0] -or $upgrade[0][3] -ne $version[0][0] -or $upgrade[0][4] -ne '' -or
        $action.Count -ne 1 -or $action[0][1] -ne '19' -or
        $guard.Count -ne 1 -or $guard[0][0] -ne 'NEWERPRODUCTFOUND' -or $guard[0][1] -ne '301' -or
        $secure.Count -ne 1 -or $secure[0][0].Split(';') -notcontains 'NEWERPRODUCTFOUND') {
        throw 'Unexpected MSI version guard; refusing to modify the package.'
    }

    Invoke-MsiQuery -Sql "UPDATE ``InstallExecuteSequence`` SET ``Sequence`` = 1501 WHERE ``Action`` = 'RemoveExistingProducts'"
    # Attributes is part of the Upgrade table's primary key and must be replaced, not updated.
    Invoke-MsiQuery -Sql "DELETE FROM ``Upgrade`` WHERE ``ActionProperty`` = 'NEWERPRODUCTFOUND'"
    $insert = $database.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $database,
        @('INSERT INTO `Upgrade` (`UpgradeCode`, `VersionMin`, `VersionMax`, `Language`, `Attributes`, `Remove`, `ActionProperty`) VALUES (?, ?, ?, ?, ?, ?, ?)'))
    $record = $installer.GetType().InvokeMember('CreateRecord', 'InvokeMethod', $null, $installer, @(7))
    try {
        $values = @($upgrade[0][2], $upgrade[0][3], $upgrade[0][4], $upgrade[0][5], $null, $upgrade[0][6], $upgrade[0][0])
        for ($index = 1; $index -le 7; $index++) {
            if ($index -eq 5) {
                [void]$record.GetType().InvokeMember('IntegerData', 'SetProperty', $null, $record, @($index, 258))
            } elseif (-not [string]::IsNullOrEmpty($values[$index - 1])) {
                [void]$record.GetType().InvokeMember('StringData', 'SetProperty', $null, $record, @($index, $values[$index - 1]))
            }
        }
        [void]$insert.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $insert, @($record))
    } finally {
        [void]$insert.GetType().InvokeMember('Close', 'InvokeMethod', $null, $insert, $null)
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($record)
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($insert)
    }
    Invoke-MsiQuery -Sql "UPDATE ``CustomAction`` SET ``Target`` = 'The same or a newer version is already installed.' WHERE ``Action`` = 'CA_NEWERPRODUCTFOUND'"
    $summary = $database.GetType().InvokeMember('SummaryInformation', 'GetProperty', $null, $database, @(1))
    try {
        $packageCode = [guid]::NewGuid().ToString('B').ToUpperInvariant()
        [void]$summary.GetType().InvokeMember('Property', 'SetProperty', $null, $summary, @(9, $packageCode))
        [void]$summary.GetType().InvokeMember('Persist', 'InvokeMethod', $null, $summary, $null)
    } finally {
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($summary)
    }
    [void]$database.GetType().InvokeMember('Commit', 'InvokeMethod', $null, $database, $null)
} finally {
    [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($database)
    [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($installer)
}
