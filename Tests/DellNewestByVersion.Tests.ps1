<#
    Tests for the choice of the newest DUP of a driver in a Dell Latest Drivers build
    (Select-DATDellLatestComponent): the vendor's version number decides before the release date,
    between DUPs of the same name.
    The cases are taken from Dell's catalogs (December 2026).
    Plain PowerShell, no Pester needed. Runs offline in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\DellNewestByVersion.Tests.ps1
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
$needed = 'ConvertTo-DATDellVersionInfo', 'Compare-DATDellRelease', 'Select-DATDellLatestComponent', 'Get-DcuGraphicsFamilyTokens'
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($needed -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

Write-Host 'DCU selection: the version number decides which DUP of a driver is newest'
$bt = 'intel bluetooth driver'
$sel = Select-DATDellLatestComponent -Applicable @(
    [pscustomobject]@{ Category = 'Network'; Name = 'Intel BE2xx/AX4xx/AX2xx/9xxx Bluetooth Driver'; Signature = $bt; Version = 'A48'; VendorVersion = '23.150.0.3'; ReleaseSort = [datetime]'2025-09-16'; Identifier = 'B48' }
    [pscustomobject]@{ Category = 'Network'; Name = 'Intel BE2xx/AX4xx/AX2xx/9xxx Bluetooth Driver'; Signature = $bt; Version = 'A49'; VendorVersion = '23.160.0.9'; ReleaseSort = [datetime]'2025-08-22'; Identifier = 'B49' }
    [pscustomobject]@{ Category = 'Network'; Name = 'Intel BE2xx/AX4xx/AX2xx/9xxx Bluetooth Driver'; Signature = $bt; Version = 'A40'; VendorVersion = '23.100.0.1'; ReleaseSort = [datetime]'2025-03-01'; Identifier = 'B40' }
)
Assert-That (@($sel.Selected).Count -eq 1 -and $sel.Selected[0].Identifier -eq 'B49') '23.160.0.9 (A49) is kept although 23.150.0.3 (A48) has a later date (Dell Pro 14 Plus)'
Assert-That (@($sel.Notes | Where-Object { $_ -like '*23.160.0.9*kept*' }).Count -eq 1) 'the log says why'
$sel = Select-DATDellLatestComponent -Applicable @(
    [pscustomobject]@{ Category = 'Audio'; Name = 'Realtek High Definition Audio Driver'; Signature = 'realtek audio'; Version = 'A02'; VendorVersion = '6.0.9329.1'; ReleaseSort = [datetime]'2023-09-16'; Identifier = 'R02' }
    [pscustomobject]@{ Category = 'Audio'; Name = 'Realtek High Definition Audio Driver'; Signature = 'realtek audio'; Version = 'A04'; VendorVersion = '6.0.9376.1'; ReleaseSort = [datetime]'2022-07-29'; Identifier = 'R04' }
)
Assert-That ($sel.Selected[0].Identifier -eq 'R04') 'Realtek audio 6.0.9376.1 is kept over 6.0.9329.1 with a later date (Latitude 5430)'
$sel = Select-DATDellLatestComponent -Applicable @(
    [pscustomobject]@{ Category = 'Chipset'; Name = 'Intel Dynamic Tuning Driver'; Signature = 'intel dynamic tuning driver'; Version = 'A08'; VendorVersion = '9.1.10009.1745'; ReleaseSort = [datetime]'2026-05-12'; Identifier = 'T08' }
    [pscustomobject]@{ Category = 'Chipset'; Name = 'Intel Dynamic Tuning Driver'; Signature = 'intel dynamic tuning driver'; Version = 'A09'; VendorVersion = '9.1.10009.1745'; ReleaseSort = [datetime]'2026-07-14'; Identifier = 'T09' }
)
Assert-That ($sel.Selected[0].Identifier -eq 'T09' -and @($sel.Notes).Count -eq 0) 'the same version number: the later date is kept, with no note'

Write-Host 'Two products in one group: the release date decides between them, the version number within each'
$wwan = 'dell wireless qualcomm snapdragon x12 firmware'
$sel = Select-DATDellLatestComponent -Applicable @(
    [pscustomobject]@{ Category = 'Network'; Name = 'Dell Wireless 5825e and Qualcomm Snapdragon X12 Firmware'; Signature = $wwan; Version = 'A06'; VendorVersion = '6.1.5.43'; ReleaseSort = [datetime]'2025-06-10'; Identifier = '5873G' }
    [pscustomobject]@{ Category = 'Network'; Name = 'Dell Wireless 5826e and Qualcomm Snapdragon X12 Firmware'; Signature = $wwan; Version = 'A11'; VendorVersion = '1.0.22.31'; ReleaseSort = [datetime]'2026-03-20'; Identifier = 'X7KP1' }
)
Assert-That (@($sel.Selected).Count -eq 1 -and $sel.Selected[0].Identifier -eq 'X7KP1' -and @($sel.Notes).Count -eq 0) 'the DW5826e firmware with the later date is kept, not the DW5825e one with a higher number from another maker (Latitude 7450)'
$sel = Select-DATDellLatestComponent -Applicable @(
    [pscustomobject]@{ Category = 'Network'; Name = 'Intel BE2xx/AX4xx/AX2xx/9xxx Bluetooth Driver'; Signature = $bt; Version = 'A48'; VendorVersion = '23.150.0.3'; ReleaseSort = [datetime]'2025-09-16'; Identifier = 'B48' }
    [pscustomobject]@{ Category = 'Network'; Name = 'Intel BE2xx/AX4xx/AX2xx/9xxx Bluetooth Driver'; Signature = $bt; Version = 'A49'; VendorVersion = '23.160.0.9'; ReleaseSort = [datetime]'2025-08-22'; Identifier = 'B49' }
    [pscustomobject]@{ Category = 'Network'; Name = 'Intel AX211 Bluetooth Driver'; Signature = $bt; Version = 'A10'; VendorVersion = '99.0.0.1'; ReleaseSort = [datetime]'2024-01-10'; Identifier = 'OLD' }
)
Assert-That ($sel.Selected[0].Identifier -eq 'B49') 'with an older product of another name in the group, the version number still decides within the newest product'

Write-Host 'The version number decides before the release date'
# An old driver published again by Dell gets a later date than the newer release
$a = [pscustomobject]@{ Version = '1.1.25.0, A02'; VendorVersion = '1.1.25.0'; ReleaseSort = [datetime]'2026-11-01' }
$b = [pscustomobject]@{ Version = '1.1.56.0, A04'; VendorVersion = '1.1.56.0'; ReleaseSort = [datetime]'2026-06-15' }
$c = Compare-DATDellRelease -A $a -B $b
Assert-That ($c.Result -eq -1 -and $c.Basis -eq 'Version') 'the higher version wins over the later date'
Assert-That $c.VersionDisagrees 'the disagreement is reported'
$a1 = [pscustomobject]@{ Version = '2613.9.28.0, A16'; VendorVersion = '2613.9.28.0'; ReleaseSort = [datetime]'2026-07-08' }
$b1 = [pscustomobject]@{ Version = '2603.9.4.0, A17'; VendorVersion = '2603.9.4.0'; ReleaseSort = [datetime]'2026-07-08' }
Assert-That ((Compare-DATDellRelease -A $a1 -B $b1).Result -eq 1) 'the version number decides before Dell''s revision'
$a2 = [pscustomobject]@{ Version = 'A23'; VendorVersion = '6001.15.161.201'; ReleaseSort = [datetime]'2026-02-13' }
$b2 = [pscustomobject]@{ Version = '6001.15.157.0, A09'; VendorVersion = '6001.15.157.0'; ReleaseSort = [datetime]'2026-02-13' }
Assert-That ((Compare-DATDellRelease -A $a2 -B $b2).Basis -eq 'Version') 'the version numbers decide on the same date too'
# Real version formats, from the DCU catalogs and support pages of six models (December 2026)
$a4 = [pscustomobject]@{ Version = 'A00'; VendorVersion = '1.0.50'; ReleaseSort = [datetime]'2026-09-02' }
$b4 = [pscustomobject]@{ Version = 'A00'; VendorVersion = '1.0.41.0'; ReleaseSort = [datetime]'2026-09-02' }
$c4 = Compare-DATDellRelease -A $a4 -B $b4
Assert-That ($c4.Result -eq 1 -and $c4.Basis -eq 'Version') 'a different number of parts is padded with zeros: 1.0.50 is newer than 1.0.41.0 (Windows Studio Effects)'
$a5 = [pscustomobject]@{ Version = 'A23'; VendorVersion = '36.25.3250'; ReleaseSort = [datetime]'2026-10-09' }
$b5 = [pscustomobject]@{ Version = 'A24'; VendorVersion = '40.26.403.22335'; ReleaseSort = [datetime]'2026-07-14' }
Assert-That ((Compare-DATDellRelease -A $a5 -B $b5).Result -eq -1) 'Intel Wi-Fi 40.26.403.22335 is newer than 36.25.3250'
$a6 = [pscustomobject]@{ Version = 'A00'; VendorVersion = '23.30.2'; ReleaseSort = [datetime]'2026-06-07' }
$b6 = [pscustomobject]@{ Version = 'A00'; VendorVersion = '23.30.13.17'; ReleaseSort = [datetime]'2026-06-07' }
Assert-That ((Compare-DATDellRelease -A $a6 -B $b6).Result -eq -1) 'each part is a number, not text: AMD 23.30.13.17 is newer than 23.30.2'
$a7 = [pscustomobject]@{ Version = 'A49'; VendorVersion = '23.160.0.9'; ReleaseSort = [datetime]'2025-08-22' }
$b7 = [pscustomobject]@{ Version = 'A48'; VendorVersion = '23.150.0.3'; ReleaseSort = [datetime]'2025-09-16' }
$c7 = Compare-DATDellRelease -A $a7 -B $b7
Assert-That ($c7.Result -eq 1 -and $c7.VersionDisagrees) 'Intel Bluetooth 23.160.0.9 (A49) is newer than 23.150.0.3 (A48), whose date is later (Dell Pro 14 Plus)'
$a8 = [pscustomobject]@{ Version = '2024.10.145.0, A21'; VendorVersion = '2024.10.145.0'; ReleaseSort = [datetime]'2026-04-20' }
$b8 = [pscustomobject]@{ Version = '2024.10.144.0, A12'; VendorVersion = '2024.10.144.0'; ReleaseSort = [datetime]'2025-06-13' }
Assert-That ((Compare-DATDellRelease -A $a8 -B $b8).Result -eq 1) 'a version number that starts with a year (Realtek Wi-Fi 2024.10.145.0)'
$a9 = [pscustomobject]@{ Version = 'A08'; VendorVersion = '9.1.10009.1745'; ReleaseSort = [datetime]'2026-05-12' }
$b9 = [pscustomobject]@{ Version = 'A09'; VendorVersion = '9.1.10009.1745'; ReleaseSort = [datetime]'2026-07-14' }
$c9 = Compare-DATDellRelease -A $a9 -B $b9
Assert-That ($c9.Result -eq -1 -and $c9.Basis -eq 'Date') 'the same version number: the release date decides (Intel Dynamic Tuning)'
$a10 = [pscustomobject]@{ Version = 'A05'; VendorVersion = ''; ReleaseSort = [datetime]'2026-01-01' }
$b10 = [pscustomobject]@{ Version = '1.2.3.4, A04'; VendorVersion = '1.2.3.4'; ReleaseSort = [datetime]'2026-02-01' }
Assert-That ((Compare-DATDellRelease -A $a10 -B $b10).Basis -eq 'Date') 'only one has a version number: the release date decides'
$a3 = [pscustomobject]@{ Version = 'A05'; VendorVersion = ''; ReleaseSort = [datetime]::MinValue }
$b3 = [pscustomobject]@{ Version = 'A04'; VendorVersion = ''; ReleaseSort = [datetime]::MinValue }
Assert-That ((Compare-DATDellRelease -A $a3 -B $b3).Result -eq 1) 'no dates or numbers: Dell''s revision decides'

if ($script:failed -gt 0) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
