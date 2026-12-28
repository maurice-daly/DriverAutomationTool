<#
    Tests for the Dell support page merge (Merge-DATDellSupportPageComponent): the package must get
    the newest release of every driver, also when Dell has renamed it or changed its numbering.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\DellSupportPageMerge.Tests.ps1
    The cases are taken from real Dell data (Latitude 5440, 3540, 5550, December 2026).
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
$needed = 'Get-DATDellDupFileKey', 'ConvertTo-DATDellVersionInfo', 'Compare-DATDellRelease', 'Merge-DATDellSupportPageComponent', 'Get-DATDellSupportEnglishText', 'Select-DATDellSupportProduct', 'Get-DATInfHardwareId', 'Add-DATDellReportHardwareId', 'Test-DATDellLatestSetUnchanged', 'Get-DATDellSupportBuildKey', 'Select-DATDellLatestComponent', 'Get-DcuGraphicsFamilyTokens', 'ConvertTo-DATDellReportRow', 'ConvertTo-DATDellReportDate', 'Select-DATDellSameInfRelease', 'Set-DATDellReportNonDriverRow', 'Add-DATDellDriverPackFallback', 'Test-DATDellOtherModelHardwareId', 'Get-DATHardwareIdForm', 'Test-DATHardwareIdCovered', 'Add-DATDellDriverPackCoverage', 'Get-DATInfRank', 'Compare-DATInfRank'
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($needed -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Write-DATLogEntry { param($Value, $Severity) }
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}
function New-Page($Id, $Name, $Ver, $Date, $File, [string[]]$Older = @(), $Type = 'DRVR', $Imp = '') {
    [pscustomobject]@{ DriverId = $Id; DriverName = $Name; Type = $Type; Cat = 'X'; CatName = 'Test'; DellVer = $Ver; ReleaseDateValue = $Date
        OtherVersions = $Older; Predecessor = ''; Successor = ''; Imp = $Imp
        FileFrmtInfo = [pscustomobject]@{ HttpFileLocation = "https://dl.dell.com/FOLDER1/1/$File"; SHA256 = 'AA' } }
}
function New-Dcu($Id, $Name, $Ver, $VendorVer, $Date, $File) {
    [pscustomobject]@{ Type = 'DRVR'; Category = 'Test'; Name = $Name; Signature = $Name.ToLowerInvariant(); Version = $Ver; VendorVersion = $VendorVer
        ReleaseDate = $Date; ReleaseSort = [datetime]::Parse($Date, [System.Globalization.CultureInfo]::InvariantCulture); Identifier = $Id
        Path = "FOLDER2/2/$File"; FileName = $File }
}
function Get-InPackage($Merge) { @($Merge.Selected | ForEach-Object { "$($_.Identifier)".ToUpperInvariant() } | Sort-Object) -join ',' }

Write-Host 'A support page in Swedish gives the same categories and ratings as the English one (Latitude 7450, December 2026)'
$swedish = New-Page '5GP9M' 'Drivrutin för Microsoft Windows Studio-effekter' '1.0.50, A00' '2026-09-02T00:00:00' 'Studio-Effects_5GP9M.EXE' @() 'DRVR' 'Rekommenderas'
$swedish.Cat = 'AP'; $swedish.CatName = 'Applikation'
$swedish | Add-Member -NotePropertyName ImpId -NotePropertyValue 2
$m = Merge-DATDellSupportPageComponent -CatalogSelected @() -SupportDrivers @($swedish)
$row = @(ConvertTo-DATDellReportRow -Rows $m.Rows)[0]
Assert-That ($row.Category -eq 'Application' -and $row.Included_Importance -eq 'Recommended' -and $row.SupportPage_Importance -eq 'Recommended') 'the category and rating are in English'
Assert-That ((Get-InPackage $m) -eq '5GP9M' -and @($m.Notes | Where-Object { $_ -like '*another language than English*' }).Count -eq 1) 'the same release is packaged, and the log says the page was in another language'

Write-Host 'Renamed driver, linked by Dell''s list of older versions'
$m = Merge-DATDellSupportPageComponent -CatalogSelected @(
    New-Dcu '8PF4J' 'Intel AI Boost Driver' 'A06' '32.0.100.4100' 'February 10, 2026' 'Intel-AI-Boost-Driver_8PF4J_WIN64_32.0.100.4100_A06.EXE'
) -SupportDrivers @(
    New-Page 'F7XT7' 'Intel NPU Driver' '32.0.100.5540, A09' '2026-12-11T00:00:00' 'Intel-NPU-Driver_F7XT7_WIN64_32.0.100.5540_A09.EXE' @('8PF4J', 'P12P2')
)
Assert-That ((Get-InPackage $m) -eq 'F7XT7') 'only the support page release is packaged'
Assert-That ($m.Rows[0].Match_Driver -eq "Dell's older versions" -and $m.Rows[0].Match_Newest -eq "Dell's older versions") 'matched by Dell''s older versions, which also says the page''s is newest'
Assert-That ($m.Rows[0].DCU_Version -eq '32.0.100.4100, A06' -and $m.Rows[0].SupportPage_Version -eq '32.0.100.5540, A09') 'DCU''s version is written as the support page writes it'
Assert-That ($m.Rows[0].Included_Id -eq 'F7XT7' -and $m.Rows[0].Included_Version -eq '32.0.100.5540, A09' -and $m.Rows[0].Included_ReleaseDate -eq '2026-12-11T00:00:00') 'Included has the version and date of what the package got'
Assert-That ($m.Rows[0].Note -like 'Renamed*') 'the report notes the rename'

Write-Host 'DCU lists the same release and an older one of the driver (Pro 14 Plus, December 2026)'
$m = Merge-DATDellSupportPageComponent -CatalogSelected @(
    New-Dcu 'CG7GP' 'Intel Innovation Platform Framework Driver' 'A15' '2.5.10200.2201' 'December 11, 2026' 'Intel-Innovation-Platform-Framework-and-Provider_CG7GP_WIN64_2.5.10200.2201_A15.EXE'
    New-Dcu 'H5G7M' 'Intel Innovation Platform Framework Driver' 'A04' '2.2.10204.8' 'March 10, 2025' 'Intel-Innovation-Platform-Framework_H5G7M_WIN64_2.2.10204.8_A04.EXE'
) -SupportDrivers @(
    New-Page 'CG7GP' 'Intel Innovation Platform Framework Driver' '2.5.10200.2201, A15' '2026-12-11T00:00:00' 'Intel-Innovation-Platform-Framework-and-Provider_CG7GP_WIN64_2.5.10200.2201_A15.EXE' @('H5G7M')
)
$ipf = @(ConvertTo-DATDellReportRow -Rows $m.Rows)
Assert-That ((Get-InPackage $m) -eq 'CG7GP') 'only the release both have is packaged'
Assert-That ($ipf.Count -eq 1 -and $ipf[0].Result -eq 'Same release' -and $ipf[0].Included_Source -eq 'DCU and support page') 'the row says the same release, from both sources'
Assert-That ($ipf[0].DCU_Id -eq 'CG7GP / H5G7M' -and $ipf[0].Note -like '*DCU also lists the older H5G7M 2.2.10204.8, A04*left out*') 'and names the older DCU release that was left out'

Write-Host 'A DCU release that a newer one replaces does not keep a page release out (OptiPlex 7080, December 2026)'
$m = Merge-DATDellSupportPageComponent -CatalogSelected @(
    New-Dcu '1CC81' 'Intel PCIe Ethernet Controller Driver' 'A12' '23.5.2.1' 'June 19, 2019' 'Intel-PCIe-Ethernet-Controller-Driver_1CC81_WIN_23.5.2.1_A12_03.EXE'
    New-Dcu 'VP20T' 'Intel PCIe Ethernet Network Driver' 'A13' '24.1.0.0' 'November 12, 2019' 'Intel-PCIe-Ethernet-Network-Driver_VP20T_WIN_24.1.0.0_A13_04.EXE'
) -SupportDrivers @(
    New-Page 'VP20T' 'Intel PCIe Ethernet Network Driver' '24.1.0.0, A13' '2019-11-15T00:00:00' 'Intel-PCIe-Ethernet-Network-Driver_VP20T_WIN_24.1.0.0_A13_04.EXE' @('1CC81')
    New-Page '140X5' 'Intel PCIe Ethernet Controller Driver' '20.0.3.35, A08' '2026-11-02T00:00:00' 'Intel-PCIe-Ethernet-Controller-Driver_140X5_WIN64_20.0.3.35_A08.EXE'
)
$eth = @($m.Rows | Where-Object { $_.SupportPage_Id -eq '140X5' })
Assert-That ((Get-InPackage $m) -eq '140X5,VP20T') 'the page release is packaged when the DCU release that looked newer is itself replaced'
Assert-That ($eth.Count -eq 1 -and $eth[0].Result -eq 'Only on support page - added' -and $eth[0].Included_Id -eq '140X5') 'its row says what the package got'
Assert-That ($eth[0].Note -like "*DCU's 1CC81 23.5.2.1, A12 has the same file name*") 'and names the DCU release that no longer decides'

Write-Host 'Older release listed next to the newer one on the support page'
$m = Merge-DATDellSupportPageComponent -SupportDrivers @(
    New-Page 'KVWVW' 'Intel Rapid Storage Technology Driver and Application' '20.3.2.1007, A08' '2026-10-14T00:00:00' 'Intel-Rapid-Storage-Technology-Driver-and-Application_KVWVW_WIN64_20.3.2.1007_A08.EXE'
    New-Page 'FXX89' 'Intel Rapid Storage Technology Driver and Application' '20.2.13.1038, A06' '2026-05-07T00:00:00' 'Intel-Rapid-Storage-Technology-Driver-and-Application_FXX89_WIN64_20.2.13.1038_A06.EXE'
)
Assert-That ((Get-InPackage $m) -eq 'KVWVW') 'the older listing is left out'
Assert-That (@($m.Rows | Where-Object { $_.Result -like 'Older release*' }).SupportPage_Id -eq 'FXX89') 'the report shows the left-out release'
Assert-That (@($m.Rows | Where-Object { $_.Result -like 'Older release*' }).Note -like 'Not packaged: the package has the newer release KVWVW instead*') 'and says that Included is the newer release, not this one'
$older = @($m.Rows | Where-Object { $_.Result -like 'Older release*' })[0]
Assert-That ($older.Match_Driver -eq 'File name' -and $older.Match_Newest -eq 'Version' -and $older.Included_Version -eq '20.3.2.1007, A08') 'the left-out release says how it was matched and that the version decided'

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

Write-Host 'DCU newer than the support page, same file name'
$m = Merge-DATDellSupportPageComponent -CatalogSelected @(
    New-Dcu 'RHMT5' 'Realtek RTL8852BE Wi-Fi and Bluetooth Driver' 'A23' '6001.15.161.201' 'February 12, 2026' 'Realtek-RTL8852BE-Wi-Fi-and-Bluetooth-Driver_RHMT5_WIN64_6001.15.161.201_A23.EXE'
) -SupportDrivers @(
    New-Page '39NG4' 'Realtek RTL8852BE Wi-Fi and Bluetooth Driver' '6001.15.157.0, A09' '2025-06-11T00:00:00' 'Realtek-RTL8852BE-Wi-Fi-and-Bluetooth-Driver_39NG4_WIN64_6001.15.157.0_A09.EXE'
)
Assert-That ((Get-InPackage $m) -eq 'RHMT5') 'DCU''s newer release is packaged'
Assert-That ($m.Rows[0].Result -eq 'DCU newer - DCU kept') 'the report says DCU was newer'
Assert-That ($m.Rows[0].Match_Driver -eq 'File name' -and $m.Rows[0].Match_Newest -eq 'Version') 'matched by file name, and the version number decided'
Assert-That ($m.Rows[0].Included_Id -eq 'RHMT5' -and $m.Rows[0].Included_Version -eq '6001.15.161.201, A23' -and $m.Rows[0].Included_ReleaseDate -eq 'February 12, 2026') 'Included is DCU''s release'

Write-Host 'Only on one side, and hardware variants'
$m = Merge-DATDellSupportPageComponent -CatalogSelected @(
    New-Dcu 'MWN7Y' 'Goodix Fingerprint Sensor Driver' 'A08' '4.10.3.390' 'June 09, 2025' 'Goodix-Fingerprint-Sensor-Driver_MWN7Y_WIN64_4.10.3.390_A08.EXE'
) -SupportDrivers @(
    New-Page 'C3XRM' 'Intel Chipset Device Software' '10.1.20579.8853, A04' '2026-08-05T00:00:00' 'Intel-Chipset-Device-Software_C3XRM_WIN64_10.1.20579.8853_A04.EXE' @() 'UTIL'
    New-Page '658C2' 'NVIDIA GeForce MXxx0/Txx0/RTX xx0 Ada' '32.0.15.9608, A29' '2026-10-01T00:00:00' 'NVIDIA-GeForce-MXxx0-Txx0-RTX-xx0-Ada_658C2_WIN64_32.0.15.9608_A29.EXE'
    New-Page '1J8Y9' 'NVIDIA GeForce MXxx0/Txxx/9xxxX/RTX Axxx' '32.0.15.7276, A25' '2026-03-01T00:00:00' 'NVIDIA-GeForce-MXxx0-Txxx-9xxxX-RTX-Axxx_1J8Y9_WIN64_32.0.15.7276_A25.EXE'
)
Assert-That ((Get-InPackage $m) -eq '1J8Y9,658C2,C3XRM,MWN7Y') 'DCU-only kept, page-only added, both GPU variants kept'

Write-Host 'Driver pack in the report'
$m = Merge-DATDellSupportPageComponent -SupportDrivers @(
    New-Page 'J3VXM' 'Realtek High Definition Audio Driver' '6.0.9954.2, A88' '2026-06-10T00:00:00' 'Realtek-High-Definition-Audio-Driver_J3VXM_WIN64_6.0.9954.2_A88.EXE' @('TMP8R', 'J3NY1')
) -DriverPack @(
    [pscustomobject]@{ Identifier = 'J3NY1'; Category = 'audio'; Name = 'audio: HDXDell.inf'; Version = '6.0.9900.1'; ReleaseDate = '05/02/2025'; Type = 'DRVR' }
    [pscustomobject]@{ Identifier = 'KVVGF'; Category = 'input'; Name = 'input: x.inf'; Version = '1.0' }
) -DriverPackInfo ([pscustomobject]@{ Identifier = '3M32T'; Version = 'A14'; Date = [datetime]'2026-05-25'; Path = 'FOLDER/1/Latitude-5440-3M32T_Win11_1.0_A14.exe' })
Assert-That ($m.Rows[0].Category -eq 'Driver pack' -and $m.Rows[0].DriverPack_Id -eq '3M32T') 'the pack is the first row'
Assert-That (@($m.Rows | Where-Object { $_.SupportPage_Id -eq 'J3VXM' }).DriverPack_Id -eq 'J3NY1') 'the pack''s older release is shown next to the driver'
Assert-That (@($m.Rows | Where-Object { $_.Result -like 'Only in driver pack*' }).DriverPack_Id -eq 'KVVGF') 'a pack-only driver is reported'
Assert-That ($m.Rows[0].DriverPack_Version -eq 'A14' -and $m.Rows[0].DriverPack_ReleaseDate -eq '2026-05-25') 'the pack row has its version and date in their own columns'
$audio = @(ConvertTo-DATDellReportRow -Rows @($m.Rows | Where-Object { $_.SupportPage_Id -eq 'J3VXM' }))
Assert-That ($audio[0].DriverPack_Version -eq '6.0.9900.1' -and $audio[0].DriverPack_ReleaseDate -eq '2025-05-02' -and $audio[0].DriverPack_Type -eq 'DRVR') 'the pack''s release has version, date and type, as the other sources'
Assert-That ($audio[0].SupportPage_ReleaseDate -eq '2026-06-10') 'every source''s date is given as yyyy-MM-dd'
$srcCols = 'DCU_Id,DCU_Version,DCU_ReleaseDate,DCU_Type,SupportPage_Id,SupportPage_Version,SupportPage_ReleaseDate,SupportPage_Type,DriverPack_Id,DriverPack_Version,DriverPack_ReleaseDate,DriverPack_Type'
# The merge adds Dell's importance last; the report puts each source's right after its type
$srcColsMerge = "$srcCols,DCU_Importance,SupportPage_Importance,DriverPack_Importance"
$srcColsCsv = 'DCU_Id,DCU_Version,DCU_ReleaseDate,DCU_Type,DCU_Importance,SupportPage_Id,SupportPage_Version,SupportPage_ReleaseDate,SupportPage_Type,SupportPage_Importance,DriverPack_Id,DriverPack_Version,DriverPack_ReleaseDate,DriverPack_Type,DriverPack_Importance'
$m2 = Merge-DATDellSupportPageComponent -CatalogSelected @(
    New-Dcu 'MWN7Y' 'Goodix Fingerprint Sensor Driver' 'A08' '4.10.3.390' 'June 09, 2025' 'Goodix-Fingerprint-Sensor-Driver_MWN7Y_WIN64_4.10.3.390_A08.EXE'
    New-Dcu 'TMP8R' 'Realtek High Definition Audio Driver' 'A80' '6.0.9900.1' 'May 02, 2025' 'Realtek-High-Definition-Audio-Driver_TMP8R_WIN64_6.0.9900.1_A80.EXE'
) -SupportDrivers @(
    New-Page 'J3VXM' 'Realtek High Definition Audio Driver' '6.0.9954.2, A88' '2026-06-10T00:00:00' 'Realtek-High-Definition-Audio-Driver_J3VXM_WIN64_6.0.9954.2_A88.EXE' @('TMP8R', 'J3NY1')
    New-Page 'J3OLD' 'Realtek High Definition Audio Driver' '6.0.9900.1, A80' '2025-05-02T00:00:00' 'Realtek-High-Definition-Audio-Driver_J3OLD_WIN64_6.0.9900.1_A80.EXE'
    New-Page 'X1KIT' 'Dell Wireless 5820e/Intel XMM 7360 Customer Kit Tool' '1.8, A00' '2026-06-01T00:00:00' 'DW5820e%20CUSTKIT%20TOOL%20V1.8.zip'
) -DriverPack @([pscustomobject]@{ Identifier = 'KVVGF'; Category = 'input'; Name = 'input: x.inf'; Version = '1.0'; ReleaseDate = '01/01/2025'; Type = 'DRVR' }) `
  -DriverPackInfo ([pscustomobject]@{ Identifier = '3M32T'; Version = 'A14'; Date = [datetime]'2026-05-25'; Path = 'x.exe' })
$kinds = @($m2.Rows | ForEach-Object { $_.Result } | Select-Object -Unique)
$bad = @(@($m.Rows) + @($m2.Rows) | Where-Object { (@($_.PSObject.Properties.Name | Where-Object { $_ -match '^(DCU|SupportPage|DriverPack)_' }) -join ',') -ne $srcColsMerge })
Assert-That ($kinds.Count -ge 5 -and $bad.Count -eq 0) "the three sources have the same columns in the same order on every kind of row ($($kinds.Count) kinds)"
Assert-That (@($m2.Rows | Where-Object { $_.DCU_Id -eq 'MWN7Y' }).DCU_Type -eq 'DRVR') 'a DCU component has its type'
$csvRows = @(ConvertTo-DATDellReportRow -Rows $m2.Rows)
$heads = @($csvRows | ForEach-Object { ($_.PSObject.Properties.Name) -join ',' } | Select-Object -Unique)
Assert-That ($heads.Count -eq 1 -and $heads[0] -eq "Category,Driver,Included,Included_Id,Included_Version,Included_ReleaseDate,Included_Importance,Included_Source,Included_File,Result,Match_Driver,Match_Newest,$srcColsCsv,Note") 'every row of the CSV has the same columns in the same order, and FileKey is left out'
Assert-That (@($heads[0] -split ',' | Where-Object { $_ -notmatch '^(Category|Driver|Included|Result|Note|(Included|Match|DCU|SupportPage|DriverPack)_[A-Z][A-Za-z]+)$' }).Count -eq 0) 'every column name follows Source_Field'
Assert-That ((Get-InPackage $m) -eq 'J3VXM') 'the pack does not change what is packaged'

Write-Host 'A file Dell types as DRVR that is not a Dell Update Package (Latitude 5430, December 2026)'
$m = Merge-DATDellSupportPageComponent -CatalogSelected @(
    New-Dcu 'WDYFN' 'Dell Wireless 5820e LTE Driver' 'A02' '1.0' 'March 01, 2026' 'Dell-Wireless-5820e-LTE-Driver_WDYFN_WIN64_1.0_A02.EXE'
) -SupportDrivers @(
    New-Page 'X1KIT' 'Dell Wireless 5820e/Intel XMM 7360 Customer Kit Tool' '1.8, A00' '2026-06-01T00:00:00' 'DW5820e%20CUSTKIT%20TOOL%20V1.8.zip' @('WDYFN')
)
Assert-That ((Get-InPackage $m) -eq 'WDYFN') 'the zip is left out, and the DCU driver it names as older is kept'
$kit = @($m.Rows | Where-Object { $_.SupportPage_Id -eq 'X1KIT' })
Assert-That ($kit.Count -eq 1 -and $kit[0].Result -eq 'Not a Dell Update Package - left out') 'the report says why it was left out'
Assert-That ($kit[0].Note -like '*DW5820e CUSTKIT TOOL V1.8.zip') 'the report names the file, decoded'
Assert-That (@($m.Rows | Where-Object { $_.DCU_Id -eq 'WDYFN' }).Result -eq 'Only in DCU - kept') 'the DCU driver is reported as kept'
$m = Merge-DATDellSupportPageComponent -SupportDrivers @(
    New-Page 'D6RT2' 'Intel PPM Provisioning Package' '8.0.0, A00' '2026-04-01T00:00:00' 'Intel-PPM-Provisioning-Package_D6RT2_WIN64_8.0.0_A00_04.exe'
)
Assert-That ((Get-InPackage $m) -eq 'D6RT2') 'an .exe only on the support page is still added, in any letter case'

Write-Host 'Dell''s importance of each release'
$dcuMe = New-Dcu 'M6WYJ' 'Intel Management Engine Components Installer' 'A16' '2613.9.28.0' 'October 01, 2026' 'Intel-Management-Engine-Components-Installer_M6WYJ_WIN64_2613.9.28.0_A16.EXE'
$dcuMe | Add-Member -NotePropertyName Criticality -NotePropertyValue 'Recommended'
$dcuCam = New-Dcu 'XX5G7' 'Intel 2D Imaging Driver for Camera' 'A14' '80.26100.0.30' 'September 01, 2026' 'Intel-2D-Imaging-Driver-for-Camera_XX5G7_WIN64_80.26100.0.30_A14.EXE'
$dcuCam | Add-Member -NotePropertyName Criticality -NotePropertyValue 'Optional'
$mi = Merge-DATDellSupportPageComponent -CatalogSelected @($dcuMe, $dcuCam) -SupportDrivers @(
    New-Page 'XWJMM' 'Intel Management Engine Components Installer' '2613.9.28.1, A17' '2026-11-20T00:00:00' 'Intel-Management-Engine-Components-Installer_XWJMM_WIN64_2613.9.28.1_A17.EXE' @('M6WYJ') -Imp 'Urgent'
)
$me = @($mi.Rows | Where-Object { $_.SupportPage_Id -eq 'XWJMM' })[0]
$cam = @($mi.Rows | Where-Object { $_.DCU_Id -eq 'XX5G7' })[0]
Assert-That ($me.Included_Importance -eq 'Urgent' -and $me.SupportPage_Importance -eq 'Urgent' -and $me.DCU_Importance -eq 'Recommended') 'each source keeps its own importance, and the package''s is the release it got'
Assert-That ($cam.Included_Importance -eq 'Optional' -and $cam.SupportPage_Importance -eq '' -and $cam.DriverPack_Importance -eq '') 'a driver only in DCU has DCU''s importance'
$ci = @(ConvertTo-DATDellReportRow -Rows @($me))
Assert-That ((($ci[0].PSObject.Properties.Name) -join ',') -like '*,Included_ReleaseDate,Included_Importance,Included_Source,*,DCU_Type,DCU_Importance,SupportPage_Id,*') 'the importance comes after the release date, and after each source''s type'

Write-Host 'A component that holds no driver is not in the package'
$nd = @(
    [pscustomobject]@{ Result = 'Only on support page - added'; Included_Id = 'KDC02'; DriverPack_Id = 'KDC02'; DriverPack_Version = '2.0.0.1'; Note = '' }
    [pscustomobject]@{ Result = 'Older release on support page - left out'; Included_Id = 'KDC02'; DriverPack_Id = ''; DriverPack_Version = ''; Note = 'Not packaged: the package has the newer release KDC02 instead (Included_Id)' }
    [pscustomobject]@{ Result = 'Same release'; Included_Id = 'G3KPN'; DriverPack_Id = ''; DriverPack_Version = ''; Note = '' }
)
$changed = Set-DATDellReportNonDriverRow -Rows $nd -Identifiers @('KDC02')
$ndCsv = @(ConvertTo-DATDellReportRow -Rows $nd)
Assert-That ($changed -eq 1 -and $ndCsv[0].Included -eq 'No' -and $ndCsv[0].Result -like 'No driver files*') 'an application is Included = No, with its reason'
Assert-That ($ndCsv[0].Note -like '*the driver pack has KDC02 2.0.0.1 as a driver*') 'the note says when the driver pack has it as a driver'
Assert-That ($ndCsv[1].Result -like 'Older release*' -and $ndCsv[2].Included -eq 'Yes') 'rows already left out and other components are unchanged'

Write-Host 'A DUP that holds no driver: the driver is taken from the driver pack'
$fbDir = Join-Path ([IO.Path]::GetTempPath()) ("DATFallback-" + [guid]::NewGuid().ToString('N'))
$packDrv = Join-Path $fbDir 'pack\Application\KDC02_A00-00'; $stage = Join-Path $fbDir 'Staging'
New-Item -ItemType Directory -Force -Path $packDrv, $stage | Out-Null
Set-Content -LiteralPath (Join-Path $packDrv 'WDTKernel.inf') -Value '[Version]'
$wdtInf = [pscustomobject]@{ Inf = 'WDTKernel.inf'; Version = '2.0.0.1'; Date = ''; HardwareIds = @('ROOT\WDT') }
$pd = @(
    [pscustomobject]@{ Identifier = 'KDC02'; Dir = $packDrv; Name = 'Application: WDTKernel.inf'; Version = '2.0.0.1'; ReleaseDate = '08/06/2026'; Infs = @($wdtInf) }
    [pscustomobject]@{ Identifier = 'EMPTY'; Dir = $packDrv; Name = 'x'; Version = '1'; ReleaseDate = ''; Infs = @() }
)
$fb = @(
    [pscustomobject]@{ Result = 'Only on support page - added'; Included_Id = 'KDC02'; Included_Version = '2.0.0.1, A00'; Included_ReleaseDate = '2026-08-06'; Included_File = 'Dell-Watchdog_KDC02.EXE'; DriverPack_Id = 'KDC02'; DriverPack_Version = '2.0.0.1'; Note = '' }
    [pscustomobject]@{ Result = 'Only on support page - added'; Included_Id = 'APP99'; Included_Version = '1'; Included_ReleaseDate = ''; Included_File = 'App.EXE'; DriverPack_Id = 'EMPTY'; DriverPack_Version = '1'; Note = '' }
)
try {
    $null = Set-DATDellReportNonDriverRow -Rows $fb -Identifiers @('KDC02', 'APP99')
    $taken = @(Add-DATDellDriverPackFallback -Rows $fb -Identifiers @('KDC02', 'APP99') -PackDrivers $pd -StagingDirectory $stage)
    $fbCsv = @(ConvertTo-DATDellReportRow -Rows $fb)
    Assert-That ($taken.Count -eq 1 -and (Test-Path -LiteralPath (Join-Path $stage 'DriverPack_KDC02\WDTKernel.inf'))) 'the driver pack''s folder is copied into the staging folder'
    Assert-That ($fbCsv[0].Included -eq 'Yes' -and $fbCsv[0].Included_Source -eq 'Driver pack' -and $fbCsv[0].Included_File -eq 'Application: WDTKernel.inf' -and $fbCsv[0].Note -notlike '*Not packaged*') 'the row says the package has it, from the driver pack'
    Assert-That ($fbCsv[1].Included -eq 'No' -and $fbCsv[1].Result -like 'No driver files*') 'a pack release without INF files is not taken'
} finally { Remove-Item -LiteralPath $fbDir -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host 'Hardware IDs from an INF, as Windows reads it'
$infDir = Join-Path ([IO.Path]::GetTempPath()) ("DATInf-" + [guid]::NewGuid().ToString('N'))
New-Item -Path $infDir -ItemType Directory -Force | Out-Null
$inf = Join-Path $infDir 'heci.inf'
@'
[Version]
Signature = "$WINDOWS NT$"
DriverVer = 01/13/2026,2603.9.4.0 ; the release

[Manufacturer]
%Intel% = Intel, NTamd64.10.0...16299, NTarm64

[Intel.NTamd64.10.0...16299]
%HECI_DESC% = HECI_Inst, PCI\VEN_8086&DEV_51E0
%HECI_DESC% = HECI_Inst, PCI\VEN_8086&DEV_7E70, PCI\CC_078000
"Software ; component" = SWC_Inst, %DAL_ID%

[Intel.NTarm64]
%HECI_DESC% = HECI_Inst, PCI\VEN_8086&DEV_ARM1

[Strings]
Intel = "Intel"
HECI_DESC = "Intel(R) Management Engine Interface"
DAL_ID = "SWC\3C4852D6-D47B-4F46-B05E-B5EDC1AA440E"
'@ | Set-Content -LiteralPath $inf -Encoding Unicode
$i = Get-DATInfHardwareId -Path $inf
Assert-That ($i.Version -eq '2603.9.4.0' -and $i.Date -eq '01/13/2026') 'the version and date are read'
Assert-That (($i.HardwareIds -join ',') -eq 'PCI\CC_078000,PCI\VEN_8086&DEV_51E0,PCI\VEN_8086&DEV_7E70,SWC\3C4852D6-D47B-4F46-B05E-B5EDC1AA440E') 'the x64 IDs, compatible IDs and expanded %strings%, not the arm64 section'

Write-Host 'Comments and quotes in an INF: only a quote before the first ; needs the character scan'
$inf2 = Join-Path $infDir 'quotes.inf'
@'
; a comment line, with "quotes" ; and more
[Version] ; the version section
DriverVer=%DrvDate%,%DrvVer%

[Manufacturer]
%Mfg%=Models,NTamd64

[Models.NTamd64] ; x64 models
"Name ""with"" ; a semicolon" = Inst, PCI\VEN_1234&DEV_0001 ; a trailing comment
Plain name = Inst, PCI\VEN_1234&DEV_0002;no space before the comment
Quoted after = Inst, "PCI\VEN_1234&DEV_0003" ; "quoted" comment
Empty =
[]

[Strings]
Mfg = "Test"
DrvDate = "12/01/2026"
DrvVer = "1.2.3.4"
'@ | Set-Content -LiteralPath $inf2 -Encoding UTF8
$q = Get-DATInfHardwareId -Path $inf2
Assert-That ($q.Version -eq '1.2.3.4' -and $q.Date -eq '12/01/2026') 'the version and date come from %strings%'
Assert-That (($q.HardwareIds -join ',') -eq 'PCI\VEN_1234&DEV_0001,PCI\VEN_1234&DEV_0002,PCI\VEN_1234&DEV_0003') 'a ; inside quotes is not a comment, one outside is, with or without a space'

Write-Host 'Hardware IDs in the report'
$old = [pscustomobject]@{ Inf = 'heci.inf'; Version = '2433.6.3.0'; Date = ''; HardwareIds = @('PCI\VEN_8086&DEV_51E0', 'PCI\VEN_8086&DEV_D270') }
$new = [pscustomobject]@{ Inf = 'heci.inf'; Version = '2603.9.4.0'; Date = ''; HardwareIds = @('PCI\VEN_8086&DEV_51E0', 'PCI\VEN_8086&DEV_7E70') }
$hid = [pscustomobject]@{ Inf = 'HidEventFilter.inf'; Version = '2.2.2.9'; Date = ''; HardwareIds = @('ACPI\INTC1070') }
$rows = @(
    [pscustomobject][ordered]@{ Result = 'Same release'; Driver = 'Intel ME'; DriverPack_Id = ''; Included_File = 'ME_M6WYJ.EXE'; Note = '' }
    [pscustomobject][ordered]@{ Result = 'Only in driver pack - not in package'; Driver = 'chipset: heci.inf'; DriverPack_Id = 'D4RPV'; Included_File = ''; Note = '' }
    [pscustomobject][ordered]@{ Result = 'Only in driver pack - not in package'; Driver = 'input: HidEventFilter.inf'; DriverPack_Id = '78FNP'; Included_File = ''; Note = '' }
)
$hw = Add-DATDellReportHardwareId -Rows $rows `
    -DriverPack @([pscustomobject]@{ Identifier = 'D4RPV'; Infs = @($old) }, [pscustomobject]@{ Identifier = '78FNP'; Infs = @($hid) }) `
    -Components @([pscustomobject]@{ Identifier = 'M6WYJ'; FileName = 'ME_M6WYJ.EXE'; Infs = @($new) }, [pscustomobject]@{ Identifier = '92FH5'; FileName = 'HID_92FH5.EXE'; Infs = @([pscustomobject]@{ Inf = 'HidEventFilter.inf'; Version = '2.2.2.18'; HardwareIds = @('ACPI\INTC1070') }) })
$notes = $hw.Notes
Assert-That ($rows[0].Included_HardwareIdCount -eq 2) 'a packaged driver shows how many hardware IDs it installs on'
$hc = @(ConvertTo-DATDellReportRow -Rows @($rows[0]))
Assert-That ((($hc[0].PSObject.Properties.Name) | Select-Object -Last 3) -join ',' -eq 'DriverPack_HardwareIdCount,Included_HardwareIdCount,Note') 'the hardware ID counts, added after the build, come before Note, which is last'
Assert-That ($rows[1].DriverPack_HardwareIdCount -eq 2 -and $rows[1].Result -eq 'Not needed - left out on purpose') 'a pack driver whose missing ID a newer INF of the same name dropped is not needed'
Assert-That ($rows[1].Note -like "1 of 2 hardware IDs are not in the package, all on purpose: 1 that the package's newer heci.inf no longer lists*PCI\VEN_8086&DEV_D270*" -and @($notes | Where-Object { $_ -like '`[Warning`]*D4RPV*' }).Count -eq 0) 'the note says why, and the log does not warn'
Assert-That ($rows[2].Result -eq 'Covered by the package - not needed' -and $rows[2].Note -like 'All 1 hardware IDs are covered by the package (92FH5)*') 'a pack driver whose devices the package covers is not needed'
Assert-That ($rows[1].Match_Driver -eq 'Hardware ID' -and $rows[1].Included_Id -eq 'M6WYJ' -and $rows[1].Included_File -eq 'ME_M6WYJ.EXE') 'a pack-only driver is matched to the package component by hardware ID'
Assert-That ($rows[2].Match_Driver -eq 'Hardware ID' -and $rows[2].Included_File -eq 'HID_92FH5.EXE') 'with the component''s file'
Assert-That (@($rows | Where-Object { $null -eq $_.PSObject.Properties['DriverPack_HardwareIdCount'] }).Count -eq 0) 'every row gets the columns, so the CSV has them'
Assert-That (@($rows | Where-Object { $_.PSObject.Properties.Name -match '^(DriverPack_Inf|InPackage_Inf|NotInPackage_HardwareIds)$' }).Count -eq 0) 'the INF names and the ID list are left to the hardware ID report'
$d270 = @($hw.HardwareIdRows | Where-Object { $_.HardwareId -eq 'PCI\VEN_8086&DEV_D270' })
Assert-That ($d270.Count -eq 1 -and $d270[0].Source -eq 'Driver pack' -and $d270[0].Release_Id -eq 'D4RPV' -and $d270[0].Included -eq 'No') 'the hardware ID report has one row per ID, with its source and whether the package covers it'

Write-Host 'Why IDs of a driver only in the driver pack are not in the package'
$iclsOld = [pscustomobject]@{ Inf = 'iclsClient.inf'; Version = '2435.6.14.0'; Date = ''; HardwareIds = @('SWC\PROVIDER_INTEL_COMPONENT_ICLSCLIENT_ES_ONLY', 'PCI\VEN_8086&DEV_51E0&SUBSYS_0B041028', 'PCI\VEN_8086&DEV_51E0&SUBSYS_0AFF1028') }
$why = @([pscustomobject][ordered]@{ Result = 'Only in driver pack - not in package'; Driver = 'chipset: iclsClient.inf'; DriverPack_Id = 'D4RPV'; Included_File = ''; Note = '' })
$hwWhy = Add-DATDellReportHardwareId -Rows $why -SystemIds @('0B04') `
    -DriverPack @([pscustomobject]@{ Identifier = 'D4RPV'; Infs = @($iclsOld) }) `
    -Components @([pscustomobject]@{ Identifier = 'M6WYJ'; FileName = 'ME_M6WYJ.EXE'; Infs = @([pscustomobject]@{ Inf = 'heci.inf'; Version = '2603.9.4.0'; HardwareIds = @('PCI\VEN_8086&DEV_51E0&SUBSYS_0B041028') }) })
Assert-That ($why[0].Result -eq 'Not needed - left out on purpose') 'a software component and another model''s ID are left out on purpose'
Assert-That ($why[0].Note -like '*1 software component(s), which exist only when a driver creates them*' -and $why[0].Note -like '*1 of other Dell models (PCI\VEN_8086&DEV_51E0&SUBSYS_0AFF1028)*' -and $why[0].Note -like '*the rest are covered by M6WYJ') 'the note gives each reason with its IDs, and what covers the rest'
$open = @([pscustomobject][ordered]@{ Result = 'Only in driver pack - not in package'; Driver = 'chipset: iclsClient.inf'; DriverPack_Id = 'D4RPV'; Included_File = ''; Note = '' })
$hwOpen = Add-DATDellReportHardwareId -Rows $open -SystemIds @('0B04') `
    -DriverPack @([pscustomobject]@{ Identifier = 'D4RPV'; Infs = @($iclsOld) }) -Components @()
Assert-That ($open[0].Result -eq 'Only in driver pack - not in package' -and $open[0].Note -like '1 of 3 hardware IDs are not covered by the package*and 2 more are left out on purpose*check whether a device needs this driver') 'an ID of this model with no reason keeps the label and asks for a check'
Assert-That (@($hwOpen.Notes | Where-Object { $_ -like '`[Warning`]*D4RPV*SUBSYS_0B041028*' }).Count -eq 1 -and @($hwOpen.Notes | Where-Object { $_ -like '`[Warning`]*SWC*' }).Count -eq 0) 'and the log warns about that ID only'
$noSys = @([pscustomobject][ordered]@{ Result = 'Only in driver pack - not in package'; Driver = 'x'; DriverPack_Id = 'D4RPV'; Included_File = ''; Note = '' })
$null = Add-DATDellReportHardwareId -Rows $noSys -DriverPack @([pscustomobject]@{ Identifier = 'D4RPV'; Infs = @($iclsOld) }) -Components @()
Assert-That ($noSys[0].Result -eq 'Only in driver pack - not in package') 'without SystemIDs no ID counts as another model''s'
Assert-That (@($hw.HardwareIdRows | Where-Object { $_.HardwareId -eq 'PCI\VEN_8086&DEV_51E0' }).Count -eq 2) 'an ID in both the driver pack and the package has a row for each'
# Precision 7680, 2026-12-23: Inf_Date was MM/dd/yyyy as in DriverVer, and WiMan.inf listed IDs in several sections
$wiman = [pscustomobject]@{ Inf = 'WiMan.inf'; Version = '2543.98.178.0'; Date = '07/18/1968'; HardwareIds = @('SWC\86B43EA6', 'SWC\86B43EA6', 'SWC\A3C034FB') }
$hw2 = Add-DATDellReportHardwareId -Rows @() -DriverPack @([pscustomobject]@{ Identifier = 'G896W'; Infs = @($wiman) }) -Components @()
Assert-That (@($hw2.HardwareIdRows).Count -eq 2) 'an ID an INF lists twice is one row in the hardware ID report'
Assert-That (@($hw2.HardwareIdRows | Where-Object { $_.Inf_Date -ne '1968-07-18' }).Count -eq 0) 'the hardware ID report gives Inf_Date as yyyy-MM-dd'
Remove-Item -LiteralPath $infDir -Recurse -Force -ErrorAction SilentlyContinue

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
$wwan = 'dell wireless qualcomm snapdragon x12 firmware'
$sel = Select-DATDellLatestComponent -Applicable @(
    [pscustomobject]@{ Category = 'Network'; Name = 'Dell Wireless 5825e and Qualcomm Snapdragon X12 Firmware'; Signature = $wwan; Version = 'A06'; VendorVersion = '6.1.5.43'; ReleaseSort = [datetime]'2025-06-10'; Identifier = '5873G' }
    [pscustomobject]@{ Category = 'Network'; Name = 'Dell Wireless 5826e and Qualcomm Snapdragon X12 Firmware'; Signature = $wwan; Version = 'A11'; VendorVersion = '1.0.22.31'; ReleaseSort = [datetime]'2026-03-20'; Identifier = 'X7KP1' }
)
Assert-That (@($sel.Selected).Count -eq 1 -and $sel.Selected[0].Identifier -eq 'X7KP1' -and @($sel.Notes).Count -eq 0) 'two products in one group: the date decides, not a higher number from another maker (DW5826e over DW5825e, Latitude 7450)'
$sel = Select-DATDellLatestComponent -Applicable @(
    [pscustomobject]@{ Category = 'Network'; Name = 'Intel BE2xx/AX4xx/AX2xx/9xxx Bluetooth Driver'; Signature = $bt; Version = 'A48'; VendorVersion = '23.150.0.3'; ReleaseSort = [datetime]'2025-09-16'; Identifier = 'B48' }
    [pscustomobject]@{ Category = 'Network'; Name = 'Intel BE2xx/AX4xx/AX2xx/9xxx Bluetooth Driver'; Signature = $bt; Version = 'A49'; VendorVersion = '23.160.0.9'; ReleaseSort = [datetime]'2025-08-22'; Identifier = 'B49' }
    [pscustomobject]@{ Category = 'Network'; Name = 'Intel AX211 Bluetooth Driver'; Signature = $bt; Version = 'A10'; VendorVersion = '99.0.0.1'; ReleaseSort = [datetime]'2024-01-10'; Identifier = 'OLD' }
)
Assert-That ($sel.Selected[0].Identifier -eq 'B49') 'with an older product of another name in the group, the version number still decides within the newest product'

Write-Host 'The report says first what the package got'
$rr = @(ConvertTo-DATDellReportRow -Rows @(
    [pscustomobject]@{ Category = 'Audio'; Driver = 'Realtek'; Result = 'Support page newer'; Match_Driver = 'x'; Note = '' }
    [pscustomobject]@{ Category = 'Chipset'; Driver = 'Genesys'; Result = 'Same release'; Match_Driver = 'Release ID'; Note = '' }
    [pscustomobject]@{ Category = 'Chipset'; Driver = 'Genesys'; Result = 'Older release on support page - left out'; Match_Driver = ''; Note = '' }
    [pscustomobject]@{ Category = 'chipset'; Driver = 'chipset: DAL.inf'; Result = 'Only in driver pack - not in package'; Match_Driver = ''; Note = '' }
    [pscustomobject]@{ Category = 'Driver pack'; Driver = 'RRD1V'; Result = 'Driver pack in DriverPackCatalog'; Match_Driver = ''; Note = '' }
    [pscustomobject]@{ Category = 'Video'; Driver = 'Intel'; Result = 'DCU newer - DCU kept'; Match_Driver = ''; Note = '' }
    [pscustomobject]@{ Category = 'Modem'; Driver = 'Kit'; Result = 'Not a Dell Update Package - left out'; Match_Driver = ''; Note = '' }
))
Assert-That ((($rr[0].PSObject.Properties.Name) -join ',') -like 'Category,Driver,Included,Included_Id,Included_Version,Included_ReleaseDate,Included_Importance,Included_Source,Included_File,Result,Match_Driver,Match_Newest,*') 'what the package got comes right after the driver, then how it was matched'
Assert-That (($rr | ForEach-Object { $_.Included }) -join ',' -eq 'Yes,Yes,No,No,,Yes,No') 'Included'
Assert-That (($rr | ForEach-Object { $_.Included_Source }) -join ',' -eq 'Support page,DCU and support page,,,,DCU,') 'Included_Source'
$hwRow = [pscustomobject]@{ HardwareId = 'PCI\VEN_8086&DEV_51E0'; Source = 'Package'; Release_Id = 'M6WYJ'; Inf = 'heci.inf'; Inf_Version = '2603.9.4.0'; Inf_Date = '01/13/2026'; Included = 'Yes' }
$hr = @(ConvertTo-DATDellReportRow -Rows @($hwRow))
Assert-That ((($hr[0].PSObject.Properties.Name) -join ',') -eq 'HardwareId,Source,Release_Id,Inf,Inf_Version,Inf_Date,Included' -and $hr[0].Source -eq 'Package') 'a hardware ID row keeps its own columns and Source'

Write-Host 'An incomplete build is never taken as current (Latitude 5430, December 2026)'
$fp = '069ae6d2'
Assert-That (Test-DATDellLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = $fp; incompleteCount = 0 }) -Fingerprint $fp) 'a complete build with the same fingerprint is current'
Assert-That (-not (Test-DATDellLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = $fp; incompleteCount = 1 }) -Fingerprint $fp)) 'an incomplete build with the same fingerprint is rebuilt'
Assert-That (-not (Test-DATDellLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = 'other'; incompleteCount = 0 }) -Fingerprint $fp)) 'another fingerprint is rebuilt'
Assert-That (Test-DATDellLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = $fp }) -Fingerprint $fp) 'an entry from before incompleteCount existed counts as complete'
Assert-That (-not (Test-DATDellLatestSetUnchanged -Entry $null -Fingerprint $fp)) 'no entry is rebuilt'

# With the support page button: the DUP files and the driver pack count too (Get-DATDellSupportBuildKey)
$script:DATDellSupportBuildRules = 1
$dups = @(
    [pscustomobject]@{ Identifier = 'TV5XX'; FileName = 'Intel-BE2xx-AX4xx-AX2xx-9xxx-and-Killer-BE17xx-AX16xx_TV5XX_WIN64_24.70.0.4_A78_01.EXE' }
    [pscustomobject]@{ Identifier = 'MVVNT'; FileName = 'Realtek-High-Definition-Audio-Driver_MVVNT_WIN64_6.0.9954.2_A90.EXE' }
)
$pack = [pscustomobject]@{ Identifier = 'RRD1V'; Version = 'A13' }
$key = Get-DATDellSupportBuildKey -Components $dups -DriverPackInfo $pack
Assert-That ($key -match '^[0-9a-f]{64}$') 'the support build key is a SHA-256'
Assert-That ($key -eq (Get-DATDellSupportBuildKey -Components @($dups[1], $dups[0]) -DriverPackInfo $pack)) 'the key does not depend on the order of the DUPs'
$newFile = @([pscustomobject]@{ Identifier = 'TV5XX'; FileName = 'Intel-BE2xx-AX4xx-AX2xx-9xxx-and-Killer-BE17xx-AX16xx_TV5XX_WIN64_24.70.0.4_A78_02.EXE' }, $dups[1])
Assert-That ($key -ne (Get-DATDellSupportBuildKey -Components $newFile -DriverPackInfo $pack)) 'a new file under the same release ID changes the key'
Assert-That ($key -ne (Get-DATDellSupportBuildKey -Components $dups -DriverPackInfo ([pscustomobject]@{ Identifier = 'RRD1V'; Version = 'A14' }))) 'a new driver pack changes the key'
Assert-That ($key -ne (Get-DATDellSupportBuildKey -Components $dups -DriverPackInfo $null)) 'no driver pack changes the key'
$script:DATDellSupportBuildRules = 2
Assert-That ($key -ne (Get-DATDellSupportBuildKey -Components $dups -DriverPackInfo $pack)) 'new rules change the key'
$script:DATDellSupportBuildRules = 1
Assert-That ('' -eq (Get-DATDellSupportBuildKey -Components @() -DriverPackInfo $pack)) 'no components give no key'
Assert-That (Test-DATDellLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = $fp; incompleteCount = 0; supportBuildKey = $key }) -Fingerprint $fp -SupportBuildKey $key) 'same fingerprint and same key: current'
Assert-That (-not (Test-DATDellLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = $fp; incompleteCount = 0; supportBuildKey = 'other' }) -Fingerprint $fp -SupportBuildKey $key)) 'same fingerprint, another key: rebuilt'
Assert-That (-not (Test-DATDellLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = $fp; incompleteCount = 0 }) -Fingerprint $fp -SupportBuildKey $key)) 'an entry without a key (the 5430 from 2026-12-22) is rebuilt with the button'
Assert-That (Test-DATDellLatestSetUnchanged -Entry ([pscustomobject]@{ fingerprint = $fp; incompleteCount = 0 }) -Fingerprint $fp) 'without the button the key plays no part, as upstream'
$buildText = ($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-DATDellLatestDriverPackage' }, $false) | Select-Object -First 1).Extent.Text
Assert-That ($buildText.Contains('-SupportBuildKey $supportBuildKey') -and $buildText.Contains('supportBuildKey    = "$supportBuildKey"')) 'the build checks the key and writes it to the manifest'
$psm1Text = Get-Content -Raw -LiteralPath $psm1
Assert-That ($psm1Text -match '(?m)^\$script:DATDellSupportBuildRules = \d+') 'the rules version is set in the module'

Write-Host 'Which product on the support site is the model'
function New-Dl($Id, $Type = 'DRVR', [string[]]$Older = @()) { [pscustomobject]@{ DriverId = $Id; Type = $Type; OtherVersions = $Older; Predecessor = '' } }
$laptop = [pscustomobject]@{ Code = 'optiplex-7010-micro'; Name = 'OptiPlex 7010 Micro'; Drivers = @((New-Dl 'BIOS1' 'BIOS' @('BIOS0')), (New-Dl 'AUD1'), (New-Dl 'NIC1')) }
$tower  = [pscustomobject]@{ Code = 'optiplex-7010-tower'; Name = 'OptiPlex 7010 Tower'; Drivers = @((New-Dl 'BIOS9' 'BIOS'), (New-Dl 'AUD1'), (New-Dl 'NIC1'), (New-Dl 'GPU1')) }
$p = Select-DATDellSupportProduct -Model 'OptiPlex 7010' -Candidates @($laptop, $tower) -ReferenceIds @('AUD1', 'NIC1', 'GPU1', 'BIOS0') -ReferenceBiosIds @('BIOS0')
Assert-That ($p.ProductCode -eq 'optiplex-7010-micro') 'the BIOS decides, also through Dell''s older BIOS releases'
$p = Select-DATDellSupportProduct -Model 'OptiPlex 7010' -Candidates @($laptop, $tower) -ReferenceIds @('AUD1', 'NIC1', 'GPU1')
Assert-That ($p.ProductCode -eq 'optiplex-7010-tower') 'without a BIOS match, the most shared release IDs decide'
$p = Select-DATDellSupportProduct -Model 'OptiPlex 7010' -Candidates @($laptop, $tower) -ReferenceIds @('XXX1') -NoThrow
Assert-That ($null -eq $p) 'a product that shares nothing with DCU is never chosen'
$p = Select-DATDellSupportProduct -Model 'OptiPlex 7010' -Candidates @($laptop, $tower) -NoThrow
Assert-That ($null -eq $p) 'two products and no SystemIDs: no guess'
$p = Select-DATDellSupportProduct -Model 'OptiPlex 7010' -Candidates @($tower)
Assert-That ($p.ProductCode -eq 'optiplex-7010-tower' -and @($p.Notes).Count -eq 0) 'one product and no SystemIDs: the name decides'

$plus = [pscustomobject]@{ Code = 'optiplex-7020t-plus-desktop'; Name = 'OptiPlex Tower Plus 7020'; Drivers = $tower.Drivers }
$towerNamed = [pscustomobject]@{ Code = 'optiplex-7020t-desktop'; Name = 'OptiPlex Tower 7020'; Drivers = $tower.Drivers }
$p = Select-DATDellSupportProduct -Model 'OptiPlex Tower 7020' -Candidates @($plus, $towerNamed) -ReferenceIds @('AUD1', 'NIC1', 'GPU1', 'BIOS9') -ReferenceBiosIds @('BIOS9')
Assert-That ($p.ProductCode -eq 'optiplex-7020t-desktop' -and @($p.Notes | Where-Object { $_ -like '*Warning*' }).Count -eq 0) 'equal matches with the same list: the closest name, no warning'

Write-Host 'Two names, the same INF files: the older is left out (Dell Pro 14 Plus, December 2026)'
$gfxInfs = { param($v) @('iigd_dch.inf', 'iigd_ext.inf', 'cui_dch.inf', 'igs.inf', 'GSCAuxDriver.inf') | ForEach-Object { [pscustomobject]@{ Inf = $_; Version = $v; Date = ''; HardwareIds = @('PCI\VEN_8086&DEV_7D51') } } }
$g3 = [pscustomobject]@{ Identifier = 'G3KPN'; FileName = 'Intel-Graphics-Driver_G3KPN_WIN64_32.0.101.9150_A03.EXE'; Infs = @(& $gfxInfs '32.0.101.9150')
    Release = [pscustomobject]@{ Name = 'Intel Graphics Driver'; Version = 'A03'; VendorVersion = '32.0.101.9150'; ReleaseSort = [datetime]'2026-12-03' } }
$f6 = [pscustomobject]@{ Identifier = '6F6N1'; FileName = 'Intel-Graphics-UHD-Iris-Xe-Arc-Arc-Pro-Graphics-Driver_6F6N1_WIN64_32.0.101.8724_A03.EXE'; Infs = @(& $gfxInfs '32.0.101.8724')
    Release = [pscustomobject]@{ Name = 'Intel Graphics/UHD/Iris Xe/Arc/Arc Pro Graphics Driver'; Version = '32.0.101.8724, A03'; ReleaseSort = [datetime]'2026-05-22' } }
$wifi = [pscustomobject]@{ Identifier = '474T1'; FileName = 'Wifi_474T1.EXE'; Infs = @([pscustomobject]@{ Inf = 'Netwtw.inf'; Version = '24.80.0.2'; HardwareIds = @('PCI\VEN_8086&DEV_272B') })
    Release = [pscustomobject]@{ Name = 'Intel Wi-Fi'; VendorVersion = '24.80.0.2'; ReleaseSort = [datetime]'2026-10-27' } }
$bt = [pscustomobject]@{ Identifier = 'T33YW'; FileName = 'BT_T33YW.EXE'; Infs = @([pscustomobject]@{ Inf = 'ibtusb.inf'; Version = '24.80.0.2'; HardwareIds = @('USB\VID_8087&PID_0037') })
    Release = [pscustomobject]@{ Name = 'Intel Bluetooth'; VendorVersion = '24.80.0.2'; ReleaseSort = [datetime]'2026-10-27' } }
$noInf = [pscustomobject]@{ Identifier = 'APP01'; FileName = 'App.EXE'; Infs = @(); Release = [pscustomobject]@{ Name = 'App'; VendorVersion = '1.0' } }
$noInf2 = [pscustomobject]@{ Identifier = 'APP02'; FileName = 'App2.EXE'; Infs = @(); Release = [pscustomobject]@{ Name = 'App 2'; VendorVersion = '2.0' } }
$pairs = @(Select-DATDellSameInfRelease -Components @($f6, $wifi, $g3, $bt, $noInf, $noInf2))
Assert-That ($pairs.Count -eq 1 -and $pairs[0].Older.Identifier -eq '6F6N1' -and $pairs[0].Newer.Identifier -eq 'G3KPN') '6F6N1 (8724) is left out for G3KPN (9150), whatever the order'
$pairs = @(Select-DATDellSameInfRelease -Components @($g3, $f6))
Assert-That ($pairs.Count -eq 1 -and $pairs[0].Older.Identifier -eq '6F6N1') 'also with the newer first'
Assert-That ($pairs[0].Basis -eq 'Version') 'the pair says what decided which is newest'
Assert-That (@(Select-DATDellSameInfRelease -Components @($wifi, $bt)).Count -eq 0) 'different INF files are two drivers, also with the same version (Wi-Fi and Bluetooth)'
Assert-That (@(Select-DATDellSameInfRelease -Components @($noInf, $noInf2)).Count -eq 0) 'components without INF files are never matched'
$fewer = [pscustomobject]@{ Identifier = 'G3OLD'; FileName = 'G3OLD.EXE'; Infs = @(& $gfxInfs '1' | Select-Object -First 3); Release = [pscustomobject]@{ Name = 'Old'; VendorVersion = '1.0' } }
$sub = @(Select-DATDellSameInfRelease -Components @($g3, $fewer))
Assert-That ($sub.Count -eq 1 -and $sub[0].Older.Identifier -eq 'G3OLD' -and $sub[0].Match -eq 'INF files and hardware IDs') 'a part of a newer one''s INF files, with all its hardware IDs there, is left out too'
Assert-That ($pairs[0].Match -eq 'INF files') 'the same set of INF files says so'
$arc = [pscustomobject]@{ Identifier = '0FFPJ'; FileName = '0FFPJ.EXE'; Infs = @(& $gfxInfs '32.0.101.8724' | Select-Object -First 3) + @([pscustomobject]@{ Inf = 'iigd_dch_d.inf'; Version = '32.0.101.8724'; HardwareIds = @('PCI\VEN_8086&DEV_5690') })
    Release = [pscustomobject]@{ Name = 'Intel Graphics/UHD Graphics Driver'; Version = '32.0.101.8724, A00'; ReleaseSort = [datetime]'2026-06-12' } }
Assert-That (@(Select-DATDellSameInfRelease -Components @($g3, $arc)).Count -eq 0) 'an INF file the newer lacks keeps the older (Arc on QBM1250)'
$extraId = [pscustomobject]@{ Identifier = 'G3ID'; FileName = 'G3ID.EXE'; Infs = @([pscustomobject]@{ Inf = 'iigd_dch.inf'; Version = '1'; HardwareIds = @('PCI\VEN_8086&DEV_7D51', 'PCI\VEN_8086&DEV_5690') }); Release = [pscustomobject]@{ Name = 'Old'; VendorVersion = '1.0' } }
Assert-That (@(Select-DATDellSameInfRelease -Components @($g3, $extraId)).Count -eq 0) 'a hardware ID the newer lacks keeps the older'
$newerPart = [pscustomobject]@{ Identifier = 'G3NEW'; FileName = 'G3NEW.EXE'; Infs = @(& $gfxInfs '1' | Select-Object -First 3); Release = [pscustomobject]@{ Name = 'New'; VendorVersion = '99.0' } }
Assert-That (@(Select-DATDellSameInfRelease -Components @($g3, $newerPart)).Count -eq 0) 'a newer release is never left out for an older one that covers it'
$noPack = @(Select-DATDellSameInfRelease -Components @($g3, $arc) -PackHardwareIds @('PCI\VEN_8086&DEV_7D51', 'PCI\VEN_8086&DEV_9999'))
Assert-That ($noPack.Count -eq 1 -and $noPack[0].Older.Identifier -eq '0FFPJ' -and $noPack[0].Match -eq 'Hardware IDs in the driver pack') 'the driver pack decides: IDs only the older has, none of them in the pack, leave it out'
Assert-That (@(Select-DATDellSameInfRelease -Components @($g3, $arc) -PackHardwareIds @('PCI\VEN_8086&DEV_5690')).Count -eq 0) 'an ID only the older has that the driver pack has keeps it (0FFPJ on QBM1250)'
Assert-That (@(Select-DATDellSameInfRelease -Components @($wifi, $bt) -PackHardwareIds @('PCI\VEN_8086&DEV_0000')).Count -eq 0) 'no INF file in common: two drivers, whatever the pack has'
$noCommonId = [pscustomobject]@{ Identifier = 'G3OTH'; FileName = 'G3OTH.EXE'; Infs = @([pscustomobject]@{ Inf = 'iigd_dch.inf'; Version = '1'; HardwareIds = @('PCI\VEN_8086&DEV_1111') }); Release = [pscustomobject]@{ Name = 'Old'; VendorVersion = '1.0' } }
Assert-That (@(Select-DATDellSameInfRelease -Components @($g3, $noCommonId) -PackHardwareIds @('PCI\VEN_8086&DEV_7D51')).Count -eq 0) 'no hardware ID in common: two drivers'
Write-Host 'No driver of the driver pack disappears'
$forms = @(Get-DATHardwareIdForm -Id 'PCI\VEN_8086&DEV_7D60&SUBSYS_0C2C1028&REV_04')
Assert-That (($forms -join ',') -eq 'PCI\VEN_8086&DEV_7D60&SUBSYS_0C2C1028&REV_04,PCI\VEN_8086&DEV_7D60&SUBSYS_0C2C1028,PCI\VEN_8086&DEV_7D60') 'an ID and its more general forms, down to vendor and device'
$set = [System.Collections.Generic.HashSet[string]]::new([string[]]@('PCI\VEN_8086&DEV_7D60'), [System.StringComparer]::OrdinalIgnoreCase)
Assert-That ((Test-DATDellOtherModelHardwareId -Id 'PCI\VEN_10DE&DEV_1340&SUBSYS_062B1028' -SystemIds @('0C41')) -and -not (Test-DATDellOtherModelHardwareId -Id 'PCI\VEN_8086&DEV_2723&SUBSYS_00848086' -SystemIds @('0C41')) -and -not (Test-DATDellOtherModelHardwareId -Id 'PCI\VEN_10DE&DEV_1340&SUBSYS_0C411028' -SystemIds @('0C41'))) 'only a Dell SUBSYS with another SystemID is another model''s device'
Assert-That ((Test-DATHardwareIdCovered -Id 'PCI\VEN_8086&DEV_7D60&SUBSYS_0C2C1028' -Covered $set) -and -not (Test-DATHardwareIdCovered -Id 'IBTPCI\PCIDEVICE' -Covered $set)) 'a general ID covers the specific one; an ID without & needs itself'
$guardPack = @('PCI\VEN_8086&DEV_5690')
Assert-That (@(Select-DATDellSameInfRelease -Components @($g3, $f6, $arc) -PackHardwareIds $guardPack | Where-Object { $_.Older.Identifier -eq '0FFPJ' }).Count -eq 0) 'a pair is never made when the newer lacks an ID of the older that the driver pack has'
$f6b = [pscustomobject]@{ Identifier = '6F6N1'; FileName = '6F6N1.EXE'; Infs = @(& $gfxInfs '32.0.101.8724') + @([pscustomobject]@{ Inf = 'iigd_dch.inf'; Version = '1'; HardwareIds = @('PCI\VEN_8086&DEV_ABCD') }); Release = $f6.Release }
Assert-That (@(Select-DATDellSameInfRelease -Components @($g3, $f6b) -PackHardwareIds @('PCI\VEN_8086&DEV_ABCD')).Count -eq 0) 'also with the same INF files'
Assert-That (@(Select-DATDellSameInfRelease -Components @($g3, $f6b) -PackHardwareIds @('PCI\VEN_8086&DEV_7D51')).Count -eq 1) 'and the pair stands when the pack has no ID that would be lost'
$cvDir = Join-Path ([IO.Path]::GetTempPath()) ("DATCoverage-" + [guid]::NewGuid().ToString('N'))
$btDir = Join-Path $cvDir 'pack\Network\C9M9C_A00-00'; $gpDir = Join-Path $cvDir 'pack\Video\W8X2C_A00-00'; $cvStage = Join-Path $cvDir 'Staging'
New-Item -ItemType Directory -Force -Path $btDir, $gpDir, $cvStage | Out-Null
Set-Content -LiteralPath (Join-Path $btDir 'ibtpci.inf') -Value '[Version]'
$packDrivers = @(
    [pscustomobject]@{ Identifier = 'C9M9C'; Dir = $btDir; Name = 'Network: ibtpci.inf, ibtusb.inf'; Category = 'Network'; Version = '24.50.0.4'; ReleaseDate = '01/01/2026'; Type = 'DRVR'
        Infs = @([pscustomobject]@{ Inf = 'ibtpci.inf'; HardwareIds = @('IBTPCI\PCIDEVICE') }, [pscustomobject]@{ Inf = 'ibtusb.inf'; HardwareIds = @('USB\VID_8087&PID_0037') }) }
    [pscustomobject]@{ Identifier = 'W8X2C'; Dir = $gpDir; Name = 'Video: iigd_dch.inf'; Category = 'Video'; Version = '1'; ReleaseDate = ''; Type = 'DRVR'
        Infs = @([pscustomobject]@{ Inf = 'iigd_dch.inf'; HardwareIds = @('PCI\VEN_8086&DEV_7D60&SUBSYS_0C2C1028') }) }
)
$pkgComponents = @([pscustomobject]@{ Identifier = 'T33YW'; FileName = 'BT.EXE'; Infs = @([pscustomobject]@{ Inf = 'ibtusb.inf'; HardwareIds = @('USB\VID_8087&PID_0037') }) }
    [pscustomobject]@{ Identifier = '0FFPJ'; FileName = 'GFX.EXE'; Infs = @([pscustomobject]@{ Inf = 'iigd_dch_d.inf'; HardwareIds = @('PCI\VEN_8086&DEV_7D60') }) })
$cvRows = @([pscustomobject][ordered]@{ Category = 'Network'; Driver = 'Intel Bluetooth'; Result = 'Same release'; Included_Id = 'T33YW'; Included_Version = '24.80.0.2'; Included_ReleaseDate = ''; Included_File = 'BT.EXE'; DriverPack_Id = 'C9M9C'; DriverPack_Version = '24.50.0.4'; DriverPack_ReleaseDate = ''; DriverPack_Type = 'DRVR'; Note = '' })
try {
    # Pro Micro Plus QBM1250: T33YW has ibtpci.inf newer than the driver pack's C9M9C, without IBTPCI\PCIDEVICE
    $t33 = @([pscustomobject]@{ Identifier = 'T33YW'; FileName = 'BT.EXE'; Release = [pscustomobject]@{ Version = '24.80.0.2' }; Infs = @(
                [pscustomobject]@{ Inf = 'ibtusb.inf'; Version = '24.80.0.2'; Date = '2026-09-01'; HardwareIds = @('USB\VID_8087&PID_0037') }
                [pscustomobject]@{ Inf = 'ibtpci.inf'; Version = '24.80.0.2'; Date = '2026-09-01'; HardwareIds = @('IBTPDODEVICE\HCIH4') }) })
    $c9 = @([pscustomobject]@{ Identifier = 'C9M9C'; Dir = $btDir; Name = 'Network: ibtpci.inf'; Category = 'Network'; Version = '24.50.0.4'; ReleaseDate = ''; Type = 'DRVR'
            Infs = @([pscustomobject]@{ Inf = 'ibtpci.inf'; Version = '24.50.0.4'; Date = '2026-05-08'; HardwareIds = @('IBTPCI\PCIDEVICE', 'IBTPDODEVICE\HCIH4') }) })
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows $cvRows -PackDrivers $c9 -Components $t33 -StagingDirectory (Join-Path $cvDir 'S0') -SystemIds @('0D03')).Added).Count -eq 0 -and -not (Test-Path -LiteralPath (Join-Path $cvDir 'S0\DriverPack_C9M9C'))) 'an ID the package''s newer INF of the same name lacks was dropped on purpose: no pack driver for it (C9M9C on QBM1250)'
    $c9[0].Infs[0].Date = '2026-10-01'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows $cvRows -PackDrivers $c9 -Components $t33 -StagingDirectory (Join-Path $cvDir 'S0b') -SystemIds @('0D03')).Added).Count -eq 1) 'but it comes in when the pack''s INF of that name is the newer'
    $ownBt = @([pscustomobject]@{ Identifier = 'C9M9C'; Dir = $btDir; Name = 'Network: ibtpci.inf'; Category = 'Network'; Version = '24.50.0.4'; ReleaseDate = ''; Type = 'DRVR'; Infs = @([pscustomobject]@{ Inf = 'ibtpci.inf'; Version = '24.50.0.4'; Date = '2026-05-08'; HardwareIds = @('PCI\VEN_8086&DEV_A876&SUBSYS_0D031028') }) })
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows $cvRows -PackDrivers $ownBt -Components $t33 -StagingDirectory (Join-Path $cvDir 'S5') -SystemIds @('0D03')).Added).Count -eq 1) 'an ID with this model''s own SUBSYS that the package lacks brings the driver in, whatever INF names the package has'
    $cov = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $packDrivers -Components $pkgComponents -StagingDirectory $cvStage
    Assert-That (@($cov.Added).Count -eq 1 -and $cov.Added[0].Identifier -eq 'C9M9C' -and (Test-Path -LiteralPath (Join-Path $cvStage 'DriverPack_C9M9C\ibtpci.inf'))) 'a pack driver with hardware the package lacks is packaged from the pack'
    Assert-That (@($cov.Added | Where-Object Identifier -eq 'W8X2C').Count -eq 0) 'a pack driver whose hardware the package covers with a general ID is not'
    $nv = @([pscustomobject]@{ Identifier = 'HV7FV'; Dir = $btDir; Name = 'Video: nvdm.inf'; Category = 'Video'; Version = '1'; ReleaseDate = ''; Type = 'DRVR'; Infs = @([pscustomobject]@{ Inf = 'nvdm.inf'; HardwareIds = @('PCI\VEN_10DE&DEV_1340&SUBSYS_062B1028') }) })
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows $cvRows -PackDrivers $nv -Components $pkgComponents -StagingDirectory $cvStage -SystemIds @('0C41')).Added).Count -eq 0) 'a device of another Dell model (SUBSYS_062B1028 on Precision 7680, 0C41) does not count'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows $cvRows -PackDrivers $nv -Components $pkgComponents -StagingDirectory $cvStage -SystemIds @('062B')).Added).Count -eq 1) 'the model''s own SystemID in SUBSYS does'
    $twoBt = @(
        [pscustomobject]@{ Identifier = 'OLDBT'; Dir = $btDir; Name = 'Network: ibtpci.inf'; Category = 'Network'; Version = '23.10.0.1'; ReleaseDate = ''; Type = 'DRVR'; Infs = @([pscustomobject]@{ Inf = 'ibtpci.inf'; HardwareIds = @('IBTPCI\PCIDEVICE') }) }
        [pscustomobject]@{ Identifier = 'NEWBT'; Dir = $btDir; Name = 'Network: ibtpci.inf'; Category = 'Network'; Version = '24.50.0.4'; ReleaseDate = ''; Type = 'DRVR'; Infs = @([pscustomobject]@{ Inf = 'ibtpci.inf'; HardwareIds = @('IBTPCI\PCIDEVICE') }) }
    )
    $tb = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $twoBt -Components $pkgComponents -StagingDirectory (Join-Path $cvDir 'S2')
    Assert-That (@($tb.Added).Count -eq 1 -and $tb.Added[0].Identifier -eq 'NEWBT') 'two pack drivers for the same hardware: only the newer is taken'
    $spec = @([pscustomobject]@{ Identifier = 'SPEC1'; Dir = $btDir; Name = 'Video: x.inf'; Category = 'Video'; Version = '1'; ReleaseDate = ''; Type = 'DRVR'; Infs = @([pscustomobject]@{ Inf = 'x.inf'; HardwareIds = @('PCI\VEN_8086&DEV_7D60&SUBSYS_0C411028', 'ACPI\NEW0001') }) })
    $sp = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $spec -Components $pkgComponents -StagingDirectory (Join-Path $cvDir 'S3') -SystemIds @('0C41')
    Assert-That (@($sp.Added).Count -eq 1 -and @($sp.Added[0].MoreSpecific) -contains 'PCI\VEN_8086&DEV_7D60&SUBSYS_0C411028' -and $sp.NewRows[0].Note -like '*Windows may choose it there*') 'an ID more specific than the package''s driver is named as a warning'
    $exact = @([pscustomobject]@{ Identifier = 'EXACT'; Dir = $btDir; Name = 'Video: y.inf'; Category = 'Video'; Version = '1'; ReleaseDate = ''; Type = 'DRVR'; Infs = @([pscustomobject]@{ Inf = 'y.inf'; HardwareIds = @('PCI\VEN_8086&DEV_7D60', 'ACPI\NEW0002') }) })
    $ex = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $exact -Components $pkgComponents -StagingDirectory (Join-Path $cvDir 'S4')
    Assert-That (@($ex.Added).Count -eq 1 -and @($ex.Added[0].MoreSpecific).Count -eq 0) 'the same ID as the package''s driver is no warning: the newer wins it'
    $cr = @(ConvertTo-DATDellReportRow -Rows @($cov.NewRows))
    Assert-That (@($cov.NewRows).Count -eq 1 -and $cr[0].Included -eq 'Yes' -and $cr[0].Included_Source -eq 'Driver pack' -and $cr[0].Note -like '*IBTPCI\PCIDEVICE*') 'without a newer release it gets a row of its own'
    # Latitude 7450: DEV_7D60 with the model's SUBSYS in the support page's 6F6N1 8724, in the driver pack's T43TD 8860
    $gfxOld = @([pscustomobject]@{ Identifier = '6F6N1'; FileName = 'GFX.EXE'; Infs = @([pscustomobject]@{ Inf = 'iigd_dch.inf'; Version = '32.0.101.8724'; Date = '07/01/2026'; Class = 'Display'; HardwareIds = @('PCI\VEN_8086&DEV_7D60&SUBSYS_0CC11028', 'PCI\VEN_8086&DEV_7D55') }) })
    $packGfx = { param($ver, $date, $class = 'Display') @([pscustomobject]@{ Identifier = 'T43TD'; Dir = $gpDir; Name = 'Video: iigd_dch.inf'; Category = 'Video'; Version = '2525.8.1.0'; ReleaseDate = ''; Type = 'DRVR'
                Infs = @([pscustomobject]@{ Inf = 'iigd_dch.inf'; Version = $ver; Date = $date; Class = $class; HardwareIds = @('PCI\VEN_8086&DEV_7D60&SUBSYS_0CC11028', 'PCI\VEN_8086&DEV_7D60&SUBSYS_0CB21028') }) }) }
    $nw = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers (& $packGfx '32.0.101.8860' '09/01/2026') -Components $gfxOld -StagingDirectory (Join-Path $cvDir 'S7') -SystemIds @('0CC1')
    Assert-That (@($nw.Added).Count -eq 1 -and @($nw.Added[0].Uncovered) -contains 'PCI\VEN_8086&DEV_7D60&SUBSYS_0CC11028' -and $nw.NewRows[0].Note -like '*only an older driver*') 'an own ID the package has only in an older driver brings in the newer pack driver (7D60 on Latitude 7450)'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers (& $packGfx '32.0.101.8860' '09/01/2026') -Components $gfxOld -StagingDirectory (Join-Path $cvDir 'S8') -SystemIds @('0D12')).Added).Count -eq 0) 'not when the IDs are another model''s'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers (& $packGfx '32.0.101.8600' '05/01/2026') -Components $gfxOld -StagingDirectory (Join-Path $cvDir 'S9') -SystemIds @('0CC1')).Added).Count -eq 0) 'not when the pack''s driver is older'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers (& $packGfx '32.0.101.8860' '07/01/2026') -Components $gfxOld -StagingDirectory (Join-Path $cvDir 'S10') -SystemIds @('0CC1')).Added).Count -eq 1) 'the same date: the higher version decides'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers (& $packGfx '1.0.0.1' '09/01/2026') -Components $gfxOld -StagingDirectory (Join-Path $cvDir 'S11') -SystemIds @('0CC1')).Added).Count -eq 1) 'the date comes before the version, as Windows ranks'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers (& $packGfx '32.0.101.8860' '09/01/2026' 'Extension') -Components $gfxOld -StagingDirectory (Join-Path $cvDir 'S12') -SystemIds @('0CC1')).Added).Count -eq 0) 'an extension INF does not compete with the driver'
    # Latitude 7450 in the rerun: the package had DEV_7D60 with the model's SUBSYS only in 6F6N1's iigd_ext.inf
    $gfxExt = @([pscustomobject]@{ Identifier = '6F6N1'; FileName = 'GFX.EXE'; Infs = @([pscustomobject]@{ Inf = 'iigd_ext.inf'; Version = '32.0.101.8724'; Date = '07/01/2026'; Class = 'Extension'; HardwareIds = @('PCI\VEN_8086&DEV_7D60&SUBSYS_0CC11028') }) })
    $xo = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers (& $packGfx '32.0.101.8860' '09/01/2026') -Components $gfxExt -StagingDirectory (Join-Path $cvDir 'S12b') -SystemIds @('0CC1')
    Assert-That (@($xo.Added).Count -eq 1 -and @($xo.Added[0].Uncovered) -contains 'PCI\VEN_8086&DEV_7D60&SUBSYS_0CC11028') 'an own ID the package has only in an extension INF has no driver: the pack driver is added'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers (& $packGfx '32.0.101.8860' '09/01/2026') -Components $gfxExt -StagingDirectory (Join-Path $cvDir 'S12c') -SystemIds @('0D12')).Added).Count -eq 0) 'not for another model''s ID'
    # XPS 14 9440: Cirrus CsGMMuteExt.inf is 1.0.0.22 in the package's KYG9X and 1.0.8.0 in the driver pack's 09R04 (#1746)
    $csId = 'SNDW\VID_01FA&PID_4243&SUBSYS_0C6B1028'
    $cs = { param($ident, $extVer, $extDate, $baseVer, $baseDate, $extName = 'CsGMMuteExt.inf') [pscustomobject]@{ Identifier = $ident; FileName = "$ident.EXE"; Dir = $btDir; Name = "Audio: $ident"; Category = 'Audio'; Version = $extVer; ReleaseDate = ''; Type = 'DRVR'; Release = [pscustomobject]@{ Version = $extVer; ReleaseDate = '' }
            Infs = @([pscustomobject]@{ Inf = 'cs42l43.inf'; Version = $baseVer; Date = $baseDate; Class = 'MEDIA'; HardwareIds = @($csId, 'SNDW\VID_01FA&PID_4243') }, [pscustomobject]@{ Inf = $extName; Version = $extVer; Date = $extDate; Class = 'Extension'; HardwareIds = @($csId) }) } }
    $kyg = @(& $cs 'KYG9X' '1.0.0.22' '2024-01-10' '1.0.9.0' '2026-01-10')
    $r09 = @(& $cs '09R04' '1.0.8.0' '2025-06-01' '1.0.8.0' '2025-06-01')
    $ce = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $r09 -Components $kyg -StagingDirectory (Join-Path $cvDir 'E1') -SystemIds @('0C6B')
    Assert-That (@($ce.Added).Count -eq 1 -and @($ce.Added[0].NewerExtension) -contains $csId -and @($ce.Added[0].Uncovered).Count -eq 0) 'a newer version of the package''s extension INF for an own device brings in the pack driver (CsGMMuteExt.inf on XPS 14 9440)'
    Assert-That (@($ce.Out).Count -eq 0) 'and the package''s release stays'
    Assert-That ($ce.NewRows[0].Result -eq 'From the driver pack - newer extension INF' -and $ce.NewRows[0].Note -like '*CsGMMuteExt.inf 1.0.8.0, the package had 1.0.0.22*' -and $ce.NewRows[0].Note -notlike '*had no driver*') 'and the row says which extension INF'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $r09 -Components $kyg -StagingDirectory (Join-Path $cvDir 'E2') -SystemIds @('0CC1')).Added).Count -eq 0) 'not for another model''s device'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers @(& $cs '09R04' '1.0.0.20' '2023-06-01' '1.0.8.0' '2025-06-01') -Components $kyg -StagingDirectory (Join-Path $cvDir 'E3') -SystemIds @('0C6B')).Added).Count -eq 0) 'not when the pack''s extension INF is older'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers @(& $cs '09R04' '1.0.8.0' '2025-06-01' '1.0.8.0' '2025-06-01' 'OtherExt.inf') -Components $kyg -StagingDirectory (Join-Path $cvDir 'E4') -SystemIds @('0C6B')).Added).Count -eq 0) 'not when the package has no extension INF of that name'
    # The real dates on the XPS 14 9440 (report of 25 December 2026): 1.0.8.0 is from 2024-01-16 and 1.0.0.22 from
    # 2026-05-11, so the higher number is the older driver, and 09R04 stays out (Tom 2026-12-25: yes, as Windows ranks it)
    $kygReal = @(& $cs 'KYG9X' '1.0.0.22' '2026-05-11' '1.0.9.0' '2026-05-11')
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers @(& $cs '09R04' '1.0.8.0' '2024-01-16' '1.0.8.0' '2024-01-16') -Components $kygReal -StagingDirectory (Join-Path $cvDir 'E3b') -SystemIds @('0C6B')).Added).Count -eq 0) 'a higher version with an older date is not newer: the XPS 14 9440''s 09R04 stays out'
    $two = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers @((& $cs 'OLDER' '1.0.5.0' '2025-01-01' '1.0.8.0' '2025-06-01'), $r09[0]) -Components $kyg -StagingDirectory (Join-Path $cvDir 'E5') -SystemIds @('0C6B')
    Assert-That (@($two.Added).Count -eq 1 -and $two.Added[0].Identifier -eq '09R04') 'two pack drivers with it: only the newer is taken'
    # The pack release has a newer driver for a general ID too: still nothing goes for the extension INF's sake
    $gen = @(& $cs '09R04' '1.0.8.0' '2025-06-01' '1.0.8.0' '2025-06-01'); $gen[0].Infs[0].Date = '2026-06-01'; $gen[0].Infs[0].HardwareIds = @('SNDW\VID_01FA&PID_4243')
    $kygGen = @(& $cs 'KYG9X' '1.0.0.22' '2024-01-10' '1.0.9.0' '2026-01-10'); $kygGen[0].Infs[0].HardwareIds = @('SNDW\VID_01FA&PID_4243')
    $go = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $gen -Components $kygGen -StagingDirectory (Join-Path $cvDir 'E6') -SystemIds @('0C6B')
    Assert-That (@($go.Added).Count -eq 1 -and @($go.Out).Count -eq 0) 'a release that comes in only for its extension INF takes nothing out'
    # OptiPlex 7000: the older Intel ME WR6M5 had only two iCLS software components the package lacks
    $me = @([pscustomobject]@{ Identifier = 'WR6M5'; Dir = $btDir; Name = 'Chipset: iclsClient.inf'; Category = 'Chipset'; Version = '2412.5.6.0'; ReleaseDate = ''; Type = 'DRVR'
            Infs = @([pscustomobject]@{ Inf = 'iclsClient.inf'; Version = '1.74.210.0'; Date = '01/01/2024'; Class = 'SoftwareComponent'; HardwareIds = @('SWC\86B43EA6-26B1-469D-97EE-FB3C3B89F161', 'SWC\A3C034FB-7B7A-4A23-9218-A458760ACD60') }) })
    $sw = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $me -Components $pkgComponents -StagingDirectory (Join-Path $cvDir 'S13')
    Assert-That (@($sw.Added).Count -eq 0) 'software components alone bring in no pack driver (WR6M5 on OptiPlex 7000)'
    $me[0].Infs += [pscustomobject]@{ Inf = 'heci.inf'; Version = '2433.6.3.0'; Date = '01/01/2024'; Class = 'System'; HardwareIds = @('PCI\VEN_8086&DEV_D270') }
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $me -Components $pkgComponents -StagingDirectory (Join-Path $cvDir 'S14')).Added).Count -eq 1) 'with a device ID as well it is added (DEV_D270)'
    Write-Host 'The rule per hardware ID, as the dry run on 23 models gave it (dryrun4, 24 December 2026)'
    $rel = { param($v) [pscustomobject]@{ Version = $v; ReleaseDate = '' } }
    $qbm = @('0D03', '0E72', '0D05', '0E73', '0D1A')
    $ffpj = { param([switch]$NoArc) [pscustomobject]@{ Identifier = '0FFPJ'; FileName = 'GFX.EXE'; Release = (& $rel '32.0.101.8724, A00'); Infs = @([pscustomobject]@{ Inf = 'iigd_dch.inf'; Version = '32.0.101.8724'; Date = '2026-04-16'; Class = 'Display'
                    HardwareIds = @(@('PCI\VEN_8086&DEV_B640', 'PCI\VEN_8086&DEV_B640&SUBSYS_0CE11028') + @(if (-not $NoArc) { 'PCI\VEN_8086&DEV_5690' })) }) } }
    $w8 = @([pscustomobject]@{ Identifier = 'W8X2C'; Dir = $gpDir; Name = 'Video: iigd_dch.inf'; Category = 'Video'; Version = '32.0.101.8860'; ReleaseDate = '2026-06-25'; Type = 'DRVR'
            Infs = @([pscustomobject]@{ Inf = 'iigd_dch.inf'; Version = '32.0.101.8860'; Date = '2026-06-25'; Class = 'Display'; HardwareIds = @('PCI\VEN_8086&DEV_B640', 'PCI\VEN_8086&DEV_B640&SUBSYS_0D031028', 'PCI\VEN_8086&DEV_B640&SUBSYS_0CE11028') }) })
    $q = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $w8 -Components @(& $ffpj) -StagingDirectory (Join-Path $cvDir 'R1') -SystemIds $qbm
    Assert-That (@($q.Added).Count -eq 1 -and $q.Added[0].Identifier -eq 'W8X2C' -and (@($q.Added[0].OwnNewer) -join ',') -eq 'PCI\VEN_8086&DEV_B640&SUBSYS_0D031028') 'QBM1250: W8X2C 8860 comes in for DEV_B640 with the model''s own SUBSYS, which the support page''s 0FFPJ has only in 8724'
    Assert-That (@($q.Out).Count -eq 0) 'and 0FFPJ stays, as it is the only driver for the Arc DEV_5690'
    $rowF = [pscustomobject][ordered]@{ Category = 'Video'; Driver = 'Intel Graphics'; Result = 'Only on support page - added'; Included_Id = '0FFPJ'; Included_Version = '32.0.101.8724, A00'; Included_ReleaseDate = ''; Included_File = 'GFX.EXE'; DriverPack_Id = ''; DriverPack_Version = ''; DriverPack_ReleaseDate = ''; DriverPack_Type = ''; Note = '' }
    $qo = Add-DATDellDriverPackCoverage -Rows @($rowF) -PackDrivers $w8 -Components @(& $ffpj -NoArc) -StagingDirectory (Join-Path $cvDir 'R2') -SystemIds $qbm
    Assert-That (@($qo.Out).Count -eq 1 -and $qo.Out[0].Identifier -eq '0FFPJ' -and $qo.Out[0].WonBy[0] -eq 'W8X2C' -and $rowF.Result -like '*left out' -and $rowF.Included_Id -eq 'W8X2C') 'a release that Windows picks for none of its IDs once the newer pack driver is in goes, and its row says which took them'
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $w8 -Components @(& $ffpj) -StagingDirectory (Join-Path $cvDir 'R3') -SystemIds @('0CC1')).Added).Count -eq 0) 'an ID with another model''s SUBSYS draws nothing in (the same driver on a model without DEV_B640 of its own)'
    # Latitude 5430: the old Intel ME D4RPV, whose device IDs the package's newer ME has, and the rest software components
    $me5430 = @([pscustomobject]@{ Identifier = 'MENEW'; FileName = 'ME.EXE'; Release = (& $rel '2540.8.1.0'); Infs = @([pscustomobject]@{ Inf = 'heci.inf'; Version = '2540.8.1.0'; Date = '2026-05-01'; Class = 'System'; HardwareIds = @('PCI\VEN_8086&DEV_02E0', 'PCI\VEN_8086&DEV_51E0') }) })
    $d4 = @([pscustomobject]@{ Identifier = 'D4RPV'; Dir = $btDir; Name = 'Chipset: heci.inf'; Category = 'Chipset'; Version = '2228.3.1.0'; ReleaseDate = ''; Type = 'DRVR'; Infs = @(
                [pscustomobject]@{ Inf = 'heci.inf'; Version = '2228.3.1.0'; Date = '2022-07-01'; Class = 'System'; HardwareIds = @('PCI\VEN_8086&DEV_02E0') }
                [pscustomobject]@{ Inf = 'DAL.inf'; Version = '1.0'; Date = '2022-07-01'; Class = 'SoftwareComponent'; HardwareIds = @('SWC\3C4852D6-D47B-4F46-B05E-B5EDC1AA440E') }
                [pscustomobject]@{ Inf = 'iclsClient.inf'; Version = '1.0'; Date = '2022-07-01'; Class = 'SoftwareComponent'; HardwareIds = @('SWC\PROVIDER_INTEL_COMPONENT_ICLSCLIENT') }) })
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $d4 -Components $me5430 -StagingDirectory (Join-Path $cvDir 'R4') -SystemIds @('0B04', '0B05')).Added).Count -eq 0) 'Latitude 5430: the old Intel ME D4RPV is not drawn in by its iCLS and DAL software components'
    # Pro Max 16 Plus MB16250: chipset TH1TK with LakeFieldSystem.inf, an INF the package does not have
    $th = @([pscustomobject]@{ Identifier = 'TH1TK'; Dir = $btDir; Name = 'Chipset: LakeFieldSystem.inf'; Category = 'Chipset'; Version = '10.1.50.1'; ReleaseDate = ''; Type = 'DRVR'; Infs = @([pscustomobject]@{ Inf = 'LakeFieldSystem.inf'; Version = '10.1.50.1'; Date = '2024-01-01'; Class = 'System'; HardwareIds = @('PCI\VEN_8086&DEV_9880', 'PCI\VEN_8086&DEV_9881') }) })
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $th -Components $me5430 -StagingDirectory (Join-Path $cvDir 'R5') -SystemIds @('0D12', '0E86')).Added).Count -eq 1) 'hardware no release of the package has in any form brings the pack driver in (TH1TK, which Tom accepts as a driver that need not be there)'
    # OptiPlex 7000: Intel I225 G9GT7 (e2f68.inf, 2021) next to the package's PV0P0 (e2f.inf, 2023) with the same IDs
    $nic = { param($id, $inf, $ver, $date) [pscustomobject]@{ Identifier = $id; FileName = "$id.EXE"; Release = (& $rel $ver); Infs = @([pscustomobject]@{ Inf = $inf; Version = $ver; Date = $date; Class = 'Net'; HardwareIds = @('PCI\VEN_8086&DEV_15F2&SUBSYS_00008086', 'PCI\VEN_8086&DEV_15F2') }) } }
    $g9 = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $th -Components @((& $nic 'G9GT7' 'e2f68.inf' '1.0.2.14' '2021-06-15'), (& $nic 'PV0P0' 'e2f.inf' '1.1.4.38' '2023-02-09')) -StagingDirectory (Join-Path $cvDir 'R6') -SystemIds @('0AC1', '0AC2')
    Assert-That ((@($g9.Out.Identifier) -join ',') -eq 'G9GT7' -and $g9.Out[0].WonBy[0] -eq 'PV0P0') 'a release that another one of the package beats for every ID goes as well (G9GT7 on OptiPlex 7000)'
    $tie = Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $th -Components @((& $nic 'G9GT7' 'e2f.inf' '1.1.4.38' '2023-02-09'), (& $nic 'PV0P0' 'e2f.inf' '1.1.4.38' '2023-02-09')) -StagingDirectory (Join-Path $cvDir 'R7')
    Assert-That (@($tie.Out).Count -eq 0) 'on a tie both stay'
    # Intel PMT FW278: intcpmt.inf is the driver; the newer PMTProvider_ext.inf of another release is an extension of it
    $pmt = @([pscustomobject]@{ Identifier = 'FW278'; FileName = 'PMT.EXE'; Release = (& $rel '5.2.6.30002, A04'); Infs = @([pscustomobject]@{ Inf = 'intcpmt.inf'; Version = '3.2.0.22'; Date = '2026-02-16'; Class = 'System'; HardwareIds = @('PCI\VEN_8086&DEV_7D0D') }) }
        [pscustomobject]@{ Identifier = 'DCD9F'; FileName = 'EXT.EXE'; Release = (& $rel '1'); Infs = @([pscustomobject]@{ Inf = 'PMTProvider_ext.inf'; Version = '03.04.1009.0'; Date = '2026-09-21'; Class = 'Extension'; HardwareIds = @('PCI\VEN_8086&DEV_7D0D') }) })
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $th -Components $pmt -StagingDirectory (Join-Path $cvDir 'R8') -SystemIds @('0CBD')).Out).Count -eq 0) 'an extension INF never beats the driver it extends, and a release of extension INFs never goes (FW278 and DCD9F, which the dry run without INF classes put out on 13 models)'
    # OptiPlex 7080: the GT 730 card's own SUBSYS_33821028 is only in the support page's 5XFKM, whose nvhda.inf IDs HT0PP has newer
    $gt = @([pscustomobject]@{ Identifier = '5XFKM'; FileName = 'GT730.EXE'; Release = (& $rel '30.0.14.7514, A00'); Infs = @(
                [pscustomobject]@{ Inf = 'nvdd.inf'; Version = '30.0.14.7514'; Date = '2024-06-10'; Class = 'Display'; HardwareIds = @('PCI\VEN_10DE&DEV_1287&SUBSYS_33821028') }
                [pscustomobject]@{ Inf = 'nvhda.inf'; Version = '1.3.38.60'; Date = '2021-05-03'; Class = 'MEDIA'; HardwareIds = @('HDAUDIO\FUNC_01&VEN_10DE&DEV_0040') }) }
        [pscustomobject]@{ Identifier = 'HT0PP'; FileName = 'HDA.EXE'; Release = (& $rel '1.4.6.3'); Infs = @([pscustomobject]@{ Inf = 'nvhda.inf'; Version = '1.4.6.3'; Date = '2026-07-23'; Class = 'MEDIA'; HardwareIds = @('HDAUDIO\FUNC_01&VEN_10DE&DEV_0040') }) })
    Assert-That (@((Add-DATDellDriverPackCoverage -Rows @() -PackDrivers $th -Components $gt -StagingDirectory (Join-Path $cvDir 'R9') -SystemIds @('09A4', '09A5')).Out).Count -eq 0) 'a release that is the only driver for an ID stays, also when the ID looks like another model''s (the GT 730 of OptiPlex 7080)'
    $extInf = Join-Path $cvDir 'ext.inf'
    Set-Content -LiteralPath $extInf -Value @('[Version]', 'Class = Extension', 'DriverVer = 09/21/2026,03.04.1009.0', '[Manufacturer]', '%M% = Dev,NTamd64', '[Dev.NTamd64]', 'x = y, PCI\VEN_8086&DEV_647D', '[Strings]', 'M = "Intel"')
    $pi = Get-DATInfHardwareId -Path $extInf
    Assert-That ($pi.Class -eq 'Extension' -and $pi.Version -eq '03.04.1009.0' -and $pi.HardwareIds -contains 'PCI\VEN_8086&DEV_647D') 'the INF parser gives the class (Intel PMT''s PMTProvider_ext.inf is an extension INF)'
} finally { Remove-Item -LiteralPath $cvDir -Recurse -Force -ErrorAction SilentlyContinue }

$buildText = Get-Content -Raw -LiteralPath $psm1
$iRule = $buildText.IndexOf('Select-DATDellSameInfRelease -Components $reportComponents')
$iWim = $buildText.IndexOf('# -- 6. Package via the common WIM pipeline')
Assert-That ($iRule -gt 0 -and $iRule -lt $iWim) 'the build applies the rule after extraction and before the WIM is made'
$iCover = $buildText.IndexOf('Add-DATDellDriverPackCoverage -Rows @($merge.Rows)')
Assert-That ($iCover -gt $iRule -and $iCover -lt $iWim) 'the driver pack check runs after the rules that leave components out, and before the WIM is made'
Assert-That ($buildText.Contains('@($extractedIdentifiers) + @($nonDriverIdentifiers) + @($sameInfIdentifiers)') -and $buildText.Contains('- $nonDriverIdentifiers.Count - $sameInfIdentifiers.Count')) 'a component left out counts as settled, not as a failure or a changed set'

if ($script:failed -gt 0) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
