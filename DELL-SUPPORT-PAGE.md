# Dell drivers from Dell's support page

[Quick start](#getting-started) · [Read the report](#understanding-the-report) · [Flowchart](#how-it-works) · [Troubleshooting](#troubleshooting) · [Test results](Content/Dell/Validation.md#test-results)

Use **Latest Drivers** to combine the Dell Command Update (DCU) catalog with the
*Drivers & Downloads* page for your model. Driver Automation Tool (DAT) compares releases,
keeps drivers available only in DCU and checks the extracted files against Dell's driver pack
when it can read the pack.

## HTML report for Dell Pro 14 Plus PB14250

Of the **27 drivers** in this package, 21 came from DCU, five from the support page and
one from the driver pack. The five from the support page include two updates and three
drivers missing from DCU.

![Dell Pro 14 Plus PB14250 HTML report showing the contribution of each source](Content/Screenshots/DellSupportPageHtmlReport.png)

DAT01 generated this report on 24 December 2026. The *Only rows where the sources differ*
filter is on. [How to read the counts and colors](Content/Dell/Reports.md#the-report-as-a-web-page)

## Example: Latitude 7450

On 25 December 2026, DCU had no entry for **Intel Chipset Device Software** on this model.
The support page supplied release `C3XRM`. Dell's driver pack still contributed chipset INF
files missing from that release. You can see both decisions in the report below.

With *Only rows where the sources differ* selected, the report shows **23 of 30 driver rows**.
The other seven have the same release ID in all three sources.

- **Five additions from the support page** included the chipset software, two modem drivers,
  the smartcard keyboard driver and a second Intel graphics package.
- **One update** replaced DCU's Intel Management Engine Components Installer `M6WYJ` with `XWJMM`.
- **Two additions from the driver pack** supplied missing Intel graphics and chipset files.

[Open the full CSV](Content/Reports/Latitude7450_Windows11_20261225-004839.csv) · [Compare another model](Content/Dell/Validation.md#dcu-comparison-latitude-5440) · [Upstream chipset issue #940](https://github.com/maurice-daly/DriverAutomationTool/issues/940)

<details>
<summary>Compare the 23 rows for the Latitude 7450 side by side</summary>

SystemIDs 0CC1, 0CC2, 0CC3 and 0CC5. Dell driver pack 7GMJT A11 contained 24 drivers.

🟢 DAT used the files from this source. 🟡 DAT chose other files. 🔴 This source lacks the driver.
The driver pack column shows the newest INF `DriverVer` for each release. Dell uses a separate
version for its installer, so compare release IDs before comparing version numbers.

| Category | Driver | Driver pack | DCU | Support page | Package |
|---|---|---|---|---|---|
| Application | Microsoft Windows Studio Effects Driver | 🟡 M24VR 1.0.41.0 | 🟢 5GP9M 1.0.50 | 🟢 5GP9M 1.0.50 | 5GP9M 1.0.50, DCU and support page |
| Audio | Realtek High Definition Audio Driver | 🟡 5RPCG 21.51.46.157 | 🟢 3VX01 6.0.10029.2 | 🟢 3VX01 6.0.10029.2 | 3VX01 6.0.10029.2, DCU and support page |
| Chipset | Intel Chipset Device Software | 🟡 TH1TK 10.1.57.6 | 🔴 | 🟢 C3XRM 10.1.20579.8853 | C3XRM 10.1.20579.8853, Support page |
| Chipset | Intel Dynamic Tuning Driver | 🟡 34HGT 9.1.10009.1745 | 🟢 7NDW0 9.1.10501.3322 | 🟢 7NDW0 9.1.10501.3322 | 7NDW0 9.1.10501.3322, DCU and support page |
| Chipset | Intel Innovation Platform Framework and Provider Package Driver | 🟡 8YJ9W 16.1.0.257 | 🟢 DCD9F 2.4.10400.2702<br>🟡 965D0 2.2.10203.4 | 🟢 DCD9F 2.4.10400.2702 | DCD9F 2.4.10400.2702, DCU and support page |
| Chipset | Intel Management Engine Components Installer | 🟡 VN031 2546.8.12.0 | 🟡 M6WYJ 2613.9.28.0 | 🟢 XWJMM 2613.9.28.1 | XWJMM 2613.9.28.1, Support page |
| Chipset | Intel NPU Driver | 🟡 K1C7K 32.0.100.4724 | 🟡 XX4GT 32.0.100.4239<br>🟢 YVTY2 32.0.100.5540 | 🟢 YVTY2 32.0.100.5540 | YVTY2 32.0.100.5540, DCU and support page |
| Chipset | Intel Platform Monitoring Technology Driver | 🟡 PKC7X 5.2.6.3 | 🟢 FW278 5.2.6.30002 | 🟢 FW278 5.2.6.30002 | FW278 5.2.6.30002, DCU and support page |
| Chipset | Intel PPM Provisioning Package | 🔴 | 🟢 9C3KM 12.0.3<br>🟡 67P2V 5.0.3 | 🟢 9C3KM 12.0.3 | 9C3KM 12.0.3, DCU and support page |
| Docks/Stands | DisplayLink Dock Driver | 🔴 | 🟢 DMD55 12.2.2204.0 | 🟢 DMD55 12.2.2204.0 | DMD55 12.2.2204.0, DCU and support page |
| Docks/Stands | Realtek USB GBE Ethernet Controller Driver | 🟡 V24MF 1157.22.20.0113 | 🟢 PR1R8 1156.23.20.605 | 🟢 PR1R8 1156.23.20.605 | PR1R8 1156.23.20.605, DCU and support page |
| Modem/Communications | Dell Wireless 5825e and Qualcomm Snapdragon X12 Firmware and GNSS/GPS Driver | 🟡 5873G / WDGM3 1010.5902.0279.1409 / 5826.80.0.3 | 🟢 5873G 6.1.5.43 | 🟢 5873G 6.1.5.43 | 5873G 6.1.5.43, DCU and support page |
| Modem/Communications | Dell Wireless 5826e and Qualcomm Snapdragon X12 Firmware and GNSS/GPS Driver | 🟡 WDGM3 5826.80.0.3 | 🔴 | 🟢 X7KP1 1.0.22.31 | X7KP1 1.0.22.31, Support page |
| Modem/Communications | Dell Wireless 5932e and Qualcomm Snapdragon X62 Firmware and GNSS/GPS Driver | 🟡 TCMFX 3.1.0.20 | 🔴 | 🟢 X94DY 3.2.0.26 | X94DY 3.2.0.26, Support page |
| Mouse, Keyboard & Input Devices | Dell USB Smartcard Keyboard Driver | 🔴 | 🔴 | 🟢 MTM06 3.0.0 | MTM06 3.0.0, Support page |
| Network, Ethernet & Wireless | Intel BE2xx/AX4xx/AX2xx/9xxx and Killer BE17xx/AX16xx Bluetooth Driver | 🟡 C9M9C 24.50.0.4 | 🟢 TV5XX 24.70.0.4<br>🟡 YH9JW 23.160.0.9 | 🟢 TV5XX 24.70.0.4 | TV5XX 24.70.0.4, DCU and support page |
| Network, Ethernet & Wireless | Intel BE2xx/AX4xx/AX2xx/9xxx Wi-Fi Driver | 🟡 K3RDN 24.50.0.4 | 🟢 J9FYC 24.70.0.3 | 🟢 J9FYC 24.70.0.3 | J9FYC 24.70.0.3, DCU and support page |
| Security | Dell ControlVault3 Plus Driver and Firmware | 🟡 WT69J 6.4.48.61 | 🟢 222KD 6.5.11.16 | 🟢 222KD 6.5.11.16 | 222KD 6.5.11.16, DCU and support page |
| Security | Goodix and Synaptics Fingerprint Sensor Driver | 🟡 0HKYR 6.1.12.1164 | 🟡 DX842 4.10.6.370<br>🟢 RMPCY 4.10.6.420<br>🟡 NPH0Y 4.10.3.330 | 🟢 RMPCY 4.10.6.420 | RMPCY 4.10.6.420, DCU and support page |
| Video | Intel Graphics Driver | 🟡 T43TD 2525.8.1.0 | 🟢 4NMCR 32.0.101.9150 | 🟢 4NMCR 32.0.101.9150 | 4NMCR 32.0.101.9150, DCU and support page |
| Video | Intel Graphics/UHD/Iris Xe/Arc/Arc Pro Graphics Driver and Intel Graphics Software Application | 🔴 | 🔴 | 🟢 6F6N1 32.0.101.8724 | 6F6N1 32.0.101.8724, Support page |
| video | video (INF files only the pack has) | 🟢 T43TD 2525.8.1.0 | 🔴 | 🔴 | T43TD 2525.8.1.0, Driver pack |
| chipset | chipset (INF files only the pack has) | 🟢 TH1TK 10.1.57.6 | 🔴 | 🔴 | TH1TK 10.1.57.6, Driver pack |

The last two rows explain why two entries can appear for one device family. Intel graphics
`T43TD` covers `DEV_7D60` with this model's subsystem ID, which `4NMCR` lacks. Chipset
release `TH1TK` provides INF files missing from `C3XRM`.

</details>

## Getting started

### Requirements

Use the [dell-support-page-drivers branch](https://github.com/GeneralTgul/DriverAutomationTool/tree/dell-support-page-drivers)
of this fork. If installing from a ZIP, extract it and launch
[`Start-DriverAutomationTool.ps1`](Driver%20Automation%20Tool/Start-DriverAutomationTool.ps1)
from the **Driver Automation Tool** folder as administrator.

- Select an **x64** build and sign in to Windows. DAT opens Microsoft Edge off-screen in your
  desktop session. It checks Microsoft's signature before starting Edge.
- Allow access to `www.dell.com` and `downloads.dell.com`.
- Enable long paths on the build machine. Some packages extract into deeply nested folders.
  DAT warns if `LongPathsEnabled` under `HKLM\SYSTEM\CurrentControlSet\Control\FileSystem` is off.

### Turn it on

1. In **Common Settings → Build & Packaging**, set **Driver Package Build Type** to **Latest Drivers**.
2. Enable **Dell: latest versions from Dell's support page**.

   ![Dell support page option under Common Settings](Content/Screenshots/DellSupportPageToggle.png)

3. Select a Dell model and Windows version. For a first run, choose **Download Only** and start
   the build. DAT downloads and extracts the drivers and writes the reports without creating
   a WIM or deployment package. In testing this took 21–31 minutes per model.
4. Open the HTML file named in the build log and review the results below. To create a package,
   select your usual deployment platform and run the build again.

The setting also applies to scheduled and headless runs. [Check session requirements](Content/Dell/Troubleshooting.md#can-i-schedule-a-build)
before enabling it on a shared build machine.

## Understanding the report

Look in `C:\ProgramData\Driver Automation Tool\Logs\DellDriverSources\` by default.
Files for the same run share the prefix `<model>_<OS>_<time>`.

1. Open the **[HTML report](Content/Dell/Reports.md#the-report-as-a-web-page)**. Select *Only rows where the sources differ*.
   Read the **Package** column first. A red cell means one source lacks a driver. The package
   can still contain it from another source.
2. Use the **[driver CSV](Content/Dell/Reports.md#driver-csv)** to explain a choice. Check `Included`, `Included_Id`
   and `Included_Source`, then read `Result` and `Note`. A row marked `No` can point to the
   newer release that replaced it.
3. After extraction, search for a device's hardware ID in the HTML report or
   **[hardware ID CSV](Content/Dell/Reports.md#the-hardware-id-report)**. Review missing IDs against the target model
   before deployment. [Why are hardware IDs missing?](Content/Dell/Troubleshooting.md#why-are-hardware-ids-missing)

## Known limitations

- **If Dell's support page fails**, DAT stops that model and continues with the next.
  It never silently switches to DCU alone. With package type *All*, the BIOS build for
  that model also stops. [Diagnose a failed build](Content/Dell/Troubleshooting.md#when-the-support-page-cannot-be-read).
- **If the driver pack cannot be read**, DAT tries again through a short working folder and with
  7-Zip, and logs Dell's own log path. If it still fails, the build counts as incomplete: a
  deployed package is kept and the next run builds again. Only when Dell's catalog has no pack for
  the model does the build continue without the pack comparison or additions.
  [What to check](Content/Dell/Troubleshooting.md#why-are-hardware-ids-missing)
- **Coverage depends on Dell's data.** DAT compares INF files for the selected model.
  It cannot find a driver missing from all three sources. The tests did not verify installation
  on physical devices. [See the limits of the comparison](Content/Dell/Technical.md#coverage-and-systemids).

## Troubleshooting

- [Can I schedule a build or run it as SYSTEM?](Content/Dell/Troubleshooting.md#can-i-schedule-a-build)
- [What if Edge fails or Dell denies access?](Content/Dell/Troubleshooting.md#when-the-support-page-cannot-be-read)
- [Why is a report missing even though the script returned 0?](Content/Dell/Troubleshooting.md#how-do-i-check-a-headless-run)
- [What if a download fails?](Content/Dell/Troubleshooting.md#what-if-a-download-fails)
- [Why did DAT include an older release?](Content/Dell/Troubleshooting.md#why-is-an-older-release-included)
- [What changes when I turn the option off?](Content/Dell/Technical.md#with-the-toggle-off)

## How it works

[Selection rules](Content/Dell/Technical.md#selection-rules) · [Hardware coverage](Content/Dell/Technical.md#driver-pack-coverage) · [Downloads](Content/Dell/Technical.md#downloads) · [BIOS](Content/Dell/Technical.md#bios)

Colors: **purple** data sources, **yellow** decisions, **green** selected drivers and the package,
**pink** left out, **light blue** report and comparison, **grey** start and processing. With the toggle
off the build goes straight from the download to the package. ◆ marks the
[fixes](Content/Dell/Technical.md#with-the-toggle-off) that apply with the toggle off too.

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 1000}}}%%
flowchart TD
    A["Latest Drivers build<br/>of a Dell model"] --> B["DCU catalog: the newest<br/>DRVR component<br/>for each driver, for<br/>the model's SystemIDs<br/>◆ by version number<br/>within one product,<br/>by date between two"]
    B --> C{"Dell: latest<br/>versions from Dell's<br/>support page?"}
    C -- "off" --> P0["Download from<br/>downloads.dell.com<br/>curl resumes<br/>Check the hash<br/>◆ or Dell's signature<br/>Extract"]
    P0 --> W
    C -- "on" --> D["Edge reads Dell's<br/>support site: the product<br/>that is the model<br/>(by SystemIDs)<br/>and its driver list"]
    D --> E["Keep DRVR and UTIL,<br/>not Deploy packs (SM)"]
    E --> F{"A Dell Update<br/>Package (.exe)?"}
    F -- "no" --> X1["Left out: Not a Dell<br/>Update Package"]
    F -- "yes" --> G{"Listed as an older<br/>release of another<br/>entry on the page?"}
    G -- "yes" --> X2["Left out: Older release<br/>on support page"]
    G -- "no" --> H{"The same driver as<br/>a DCU component?<br/>release ID, Dell's<br/>older versions,<br/>file name"}
    H -- "yes" --> I["The newer of the two:<br/>Dell's older versions,<br/>then version number,<br/>then release date"]
    H -- "no" --> J["Only on the support<br/>page: added"]
    B -. "not on the page" .-> K["Only in DCU: kept"]
    I --> P
    J --> P
    K --> P
    P["Download from<br/>downloads.dell.com<br/>curl resumes<br/>Keep a file of an earlier<br/>build whose size matches<br/>Check SHA256<br/>◆ or Dell's signature<br/>Extract, check INF files"] --> N{"Does the DUP<br/>hold a driver?<br/>INF, CAT or SYS"}
    N -- "no" --> DP1["From the driver pack:<br/>its release there,<br/>if it has INF files"]
    N -- "yes" --> Q{"An older component<br/>with the same INF files,<br/>or covered by a newer one?"}
    DP1 --> Q
    Q -- "yes" --> X3["Left out: the older<br/>(Same INF files /<br/>Covered by a newer release)"]
    Q -- "no" --> V{"Every hardware ID<br/>of the driver pack<br/>has a driver?"}
    X3 --> V
    V -- "no" --> SW
    V -- "yes" --> OWN{"A device of the model<br/>(its SystemID in SUBSYS)<br/>with a newer driver or<br/>extension INF in the pack?<br/>(date, then version)"}
    OWN -- "yes" --> SW
    OWN -- "no" --> W["WIM / ConfigMgr /<br/>Intune package"]
    SW{"Lacks the package<br/>only software<br/>components (SWC)?"}
    SW -- "yes" --> X4["Left out: the pack<br/>driver (only software<br/>components)"]
    SW -- "no" --> DP2["From the driver pack:<br/>the pack driver for<br/>hardware the package lacks"]
    DP2 --> W
    D -.-> R
    R["Driver pack from<br/>DriverPackCatalog:<br/>the model's devices"] --> S["CSV reports: DCU,<br/>support page, driver pack<br/>and the package,<br/>one row per driver,<br/>and one per hardware ID"]
    R -.-> N
    R -.-> Q
    R -.-> V
    P -.-> HW
    R -.-> HW
    HW["Hardware IDs of every INF:<br/>the package's and<br/>the driver pack's.<br/>Which driver pack IDs<br/>no INF in the<br/>package covers"] --> S
    S --> HTML["Web page (.html)<br/>next to the CSV files:<br/>the same report"]
    I -.-> S
    J -.-> S
    K -.-> S
    X1 -.-> S
    X2 -.-> S
    X3 -.-> S
    X4 -.-> S

    classDef neutral fill:#eaecee,stroke:#566573,stroke-width:2px,color:#111
    classDef source fill:#e8daef,stroke:#7d3c98,stroke-width:2px,color:#111
    classDef decision fill:#fcf3cf,stroke:#b7950b,stroke-width:2px,color:#111
    classDef selected fill:#d5f5e3,stroke:#1e8449,stroke-width:2px,color:#111
    classDef leftout fill:#fadbd8,stroke:#c0392b,stroke-width:2px,color:#111
    classDef report fill:#d6eaf8,stroke:#2874a6,stroke-width:2px,color:#111
    class A,E,P,P0 neutral
    class B,D,R source
    class C,F,G,H,N,Q,V,OWN,SW decision
    class I,J,K,W,DP1,DP2 selected
    class X1,X2,X3,X4 leftout
    class HW,S,HTML report
```

## Validation

[Results by model](Content/Dell/Validation.md#test-results) include full builds, multi-model runs, Configuration Manager
distribution and a [comparison with upstream](Content/Dell/Validation.md#the-toggle-off-against-upstream).
For the underlying data, see the [technical appendix](Content/Dell/Validation.md#technical-appendix).
