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
$needed = 'Get-DATDellDupFileKey', 'ConvertTo-DATDellVersionInfo', 'Compare-DATDellRelease', 'Merge-DATDellSupportPageComponent', 'Select-DATDellSupportProduct'
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($needed -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Write-DATLogEntry { param($Value, $Severity) }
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

if ($script:failed -gt 0) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
