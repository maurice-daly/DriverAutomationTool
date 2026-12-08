# File Hashes
SHA256 manifest of the core PowerShell files that make up the Driver Automation Tool.
Regenerate with the **update-file-hashes** skill whenever a core `.ps1`, `.psm1` or `.psd1` file changes.
| | |
|---|---|
| Version | `10.5.0.0` |
| Generated (UTC) | 2026-12-08 20:59:04 |
| Files | 17 |
| Algorithm | SHA256 |
## Entry Points
| File | Path | Size (KB) | SHA256 |
|------|------|-----------|--------|
| Start-DriverAutomationTool.ps1 | `Start-DriverAutomationTool.ps1` | 23.3 | `830FBB7CDB18C91D8CB40C4F12E1696753BC0A9E34E042FDD25C3B4BD27FC28A` |
| Start-DATHeadlessBuild.ps1 | `Start-DATHeadlessBuild.ps1` | 49.4 | `34A5BEDE1B47B4E73E005735ABB3215629B2E36396D75F88042B37327398E3CD` |
## Core Module
| File | Path | Size (KB) | SHA256 |
|------|------|-----------|--------|
| DriverAutomationToolCore.psd1 | `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psd1` | 8.2 | `CD63BFFA2FB85D69C9D3384E69505B7E8FE3070D136E3A6CF4775144A0D93717` |
| DriverAutomationToolCore.psm1 | `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psm1` | 1717.1 | `B446DF783B406BBB909C71432694D9399459878DC11E5D60A39A91897F0E05B4` |
| Deploy-BIOSPassword-Detection.ps1 | `Modules/DriverAutomationToolCore/Templates/Deploy-BIOSPassword-Detection.ps1` | 1.8 | `0A47B04E44655EB7D1FD31E42D6795C78436D2D144CEBC302AB31E52CE1B192F` |
| Deploy-BIOSPassword-Remediation.ps1 | `Modules/DriverAutomationToolCore/Templates/Deploy-BIOSPassword-Remediation.ps1` | 3.1 | `444091322F5C1C140459EEED275E3652013F98E145EFC6F28AABD3BCC91CADDE` |
| Import-CMOfflinePackages.ps1 | `Modules/DriverAutomationToolCore/Templates/Import-CMOfflinePackages.ps1` | 10.1 | `0CEAEA94C1FDEA9899E1ECB59E32CC46363474DF3CB235CE2834578A8057B9DA` |
| Install-BIOS.ps1 | `Modules/DriverAutomationToolCore/Templates/Install-BIOS.ps1` | 112.0 | `C5D8418D492495FCF66A003AD6ADF4B6F530C20A1136362B0A0A28D82D859014` |
| Install-Drivers.ps1 | `Modules/DriverAutomationToolCore/Templates/Install-Drivers.ps1` | 67.6 | `5CE98F2D218ECA1827B60FEAFCAE2E0C199F432F1F1B9D54E5327DC2D3A79A70` |
| Invoke-DATToastTest.ps1 | `Modules/DriverAutomationToolCore/Templates/Invoke-DATToastTest.ps1` | 29.8 | `67CDAC4343D848864B41AD82F11516DDB05558BF35190A9CBF2ED68C0B70CCA0` |
| Test-DATMaintenanceWindow.ps1 | `Modules/DriverAutomationToolCore/Templates/Test-DATMaintenanceWindow.ps1` | 7.1 | `490BEF37597DDDB75DDDC05DE6BA9A66056A97DAAEA832881E6DBEC49F737495` |
## UI Layer
| File | Path | Size (KB) | SHA256 |
|------|------|-----------|--------|
| MainApplication.ps1 | `UI/MainApplication.ps1` | 1911.0 | `9AA38CC0DC72D43D644307DDDDE9C6809CCEEFCBE229F38F2EB03379B4143A71` |
| ThemeDefinitions.ps1 | `UI/Themes/ThemeDefinitions.ps1` | 9.7 | `B7BC9E63C71CA7C752272D9A77B94522C77C116B12668DBAA7735F6DFCF4840F` |
## Deployment Scripts
| File | Path | Size (KB) | SHA256 |
|------|------|-----------|--------|
| Invoke-CMApplyDriverPackage.ps1 | `Scripts/Invoke-CMApplyDriverPackage.ps1` | 205.4 | `5BE5A2320C1E48664A1FE1A0E82090966C46679982563E7DC217A1FF7E824D22` |
| Invoke-CMDownloadBIOSPackage.ps1 | `Scripts/Invoke-CMDownloadBIOSPackage.ps1` | 116.8 | `5BD21EA129B7992A8A2AE222A463E4B45060F51CF0712436A67AD41333F611CD` |
| Remove-DATStaleBIOSMarkers.ps1 | `Scripts/Remove-DATStaleBIOSMarkers.ps1` | 5.4 | `AF624C70258F547046769565C2BAE3E2A2D422790883835C5A8D904CC0A8C031` |
| Test-ModernDriverManagement.ps1 | `Scripts/Test-ModernDriverManagement.ps1` | 130.0 | `2EC033D4A9D5ED79DE015AE652B39897D58EA752E506352F097DCE43688FF47B` |
---
Verify a copy of the tool against this manifest:
```powershell
Get-FileHash -Path .\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1 -Algorithm SHA256
```
