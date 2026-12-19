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
$needed = 'Get-DATDellDupFileKey', 'ConvertTo-DATDellVersionInfo', 'Compare-DATDellRelease', 'Merge-DATDellSupportPageComponent', 'Select-DATDellSupportPageBios'
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($needed -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}
function New-Page($Id, $Name, $Ver, $Date, $File, [string[]]$Older = @(), $Type = 'DRVR') {
    [pscustomobject]@{ DriverId = $Id; DriverName = $Name; Type = $Type; Cat = 'X'; CatName = 'Test'; DellVer = $Ver; ReleaseDateValue = $Date
        OtherVersions = $Older; Predecessor = ''; Successor = ''; Imp = ''
        FileFrmtInfo = [pscustomobject]@{ HttpFileLocation = "https://dl.dell.com/FOLDER1/1/$File"; SHA256 = 'AA' } }
}
function New-Dcu($Id, $Name, $Ver, $VendorVer, $Date, $File) {
    [pscustomobject]@{ Type = 'DRVR'; Category = 'Test'; Name = $Name; Signature = $Name.ToLowerInvariant(); Version = $Ver; VendorVersion = $VendorVer
        ReleaseDate = $Date; ReleaseSort = [datetime]::Parse($Date, [System.Globalization.CultureInfo]::InvariantCulture); Identifier = $Id
        Path = "FOLDER2/2/$File"; FileName = $File }
}
function Get-InPackage($Merge) { @($Merge.Selected | ForEach-Object { "$($_.Identifier)".ToUpperInvariant() } | Sort-Object) -join ',' }

Write-Host 'Renamed driver, linked by Dell''s list of older versions'
$m = Merge-DATDellSupportPageComponent -CatalogSelected @(
    New-Dcu '8PF4J' 'Intel AI Boost Driver' 'A06' '32.0.100.4100' 'February 10, 2026' 'Intel-AI-Boost-Driver_8PF4J_WIN64_32.0.100.4100_A06.EXE'
) -SupportDrivers @(
    New-Page 'F7XT7' 'Intel NPU Driver' '32.0.100.5540, A09' '2026-12-11T00:00:00' 'Intel-NPU-Driver_F7XT7_WIN64_32.0.100.5540_A09.EXE' @('8PF4J', 'P12P2')
)
Assert-That ((Get-InPackage $m) -eq 'F7XT7') 'only the support page release is packaged'
Assert-That ($m.Rows[0].Match -eq "Dell's older versions") 'matched by Dell''s older versions'
Assert-That ($m.Rows[0].Note -like 'Renamed*') 'the report notes the rename'

Write-Host 'Older release listed next to the newer one on the support page'
$m = Merge-DATDellSupportPageComponent -SupportDrivers @(
    New-Page 'KVWVW' 'Intel Rapid Storage Technology Driver and Application' '20.3.2.1007, A08' '2026-10-14T00:00:00' 'Intel-Rapid-Storage-Technology-Driver-and-Application_KVWVW_WIN64_20.3.2.1007_A08.EXE'
    New-Page 'FXX89' 'Intel Rapid Storage Technology Driver and Application' '20.2.13.1038, A06' '2026-05-07T00:00:00' 'Intel-Rapid-Storage-Technology-Driver-and-Application_FXX89_WIN64_20.2.13.1038_A06.EXE'
)
Assert-That ((Get-InPackage $m) -eq 'KVWVW') 'the older listing is left out'
Assert-That (@($m.Rows | Where-Object { $_.Result -like 'Older release*' }).SupportPage_Id -eq 'FXX89') 'the report shows the left-out release'

Write-Host 'Changed version numbering: the release date decides'
$a = [pscustomobject]@{ Version = '31.0.101.5382, A03'; VendorVersion = '31.0.101.5382'; ReleaseSort = [datetime]'2026-11-01' }
$b = [pscustomobject]@{ Version = '32.0.101.4000, A19'; VendorVersion = '32.0.101.4000'; ReleaseSort = [datetime]'2026-04-01' }
$c = Compare-DATDellRelease -A $a -B $b
Assert-That ($c.Result -eq 1 -and $c.Basis -eq 'Date') 'the later date wins over the higher version'
Assert-That $c.VersionDisagrees 'the disagreement is reported'
$a2 = [pscustomobject]@{ Version = 'A23'; VendorVersion = '6001.15.161.201'; ReleaseSort = [datetime]'2026-02-13' }
$b2 = [pscustomobject]@{ Version = '6001.15.157.0, A09'; VendorVersion = '6001.15.157.0'; ReleaseSort = [datetime]'2026-02-13' }
Assert-That ((Compare-DATDellRelease -A $a2 -B $b2).Basis -eq 'Version') 'the same date: the version numbers decide'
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
    [pscustomobject]@{ Identifier = 'J3NY1'; Category = 'audio'; Name = 'audio: HDXDell.inf'; Version = '6.0.9900.1 (INF 05/02/2025)' }
    [pscustomobject]@{ Identifier = 'KVVGF'; Category = 'input'; Name = 'input: x.inf'; Version = '1.0' }
) -DriverPackInfo ([pscustomobject]@{ Identifier = '3M32T'; Version = 'A14'; Date = [datetime]'2026-05-25'; Path = 'FOLDER/1/Latitude-5440-3M32T_Win11_1.0_A14.exe' })
Assert-That ($m.Rows[0].Category -eq 'Driver pack' -and $m.Rows[0].DriverPack_Id -eq '3M32T') 'the pack is the first row'
Assert-That (@($m.Rows | Where-Object { $_.SupportPage_Id -eq 'J3VXM' }).DriverPack_Id -eq 'J3NY1') 'the pack''s older release is shown next to the driver'
Assert-That (@($m.Rows | Where-Object { $_.Result -like 'Only in driver pack*' }).DriverPack_Id -eq 'KVVGF') 'a pack-only driver is reported'
Assert-That ((Get-InPackage $m) -eq 'J3VXM') 'the pack does not change what is packaged'

Write-Host 'BIOS: the support page against the BIOS catalog'
$pageBios = [pscustomobject]@{ DriverId = 'F5VX1'; DriverName = 'Dell Precision 3480 and Latitude 5440 System BIOS'; Type = 'BIOS'; Cat = 'BI'; CatName = 'BIOS'
    DellVer = '1.36.0, 1.36.0'; ReleaseDateValue = '2026-11-18T05:36:37'
    FileFrmtInfo = [pscustomobject]@{ HttpFileLocation = 'https://dl.dell.com/FOLDER15059085M/1/Latitude_5440_Precision_3480_1.36.0.exe'; SHA256 = '750a2a37fb4f' } }
$drvr = New-Page 'J3VXM' 'Realtek High Definition Audio Driver' '6.0.9954.2, A88' '2026-12-10T00:00:00' 'Realtek_J3VXM_WIN64_6.0.9954.2_A88.EXE'
function New-CatalogBios($Ver, $Date) {
    [pscustomobject]@{ DisplayName = 'Latitude 5440'; Version = $Ver; DownloadURL = "https://downloads.dell.com/FOLDER1/1/Latitude_5440_Precision_3480_$Ver.exe"
        FileName = "Latitude_5440_Precision_3480_$Ver.exe"; FileHash = 'BB'; HashMethod = 'SHA256'; ReleaseDate = $Date; Classification = 'BIOS'
        MinimumVersion = '1.2.0'; SupportedDevices = '0C00;0C01' }
}
$b = Select-DATDellSupportPageBios -CatalogEntry (New-CatalogBios '1.35.0' '2026-10-20') -SupportDrivers @($drvr, $pageBios) -Baseboards '0C00'
Assert-That ($b.Choice -eq 'SupportPage' -and $b.Entry.Version -eq '1.36.0') 'a newer page BIOS is used'
Assert-That ($b.Entry.DownloadURL -eq 'https://downloads.dell.com/FOLDER15059085M/1/Latitude_5440_Precision_3480_1.36.0.exe') 'it downloads from downloads.dell.com, the same path'
Assert-That ($b.Entry.HashMethod -eq 'SHA256' -and $b.Entry.FileHash -eq '750A2A37FB4F') 'it is checked with the page''s SHA256'
Assert-That ($b.Entry.MinimumVersion -eq '1.2.0' -and $b.Entry.SupportedDevices -eq '0C00;0C01') 'the catalog''s minimum version and devices are kept'
$b = Select-DATDellSupportPageBios -CatalogEntry (New-CatalogBios '1.36.0' '2026-11-18') -SupportDrivers @($pageBios)
Assert-That ($b.Choice -eq 'Same' -and $b.Entry.FileHash -eq 'BB') 'the same BIOS keeps the catalog entry'
$b = Select-DATDellSupportPageBios -CatalogEntry (New-CatalogBios '1.37.0' '2026-12-15') -SupportDrivers @($pageBios)
Assert-That ($b.Choice -eq 'Catalog' -and $b.Entry.Version -eq '1.37.0') 'a newer catalog BIOS is kept'
$b = Select-DATDellSupportPageBios -CatalogEntry (New-CatalogBios '1.40.0' '2026-10-01') -SupportDrivers @($pageBios)
Assert-That ($b.Choice -eq 'Catalog' -and $b.Notes[-1] -like '`[Warning`]*') 'newer by date but lower by version: the catalog BIOS is kept, with a warning'
$b = Select-DATDellSupportPageBios -CatalogEntry $null -SupportDrivers @($pageBios) -Baseboards '0C00'
Assert-That ($b.Choice -eq 'SupportPage' -and $b.Entry.SupportedDevices -eq '0C00') 'no catalog BIOS: the page BIOS is used'
$b = Select-DATDellSupportPageBios -CatalogEntry (New-CatalogBios '1.35.0' '2026-10-20') -SupportDrivers @($drvr)
Assert-That ($b.Choice -eq 'Catalog' -and $b.Entry.Version -eq '1.35.0') 'no page BIOS: the catalog decides'

if ($script:failed -gt 0) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
