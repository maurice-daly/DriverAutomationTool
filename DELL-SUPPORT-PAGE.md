# Dell drivers from Dell's support page

Branch: [`dell-support-page-drivers`](https://github.com/GeneralTgul/DriverAutomationTool/tree/dell-support-page-drivers)

**Contents**

- [Overview](#overview)
- [Getting started](#getting-started)
- [Understanding the report](#understanding-the-report)
- [Known limitations](#known-limitations)
- [How it works](#how-it-works)
  - [Which product is the model](#which-product-is-the-model)
  - [Customer Kit Tool: files that are not Dell Update Packages](#customer-kit-tool-files-that-are-not-dell-update-packages)
  - [How the newest release is chosen](#how-the-newest-release-is-chosen)
  - [Intel Bluetooth on Dell Pro 14 Plus: version against date](#intel-bluetooth-on-dell-pro-14-plus-version-against-date)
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
driver failure in the tool.

## Understanding the report

Every build writes a CSV, named in the build log, with one row per driver:

`C:\ProgramData\Driver Automation Tool\Logs\DellDriverSources\<model>_<OS>_<time>.csv`

The first row is the driver pack itself (release ID, version and date).

| Column | Content |
|---|---|
| `Category`, `Driver` | The driver |
| `Included` | `Yes` or `No`: whether the package has this driver (a `No` row says why). Empty on the driver pack's own row |
| `Included_Id`, `Included_Version`, `Included_ReleaseDate` | The release the package got. On an *Older release on support page* or *Same INF files* row, the newer release it got instead; on an *Only in driver pack* row, the components that cover its hardware IDs |
| `Included_Source` | Where that release comes from: `DCU`, `Support page`, or `DCU and support page` for the same release |
| `Included_File` | Its file |
| `Result` | `Same release`, `Support page newer`, `DCU newer - DCU kept`, `Only on support page - added`, `Only in DCU - kept`, `Older release on support page - left out`, `Same INF files as a newer release - left out`, `Not a Dell Update Package - left out`, or `Only in driver pack - not in package` |
| `Match_Driver` | How two releases were found to be one driver: `Release ID` (Dell's ID of one release of a file, such as `G3KPN`: the same ID is the same file), `Dell's older versions` (Dell lists the one as an older version of the other), `File name` (the same name without ID and version), `INF files` (the same set of INF files) or `Hardware ID` (a package component installs on the devices of a driver only in the driver pack) |
| `Match_Newest` | What decided which of them is newest: `Same release` (the same release ID, nothing to compare), `Dell's older versions`, `Version` (the vendor's version number), `Date` (the release date, when a version number is missing or the same), `Revision` (Dell's `A08`, last) or `None` |
| `DCU_Id`, `DCU_Version`, `DCU_ReleaseDate`, `DCU_Type` | What the DCU catalog had |
| `SupportPage_Id`, `SupportPage_Version`, `SupportPage_ReleaseDate`, `SupportPage_Type` | What the support page has |
| `DriverPack_Id`, `DriverPack_Version`, `DriverPack_ReleaseDate`, `DriverPack_Type` | The driver pack's release of this driver: release ID, and version and date from the newest `DriverVer` in its INF files. On the pack's own row, the pack's version (`A09`) and date |
| `DriverPack_HardwareIdCount` | How many x64 hardware IDs the INF files of the driver pack's release install on |
| `Included_HardwareIdCount` | The same for what the package got |
| `Note` | Renames, changed version numbering, and successors Dell names but does not list for the model |

Every column is named `Source_Field`, and what the package got, DCU, the support page and the
driver pack have the same columns in the same order, with every date as `yyyy-MM-dd` and every
version as the support page writes it (`4.10.3.390, A08`), so a row reads straight across. The `_Type` is Dell's: `DRVR` for a driver, `UTIL`
for a utility. Every DCU component and driver pack driver is a driver; the support page also lists
utilities. Which INF files a release has, and which of its hardware IDs the package lacks, is in the
hardware ID report.

![The report for Latitude 5430](Content/Screenshots/DellSupportPageReport.png)

The report for the Latitude 5430 (its left part). The five *Only in driver pack* rows are matched to
the package components that cover their hardware IDs, for example 78FNP to 92FH5. On the *Older
release on support page* rows, `Included_Id` is the newer release.

### The hardware ID report

A second CSV, `<model>_<OS>_<time>_HardwareIds.csv`, has one row per hardware ID: `HardwareId`,
`Source` (`Driver pack` or `Package`), `Release_Id`, `Inf`, `Inf_Version`, `Inf_Date` and
`Included` (`Yes` when an INF in the package lists the ID). Filter on a hardware ID from Device
Manager to see which INF in the driver pack and in the package installs on it.

It is a separate file because one driver can list thousands of IDs (the DisplayLink dock driver
lists over 4,000) and a spreadsheet cell holds 32,767 characters.

![The hardware ID report for Latitude 5430, filtered](Content/Screenshots/DellSupportPageHardwareIds.png)

Filtered on four IDs: the Intel HID Event Filter and the Intel Management Engine (`DEV_51E0`) are in
both the driver pack and the package, in newer releases in the package, while `DEV_D270` and the
display audio `DEV_2819` are only in older driver pack releases.

### Drivers only in the driver pack

A driver that neither the support page nor DCU links to gets *Only in driver pack - not in
package*. Windows chooses a driver by hardware ID, so the IDs show which of two cases it is:

- **An older release of one the package has:** every ID is covered, and the note says so.
- **A driver for devices the package lacks:** the note says how many IDs, the hardware ID report
  lists them with `Included` `No`, and the log warns.

IDs that a newer release has dropped also show up there, so check a listed ID against the model's
hardware.

## Known limitations

- The driver list comes from an internal endpoint of Dell's site, which Dell does not document. If
  Dell changes the site, reading the list stops with an error. It does not produce a partial list,
  and DCU-only builds still work with the toggle off.
- The driver pack is downloaded for the report on every build (2.2 GB for the Latitude 5440, about
  four minutes in the test). If it cannot be read, the build goes on without the DriverPack columns.
- Only the SystemID that DCU matches is compared with the support page. A model with several
  SystemIDs (the Latitude 5440 has 0C00, 0C01 and 0D0B) can differ in DCU between them.
- Nothing checks the package against real hardware yet. That check would list, for a reference
  machine, every hardware ID that no INF in the package covers.

## How it works

Colors: **purple** data sources, **yellow** decisions, **green** selected drivers and the package,
**pink** left out, **light blue** report and comparison, **grey** start and processing.

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 1000}}}%%
flowchart TD
    A["Latest Drivers build<br/>of a Dell model"] --> B["DCU catalog: the newest<br/>DRVR component<br/>for each driver, for<br/>the model's SystemIDs"]
    B --> C{"Dell: latest<br/>versions from Dell's<br/>support page?"}
    C -- "off" --> P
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
    P["Download from<br/>downloads.dell.com,<br/>check SHA256<br/>(or Dell's signature),<br/>extract, check INF files"] --> Q{"Two components<br/>with the same<br/>INF files?"}
    Q -- "yes" --> X3["Left out: the older,<br/>Same INF files as<br/>a newer release"]
    Q -- "no" --> W["WIM / ConfigMgr /<br/>Intune package"]
    X3 --> W
    D -.-> R
    R["Driver pack from<br/>DriverPackCatalog,<br/>for the report only"] --> S["CSV report: DCU,<br/>support page, driver pack<br/>and the package,<br/>one row per driver"]
    P -.-> HW
    R -.-> HW
    HW["Hardware IDs of every INF:<br/>the package's and<br/>the driver pack's.<br/>Which driver pack IDs<br/>no INF in the<br/>package covers"] --> S
    I -.-> S
    J -.-> S
    K -.-> S
    X1 -.-> S
    X2 -.-> S
    X3 -.-> S

    classDef neutral fill:#eaecee,stroke:#566573,stroke-width:2px,color:#111
    classDef source fill:#e8daef,stroke:#7d3c98,stroke-width:2px,color:#111
    classDef decision fill:#fcf3cf,stroke:#b7950b,stroke-width:2px,color:#111
    classDef selected fill:#d5f5e3,stroke:#1e8449,stroke-width:2px,color:#111
    classDef leftout fill:#fadbd8,stroke:#c0392b,stroke-width:2px,color:#111
    classDef report fill:#d6eaf8,stroke:#2874a6,stroke-width:2px,color:#111
    class A,E,P neutral
    class B,D source
    class C,F,G,H,Q decision
    class I,J,K,W selected
    class X1,X2,X3 leftout
    class R,HW,S report
```

Each driver ends up in the package once, in its newest release. The driver pack never changes what
is packaged; it is read only for the report.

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
   pipeline, unchanged.

A model whose driver set is unchanged since its last build is skipped, as before, but now only if
that build was complete. An incomplete build (a component staged no drivers) fingerprints only the
components that worked, and its package is usually not published. This fix is in the upstream check,
so it covers every Dell Latest Drivers build. Lenovo's Latest Drivers have the same check and are
not changed here.

### The driver pack and hardware IDs

The pack is found in the DriverPackCatalog the tool already read for Model Selection, downloaded by
the tool's own downloader (it follows *Download Engine* and the proxy), checked against the
catalog's MD5, extracted for the report and removed afterwards. An `.exe` pack must also carry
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
shown in the report. A file that is not an `.exe` is never run, even when its hash matches.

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
([example](#intel-bluetooth-on-dell-pro-14-plus-version-against-date)). Two different drivers that
DCU's grouping puts together (Dell Wireless 5826e and 5934e) still give one, as before.

A driver only on the support page is added, and a driver only in DCU is kept, so nothing the catalog
has is lost. When the support page lists an older release next to a newer one (Intel Rapid Storage
Technology 20.2 FXX89 and 20.3 KVWVW), the older is left out and shown in the report. A renamed driver can
also have nothing in common with its other name: on the Dell Pro 14 Plus the support page listed
*Intel Graphics/UHD/Iris Xe/Arc...* 32.0.101.8724 (6F6N1) next to *Intel Graphics Driver*
32.0.101.9150 (G3KPN), no release ID or older version linked them, and both were packaged. After
extraction, two components that install the same set of INF files are therefore one driver: the
newer stays and the older is taken out before the package is built (`Same INF files as a newer
release - left out`). It counts as settled, so the next run does not rebuild the set. Hardware
variants are different drivers and are all kept (NVIDIA GPU families, Realtek and Intel Wi-Fi). Dell
also names a *successor* for many drivers that neither source lists for the model, some with no
public page; those are not taken, and the report notes them.

### Intel Bluetooth on Dell Pro 14 Plus: version against date

Intel Bluetooth `23.160.0.9` (A49) is newer than `23.150.0.3` (A48), but `23.150.0.3` has the later
release date. Selection by date therefore kept the older driver from DCU on the Dell Pro 14 Plus.
The version number now decides. The Latitude 5430 had the same fault with Realtek audio:
`6.0.9329.1` was kept instead of `6.0.9376.1`.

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

The merge cases are kept as tests in `Tests/DellSupportPageMerge.Tests.ps1`, and the download checks
in `Tests/DellDownloadChecks.Tests.ps1`. Both pass in Windows PowerShell 5.1 and PowerShell 7. No
package has been checked against [real hardware](#known-limitations).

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

## Changes for merging

The change is kept small and in separate blocks, so that upstream changes merge easily:

| File | Change |
|---|---|
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psm1` | A new region before `Invoke-DATDellLatestDriverPackage` (the Edge session, the support page list, the driver pack for the report, the comparison of releases, the merge, the hardware IDs of INF files and the report), one block in `Invoke-DATDellLatestDriverPackage` after the DCU selection, one after the extraction that adds the hardware IDs to the report, one line that keeps DCU's `vendorVersion`, the choice of the newest DUP in `Select-DATDellLatestComponent` (the version number before the date), the skip of an unchanged driver set, which now also needs the last build to be complete, and in `Invoke-DATDellLatestComponent` the checks that a DUP is an `.exe` and, with no hash to check against, signed by Dell |
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psd1` | Five exported functions, for testing |
| `UI/MainWindow.xaml` | The toggle, as its own block after Update Cadence |
| `UI/MainApplication.ps1` | Its own block after the Update Cadence handler. It adds a second handler to the build type combo and leaves the existing handlers untouched |
| `Tests/DellSupportPageMerge.Tests.ps1` | New: tests for the merge with cases from real Dell data (renames, an older release next to the newer one, changed numbering, DCU newer, a file that is not a Dell Update Package, the driver pack, hardware IDs from an INF and in the report, which product is the model), the version comparison with the formats of five models, DCU's selection, the unchanged check after an incomplete build, and the report's columns: the same names and order on every row. Plain PowerShell, no Pester: `powershell -NoProfile -File .\Tests\DellSupportPageMerge.Tests.ps1` |
| `Tests/DellDownloadChecks.Tests.ps1` | New: tests for the checks on Dell downloads (the driver pack through the tool's downloader, its MD5 and Dell's signature before it is run, a DUP without a hash only when Dell signed it, never a file that is not an `.exe`). Offline, and it starts no program: `powershell -NoProfile -File .\Tests\DellDownloadChecks.Tests.ps1` |
