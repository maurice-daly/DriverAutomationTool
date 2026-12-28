# File Hashes

SHA256 manifest of the core PowerShell files that make up the Driver Automation Tool.
Regenerate with the **update-file-hashes** skill whenever a core `.ps1`, `.psm1` or `.psd1` file changes.

| | |
|---|---|
| Version | `10.5.10.0` |
| Generated (UTC) | 2026-12-28 02:04:37 |
| Files | 22 |
| Algorithm | SHA256 |

## Entry Points

| File | Path | Size (KB) | SHA256 |
|------|------|-----------|--------|
| Start-DriverAutomationTool.ps1 | `Start-DriverAutomationTool.ps1` | 26.7 | `E2C7DEFA335E6891E5D4BF82DC23BD66BDCFAE323D5AB833D6C5E632863BDAD0` |
| Start-DATHeadlessBuild.ps1 | `Start-DATHeadlessBuild.ps1` | 48.7 | `E12C93DA46BAC703993613084020AFF8E0F154550348195A55EEA638514E5CFE` |

## Core Module

| File | Path | Size (KB) | SHA256 |
|------|------|-----------|--------|
| DriverAutomationToolCore.psd1 | `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psd1` | 9.4 | `8784BAA21A91F12B3FA2D4798D5C8E3185FB2F7FBCCD54C71DF102F2E84EA538` |
| DriverAutomationToolCore.psm1 | `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psm1` | 2011.7 | `FD55ABE09C1526554997CF75A65A7960E06FC5E900DD9FCB6A7F626A74970C2E` |
| Deploy-BIOSPassword-Detection.ps1 | `Modules/DriverAutomationToolCore/Templates/Deploy-BIOSPassword-Detection.ps1` | 1.8 | `84E55B09DA36DC923479C4284B17161D169B11621F91E79F48985DCAD36697C0` |
| Deploy-BIOSPassword-Remediation.ps1 | `Modules/DriverAutomationToolCore/Templates/Deploy-BIOSPassword-Remediation.ps1` | 3.1 | `25AD02B790EED413AA5A6ECE454F2E7F7DB56059D854D59DA6456DDA9A7A05DF` |
| Import-CMOfflinePackages.ps1 | `Modules/DriverAutomationToolCore/Templates/Import-CMOfflinePackages.ps1` | 10.1 | `0CEAEA94C1FDEA9899E1ECB59E32CC46363474DF3CB235CE2834578A8057B9DA` |
| Install-BIOS.ps1 | `Modules/DriverAutomationToolCore/Templates/Install-BIOS.ps1` | 149 | `05564ABDA44BA52697F98E4BE7B924CD16544FAF4CA2A172F2C783E870B34D61` |
| Install-Drivers.ps1 | `Modules/DriverAutomationToolCore/Templates/Install-Drivers.ps1` | 69.1 | `6B0449F6E3F085152EA314B900B8CE7F6317FC099DC8CAA878844F5B2DE4212E` |
| Invoke-DATToastTest.ps1 | `Modules/DriverAutomationToolCore/Templates/Invoke-DATToastTest.ps1` | 29.6 | `2446DEE152595405F336AD8CFB2B92961AE61139E13DA021193595F7CA025BAD` |
| Test-DATMaintenanceWindow.ps1 | `Modules/DriverAutomationToolCore/Templates/Test-DATMaintenanceWindow.ps1` | 7.1 | `490BEF37597DDDB75DDDC05DE6BA9A66056A97DAAEA832881E6DBEC49F737495` |

## UI Layer

| File | Path | Size (KB) | SHA256 |
|------|------|-----------|--------|
| MainApplication.ps1 | `UI/MainApplication.ps1` | 2023.1 | `B16A1B12424C11DE12F1DD4BC581CEE49359C3F6B451A63FC6FFBE691A988E8A` |
| ThemeDefinitions.ps1 | `UI/Themes/ThemeDefinitions.ps1` | 9.7 | `B7BC9E63C71CA7C752272D9A77B94522C77C116B12668DBAA7735F6DFCF4840F` |

## Deployment Scripts

| File | Path | Size (KB) | SHA256 |
|------|------|-----------|--------|
| Invoke-CMApplyDriverPackage.ps1 | `Scripts/Invoke-CMApplyDriverPackage.ps1` | 207.1 | `09E66608AF1F0A06D466D543BEEC79956AF8AF50FF45CA922CBB8A4068F7EBFD` |
| Invoke-CMDownloadBIOSPackage.ps1 | `Scripts/Invoke-CMDownloadBIOSPackage.ps1` | 116.8 | `5BD21EA129B7992A8A2AE222A463E4B45060F51CF0712436A67AD41333F611CD` |
| Remove-DATStaleBIOSMarkers.ps1 | `Scripts/Remove-DATStaleBIOSMarkers.ps1` | 5.4 | `AF624C70258F547046769565C2BAE3E2A2D422790883835C5A8D904CC0A8C031` |
| Test-DATAzCopyUpload.ps1 | `Scripts/Test-DATAzCopyUpload.ps1` | 13.5 | `1AAA04186EF87D1C2F3902E1186C933D9D22922054B83DA5E1B4FFB57BC33524` |
| Test-DellDCUDriverDownload.ps1 | `Scripts/Test-DellDCUDriverDownload.ps1` | 23.5 | `4F0EA8572F85896C4C23FFB803CA251995FC101176F7978E59CF717155D499AD` |
| Test-LenovoLatestDriverDownload.ps1 | `Scripts/Test-LenovoLatestDriverDownload.ps1` | 19.3 | `C9C5A4949B8AA3755778A27E656368523925D48950C49D126B15D26C0BA304E6` |
| Test-ModernDriverManagement.ps1 | `Scripts/Test-ModernDriverManagement.ps1` | 130 | `2EC033D4A9D5ED79DE015AE652B39897D58EA752E506352F097DCE43688FF47B` |

## PowerShell Gallery Module

| File | Path | Size (KB) | SHA256 |
|------|------|-----------|--------|
| DriverAutomationTool-Official.psd1 | `Build/Gallery/DriverAutomationTool-Official.psd1` | 3.2 | `B7C0235C9E8181B5A721325CB5375E63D27E6F5AF6723ACD2DEEEA75C0500EBF` |
| DriverAutomationTool-Official.psm1 | `Build/Gallery/DriverAutomationTool-Official.psm1` | 5.9 | `7818D536D8A9D70ADB5C4E5D1B32847DFBA5620312FF2B911BE9B00198BD5DE1` |

---

Verify a copy of the tool against this manifest:

```powershell
Get-FileHash -Path .\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1 -Algorithm SHA256
```
