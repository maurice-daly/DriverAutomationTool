# Dell drivers from Dell's support page

Branch: [`dell-support-page-drivers`](https://github.com/GeneralTgul/DriverAutomationTool/tree/dell-support-page-drivers)

**Contents**

- [Overview](#overview)
- [Getting started](#getting-started)
- [Understanding the report](#understanding-the-report)
  - [Example: Latitude 7450](#example-latitude-7450)
  - [The report as a web page](#the-report-as-a-web-page)
- [Known limitations](#known-limitations)
- [How it works](#how-it-works)
  - [With the toggle off](#with-the-toggle-off)
  - [Which product is the model](#which-product-is-the-model)
  - [Customer Kit Tool: files that are not Dell Update Packages](#customer-kit-tool-files-that-are-not-dell-update-packages)
  - [How the newest release is chosen](#how-the-newest-release-is-chosen)
  - [The driver pack: no driver disappears](#the-driver-pack-no-driver-disappears)
  - [Intel Bluetooth on Dell Pro 14 Plus: version against date](#intel-bluetooth-on-dell-pro-14-plus-version-against-date)
  - [Downloads](#downloads)
- [Validation](#validation)
- [Technical appendix](#technical-appendix)
- [Changes for merging](#changes-for-merging)

## Overview

This branch adds an option to Driver Automation Tool's Dell **Latest Drivers** build: take every
driver's version from the model's *Drivers & Downloads* page on dell.com, not from the Dell Command
Update (DCU) catalog alone. The goal is a bare-metal driver package where no driver is missing and
every driver is the newest Dell publishes.

Both of the tool's Dell sources lag the support page:

- **Driver packs** (`DriverPackCatalog.cab`) are updated rarely.
- **Latest Drivers** (the DCU catalog, `CatalogIndexPC.cab`) is newer, but still behind, and lacks
  some drivers completely. In upstream
  [#940](https://github.com/maurice-daly/DriverAutomationTool/issues/940) the Intel Chipset Device
  Software is not in DCU, which leaves Intel SPI, SMBus and HECI devices without a driver.

See [the Latitude 5440 comparison](#dcu-comparison-latitude-5440) for examples.

## Getting started

### Requirements

- Microsoft Edge (built into Windows). It is checked for Microsoft's signature before it is started,
  as the tool checks its other external tools.
- **A signed-in Windows session.** Dell's site refuses scripted HTTP clients and headless browsers,
  so the build opens a normal Edge window off-screen. A window needs a desktop: a service, a
  scheduled task set to *Run whether user is logged on or not*, or anything else in session 0 cannot
  use this option. The build stops with a clear message.
- Internet access to `www.dell.com` and `downloads.dell.com`.
- x64 builds only, which is all the support page lists.
- **Long paths.** Some Dell packages extract to very deep folders. Set `LongPathsEnabled` to 1
  (`HKLM\SYSTEM\CurrentControlSet\Control\FileSystem`) on the build machine; the build warns if it
  is off.

### Turn it on

In **Common Settings → Build & Packaging**, set *Driver Package Build Type* to **Latest Drivers**,
then turn on **Dell: latest versions from Dell's support page**. The toggle works only for Latest
Drivers builds.

![The toggle in Common Settings](Content/Screenshots/DellSupportPageToggle.png)

The toggle writes `DellLatestDriverSource` under `HKLM\SOFTWARE\DriverAutomationTool`:
`SupportPage` is on, `DCU` or no value is off. Headless and scheduled builds read the same value.

### When the support page cannot be read

No package is built for that model, and the build goes on with the next one. The log and the failure
report give the reason and what to check, for example *Could not read Dell's support page for
Latitude 5440: Dell refused the browser (Access Denied). Check that https://www.dell.com/support
opens in Edge in this Windows session, or turn off 'Dell: latest versions from Dell's support
page'.* There is no fallback to DCU alone, since a package that silently lacks drivers is what the
option is there to prevent. With package type *All*, the model's BIOS package also stops, as for any
driver failure in the tool. A headless build (`Start-DATHeadlessBuild.ps1`) still ends with exit code 0
when one model failed, as for any model that fails in the tool, so a script that runs it should read the
log or check that each model got its report.

An Edge that does not start within 30 seconds is first tried once more: the tool stops the Edge it
started (only the processes with its own temporary profile), waits 5 seconds and starts a new one with
a new port and profile. The log says why. Only when the second start fails too does the model fail.

## Understanding the report

The report is in English, whatever the language of Windows or the country. The tool starts Edge with
`--lang=en-US` and asks the support site for English. The site has still answered in Swedish once
(Latitude 7450, 25 December, five minutes after an English answer on the same computer), so the
category and importance are taken from the page's codes, which are the same in every language. Driver
names are the page's own text, and the log says when the page answered in another language. Which
drivers are packaged does not depend on the language: releases are matched by ID, file name and
version.

With the toggle on, every build writes a CSV, named in the build log, with one row per driver, and
next to it [the same report as a web page](#the-report-as-a-web-page). With the toggle off no report
is written:

`C:\ProgramData\Driver Automation Tool\Logs\DellDriverSources\<model>_<OS>_<time>.csv`

The first row is the driver pack itself (file, release ID, version and date).

To get only the reports, build with the tool's own platform **Download Only**: the drivers are
downloaded and extracted and the reports are written, but no WIM or package is made. A model with
the toggle on took 21 to 31 minutes that way in the tests.

| Column | Content |
|---|---|
| `Category`, `Driver` | The driver |
| `Included` | `Yes` or `No`: whether the package has this driver (a `No` row says why). Empty on the driver pack's own row |
| `Included_Id`, `Included_Version`, `Included_ReleaseDate` | The release the package got. On a row that is left out for a newer release (*Older release on support page*, *Same INF files*, *Covered by a newer release*), the newer release it got instead; on an *Only in driver pack* row, the components that cover its hardware IDs |
| `Included_Importance` | Dell's rating of that release: the support page's, else DCU's |
| `Included_Source` | Where that release comes from: `DCU`, `Support page`, `DCU and support page` for the same release, or `Driver pack` |
| `Included_File` | Its file |
| `Result` | `Same release`, `Support page newer`, `DCU newer - DCU kept`, `Only on support page - added`, `Only in DCU - kept`, `From the driver pack - the DUP holds no driver`, `From the driver pack - hardware the package lacks`, `From the driver pack - newer extension INF`, `Older release on support page - left out`, `Same INF files as a newer release - left out`, `Covered by a newer release - left out`, `Not a Dell Update Package - left out`, `No driver files (an application) - left out`, or `Only in driver pack - not in package` |
| `Match_Driver` | How two releases were found to be one driver: `Release ID` (Dell's ID of one release of a file, such as `G3KPN`: the same ID is the same file), `Dell's older versions` (Dell lists the one as an older version of the other), `File name` (the same name without ID and version), `INF files` (the same set of INF files), `INF files and hardware IDs` (the older's INF files and hardware IDs are all in the newer), `Hardware IDs in the driver pack` (the hardware IDs only the older has are not in the model's driver pack) or `Hardware ID` (a package component installs on the devices of a driver only in the driver pack) |
| `Match_Newest` | What decided which of them is newest: `Same release` (the same release ID, nothing to compare), `Dell's older versions`, `Version` (the vendor's version number), `Date` (the release date, when a version number is missing or the same), `Revision` (Dell's `A08`, last) or `None` |
| `DCU_Id`, `DCU_Version`, `DCU_ReleaseDate`, `DCU_Type`, `DCU_Importance` | What the DCU catalog had |
| `SupportPage_Id`, `SupportPage_Version`, `SupportPage_ReleaseDate`, `SupportPage_Type`, `SupportPage_Importance` | What the support page has |
| `DriverPack_Id`, `DriverPack_Version`, `DriverPack_ReleaseDate`, `DriverPack_Type`, `DriverPack_Importance` | The driver pack's release of this driver: release ID, and version and date from the newest `DriverVer` in its INF files (the INF's version, not Dell's: `20.40.12589.3` against `6.0.9974.1` on the support page). On the pack's own row, the pack's version (`A09`) and date. The pack has no rating, so `DriverPack_Importance` is empty |
| `DriverPack_HardwareIdCount` | How many x64 hardware IDs the INF files of the driver pack's release install on |
| `Included_HardwareIdCount` | The same for what the package got |
| `Note` | Renames, changed version numbering, successors Dell names but does not list for the model, and the hardware IDs a newer release dropped |

Every column is named `Source_Field`, and what the package got, DCU, the support page and the
driver pack have the same columns in the same order, with every date as `yyyy-MM-dd` and every
version as the support page writes it (`4.10.3.390, A08`), so a row reads straight across. The `_Type` is Dell's: `DRVR` for a driver, `UTIL`
for a utility. Every DCU component and driver pack driver is a driver; the support page also lists
utilities. The `_Importance` is Dell's own word: `Critical`, `Recommended` or `Optional` on the
support page, `Urgent`, `Recommended` or `Optional` in DCU. Where both rate the same release, DCU's
*Urgent* is the support page's *Critical*. Which INF files a release has, and which of its hardware
IDs the package lacks, is in the hardware ID report.

![The report for Precision 7680](Content/Screenshots/DellSupportPageReport.png)

The report for the Precision 7680 (its left part: what the package got and how it was decided). The
two older NVIDIA releases are left out for the same INF files as 0WMKR, and the older Intel graphics
release because the support page lists it next to T4V0G; on those rows `Included_Id` is the newer
release. The two *Only in driver pack* rows are matched by hardware ID to the components that cover
them. `Included_Importance` is Dell's rating, *Optional* for the smartcard keyboard.

### Example: Latitude 7450

The report for the Latitude 7450 (SystemIDs 0CC1, 0CC2, 0CC3 and 0CC5), written with the rule per hardware ID on
25 December 2026 against the driver pack 7GMJT A11 (24 drivers). It has 30 rows; the 23 below are those where the
sources differ, and the 7 left out have the same release in the driver pack, DCU and the support page. The whole
report is [Latitude7450_Windows11_20261225-004839.csv](Content/Reports/Latitude7450_Windows11_20261225-004839.csv).

🟢 the release the package got, 🟡 the source has an older or another release that the package's replaces, 🔴 the
source does not have the driver. The driver pack's version is the newest `DriverVer` in its INF files, not Dell's
version, so `T43TD 2525.8.1.0` and `4NMCR 32.0.101.9150` are both Intel graphics. A driver pack cell is green only
when the files come from the pack: with the same release ID as DCU or the support page, the package gets that
DUP's files, and Dell keeps the release ID over its revisions (A00, A10 …).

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

The last two rows are the driver pack's own additions: the Intel graphics T43TD for `DEV_7D60` with the model's
SUBSYS, which 4NMCR lacks, and Intel chipset INF files of TH1TK that C3XRM does not have. Every other driver comes
from DCU or the support page, and the support page alone adds five (chipset C3XRM, two modems, the smartcard
keyboard and the second Intel graphics package).

### The report as a web page

Next to the CSV files is a web page with the same content, `<model>_<OS>_<time>.html`. It is one file
that fetches nothing, so it can be opened offline, mailed or put on a share:

- The counts, where DCU, the support page and the driver pack sum to the drivers in the package:
  - *from DCU*: also a driver DCU and the support page have in the same release, as DCU alone would
    have added it. The small line says how many are newer than the driver pack, how many the driver
    pack lacks, and how many are the same release as the driver pack.
  - *from the support page*: what the toggle adds. The small line says how many are newer than DCU's
    and how many DCU lacks.
  - *taken from the driver pack*, *rows left out*, and the driver pack with its version and date.
- One row per driver with the driver pack, DCU, the support page and the package side by side. Green:
  the package has that source's files, and in the driver pack column only when the files come from
  the pack. Yellow: an older or replaced release, also the driver pack's copy of a release ID that came
  from DCU or the support page (*replaced by &lt;id&gt; (same release ID)*, with the INF versions of
  both). Red: the source lacks the driver.
- *Only rows where the sources differ* hides the rest.
- A search in the hardware IDs, and a filter for the IDs the package lacks.

![The web page for Dell Pro 14 Plus PB14250](Content/Screenshots/DellSupportPageHtmlReport.png)

The page for the Dell Pro 14 Plus PB14250, made from the report DAT01 wrote on 24 December 2026, with
*Only rows where the sources differ* on. Of the 27 drivers in the package 21 came from DCU, 5 from the
support page (2 newer than DCU's, 3 that DCU lacks) and 1 from the driver pack. Rows with the same release
in every source and the driver pack's copy of the same release ID show a yellow driver pack cell,
*replaced by &lt;id&gt; (same release ID)*, with the INF versions of the pack and the package.

### The hardware ID report

A second CSV, `<model>_<OS>_<time>_HardwareIds.csv`, has one row per hardware ID: `HardwareId`,
`Source` (`Driver pack` or `Package`), `Release_Id`, `Inf`, `Inf_Version`, `Inf_Date`
(`yyyy-MM-dd`) and `Included` (`Yes` when an INF in the package lists the ID). An ID that an INF lists
in several sections is one row. Filter on a hardware ID from Device Manager to see which INF in the
driver pack and in the package installs on it.

It is a separate file because one driver can list thousands of IDs (the DisplayLink dock driver
lists over 4,000) and a spreadsheet cell holds 32,767 characters.

![The hardware ID report for Precision 7680, filtered](Content/Screenshots/DellSupportPageHardwareIds.png)

Filtered on four IDs. The Intel HID Event Filter (`ACPI\INTC1070`) is in the driver pack as 2.2.2.1
and in the package as 2.2.2.18, and the Meteor Lake chipset ID (`DEV_7E7F`) is in both. The
Bluetooth UART `ACPI\INT33E0` and the Panther Lake `DEV_E35D` are only in older driver pack
releases (YH9JW and TH1TK), whose newer releases in the package dropped them. Neither has the
model's SystemID, so the older releases count as replaced and are
[not added](#the-driver-pack-no-driver-disappears). Intel dates its chipset INF files 1968-07-18,
so that any other driver for the same device wins over them.

### Drivers only in the driver pack

A driver that neither the support page nor DCU links to is compared with the package by hardware ID,
as Windows chooses a driver by hardware ID:

- **An older release of one the package has:** every ID is covered. The row says *Only in driver
  pack - not in package*, and the note says so.
- **A driver for devices the package lacks:** it is
  [taken from the driver pack](#the-driver-pack-no-driver-disappears), and the row says *From the
  driver pack - hardware the package lacks*.

IDs that no rule brings a driver in for (another model's, software components, or dropped by a
newer INF of the same name) are listed with `Included` `No` in the hardware ID report.

## Known limitations

- The driver list comes from an internal endpoint of Dell's site, which Dell does not document. If
  Dell changes the site, reading the list stops with an error. It does not produce a partial list,
  and DCU-only builds still work with the toggle off.
- The driver pack is downloaded on every build (2.2 GB for the Latitude 5440, about four minutes in
  the test), unless *Clean temporary storage on exit* is turned off: then the file stays until a
  newer pack replaces it, and its MD5 is checked every time. If the pack cannot be read, the build
  goes on without the DriverPack columns and without the
  [driver pack check](#the-driver-pack-no-driver-disappears).
- The driver pack is Dell's list of the model's devices. A driver that is in neither the pack, the
  support page nor DCU is not found.
- Only the SystemID that DCU matches is compared with the support page. A model with several
  SystemIDs (the Latitude 5440 has 0C00, 0C01 and 0D0B) can differ in DCU between them.
- An extension INF of the driver pack comes in only when it is newer as Windows ranks it, the date
  before the version. On the XPS 14 9440 the pack's 09R04 has Cirrus `CsGMMuteExt.inf` 1.0.8.0 dated
  16 January 2024, and the package's KYG9X has 1.0.0.22 dated 11 May 2026 for the same
  `SNDW\…&SUBSYS_0C6B1028` IDs: the higher number is the older driver, so 09R04 is not added, and
  Windows would choose 1.0.0.22 if both were in the package.
- Nothing checks the package against real hardware yet. That check would list, for a reference
  machine, every hardware ID that no INF in the package covers.

## How it works

Colors: **purple** data sources, **yellow** decisions, **green** selected drivers and the package,
**pink** left out, **light blue** report and comparison, **grey** start and processing. With the toggle
off the build goes straight from the download to the package. ◆ marks the
[fixes](#with-the-toggle-off) that apply with the toggle off too.

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 1000}}}%%
flowchart TD
    A["Latest Drivers build<br/>of a Dell model"] --> B["DCU catalog: the newest<br/>DRVR component<br/>for each driver, for<br/>the model's SystemIDs<br/>◆ by version number<br/>within one product,<br/>by date between two"]
    B --> C{"Dell: latest<br/>versions from Dell's<br/>support page?"}
    C -- "off" --> P0["Download from<br/>downloads.dell.com<br/>◆ curl resumes<br/>Check the hash<br/>◆ or Dell's signature<br/>Extract"]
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
    P["Download from<br/>downloads.dell.com<br/>◆ curl resumes<br/>Keep a file of an earlier<br/>build whose size matches<br/>Check SHA256<br/>◆ or Dell's signature<br/>Extract, check INF files"] --> N{"Does the DUP<br/>hold a driver?<br/>INF, CAT or SYS"}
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

Each driver ends up in the package once, in its newest release. The driver pack decides nothing
about which release is newest. It is Dell's list of the model's devices, and it makes sure that no
device of the model is left without a driver.

1. **DCU runs as before.** The model is matched on its SystemID, and the newest driver of each kind
   is selected from the DCU catalog.
2. **The support page is read.** Edge opens Dell's support site and looks up
   [the model's product](#which-product-is-the-model). The page's driver list for that product and
   Windows version is fetched from inside the page. The site sends it with every letter shifted
   three places, and it is shifted back the same way the page's own script does.
3. **Selection.** Everything of type `DRVR` and `UTIL` is taken (the Intel Chipset Device Software
   is a `UTIL`). Left out are the *Dell Command | Deploy* packs (category `SM`), firmware,
   applications and BIOS (`FRMW`, `APP`, `BIOS`), and
   [files that are not `.exe`](#customer-kit-tool-files-that-are-not-dell-update-packages). Every
   hardware variant is kept (two Realtek Wi-Fi drivers, several NVIDIA drivers for different GPUs),
   so no configuration lacks a driver. Windows picks the best match at installation.
4. **Merge:** [the newest release of every driver](#how-the-newest-release-is-chosen).
5. **Download and check.** The support page links to `dl.dell.com`, whose CDN refuses scripted
   downloads, so every file is fetched by the same `FOLDER…` path from `downloads.dell.com`, the
   server the DCU downloads use, with the same downloader (it follows *Download Engine*). Each file
   is checked against the support page's **SHA256**; a mismatch is skipped and recorded as a
   failure. A file with no hash must be signed by Dell (*Dell Technologies Inc.* or *Dell Inc.*),
   since it is run to extract it. This also covers DCU files without a hash.
6. **Package.** Extraction, the INF check and the WIM are the tool's existing Latest Drivers
   pipeline. Between extraction and the WIM, older components that a newer one covers are taken
   out, and drivers from the driver pack are added where the package lacks them
   ([the driver pack](#the-driver-pack-no-driver-disappears)).

A model whose driver set is unchanged since its last build is skipped, as before, but now only if
that build was complete. An incomplete build (a component staged no drivers) fingerprints only the
components that worked, and its package is usually not published. This fix is in the upstream check,
so it covers every Dell Latest Drivers build. Lenovo's Latest Drivers have the same check and are
not changed here.

### With the toggle off

The build then takes the same path as upstream: the DCU selection, the download, the extraction and
the package. The support page and the driver pack are not read, no driver is added or taken out by
the rules above, no report is written, and the files of an earlier build are handled as upstream
does: every file is downloaded again, and no DUP is removed. The [check of the result against
upstream](#the-toggle-off-against-upstream) is under Validation. Lenovo builds never use the toggle. What differs from upstream is four fixes, which apply whatever the toggle says:

- [curl resumes a download that stopped](#downloads), for every manufacturer.
- [The version number picks the newest DUP](#intel-bluetooth-on-dell-pro-14-plus-version-against-date)
  of a product in the DCU selection, before the release date.
- An incomplete build is never taken as current (the paragraph above).
- A DUP with no hash to check against is extracted only when it is signed by Dell.

### The driver pack and hardware IDs

The pack is found in the DriverPackCatalog the tool already read for Model Selection, downloaded by
the tool's own downloader (it follows *Download Engine* and the proxy), checked against the
catalog's MD5, and extracted into the model's temp folder (`DriverPackDrivers`), from where drivers
can be [added to the package](#the-driver-pack-no-driver-disappears). An `.exe` pack must also carry
Dell's signature before it is run to extract itself, and a `.cab` pack without an MD5 in the catalog
is not used. Each driver is in a folder named by its release ID (`Win11\x64\audio\J3NY1_A00-00`), so
it can be matched with the same IDs as the support page and DCU.

Hardware IDs are read once the package is extracted, and the report is then written again. An INF is
read as Windows reads it: `[Manufacturer]` names the models sections, only the x64 ones are read,
and every model line gives a hardware ID and its compatible IDs, with `%strings%` expanded.

### Which product is the model

Dell's support site knows a model by its product code, not its SystemID. One name can find several
products (a laptop and a 2-in-1, or the form factors and *Plus* versions of a desktop), and can
differ from the site's: DCU's *OptiPlex SFF 7020* is *OptiPlex Small Form Factor 7020* there. The
model's SystemIDs, which the tool already has, decide:

1. Every product with the model's name is read; if none matches, every product with the model's
   family and numbers (*OptiPlex … 7020*).
2. Each product's download list, Dell's older releases included, is compared with the DCU catalog
   for the model's SystemIDs. The BIOS decides first, since every platform has its own. Among
   products whose BIOS matches, the one sharing the most release IDs with DCU wins, and on a tie the
   one whose name is closest to the model's.
3. A product that shares nothing with DCU is never used. If none matches, the model stops with an
   error that lists the products tried and how each matched.

Nothing has to be set by hand. The registry value `DellSupportProductCodes` (`Model=product-code`
pairs, one per line or separated by `;`) still overrides the lookup if Dell's product list does not
find a model. See [the tested models](#product-lookup-nine-models).

### Customer Kit Tool: files that are not Dell Update Packages

Only Dell Update Packages (`.exe`) are taken, as every DCU component is one. Dell also types other
files as `DRVR`: the Latitude 5430 lists *Dell Wireless 5820e/Intel XMM 7360 Customer Kit Tool*
(499RV), a zip with a program in it. Such a file is left out by its format, for every model, and
shown in the report. With the toggle on, a file that is not an `.exe` is never run, even when its hash
matches.

Before this check, a [Latitude 5430 build](#file-that-is-not-a-dell-update-package-latitude-5430)
stopped as incomplete on that file.

### How the newest release is chosen

Dell renames drivers and vendors change their version numbering, so neither the file name nor the
version number alone is enough. On the Latitude 5440:

- DCU's newest *Intel Graphics Driver* VK808 is *Intel Graphics/UHD/Iris Xe/Arc/Arc Pro Graphics
  Driver* T4V0G on the support page.
- *Intel AI Boost Driver* became *Intel NPU Driver*, and *Intel Processor Power Management Package*
  became *Intel PPM Provisioning Package*.
- Intel graphics went from 31.0.101.x to 32.0.101.x, and Dell's revision (A19, A01) starts over when
  a driver is renamed.

A DCU driver and a support page driver are the same driver when one of these holds, in this order:

1. **The same release ID** (`T4V0G` in both).
2. **Dell's list of older versions.** Every driver on the support page carries the release IDs of
   its earlier releases (`OtherVersions` and `Predecessor`), across renames. If the DCU release is
   in that list, the support page's release is newer, whatever names and version numbers say.
3. **The same file name** before the release ID (`Realtek-High-Definition-Audio-Driver_…`).

Otherwise, the newer of two releases of the same driver is decided like this:

- **The vendor's version number** (`2613.9.28.0`), when both have one. It grows with every release,
  while Dell's release date can be wrong, for example when an old driver is published again. Each
  part is compared as a number (`23.30.13.17` is newer than `23.30.2`), and a missing part counts as
  0, as Dell writes one release `1.0.41.0` and the next `1.0.50`.
- **The release date**, only when one release has no version number or both have the same. Dell's
  revision (`A28`) comes last.
- When dates and version numbers point different ways, the report says so.

**DCU's own selection uses the same rule**, with the toggle on or off. The tool keeps the newest DUP
of each driver in the DCU catalog, and used to take the latest release date. The log names every
driver where the version number chose against the date
([example](#intel-bluetooth-on-dell-pro-14-plus-version-against-date)). The version number decides
only between DUPs of the same name, the same product. Two different products that DCU's grouping
puts together (the modems Dell Wireless 5825e and 5826e on the Latitude 7450, or 5826e and 5934e)
still give one, chosen by the release date as before, as their numbers come from different makers.

A driver only on the support page is added, and a driver only in DCU is kept, so nothing the catalog
has is lost. When the support page lists an older release next to a newer one (Intel Rapid Storage
Technology 20.2 FXX89 and 20.3 KVWVW), the older is left out and shown in the report. A renamed driver can
also have nothing in common with its other name: on the Dell Pro 14 Plus the support page listed
*Intel Graphics/UHD/Iris Xe/Arc...* 32.0.101.8724 (6F6N1) next to *Intel Graphics Driver*
32.0.101.9150 (G3KPN), no release ID or older version linked them, and both were packaged. After
extraction, two components are therefore compared by their INF files and hardware IDs, and the
older is taken out before the package is built when:

- **they install the same set of INF files** (`Same INF files as a newer release - left out`);
- **the older's INF files are a part of the newer's, and the newer has all its hardware IDs**
  (`Covered by a newer release - left out`, `Match_Driver` *INF files and hardware IDs*). On the
  Pro Micro Plus QBM1250, Realtek PCIe 5 GBE 31M22 (2025) had 7 of the 9 INF files of Realtek PCIe
  Ethernet YYM44 (2026), and all its 12,076 hardware IDs were in YYM44;
- **they share INF files and hardware IDs, and none of the IDs only the older has is in the
  model's driver pack** (`Covered by a newer release - left out`, `Match_Driver` *Hardware IDs in
  the driver pack*). The build cannot know what hardware a given machine has, so the driver pack,
  Dell's list of the model's devices, decides. On the QBM1250 the MediaTek Wi-Fi JVK5J had 6 IDs
  that DH8W8 lacks, all cards of other makers, and is left out. The Intel graphics 0FFPJ stays next
  to G3KPN: 22 of the IDs G3KPN lacks are in the driver pack, `PCI\VEN_8086&DEV_7D60` among them.

The older always stays when the newer has no driver for one of its hardware IDs that the driver
pack has. A component left out counts as settled, so the next run does not rebuild the set.
Hardware variants are different drivers and are all kept (NVIDIA GPU families, Realtek and Intel
Wi-Fi). Dell also names a *successor* for many drivers that neither source lists for the model,
some with no public page; those are not taken, and the report notes them.

### The driver pack: no driver disappears

A driver in the model's driver pack may be replaced by a newer one, but never dropped so that a
device is left without a driver. Three steps make sure of that, after extraction:

1. **A DUP that holds no driver.** A DUP that extracts to no INF, CAT or SYS is an application,
   and the build leaves it out (`No driver files (an application) - left out`). When the driver
   pack has the release as a driver (`DriverPack_Id` on the row), that is packaged instead (`From
   the driver pack - the DUP holds no driver`, `Included_Source` *Driver pack*). On the QBM1250 the
   *Dell Watchdog Timer Driver* KDC02 DUP holds an installer, while the driver pack's KDC02 has
   `WDTKernel.inf` (`ROOT\WDT`).
2. **The pairs above** never leave out an older driver that has a hardware ID of the driver pack
   the newer lacks.
3. **The driver pack decides per hardware ID** (since 24 December 2026). A pack driver is copied
   in from the extracted pack (`From the driver pack - hardware the package lacks`) when one of its
   hardware IDs needs it:
   - **a device of the model** (the model's own SystemID in `SUBSYS`) that the package has only in
     an older driver, or only in extension INFs. Older and newer are ranked as Windows ranks two
     drivers that match a device equally well: the INF date (`DriverVer`) first, then the version.
     Extension INFs (`Class = Extension`) add to a device's driver and do not compete with it. On
     the Latitude 7450 and 5550 the graphics `DEV_7D60` and on the Pro Max 16 Plus MB16250 and Pro
     Micro Plus QBM1250 `DEV_B640`, all with the model's SUBSYS, were in the package only in an
     older support page release (32.0.101.8724 or 8132), while the driver pack had T43TD or W8X2C
     (32.0.101.8860). The row's note says *for N of them, with this model's SUBSYS, the package had
     only an older driver*;
   - **hardware the package has no driver for** in any form, as Windows matches them
     (`PCI\VEN_8086&DEV_7D60&SUBSYS_0C2C1028` is covered by `PCI\VEN_8086&DEV_7D60`), unless
     the package has an INF of the same file name that is as new or newer: a newer INF of the same
     name without the ID dropped it on purpose. On the QBM1250 the Intel Bluetooth T33YW has
     `ibtpci.inf` 24.80.0.2 without `IBTPCI\PCIDEVICE`, which the pack's C9M9C 24.50.0.4 has;
   - **a newer extension INF for a device of the model** (since 25 December 2026): the package has
     the extension INF of the same file name in an older version. The whole pack release comes in
     (`From the driver pack - newer extension INF`, when nothing else needs it) and takes no
     release out, so Windows can pick the driver from one release and the extension from the other.
     Newer is the date first, then the version, as for every INF: on the XPS 14 9440 the pack's
     09R04 has Cirrus `CsGMMuteExt.inf` 1.0.8.0 from 2024-01-16 and the package's KYG9X has 1.0.0.22
     from 2026-05-11, so nothing comes in there (the report of 25 December 2026).

   This can bring in a driver that the model does not need, as the driver pack is a list for many
   models and the report cannot know which devices a machine has (Lakefield IDs in the chipset
   TH1TK, DisplayLink M5JVX). Tom accepted that on 24 December 2026: an extra driver does no harm,
   a missing one does. The rule names no device: it holds for every vendor and model. Pack drivers
   are taken newest first, so of two for the same hardware only the newer comes in. When the added
   driver is more specific than the package's for an ID, so that Windows may choose it there, the
   row and the log warn.
4. **Software components bring in nothing.** A hardware ID `SWC\…` never brings in a pack driver.
   A software component exists only when a driver creates it (`AddComponent` in its INF): when the
   package's newer driver no longer creates it, there is no device to drive. This keeps out the old
   Intel ME with iCLS and DAL (D4RPV, M9F9W, WR6M5, 3XG3X) on seven models.
5. **A release Windows would never pick goes.** Once the pack drivers are in, a release from DCU
   or the support page that is Windows' pick for none of its hardware IDs is taken out of the
   package (`Newer driver in the package - left out`, with the release that took its IDs in
   `Included_Id`). For each ID the newest INF with exactly that ID wins, the package's on a tie.
   Software components, other models' IDs and extension INFs do not count, so a release of
   extension INFs never goes, and an extension never beats the driver it extends (Intel PMT
   FW278 `intcpmt.inf` against DCD9F `PMTProvider_ext.inf`). A release stays when something it
   has, even an ID that looks like another model's, has no driver in the rest of the package: the
   GT 730 card of the OptiPlex 7080 has its own SUBSYS (`SUBSYS_33821028`), and only the support
   page's 5XFKM has it. On the OptiPlex 7000 the Intel I225 G9GT7 (`e2f68.inf`, 2021) goes, as
   PV0P0 (`e2f.inf`, 2023) has the same IDs.

A device of another Dell model does not count: Dell's subsystem ID is the SystemID, so
`SUBSYS_<id>1028` with an `<id>` that is not one of the model's SystemIDs cannot be in the model.
Dell's driver packs list many models: on the Precision 7680 (0C41) the pack's NVIDIA driver HV7FV
had 74 IDs such as `PCI\VEN_10DE&DEV_1340&SUBSYS_062B1028`. Generic IDs and other vendors'
subsystems still count. Add-in cards are the exception, as above, which is why step 5 checks every
ID.

**Removed with the rule of 24 December 2026:** the *replaced* rule (a pack driver that the report
linked to a newer Dell release in the package was not added for the IDs the newer lacked, unless one
had the model's SUBSYS; the IDs were noted on the newer release's row). The INF file name rule in
step 3 does that job per ID, and without the report's name match: on the QBM1250 it keeps C9M9C out
the same way, and on the Precision 7680 it lets the chipset TH1TK in for its Lakefield IDs, as no
release of the package has `LakeFieldSystem.inf`. Also removed: the separate list of pack drivers
skipped for software components only (`SkippedSoftwareComponents`), as such IDs no longer count at
all.

### Intel Bluetooth on Dell Pro 14 Plus: version against date

Intel Bluetooth `23.160.0.9` (A49) is newer than `23.150.0.3` (A48), but `23.150.0.3` has the later
release date. Selection by date therefore kept the older driver from DCU on the Dell Pro 14 Plus.
The version number now decides between DUPs of the same name. The Latitude 5430 had the same fault
with Realtek audio: `6.0.9329.1` was kept instead of `6.0.9376.1`. Between two products in one group
the date still decides: on the Latitude 7450 the version number first chose the 5825e firmware
5873G `6.1.5.43` over the 5826e firmware X7KP1 `1.0.22.31` with its later date, two modems whose
numbers come from different makers (25 December 2026, changed the same day).

### Downloads

The first change is a fix that affects every download, also with the toggle off. It is a separate
block and can be dropped if upstream solves it another way. The other two apply only with the toggle on:

- **curl resumes a download that stopped.** curl's `--retry` does not retry an error in the middle
  of a transfer (exit code 56, the connection was reset), and the tool then deleted the partial
  file and downloaded all of it again with HttpClient. The 1.96 GB driver pack for the Dell Pro 14
  Plus took 21 minutes that way, against under 4 the next time. `Invoke-DATCurlResume` now runs
  curl again with `--continue-at -`, up to three times, before falling back to HttpClient. The hash
  is checked afterwards, as for any download.
- **Files from an earlier build are kept** in a Dell build with the toggle on, when *Clean temporary
  storage on exit* is turned off. With the toggle off, and for Lenovo, every file is downloaded again
  and nothing is removed, as upstream.
  The concurrent download used to delete them and download them again. A file whose size matches
  the server's is now kept (the hash is checked after the downloads, as for a new file; hashing
  every kept file first took longer than downloading them), and Dell DUPs that are no longer
  selected are removed. The driver pack stays until a newer pack replaces it.
- **The report reads INF files with string methods.** 1,467 INF files (59 MB, 48,326 hardware IDs) took
  5.7 seconds instead of 91.5, with the same result for every file.

### BIOS

BIOS packages do not use the support page: they come from the tool's own BIOS catalog
(`api.driverautomationtool.com`) whatever the build type. That catalog
[matched the support page](#bios-catalog-against-the-support-page), so nothing is changed for BIOS.

## Validation

| What | Models | Result |
|---|---|---|
| [Choice of the newest release](#the-newest-release-on-eight-models) | 8 | 3–13 faults per model before, 0 now |
| [Version formats](#version-formats-on-six-models) | 6 | Zero-padded version numbers handle the different lengths |
| [Product lookup](#product-lookup-nine-models) | 9 | A product chosen for all nine |
| [Full build](#a-full-build-latitude-5440) | Latitude 5440 | 27 of 27 components, 6.7 GB WIM |
| [Non-DUP file](#file-that-is-not-a-dell-update-package-latitude-5430) | Latitude 5430 | Left out; 24 of 24 components |
| [Drivers only in the pack](#drivers-only-in-the-driver-pack-latitude-5430) | Latitude 5430 | All five are older releases |
| [Configuration Manager](#configuration-manager-latitude-5430) | Latitude 5430 | Created and distributed in two labs |
| [BIOS](#bios-catalog-against-the-support-page) | 8 | Same versions, all hashes matched |
| [Configuration Manager and report](#configuration-manager-and-report-dell-pro-14-plus-pb14250) | Dell Pro 14 Plus PB14250 | 27 drivers; the renamed graphics pair led to the same INF rule |
| [Report, OptiPlex 7080](#report-optiplex-7080) | OptiPlex 7080 | One driver lost in the merge, fixed; the driver pack check added two older Intel Ethernet drivers |
| [Reports, two new models](#reports-pro-micro-plus-qbm1250-and-precision-7680) | Pro Micro Plus QBM1250, Precision 7680 | Every finding fixed by a rule or explained; no driver of the driver pack lost |
| [Reports, the night of 23–24 December](#reports-the-night-of-2324-december) | 17 new models, 4 run again | No device of a model left without a driver; on four models one graphics device gets an older driver than the driver pack's |
| [Reports with the rule per hardware ID](#reports-with-the-rule-per-hardware-id-2425-december) | 29: 14 of the dry run's 23 and 6 new on DAT01, the other 9 on their CSV files | No device of a model left without a driver or with an older one than the driver pack's |
| [Several models in one run](#several-models-in-one-run) | Latitude 7450, 5430, 5440 | The same reports as one model per run; a model whose support page fails stops no other |
| [The toggle off against upstream](#the-toggle-off-against-upstream) | Latitude 7450, ThinkPad T14 Gen 5 | Lenovo Latest and the driver pack the same as upstream; Dell Latest differs only by the version fix |

### Several models in one run

On 25 December 2026 the lab machine ran the Latitude 7450, 5430 and 5440 in one headless run, the way
the tool runs the models ticked in its window, and then each model on its own (Download Only, toggle
on, with the same downloads). Every CSV report of the run, the hardware ID reports too, was byte for
byte the same as the one from the model's own run: nothing carried over between the models (the
temp folder, Edge, the driver pack). With the support page made to fail for the Latitude 5430 (a
product code that does not exist in `DellSupportProductCodes`), the 5430 stopped with *Could not
read Dell's support page*, got no report, and the 7450 and 5440 got the same reports again; the run
ended with exit code 0. A build to Configuration Manager of the same three, with the 5430 failing,
built and distributed the Latitude 5440 package and went on to the Latitude 7450, whose WIM (6.6 GB)
was being copied to the site when the lab's own time limit for the scheduled task (90 minutes for the
whole run) stopped it. The model selection in the window was not tried; it calls the same function as
the headless build.

### The toggle off against upstream

On 25 December 2026 the lab machine ran upstream's `master` (aa79f7f, the base of this branch) and
this branch with the toggle off, one after the other with the same settings (Download Only, Windows
11 26H2, for Lenovo 25H2 as its catalog has no 26H2). Upstream ran in an empty temp folder and this
branch after it in the same folder, so that what it does with an earlier build's files shows.

| Build | Upstream | This branch, toggle off |
|---|---|---|
| Dell Latest, Latitude 7450 | 31 DUPs, 2,684 files, 6.8 min | The same DUPs but two: Intel Bluetooth YH9JW 23.160.0.9 (A49) instead of MRWGY 23.150.0.3 (A48), and the Snapdragon X12 firmware 5873G 6.1.5.43 (5825e) instead of X7KP1 1.0.22.31 (5826e), both by [the version fix](#intel-bluetooth-on-dell-pro-14-plus-version-against-date). Since that fix compares numbers only within one product, the modem is chosen by date, as upstream (a test, not run again on the machine). Every DUP downloaded again; upstream's two DUPs were left in the folder, not removed. No report. 6.9 min |
| Dell driver pack, Latitude 7450 | 7GMJT A11 (1.5 GB) | The same file; both tools keep a pack whose size matches (the tool's own cache check) |
| Lenovo Latest, ThinkPad T14 Gen 5 21ML/21MM | 27 packages, 2,069 files | The same 27 packages and files, every one downloaded again |

The two Snapdragon X12 DUPs are for different modems (5825e and 5826e) that DCU's name grouping
puts in one driver, upstream as here, so one of them is always left out. Both now keep the one
with the later date.

The merge cases are kept as tests in `Tests/DellSupportPageMerge.Tests.ps1`, the download checks
in `Tests/DellDownloadChecks.Tests.ps1`, the web page in `Tests/DellHtmlReport.Tests.ps1`, the curl
resume in `Tests/CurlResume.Tests.ps1` and the kept files in `Tests/KeptDownloads.Tests.ps1`. All five
pass in Windows PowerShell 5.1. The second start of Edge is tested in `Tests/EdgeStartRetry.Tests.ps1`,
run in PowerShell 7 so far. All but the curl test, which replaces curl with a `.cmd` file and needs
Windows, also pass in PowerShell 7 on Linux. No package has been checked against [real hardware](#known-limitations).

## Technical appendix

Open a block for the full data. The links under [Validation](#validation) lead to these headings.

### DCU comparison, Latitude 5440

<details>
<summary>Support page, DCU catalog and driver pack, 18 December 2026</summary>

Windows 11, with a DCU catalog published the same day and the model's newest driver pack in
`DriverPackCatalog` (3M32T A14, May 2026).

| Driver | Support page | DCU catalog | Driver pack |
|---|---|---|---|
| Intel Chipset Device Software | C3XRM 10.1.20579.8853 A04, Aug 2026 | **missing** | TH1TK, older release |
| Intel PPM Provisioning Package | D6RT2 A00 | **missing** | **missing** |
| Realtek High Definition Audio | J3VXM A88, Jun 2026 | TMP8R A87, Apr 2026 | J3NY1, older release (INF May 2025) |
| Dell ControlVault3 Driver and Firmware | M32RD A33, Dec 2025 | RKJWJ A32, Sep 2025 | M32RD, the same release |
| Dell Wireless 5823e LTE and GNSS | WDYFN A02 | RH9HM A00 | WDYFN, the same release |
| NVIDIA graphics | three more GPU-family variants | fewer variants | one variant, an older release (20CRH) |

The driver pack also has two drivers that neither the support page nor DCU lists for the model: an
older Intel Dynamic Tuning driver (853YK) and Intel HID Event Filter 2.2.2.1 (KVVGF), both replaced
by newer releases on the support page.

</details>

### The newest release, on eight models

<details>
<summary>Faults and driver counts before and now</summary>

On 18 December 2026 the support page list, the DCU catalog (every SystemID of each model) and the
driver pack catalog were read, and the merge was run. A check looked for three faults in each
package: a driver that the support page lists as an older version of another, a driver with a newer
release of the same file name in DCU or on the page, and the same driver twice.

| Model | SystemIDs | Faults before | Faults now | Drivers before → now |
|---|---|---|---|---|
| Latitude 5440 | 0C00, 0C01, 0D0B | 9 | 0 | 31 → 27 |
| Latitude 7440 | 0C0B, 0C0C, 0C0D | 5 | 0 | 24 → 21 |
| Latitude 7450 | 0CC1, 0CC2, 0CC3, 0CC5 | 6 | 0 | 34 → 28 |
| Latitude 3540 | 0C1C, 0C1E | 13 | 0 | 29 → 25 |
| Latitude 5550 | 0CB9, 0CBC | 13 | 0 | 44 → 35 |
| Precision 3581 | 0C07 | 10 | 0 | 35 → 29 |
| XPS 13 9340 | 0C87 | 7 | 0 | 31 → 27 |
| Dell Pro 14 Plus PB14250 | 0CDC, 0CE8, 0CF7, 0CF8, 0CF9 | 3 | 0 | 30 → 27 |

Faults before are counted for the first SystemID of each model; now every SystemID had 0. All were
older releases next to the newest: renamed drivers that DCU had in an older release, and older
releases the support page lists next to the newer one. No driver was missing before or now; the
packages are smaller because the older duplicates are gone.

</details>

### Version formats, on six models

<details>
<summary>Formats, lengths and version against date</summary>

On 22 December 2026 every two comparable releases were compared, from the DCU catalog and the
support page for the Latitude 5430, Latitude 7440, Precision 3680, XPS 13 9340 and Dell Pro 14 Plus
PB14250 (the OptiPlex 7010 has no DCU model catalog under that name).

| Question | Finding |
|---|---|
| Formats | Most drivers have four parts (`31.0.101.4032`). Three, in DCU and on the page: Intel Wi-Fi `35.23.836`, AMD Radeon Pro `23.30.2`, Intel PPM `16.0.0`, Cirrus audio `1.2.49`. One starts with a year: Realtek Wi-Fi `2024.10.145.0`. Two parts occur only on files that are not drivers (Deploy driver packs, Customer Kit Tool) |
| Same driver, two lengths | 32 pairs, for example Windows Studio Effects `1.0.41.0` → `1.0.50`, Intel Wi-Fi `36.25.3250` → `40.26.403.22335`, AMD `23.30.2` → `23.30.13.17`. The zero-padded version number and the release date agreed every time |
| Version against date | 48 pairs. In 35, Dell's revision agreed with the version number ([Bluetooth](#intel-bluetooth-on-dell-pro-14-plus-version-against-date) is one). In 5 the revision was the same. The other 8 are not one driver: DCU's grouping puts Dell Wireless 5826e (`1.0.x`) and 5934e (`0.1.0.x`) together, while the support page lists two drivers, which the merge keeps |
| Merge | Every DCU driver was linked to the page by release ID or Dell's older versions, so on these models the version number never had to decide between DCU and the page |

</details>

### Product lookup, nine models

<details>
<summary>Products found and chosen</summary>

Tested on 19 December 2026, with SystemIDs from the DCU catalog.

| DCU model | Products found by name | Chosen |
|---|---|---|
| Latitude 5440 | 1 | `latitude-14-5440-laptop` |
| Latitude 7440 | 1 | `latitude-14-7440-2-in-1-laptop` |
| Latitude 3450 | 2 | `latitude-14-3450-laptop` (the other shares no BIOS and no download) |
| OptiPlex SFF 7020 | 0 by name, 10 by family and number | `optiplex-7020-small-ff` |
| OptiPlex Tower 7020 | 1 | `optiplex-7020t-desktop` |
| OptiPlex Micro 7020 | 1 | `optiplex-7020-micro` |
| Dell Pro 14 Plus PB14250 | 1 | `dell-pro-pb14250-2-in-1-laptop` |
| Dell Pro 14 Plus PB14255 | 1 | `dell-pro-pb14255-2-in-1-laptop` |
| Precision 3680 Tower | 2 | `precision-t3680-workstation` (70 shared downloads against 68) |

</details>

### A full build, Latitude 5440

<details>
<summary>Builds of 18 and 21 December 2026</summary>

Windows Server 2025 VM, signed in, SystemID 0C00, Windows 11, *WIM Package Only*, 18 December:

| Item | Result |
|---|---|
| Support page | 75 downloads listed, 29 candidates (`DRVR` and `UTIL`) |
| Report | 17 *Same release*, 5 *Support page newer*, 5 *Only on support page - added*, 2 *Older release on support page - left out*, 2 *Only in driver pack - not in package* |
| Download | 27 of 27 components; every support page file matched its SHA256 |
| Package | 333 INF files, 3,816 files, 6.7 GB WIM. The first version of this branch, matching on file names only, gave 31 components and 7.9 GB, the extra four being older releases of drivers already in it |
| Driver pack | 3M32T, A14, May 2026: 22 drivers. Every one it shares with the package is an older or the same release in the pack |
| Time | 44 minutes to finished WIM, about four of them for the driver pack |
| Warnings | Only `LongPathsEnabled` being off |

The two *Only in driver pack* rows are older releases of drivers in the package that Dell does not
link: `chipset\853YK` (`dtt_ext.inf`, an older Intel Dynamic Tuning) and `input\KVVGF`
(`HidEventFilter.inf` 2.2.2.1; the package has Intel HID Event Filter 2.2.2.18).

The build was run again on 21 December, after the merge with 10.5.9 and the integrity checks
(headless, 45 minutes). Edge passed its check (signed by *Microsoft Corporation*). The driver pack
was signed by *Dell Technologies Inc.* and run only after its check. A headless build has no catalog
loaded, so the catalog was downloaded, with curl through the tool's downloader, as was the pack.
Every DUP had a hash, so none needed the signature fallback. Same package: 27 components, 6.7 GB
WIM.

</details>

### File that is not a Dell Update Package, Latitude 5430

<details>
<summary>Build before and after the check, 22 December 2026</summary>

SystemIDs 0B04 and 0B05. The [Customer Kit Tool](#customer-kit-tool-files-that-are-not-dell-update-packages)
matched its SHA256 but could not be extracted: the build stopped as incomplete, and the existing
package was kept.

With the check, the same build (headless, Windows Server 2025 VM) left the file out as *Not a Dell
Update Package - left out*, staged 24 of 24 components (265 INF files) and gave a 1.73 GB WIM,
version 22122026, in 14 minutes.

</details>

### Drivers only in the driver pack, Latitude 5430

<details>
<summary>Hardware ID comparison of five drivers, 22 December 2026</summary>

The report listed five drivers in the driver pack (RRD1V, A13) that neither source links to: D4RPV
(Intel Management Engine), 78FNP (Intel HID Event Filter), 904JJ (Intel Ethernet), 98DKH
(ControlVault and NFC) and 051CR (Intel graphics). The pack was downloaded (MD5 and Dell's signature
checked), and every INF in those five was compared with the package by hardware ID.

| Pack driver | Result |
|---|---|
| 78FNP `HidEventFilter.inf` 2.2.2.9 | All 12 hardware IDs in the package's 2.2.2.18 (92FH5) |
| 904JJ `e1d.inf` 12.19.2.56, `e1dn.inf` 20.0.1.46 | All 144 in the package's 12.19.2.69 and 20.0.3.35 (140X5) |
| 98DKH `cvusbdrv.inf` 5.14.14.6, `bcmnfcusb.inf` 5.14.1.1 | All 19 in the package's 5.15.19.20 and 5.15.15.3 (M32RD) |
| D4RPV, Intel ME 2433/2435 | Every INF is in the package in a newer release (M6WYJ, 2603/2613). Not covered: one PCI ID (`DEV_D270`) that the newer `heci.inf` no longer lists, and software components (`SWC\…`) of the older release, among them `DAL.inf` |
| 051CR, Intel graphics 31.0.101.4953 | Every INF that has a newer release is in the package (T4V0G, 32.0.101.7092). Not covered: PCI IDs `DEV_4F90`–`4F92` and `DEV_4FA0`–`4FA4` and display audio `DEV_2819`, which the newer release no longer lists |

So all five are older releases of drivers the package has. The dropped hardware IDs are, as far as
known, not in a Latitude 5430, but that is not confirmed on a real machine.

The report now makes this comparison in every build. In the same build with it (13 minutes), it said
the same for all five: 78FNP, 904JJ and 98DKH have every hardware ID covered, D4RPV lacks 5 of 182
and 051CR 20 of 289, all IDs the newer releases dropped. The report is 50 KB, and the hardware ID
report has 39,281 rows, 620 of them driver pack IDs that no INF in the package lists.

</details>

### Configuration Manager, Latitude 5430

<details>
<summary>Two lab builds, 22 December 2026</summary>

**First lab:** a *Drivers Pilot* package, from a workstation that is not the site server. The first
build after the [Customer Kit Tool](#customer-kit-tool-files-that-are-not-dell-update-packages) fix
was skipped as unchanged: the incomplete build before it had fingerprinted the same 24 components
(see [How it works](#how-it-works)). With *Force Rebuild of Current Version*:

- 24 of 24 components were downloaded and staged their drivers (265 INF files), in 13 minutes.
- The WIM was 1.79 GB.
- The package was created, moved to *Driver Packages\Dell* and distributed.
- Both reports gave the same result for the five driver pack drivers as in the VM.

**Second lab,** the same evening: a *Drivers* package from a dedicated Windows 11 workstation with
the Configuration Manager console, build type *Configuration Manager* and the support page on. It
was created and distributed in 16 minutes. The two
[report screenshots](#understanding-the-report) are from that build.

</details>

### BIOS catalog against the support page

<details>
<summary>Eight models, 19 December 2026</summary>

A BIOS build of the [eight models above](#the-newest-release-on-eight-models) compared the tool's
BIOS catalog with the BIOS on each support page. The catalog had the same version for all eight,
including Dell Pro 14 Plus BIOS 2.20.1, released by Dell two days earlier, and every file
downloaded from `downloads.dell.com` and matched its hash.

</details>

### Configuration Manager and report, Dell Pro 14 Plus PB14250

<details>
<summary>Build and report check, 23 December 2026</summary>

SystemIDs 0CDC, 0CE8, 0CF7, 0CF8 and 0CF9, Windows 11 26H2, in a Windows Server 2025 VM with the
Configuration Manager console. The build made a *Drivers* package with 27 drivers in 52 minutes
and distributed it. The report had the driver pack CP3D4 A09 (24 drivers) and 27 drivers: 20 the
same release in DCU and on the support page, 4 newer on the support page and 3 only there. The
hardware ID report had 39,615 rows.

The check of the report found the [renamed graphics pair](#how-the-newest-release-is-chosen):
6F6N1 *Intel Graphics/UHD/Iris Xe/Arc...* 32.0.101.8724, only on the support page, and G3KPN *Intel
Graphics Driver* 32.0.101.9150, with the same INF files and nothing else in common. 21 of 6F6N1's
743 hardware IDs are not in G3KPN: other makers' subsystems, other Dell models and four software
components, none of them a Pro 14 Plus. That led to the rule for the same INF files; the report
run again after it (48 minutes, *Download Only*) had 6F6N1 as `No`, matched by `INF files`, with
G3KPN included.

The model is named *Pro 14 Plus PB14250* in the tool's model list. With *Dell* in front, the tool
matched the model only by baseboard and named the package *Drivers - Dell Dell Pro 14 Plus
PB14250*, as upstream adds the maker to the name.

</details>

### Reports, Pro Micro Plus QBM1250 and Precision 7680

<details>
<summary>Two models not tried before, 23 December 2026</summary>

Windows 11 26H2, *Download Only*, in a Windows Server 2025 VM. Both CSV files of each model were
checked for rows that look wrong: the matching and the choice of the newest release, two
components for the same device, driver pack hardware IDs the package does not cover, dates that
are not `yyyy-MM-dd`, and empty columns that should have a value. Every date was `yyyy-MM-dd`, and
no `Included` row lacked an ID, version, date or file.

**Pro Micro Plus QBM1250** (SystemIDs 0D03, 0E72, 0D05, 0E73, 0D1A): 27 rows, 136,005 hardware ID
rows, 31 minutes.

| Finding | Now |
|---|---|
| *Dell Watchdog Timer Driver* KDC02 was `Included` `Yes`, but its DUP holds an installer and no INF, so the build left it out. The driver pack's KDC02 has `WDTKernel.inf` | `From the driver pack - the DUP holds no driver` |
| Realtek PCIe 5 GBE 31M22 (2025) next to Realtek PCIe Ethernet YYM44 (2026): 7 of 9 INF files and all 12,076 IDs in YYM44 | `Covered by a newer release - left out` |
| MediaTek Wi-Fi JVK5J next to DH8W8, both `mtkwl6ex.inf`: 6 of JVK5J's 8 IDs are not in DH8W8, all MT7920 cards of other makers | Left out: none of the 6 is in the driver pack |
| Intel graphics 0FFPJ 32.0.101.8724 next to G3KPN 32.0.101.9150: 170 of 0FFPJ's 659 IDs are not in G3KPN (Intel Arc `DEV_5690`–`5692` and others) | Kept: 22 of them are in the driver pack, `DEV_7D60` and `DEV_B640` with Dell's SUBSYS among them |
| Intel Bluetooth T33YW lacks `ibtpci.inf`, which the driver pack's C9M9C has | C9M9C is linked to T33YW as an older release, so it counts as replaced |
| 177 driver pack IDs not in the package, most of them graphics `DEV_7D60` with other Dell SUBSYS | Not counted: devices of other Dell models |
| For 11 drivers Dell names a successor that is not on the model's page (M6WYJ → XWJMM) | Noted, not taken |

Where DCU and the support page rate the same release (7 drivers), DCU's *Urgent* was always the
support page's *Critical*.

**Precision 7680** (SystemID 0C41): 29 rows, 33,502 hardware ID rows.

| Finding | Now |
|---|---|
| NVIDIA: three releases on the support page, 0WMKR 32.0.15.9734, FHX9P 31.0.15.3808 and R56J1 31.0.15.2892 | The two older left out for the same INF files |
| Intel graphics CYDTT 7084 next to T4V0G 7092 | CYDTT left out |
| The hardware ID report gave `Inf_Date` as `MM/dd/yyyy`, as in the INF's `DriverVer`, and had 274 extra copies of rows (an ID that an INF lists in several sections, most of them in Intel ME G896W) | `yyyy-MM-dd`, and one row each |
| 151 driver pack IDs not in the package: NVIDIA HV7FV (74 IDs of other Dell models), and older chipset, Bluetooth, Wi-Fi and Intel ME releases | NVIDIA not counted. The six older releases are [replaced](#the-driver-pack-no-driver-disappears), and the IDs they have and the newer lack are noted on the newer rows |

The ratings were *Critical*, *Recommended* and *Optional* (Dell USB Smartcard Keyboard) on the
support page, and *Urgent* in DCU.

The report took 34 minutes the first time. Run again with the [kept files](#downloads), on a VM
with 6 processors and 16 GB and without the tool's Defender scan of the DUPs (turned off for these
lab reports, as nothing from them is used), it took 21 minutes.

</details>

### Report, OptiPlex 7080

<details>
<summary>An older desktop with add-in cards, 23 December 2026</summary>

SystemIDs 09A4 and 09A5, Windows 11 26H2, *Download Only*: 32 rows and 27,493 hardware ID rows in
43 minutes (the 2.7 GB driver pack came at about 1.4 MB/s). Every date was `yyyy-MM-dd`, and the
hardware ID report had no duplicate rows.

| Finding | Now |
|---|---|
| Intel Ethernet: Dell lists DCU's 1CC81 (Intel PROSet 23.5.2.1, 2019) as an older version of VP20T, so 1CC81 was left out. Its file name also matched the support page's 140X5 (20.0.3.35, 2026), and the higher number made 1CC81 the newer of that pair, so 140X5 was left out too. The row said `Included` `Yes` for 1CC81, which the package did not have | A DCU release that a newer one replaces no longer keeps a page release out: 140X5 is *Only on support page - added* |
| The driver pack check added XX4J1 (`E1D68x64.inf`, the onboard I219, `DEV_0D4C` and others) and X0VX3 (`ixt68x64.inf` and others, add-in cards), as the package had no driver for their IDs | Run again with 140X5 in the package: XX4J1 is *Only in driver pack - not in package*, all 334 of its IDs covered by 140X5 and VP20T. X0VX3 is still added, for 16 IDs of Intel X540 add-in cards (`DEV_1528`) |
| *Dell Watchdog Timer Driver*: the DCU and support page release KDC02 2.0.0.1 is an installer with no driver, and the older RWM04 1.2.1.0 is listed next to it | The driver pack's RWM04 1.2.1.0 is packaged |
| AMD Radeon R5 430 (KWT1N) and R550/R540 (7GYJN) next to Radeon 550/540/RX 640 R3CCG | Left out: the IDs only they have are not in the driver pack |
| Two NVIDIA releases share `nvdd.inf`, with 1 and 74 IDs the other lacks | Both kept, as hardware variants |
| Intel RST: the support page's 17.9.6.1019 has an earlier date than DCU's 17.9.1.1009 | The version number decided, and the report says so |

</details>

### Report, Pro Max 16 Plus MB16250

<details>
<summary>A mobile workstation with Intel and NVIDIA graphics, 23 December 2026</summary>

SystemIDs 0D12 and 0E86, Windows 11 26H2, *Download Only*: 32 rows and 25,522 hardware ID rows in
31 minutes. Every date was `yyyy-MM-dd`. Rows with the same ID, release and INF name are not
duplicates: they are the same release in the driver pack and in the package (Cirrus Logic audio
76V3X is in both), or two INF files of the same name in different folders (Qualcomm `qcude.inf`
0.2.0.7 and 0.2.0.8 in R43C8).

| Finding | Now |
|---|---|
| Three Intel graphics releases in the package: 4NMCR 32.0.101.9150 (DCU and support page), and from the support page V7WC4 32.0.101.8724 and XR7M4 32.0.101.8132. All have `iigd_dch.inf` and `iigd_ext.inf`. XR7M4 has 14 IDs 4NMCR lacks and V7WC4 3, among them `PCI\VEN_8086&DEV_B640` and `DEV_7D60`, which are in the driver pack | Both kept, by the rule that an older release stays when it has a driver pack ID the newer lacks |
| 4NMCR has no `DEV_B640` at all. The driver pack's T43TD 32.0.101.8860 has `DEV_B640&SUBSYS_0D121028` and `SUBSYS_0E861028`, the model's own. In the package, `SUBSYS_0D121028` is only in XR7M4 8132 and the generic `DEV_B640` in V7WC4 and XR7M4 | A device with `DEV_B640` gets 8132 or 8724, older than the driver pack's 8860. Not changed: the driver pack check counts an ID as covered when any package driver has it, whatever its version |
| 186 rows of T43TD are `Included` `No` in the hardware ID report (94 IDs, `DEV_7D60` with other Dell SUBSYS), while the graphics row notes 1 ID the package lacks | As described: the hardware ID report compares exact IDs, the row counts an ID covered by its general form (all 94 have `PCI\VEN_8086&DEV_7D60` in the package) |
| Intel PCIe Ethernet YNHT8 and the dock's N48DT, both 2.1.5.15 A06 of 2026-12-15 with the same INF files | YNHT8 left out. The note says N48DT is newer, though the two are the same version (`Match_Newest` *None*) |
| Chipset: the support page's C3XRM replaces the driver pack's TH1TK, which has 55 IDs C3XRM lacks (Lakefield and Panther Lake) | Not added: none has the model's SystemID |
| NVIDIA RTX PRO Blackwell 29HTK 32.0.15.8197 next to 0WMKR 32.0.15.9734, the same INF files and all 274 IDs | 29HTK left out |
| For 15 drivers Dell names a successor that is not on the model's page | Noted, not taken |

</details>

### Reports, the night of 23–24 December

<details>
<summary>Seventeen models not tried before and four run again, 23–24 December 2026</summary>

Windows 11 26H2, *Download Only*, one model at a time in the lab's job queue, in a Windows Server
2025 VM. Both CSV files of each model were checked as for the [QBM1250 and Precision
7680](#reports-pro-micro-plus-qbm1250-and-precision-7680), and two more checks were added: the
hardware IDs with the model's own SystemID in `SUBSYS` that the driver pack has (each one must be
covered by the package, by the newest release), and the drivers added from the driver pack that
share INF files with a release in the package. Every report in the table ended with code 0, every date was
`yyyy-MM-dd`, no row was a duplicate, and no `Included` row lacked an ID, version, date or file.
No ID with the model's own SystemID was left without a driver.

| Model | SystemIDs | Minutes | Rows | Hardware ID rows | Driver pack drivers added |
|---|---|---|---|---|---|
| Latitude 7430 | 0B0B, 0B0C | 11 | 28 | 37,522 | D4RPV (Intel ME), 35FHC (DisplayLink) |
| Latitude 5450 | 0CB2, 0CB4 | 40 | 37 | 35,180 | – |
| OptiPlex 7000 | 0AC1, 0AC2 | 16 | 31 | 29,279 | WR6M5 (Intel ME) |
| Latitude 7350 | 0CBD, 0CBE, 0CBF, 0CC0 | 26 | 32 | 33,803 | – |
| Latitude 5440 | 0C00, 0C01, 0D0B | 20 | 32 | 35,538 | – |
| Precision 7560 | 0A69 | 16 | 32 | 32,697 | 3XG3X (Intel ME) |
| Latitude 7340 | 0C08, 0C09, 0C0A | 15 | 27 | 32,886 | M9F9W (Intel ME) |
| Latitude 7330 | 0B09, 0B0A | 6 | 27 | 29,118 | D4RPV (Intel ME), 051CR (Intel graphics) |
| Precision 7670 | 0B2A | 13 | 32 | 32,064 | D4RPV (Intel ME) |
| Latitude 5430, again | 0B04, 0B05 | 6 | 34 | 39,925 | D4RPV (Intel ME), 051CR (Intel graphics) |
| Dell Pro 14 Plus PB14250, again | 0CDC, 0CE8, 0CF7, 0CF8, 0CF9 | 17 | 29 | 47,384 | W8X2C (Intel graphics) |
| Pro Micro Plus QBM1250, again | 0D03, 0E72, 0D05, 0E73, 0D1A | 12 | 27 | 87,701 | – |
| Precision 7680, again | 0C41 | 13 | 29 | 33,228 | – |
| Dell Pro 14 Plus PB14255 (AMD) | 0D5C, 0D5D, 0D5E, 0D5F, 0D60, 0D68, 0D69, 0D6A | 17 | 17 | 52,855 | – |
| OptiPlex Micro 7020 | 0C79, 0C7A, 0C7B, 0C7C | 13 | 24 | 67,719 | – |
| Latitude 3540 | 0C1C, 0C1E | 36 | 32 | 65,166 | – |
| Latitude 7450 | 0CC1, 0CC2, 0CC3, 0CC5 | 23 | 29 | 27,894 | – |
| Precision 5690 | 0CC8 | 29 | 30 | 30,691 | T43TD (Intel graphics) |
| Dell Pro 16 Plus PB16250 | 0CDD, 0CF5, 0CF6 | 28 | 36 | 53,844 | W8X2C (Intel graphics) |
| Latitude 5550 | 0CB9, 0CBC | 58 | 38 | 49,441 | – |
| Dell Pro Max 16 MC16250 | 0CF1 | 26 | 35 | 35,383 | T43TD (Intel graphics), 3F7YR (Intel chipset) |

The Latitude 5430 again got D4RPV and 051CR from the driver pack. On the QBM1250 the rules added after
its first report now leave out Realtek 31M22 and MediaTek JVK5J, and its hardware ID report is smaller
(87,701 rows, 136,005 before), as an ID that an INF lists in several sections is written once.

| Finding | Now |
|---|---|
| **An older Intel ME is added next to the newer**, on seven models: D4RPV 2435 (Latitude 7430, 7330, 5430, Precision 7670), WR6M5 2412 (OptiPlex 7000), 3XG3X 2345 (Precision 7560) and M9F9W 2514 (Latitude 7340), next to M6WYJ 2613. They share 8 INF files with M6WYJ and have 2 to 5 IDs M6WYJ lacks: `PCI\VEN_8086&DEV_D270`, which the newer `heci.inf` no longer lists, and software components (`SWC\…`) of iCLS and DAL. 170 to 177 of their 172 to 182 IDs are in M6WYJ | Not changed: the pack driver is not linked to M6WYJ by name, so the [replaced rule](#the-driver-pack-no-driver-disappears) does not apply. Two Intel ME releases are packaged, and Windows picks the newer for the shared IDs |
| **An older Intel graphics driver is added**: 051CR 31.0.101.4953 (2023) on the Latitude 7330 and 5430, next to T4V0G 32.0.101.7092, for 20 IDs (display audio `HDAUDIO\…DEV_2819` and older PCI IDs). 6 INF files are shared, 269 of 289 IDs in T4V0G | As for Intel ME |
| **Dell Pro 14 Plus: W8X2C added** (driver pack, Intel graphics 32.0.101.8860) next to G3KPN, as the package has no driver for 8 IDs, among them `DEV_B640&SUBSYS_0CE81028`, the model's own. 4,533 of its 4,642 IDs are in G3KPN. The same on the Dell Pro 16 Plus PB16250 (W8X2C), the Precision 5690 and the Pro Max 16 MC16250 (T43TD 8860), where the support page's 8724 release was left out for the same INF files as a newer one | Right: no release in the package has `DEV_B640` |
| **A graphics device gets an older driver than the driver pack's**, on four models: on the QBM1250 `DEV_B640&SUBSYS_0D031028` and `SUBSYS_0D051028` are in the package only in the support page's 0FFPJ 32.0.101.8724, while the driver pack's W8X2C has 8860; on the [MB16250](#report-pro-max-16-plus-mb16250) only XR7M4 8132 has `DEV_B640`, against T43TD 8860; on the Latitude 7450 `DEV_7D60&SUBSYS_0CC11028` to `0CC31028` get 6F6N1 8724 against T43TD 8860, and on the Latitude 5550 `DEV_7D60&SUBSYS_0CB91028` gets DRGDD 8724 against W8X2C 8860 | Not changed. The support page's older release stays because it has a driver pack ID the newer release lacks, and then that ID counts as covered, whatever the version. Where the support page's release was left out, the newer pack driver comes in (PB14250, PB16250, Precision 5690, MC16250) |
| **DisplayLink: same IDs, different outcome.** The driver pack's DisplayLink 11.x has 413 IDs that DMD55 12.2 lacks (old USB 2 docks). On the Latitude 5440 the pack's M5JVX is linked to the DMD55 row and counts as replaced; on the Latitude 7430 the pack's 35FHC, named *docks: dlcdcncm.inf…*, is linked to nothing and is added, with a warning that 17 IDs are more specific | Not changed. Which happens depends on Dell's name in the driver pack. The same with the driver pack's Intel chipset 3F7YR 10.1.57.6: linked to 32HG9 on the Latitude 3540 and replaced, linked to nothing on the Pro Max 16 MC16250 and added, for one generic ID (`DEV_E35D`) |
| Two Intel graphics releases in the package on the Latitude 5450 and 7350 (G3KPN 9150 with 6F6N1 or DRGDD 8724) and the Precision 7560 (T4V0G 7092 with R48XH 6647) | Kept, by the rule that an older release stays when it has a driver pack ID the newer lacks. On the 7350 the rule for covered releases left out two more (8DKDH, F409X) |
| Dell Pro 14 Plus PB14255 (AMD): two Realtek Ethernet releases in the package, DCU and support page both listing them: 83PVJ *PCIe GBE Family Controller* 1168.28 (2025) and XGGCD *PCIe Ethernet Controller* 1168.31 (2026), the same INF files. 83PVJ has 3 IDs XGGCD lacks (`DEV_8127` and another maker's SUBSYS), all in the driver pack | Both kept, by the rule for driver pack IDs; for the model's own IDs Windows picks XGGCD. The AMD Radeon F94JX was left out as covered by 76XGG, and the driver pack's 6TGCM counts as replaced (12 IDs of other Dell models) |
| Intel SST audio: the driver pack lists IDs such as `INTELAUDIO\CTLR_DEV_A0C8&LINKTYPE_02&DEVTYPE_00&VEN_8086&DEV_AE20`, which are not exactly in the package (Latitude 7430: 57, 5450: 8, Precision 7560: 6). The package's newer IntcDMic and IntcSST have the general form without `&DEV_AE20` | Covered, as Windows matches the general form. The hardware ID report says `No` for them, as the tool shortens only `SUBSYS` and `REV` |
| OptiPlex 7000, Dell Watchdog Timer: the support page's RWM04 1.2.1.0 row says *Older release on support page - left out* and names KDC02 and D08XF as the package's newer releases, but KDC02 holds no driver and the package has the driver pack's RWM04 | The package is right, the row's note is not. On the OptiPlex Micro 7020 the driver pack's KDC02 is packaged, and the older T81N5 row also names D08XF, which the package does not have |
| Latitude 5450, modem: the Dell Wireless 5825e row names three driver pack modems (5873G, 7WYTC, T5GHW), two of which are also on the 5826e and 5932e rows, so its pack ID count is 120 against 48 | The package is right, the count is not |
| Dell Pro 16 Plus PB16250, Intel NPU: DCU lists F7XT7 32.0.100.5540 and 8PF4J 4512, and Dell names F7XT7 an older version of 8PF4J. The support page's W4VD6 32.0.100.4841 is packaged | Probably an older driver than DCU's F7XT7, by the version number. Dell's list of older versions decided, not the version |
| Precision 7560, Intel RST: DCU's 88DXV and the support page's 8KYW6 have DUP version numbers that seem to put the older release first | The INF version (18.37.6.1010 against 18.37.0.1002) decides, and it is right |

</details>

### Dry run of the pack rules, 23 models

In the morning of 24 December, before the first per-ID rules (commit ea84538), four candidate rules were run against the night's reports of 23
models (the main and hardware ID CSV of each, and the `ComponentIDs` of every INF on disk). The
question was which rule gives every device of the model its newest driver without bringing in old
pack drivers or naming exceptions per hardware ID.

| Rule | Result on the 23 models |
|---|---|
| The newest INF for every hardware ID, whichever model it belongs to | Worse: 3 to 11 old pack drivers more per model, such as the chipset TH1TK and 1XR6H for Lakefield IDs, old Wi-Fi drivers and DisplayLink M5JVX. |
| The newest INF by INF file name | Worse: 45 more old drivers, as Intel renames its platform INF files between releases. The old Intel ME D4RPV stays anyway. |
| **The newest for IDs with the model's own SUBSYS** | **Better:** adds only T43TD or W8X2C, on the Latitude 7450 and 5550, the MB16250 and the QBM1250, where the package had an older graphics driver for the model's own device. Nothing changes on the other 19. |
| **No pack driver for software components alone** | **Better:** WR6M5 on the OptiPlex 7000 and 3XG3X on the Precision 7560 are no longer added. |

Extension INFs first looked like a reason to add pack drivers (Intel PMT FW278 `intcpmt.inf`
against DCD9F `PMTProvider_ext.inf`). They were false hits, and they are why extension INFs are left
out of the comparison with drivers. Since 25 December an extension INF is compared with the package's
extension INF of the same file name only. Run on the CSV files of the same 23 models, that changes no package.

The fourth dry run (24 December, evening) is the rule of [step 3 to 5](#the-driver-pack-no-driver-disappears):
the newest driver for IDs with the model's own SUBSYS, a pack driver for hardware no release of the
package has unless a newer INF of the same name dropped it, no software components, and releases out
that Windows would never pick. Tom accepted the extra drivers it brings in. On the 23 models:

| | Result |
|---|---|
| New pack drivers | 34, among them T43TD and W8X2C for the graphics of the QBM1250, MB16250, Latitude 7450 and 5550; the rest are hardware the package has no driver for, such as Lakefield (TH1TK, 1XR6H), Intel Bluetooth UART `ibtuart.inf` (WTP49, YH9JW, KD8VG), DisplayLink M5JVX, Realtek card readers and older Wi-Fi |
| Pack drivers no longer added | 8: the old Intel ME D4RPV, M9F9W, WR6M5 and 3XG3X on seven models (its `PCI\VEN_8086&DEV_D270` is dropped by the newer `heci.inf` of M6WYJ), and the chipset 3F7YR on the Pro Max 16 MC16250 |
| Releases out | The dry run had no INF classes and put 16 out. 14 of them were Intel PMT FW278 (10 models) and Intel Dynamic Tuning WPR81 (4), which lose only to newer extension INFs, and one the GT 730's 5XFKM. The tool keeps those (step 5). The same code run on the CSV files with extension INFs marked by name (`*_ext.inf`) puts out only G9GT7 on the OptiPlex 7000 |

The code gives the same pack drivers as the dry run on all 23 models, which was checked by running
`Add-DATDellDriverPackCoverage` on the CSV files.

### Reports with the rule per hardware ID, 24–25 December

The night after the rule (921c517) was written, DAT01 wrote the reports again (`-Rapport`, Download Only). Every
run has exit code 0, every date is `yyyy-MM-dd`, no device of the model (its own `SUBSYS`) is without a driver, and
no own device gets an older driver than the driver pack's.

**The 23 models of the dry run.** 14 have a report with 921c517: Latitude 3540, 7330, 7340, 7350, 7430, 7450 and
5440, 5450, Precision 7560, 7670 and 7680, OptiPlex 7000 and Micro 7020, and Pro 14 Plus PB14255. On all 14 the
drivers taken from the driver pack are exactly the dry run's, and the only release that goes is the Intel I225
G9GT7 on the OptiPlex 7000 (PV0P0 has its IDs in a newer `e2f.inf`). Intel PMT FW278, which the dry run put out on
the Latitude 5450, 7350 and 7450, stays, as only an extension INF beat it. The other nine (Latitude 5430 and 5550,
Pro Max 16 Plus MB16250, Pro Micro Plus QBM1250, OptiPlex 7080, Pro 16 Plus PB16250, Precision 5690, Pro Max 16
MC16250, Pro 14 Plus PB14250) were checked only by running the code on their CSV files, which gives the dry run's
drivers. Twice Edge did not open the support page within 30 seconds (Latitude 7350 at 22:47 and 5550 at 04:47, right
after another run), and the report stopped with code 1; 7350 went through on the next try. Since then Edge
[is started once more](#when-the-support-page-cannot-be-read) before the model fails.

**Six models the rule was not built on:**

| Model | SystemID | Code | Drivers packaged | From the driver pack | Findings |
|---|---|---|---|---|---|
| Pro Tower QCT1255 (AMD, NVIDIA, desktop, 2025) | 0D56, 0E6B | 0 | 11 | – | None |
| OptiPlex 5090 (2021) | 0A54, 0A55 | 0 | 23 | DTPC3, RVRV0, TD5RJ, V7D59, VTN7J, and RWM04 for the Watchdog DUP | None. Extra drivers of the kinds the rule accepts: Intel graphics children (`VIDEO\INTC_CTA`), AMD `ROOT\AMDLOG`, an older Wi-Fi (`Netwtw04.INF`), chipset, Realtek card reader |
| XPS 14 9440 (NVIDIA) | 0C6B | 0 | 28 | P6T89 (Intel graphics 8991 for `DEV_7D60` with the model's SUBSYS, which 4NMCR 9150 lacks) | One own device gets an older extension INF: Cirrus `CsGMMuteExt.inf` 1.0.0.22 (KYG9X) against the pack's 1.0.8.0 (09R04), `SNDW\…&SUBSYS_0C6B1028`. By the INF dates 1.0.8.0 (2024-01-16) is the older one, as Windows ranks it, so the report of 25 December with the rule for extension INFs keeps KYG9X alone ([limitations](#known-limitations)). Four Intel graphics releases are packaged; Windows picks 9150 |
| Pro 13 Premium PA13250 (2025) | 0CE3 | 0 | 24 | – | None |
| Pro 16 Plus PB16255 (AMD) | 0D4D, 0D4E, 0D4F, 0D65 | 0 | 17 | 4GJF8 (AMD NPU, Dell's `SUBSYS_0X0E65…`, as on the PB14255) | None |
| Precision 3591 (NVIDIA RTX Ada) | 0CBB | 0 | 33 | W8X2C (Intel graphics for `DEV_7D60` with the model's SUBSYS, newer than the package's) | None |

## Changes for merging

The change is kept small and in separate blocks, so that upstream changes merge easily:

| File | Change |
|---|---|
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psm1` | A new region before `Invoke-DATDellLatestDriverPackage` (the Edge session, the support page list, the driver pack for the report, the comparison of releases, the merge, the hardware IDs of INF files and the report), one block in `Invoke-DATDellLatestDriverPackage` after the DCU selection, one after the extraction that takes out older components a newer one covers, adds drivers from the driver pack and adds the hardware IDs to the report, one line that keeps DCU's `vendorVersion`, the choice of the newest DUP in `Select-DATDellLatestComponent` (the version number before the date), the skip of an unchanged driver set, which now also needs the last build to be complete, and in `Invoke-DATDellLatestComponent` the checks that a DUP is an `.exe` (with the toggle on) and, with no hash to check against, signed by Dell |
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psm1`, outside the support page | `Invoke-DATCurlResume` and one call before the HttpClient fallback in the downloader, and in `Invoke-DATConcurrentDriverDownload` the files an earlier build left, kept only in a Dell build with the toggle on (see [Downloads](#downloads)). The first is a general fix and can be taken out if upstream fixes it another way |
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psd1` | Five exported functions, for testing |
| `UI/MainWindow.xaml` | The toggle, as its own block after Update Cadence |
| `UI/MainApplication.ps1` | Its own block after the Update Cadence handler. It adds a second handler to the build type combo and leaves the existing handlers untouched |
| `Tests/DellSupportPageMerge.Tests.ps1` | New: tests for the merge with cases from real Dell data (renames, an older release next to the newer one, changed numbering, DCU newer, a file that is not a Dell Update Package, the driver pack, hardware IDs from an INF and in the report, which product is the model), the version comparison with the formats of five models, DCU's selection, the unchanged check after an incomplete build, and the report's columns: the same names and order on every row. Plain PowerShell, no Pester: `powershell -NoProfile -File .\Tests\DellSupportPageMerge.Tests.ps1` |
| `Tests/DellDownloadChecks.Tests.ps1` | New: tests for the checks on Dell downloads (the driver pack through the tool's downloader, its MD5 and Dell's signature before it is run, a DUP without a hash only when Dell signed it, never a file that is not an `.exe`). Offline, and it starts no program: `powershell -NoProfile -File .\Tests\DellDownloadChecks.Tests.ps1` |
| `Tests/DellHtmlReport.Tests.ps1` | New: the web page's colors, filter and counts (DCU, the support page and the driver pack sum to the package), every text encoded, nothing fetched, and written only with the toggle on. Offline |
| `Tests/CurlResume.Tests.ps1` | New: a stopped curl download is resumed with `--continue-at -`, and HttpClient is used only when that fails. curl is replaced by a `.cmd` file, so it runs offline (Windows only) |
| `Tests/KeptDownloads.Tests.ps1` | New: with the toggle on, a file an earlier build left is kept when its size matches, and downloaded again when it does not. With it off, and for Lenovo, every file is downloaded again and nothing is removed. Offline |
| `Tests/EdgeStartRetry.Tests.ps1` | New: an Edge that does not answer in time is stopped and started once more with a new port and profile, and the user's own Edge is left alone. Offline |
