# Dell drivers from Dell's support page

This branch adds an option to Driver Automation Tool's Dell **Latest Drivers** build: take every
driver's version from the model's *Drivers & Downloads* page on dell.com instead of from the Dell
Command Update (DCU) catalog alone. The goal is a driver package for bare-metal installation where
no driver is missing and every driver is the newest Dell publishes.

Branch: [`dell-support-page-drivers`](https://github.com/GeneralTgul/DriverAutomationTool/tree/dell-support-page-drivers)

## Why

Driver Automation Tool can build Dell packages from two sources, and both lag the support page:

- **Driver packs** (`DriverPackCatalog.cab`): Dell updates these rarely.
- **Latest Drivers** (the DCU catalog, `CatalogIndexPC.cab`): newer, but still behind the support
  page, and it lacks some drivers completely. Upstream
  [#940](https://github.com/maurice-daly/DriverAutomationTool/issues/940) is one example: the
  Intel Chipset Device Software is not in DCU, which leaves Intel SPI, SMBus and HECI devices
  without a driver after installation.

For a Latitude 5440 on Windows 11, compared on 18 December 2026 with a DCU catalog published the
same day and the model's newest driver pack in `DriverPackCatalog` (3M32T A14, May 2026):

| Driver | Support page | DCU catalog | Driver pack |
|---|---|---|---|
| Intel Chipset Device Software | C3XRM 10.1.20579.8853 A04, Aug 2026 | **missing** | TH1TK, older release |
| Intel PPM Provisioning Package | D6RT2 A00 | **missing** | **missing** |
| Realtek High Definition Audio | J3VXM A88, Jun 2026 | TMP8R A87, Apr 2026 | J3NY1, older release (INF May 2025) |
| Dell ControlVault3 Driver and Firmware | M32RD A33, Dec 2025 | RKJWJ A32, Sep 2025 | M32RD, the same release |
| Dell Wireless 5823e LTE and GNSS | WDYFN A02 | RH9HM A00 | WDYFN, the same release |
| NVIDIA graphics | three more GPU-family variants | fewer variants | one variant, an older release (20CRH) |

The driver pack also has two drivers that neither the support page nor DCU lists for the model:
an older Intel Dynamic Tuning driver (853YK) and Intel HID Event Filter 2.2.2.1 (KVVGF), both
replaced by newer releases on the support page.

## How to turn it on

In **Common Settings → Build & Packaging**, set *Driver Package Build Type* to **Latest Drivers**, then turn on
**Dell: latest versions from Dell's support page**. The toggle can only be switched on for Latest
Drivers builds.

![The toggle in Common Settings](Content/Screenshots/DellSupportPageToggle.png)

The toggle writes the registry value `DellLatestDriverSource` under
`HKLM\SOFTWARE\DriverAutomationTool`: `SupportPage` turns it on, `DCU` (or no value) turns it off.
Headless and scheduled builds read the same value.

**Requirements**

- Microsoft Edge (built into Windows). It must be signed by Microsoft: it is checked before it is
  started, as Driver Automation Tool checks its other external tools.
- **A signed-in Windows session.** Dell's site refuses scripted HTTP clients and headless browsers.
  The build therefore opens a normal Edge window, placed off-screen so that nothing shows. A
  window needs a desktop, so the build cannot run in session 0. A service, or a scheduled task set
  to *Run whether user is logged on or not*, cannot use this option. The build stops with a clear
  message if it is tried.
- Internet access to `www.dell.com` and `downloads.dell.com`.
- x64 builds only, which is all the support page lists.
- **Long paths.** Some Dell packages extract to very deep folders. Turn on `LongPathsEnabled`
  (`HKLM\SYSTEM\CurrentControlSet\Control\FileSystem`, value 1) on the build machine; the build
  warns if it is off.

## How it works

```mermaid
flowchart TD
    A["Latest Drivers build of a Dell model"] --> B["DCU catalog: the newest DRVR component<br/>for each driver, for the model's SystemIDs"]
    B --> C{"Dell: latest versions from<br/>Dell's support page?"}
    C -- "off" --> P
    C -- "on" --> D["Edge reads Dell's support site: the product<br/>that is the model (by SystemIDs) and its driver list"]
    D --> E["Keep DRVR and UTIL, not Deploy packs (SM)"]
    E --> F{"A Dell Update Package (.exe)?"}
    F -- "no" --> X1["Left out: Not a Dell Update Package"]
    F -- "yes" --> G{"Listed as an older release<br/>of another entry on the page?"}
    G -- "yes" --> X2["Left out: Older release on support page"]
    G -- "no" --> H{"The same driver as a DCU component?<br/>release ID, Dell's older versions, file name"}
    H -- "yes" --> I["The newer of the two, by release date"]
    H -- "no" --> J["Only on the support page: added"]
    B -. "not on the page" .-> K["Only in DCU: kept"]
    I --> P
    J --> P
    K --> P
    P["Download from downloads.dell.com, check SHA256<br/>(or Dell's signature), extract, check INF files"] --> W["WIM / ConfigMgr / Intune package"]
    D -.-> R
    R["Driver pack from DriverPackCatalog,<br/>for the report only"] --> S["CSV report: DCU, support page, driver pack<br/>and the package, one row per driver"]
    P -.-> HW
    R -.-> HW
    HW["Hardware IDs of every INF: the package's and the driver pack's.<br/>Which driver pack IDs no INF in the package covers"] --> S
    I -.-> S
    J -.-> S
    K -.-> S
    X1 -.-> S
    X2 -.-> S
```

Each driver ends up in the package once, in its newest release. The driver pack never changes
what is packaged; it is read only so that the report can show what the pack has, and what it has
that neither source links to, and whether the package covers the devices of those drivers.

1. **DCU runs as before.** The model is matched on its SystemID, and the newest driver of each kind
   is selected from the DCU catalog.
2. **The support page is read.** Edge opens Dell's support site, and the model name (for example
   `Latitude 5440`) is looked up in the site's product list to find Dell's product code
   (`latitude-14-5440-laptop`); see [Which product is the model](#which-product-is-the-model). The
   page's own driver list for that product and Windows version is then fetched from inside the page. The site sends the list with every letter shifted three
   places, and it is shifted back here the same way the page's own script does.
3. **Selection.** From the support page list, everything of type `DRVR` and `UTIL` is taken.
   The Intel Chipset Device Software is a `UTIL`. Two things are left out: the *Dell Command |
   Deploy* packs (category `SM`), and firmware, applications and BIOS (`FRMW`, `APP` and `BIOS`).
   Only Dell Update Packages (`.exe`) are taken, as every DCU component is one. Dell also types
   other files as `DRVR`: on the Latitude 5430 the *Dell Wireless 5820e/Intel XMM 7360 Customer Kit
   Tool* is a zip with a program in it. Such a file is left out by its format, for every model, and
   the report shows it. A file that is not an `.exe` is never run, even when its hash matches.
   Every hardware variant is kept: two Realtek Wi-Fi drivers and several NVIDIA drivers for
   different GPUs, so no device in any configuration is left without a driver. Windows picks the
   best match at installation.
4. **Merge: the newest release of every driver.** See [How the newest release is chosen](#how-the-newest-release-is-chosen).
5. **Download and check.** The support page links to `dl.dell.com`, whose CDN refuses scripted
   downloads. The same `FOLDER…` path is on `downloads.dell.com`, the server the DCU downloads use,
   so every file is downloaded from there, by the same downloader as the DCU files, which follows
   the *Download Engine* setting. Each file is checked against the support page's **SHA256**
   before it is used. A file that does not match is skipped and recorded as a failure. A file
   with no hash to check against must be signed by Dell (*Dell Technologies Inc.* or *Dell Inc.*),
   since it is run to extract it; this also covers DCU files without a hash.
6. **Package.** Extraction, the INF check and the WIM are Driver Automation Tool's existing Latest
   Drivers pipeline, unchanged.

A model whose driver set is unchanged since its last build is skipped, as before. A build that was
incomplete (a component staged no drivers) no longer counts: its fingerprint covers only the
components that worked, and its package is usually not published. On a Latitude 5430 the build
that failed on the zipped Customer Kit Tool had the same 24 components as the next one, which
left the kit out, and every later run kept the old package. The fix is in the upstream check, so
it covers every Dell Latest Drivers build; Lenovo's Latest Drivers have the same check and are not
changed here.

### Which product is the model

Dell's support site knows a model by its product code, not by its SystemID, and one model name can
find several products: a laptop and a 2-in-1, or the form factors and *Plus* versions of a desktop.
The model name can also differ from the site's (DCU's *OptiPlex SFF 7020* is *OptiPlex Small Form
Factor 7020* on the site). The model's SystemIDs, which Driver Automation Tool already has for
every model, decide:

1. Every product with the model's name is read; if none matches, every product with the model's
   family and numbers (*OptiPlex … 7020*).
2. Each product's download list is compared with the DCU catalog for the model's SystemIDs,
   Dell's older releases of each download included. The BIOS decides first, since every platform
   has its own BIOS. Among the products whose BIOS matches, the one sharing the most release IDs
   with DCU is used, and on a tie the one whose name is closest to the model's.
3. A product that shares nothing with DCU is never used. If no product matches, the model stops
   with an error that lists the products tried and how each matched.

Nothing has to be set by hand. The registry value `DellSupportProductCodes` (`Model=product-code`
pairs, one per line or separated by `;`) still overrides the lookup, should Dell's product list
ever not find a model.

Tested on 19 December 2026 with nine DCU models (SystemIDs from the DCU catalog):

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

### When the support page cannot be read

The model stops: no package is built for it, and the build goes on with the next model. The log
and Driver Automation Tool's failure report give the reason and what to check, for example
*Could not read Dell's support page for Latitude 5440: Dell refused the browser (Access Denied).
Check that https://www.dell.com/support opens in Edge in this Windows session, or turn off 'Dell:
latest versions from Dell's support page'.* The build does not fall back to DCU alone, since a
package that silently lacks drivers is what the option is there to prevent. With package type
*All*, the model's BIOS package also stops, as it does for any driver failure in Driver Automation
Tool.

## How the newest release is chosen

Dell renames drivers, and vendors change how they number versions, so neither the file name nor the
version number alone says which release is newest. On the Latitude 5440, for example:

- DCU's newest Intel graphics driver is *Intel Graphics Driver* VK808, while the support page has
  it as *Intel Graphics/UHD/Iris Xe/Arc/Arc Pro Graphics Driver* T4V0G.
- The *Intel AI Boost Driver* became the *Intel NPU Driver*, and the *Intel Processor Power
  Management Package* became the *Intel PPM Provisioning Package*.
- Intel graphics went from version 31.0.101.x to 32.0.101.x, and Dell's own revision (A19, A01)
  starts over when a driver is renamed.

A DCU driver and a support page driver are therefore the same driver when one of these holds, in
this order:

1. **The same release ID** (`T4V0G` in both).
2. **Dell's list of older versions.** Every driver on the support page carries the release IDs of
   its earlier releases (`OtherVersions` and `Predecessor`), across renames. If the DCU release is
   in that list, the support page's release is newer, whatever the names and version numbers say.
3. **The same file name** before the release ID (`Realtek-High-Definition-Audio-Driver_…`).

When two releases are the same driver, the newer one is used:

- **The vendor's version number decides** (`2613.9.28.0`), when both releases have one. It grows
  with every release of a driver, while Dell's release date can be wrong, for example when Dell
  publishes an old driver again. Each part is compared as a number (`23.30.13.17` is newer than
  `23.30.2`), and a missing part counts as 0, as Dell writes one release of a driver `1.0.41.0`
  and the next `1.0.50`.
- Only when one release has no version number, or both have the same, does the release date
  decide. Dell's revision (`A28`) comes last, as Dell starts it over when it renames a driver.
- When the release dates point the other way than the version numbers, the report says so.
- **DCU's own selection uses the same rule**, with the toggle on or off. Driver Automation Tool
  keeps the newest DUP of each driver in the DCU catalog, and it took the one with the latest
  release date. On the Dell Pro 14 Plus that kept Intel Bluetooth `23.150.0.3` (A48) instead of
  `23.160.0.9` (A49), and on the Latitude 5430 Realtek audio `6.0.9329.1` instead of `6.0.9376.1`.
  The version number now decides there too, and the log names every driver where it chose against
  the date. Two different drivers that DCU's grouping puts together (the Dell Wireless 5826e and
  5934e) still give one, as before.

A driver only on the support page is added, and a driver only in DCU is kept, so nothing the
catalog has is lost.

The support page sometimes lists an older release next to the newer one, for example Intel Rapid
Storage Technology 20.2 (FXX89) and 20.3 (KVWVW). The older one is left out and shown in the report.
Hardware variants are different drivers and are all kept: NVIDIA drivers for different GPU
families, or Realtek and Intel Wi-Fi.

Dell also names a *successor* for many drivers, which neither the support page nor DCU lists for the
model, and some of which have no public page at Dell. Those are not taken; the report notes them.

## The report: DCU against the support page

Every build writes a CSV to the log folder:

`C:\ProgramData\Driver Automation Tool\Logs\DellDriverSources\<model>_<OS>_<time>.csv`

The build log names the file. There is one row per driver:

| Column | Content |
|---|---|
| `Category`, `Driver` | The driver |
| `Included` | `Yes` when the package has this driver, `No` when it was left out (the row says why). Empty on the driver pack's own row |
| `Source` | Where the package's driver comes from: `DCU`, `Support page`, or `DCU and support page` when both have the same release |
| `Result` | `Same release`, `Support page newer`, `DCU newer - DCU kept`, `Only on support page - added`, `Only in DCU - kept`, `Older release on support page - left out`, `Not a Dell Update Package - left out`, or `Only in driver pack - not in package` |
| `Match` | How DCU and the support page were matched: `Release ID`, `Dell's older versions` or `File name`. For a driver that is only in the driver pack, `Hardware ID` when a package component installs on its devices |
| `DCU_Id`, `DCU_Version`, `DCU_ReleaseDate` | What the DCU catalog had |
| `SupportPage_Id`, `SupportPage_Version`, `SupportPage_ReleaseDate`, `SupportPage_Type` | What the support page has |
| `DriverPack_Id`, `DriverPack_Version` | What the model's driver pack in Dell's `DriverPackCatalog.cab` (the XML Driver Automation Tool uses for driver packs) has for this driver: its release ID, and the version and date from its INF files |
| `InPackage_Id`, `InPackage_File` | What the package got. On an *Older release on support page* row, the newer release the package got instead; on an *Only in driver pack* row, the package components that cover its hardware IDs |
| `DriverPack_Inf`, `DriverPack_HardwareIdCount` | The INF files (name and version) of the driver pack's release of the driver, and how many x64 hardware IDs they install on |
| `InPackage_Inf`, `InPackage_HardwareIdCount` | The same for what the package got |
| `NotInPackage_HardwareIds` | The driver pack's hardware IDs that no INF anywhere in the package lists |

The hardware IDs themselves are in a second CSV next to it, `<model>_<OS>_<time>_HardwareIds.csv`,
with one row per hardware ID: `HardwareId`, `Source` (`Driver pack` or `Package`), `Release_Id`,
`Inf`, `Inf_Version`, `Inf_Date` and `InPackage` (`Yes` when an INF in the package lists the ID).
Filter it on a hardware ID from Device Manager to see which INF in the driver pack and in the
package installs on it. They are kept out of the first report because one driver can list
thousands (the DisplayLink dock driver lists over 4,000), and a spreadsheet cell holds 32,767
characters; a `NotInPackage_HardwareIds` list longer than that is cut and says so.

![The hardware ID report for Latitude 5430, filtered](Content/Screenshots/DellSupportPageHardwareIds.png)

The hardware ID report for the Latitude 5430, filtered on four IDs: the Intel HID Event Filter and the Intel Management Engine (`DEV_51E0`) are in both the driver pack and the package, in newer releases in the package, while `DEV_D270` and the display audio `DEV_2819` are only in older driver pack releases.
| `Note` | Renames, a changed version numbering, and successors Dell names but does not list for the model |

The first row is the driver pack itself (release ID, version and date). The pack is downloaded and
extracted only for the report, and removed afterwards. It is found in the DriverPackCatalog the tool
already read for Model Selection, downloaded by Driver Automation Tool's own downloader (so it
follows the *Download Engine* setting and the proxy), and checked against the catalog's MD5. An
`.exe` pack is also checked for Dell's signature before it is run to extract itself, and a `.cab`
pack without an MD5 in the catalog is not used. Dell puts each driver of the pack in a folder
named by its release ID (`Win11\x64\audio\J3NY1_A00-00`), so it can be matched with the same IDs
as the support page and DCU. A driver that is in the driver pack but that neither the support page
nor DCU links to gets the result `Only in driver pack - not in package`.

The hardware IDs are read once the package is extracted, and the report is then written again.
An INF is read as Windows reads it: `[Manufacturer]` names the models sections, only the x64
ones are read, and every model line gives a hardware ID and its compatible IDs, with `%strings%`
expanded. Windows chooses a driver for a device by these IDs, so they show whether a driver that
is only in the driver pack is an older release of one the package has (every ID covered: the
note says so) or a driver for devices the package lacks (`NotInPackage_HardwareIds` lists them,
and the log warns). The hardware IDs a newer release no longer lists also show up there, so a
listed ID still has to be checked against the model's hardware. For the Latitude 5440 there were two, and both turned out to be
older releases of drivers in the package that Dell does not link: `chipset\853YK` (`dtt_ext.inf`,
an older Intel Dynamic Tuning) and `input\KVVGF` (`HidEventFilter.inf` 2.2.2.1; the package has the
Intel HID Event Filter 2.2.2.18).

![The report for Latitude 5430](Content/Screenshots/DellSupportPageReport.png)

The report for the Latitude 5430 (its left part). The five *Only in driver pack* rows are matched to the package components that cover their hardware IDs, for example 78FNP to 92FH5. On the *Older release on support page* rows, `InPackage_Id` is the newer release the package got instead.

## Tested

### The choice of the newest release, on eight models

On 18 December 2026 the support page list, the DCU catalog (every SystemID of each model) and the
driver pack catalog were read for eight models, and the merge was run on them. A check then looked
for three faults in each package: a driver that the support page lists as an older version of
another, a driver with a newer release of the same file name in DCU or on the page, and the same
driver twice.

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

Faults before are counted for the first SystemID of each model; now every SystemID had 0. The
faults before were all older releases that came along next to the newest: renamed drivers that DCU
had in an older release, and older releases the support page lists next to the newer one. No driver
was missing before or now; the packages are smaller because the older duplicates are gone. The cases
behind the faults are kept as tests in `Tests/DellSupportPageMerge.Tests.ps1`.

### Version formats, on six models

On 22 December 2026 the DCU catalog and the support page were read for the Latitude 5430, Latitude
7440, Precision 3680, XPS 13 9340 and Dell Pro 14 Plus PB14250 (the OptiPlex 7010 has no DCU model
catalog under that name), and every two releases that could be compared were compared.

- **Formats.** Most drivers have four parts (`31.0.101.4032`). Some have three, in DCU and on the
  page: Intel Wi-Fi `35.23.836`, AMD Radeon Pro `23.30.2`, Intel PPM `16.0.0`, Cirrus audio
  `1.2.49`. One starts with a year: Realtek Wi-Fi `2024.10.145.0`. Two parts occur only on files
  that are not drivers (the Dell Command | Deploy driver packs, the Customer Kit Tool).
- **The same driver in two lengths.** Windows Studio Effects went from `1.0.41.0` to `1.0.50`, Intel
  Wi-Fi from `36.25.3250` to `40.26.403.22335` and AMD from `23.30.2` to `23.30.13.17`. In 32 such
  pairs the version number padded with zeros and the release date gave the same answer every time.
- **Version against date.** In 48 pairs the release dates pointed the other way than the version
  numbers. In 35 Dell's revision agreed with the version number, for example Intel Bluetooth
  `23.160.0.9` A49 against `23.150.0.3` A48, whose date is later, on the Dell Pro 14 Plus. In 5 the
  revision was the same. The other 8 are not one driver: DCU's grouping puts the Dell Wireless
  5826e (`1.0.x`) and 5934e (`0.1.0.x`) together, and the support page lists them as two drivers,
  which the merge keeps.
- **In the merge** every DCU driver was linked to the support page by its release ID or by Dell's
  list of older versions, so on these models the version number never had to decide between DCU and
  the page.

These cases are kept as tests.

### A full build

On a Windows Server 2025 VM, signed in, Latitude 5440 (SystemID 0C00), Windows 11, *WIM Package
Only*, on 18 December 2026:

- The support page listed 75 downloads for the model; 29 were candidates (`DRVR` and `UTIL`).
- Report: 17 *Same release*, 5 *Support page newer*, 5 *Only on support page - added*, 2 *Older
  release on support page - left out*, and 2 *Only in driver pack - not in package* (see below).
- 27 of 27 components downloaded, and every support page file matched its SHA256.
- 333 INF files and 3,816 files in the package; the WIM is 6.7 GB. The first version of this
  branch, which matched on file names only, packaged 31 components and 7.9 GB, the extra four
  being older releases of drivers that were already in it.
- The driver pack in `DriverPackCatalog` (3M32T, A14, May 2026) has 22 drivers. Every driver it
  shares with the package is an older or the same release in the pack.
- 44 minutes from start to finished WIM, including about four minutes for the driver pack.
- The only warning was `LongPathsEnabled` being off.

The same build was run again on 21 December 2026, after the merge with 10.5.9 and the integrity
checks (headless, 45 minutes). Edge passed its check (signed by *Microsoft Corporation*). The
driver pack was signed by *Dell Technologies Inc.*, and it was run only after its check. The
catalog and the pack were downloaded with curl through Driver Automation Tool's downloader; a
headless build has no catalog loaded, so the catalog was downloaded. Every DUP had a hash, so none
needed the signature fallback. The package was the same: 27 components and a 6.7 GB WIM.

### A file that is not a Dell Update Package (Latitude 5430)

On 22 December 2026 a build of the Latitude 5430 (SystemIDs 0B04 and 0B05) stopped as incomplete:
the support page lists the *Dell Wireless 5820e/Intel XMM 7360 Customer Kit Tool* (499RV) as
`DRVR`, but its file is a zip with a program in it. It matched its SHA256, could not be extracted,
and the existing package was kept. With the change the same build, headless in a Windows Server 2025
VM, left the kit out as *Not a Dell Update Package - left out*, staged 24 of 24 components (265 INF
files) and gave a 1.73 GB WIM, version 22122026, in 14 minutes. Both test files pass in Windows
PowerShell 5.1 and PowerShell 7.

### Drivers only in the driver pack (Latitude 5430)

The report for the Latitude 5430 listed five drivers that are in its driver pack (RRD1V, A13) but
that neither the support page nor DCU links to: D4RPV (Intel Management Engine), 78FNP (Intel HID
Event Filter), 904JJ (Intel Ethernet), 98DKH (ControlVault and NFC) and 051CR (Intel graphics).
On 22 December 2026 the pack was downloaded (MD5 and Dell's signature checked) and every INF in
those five was compared with the package, hardware ID by hardware ID, as Windows chooses a driver
by its hardware ID:

| Pack driver | Result |
|---|---|
| 78FNP `HidEventFilter.inf` 2.2.2.9 | All 12 hardware IDs in the package's 2.2.2.18 (92FH5) |
| 904JJ `e1d.inf` 12.19.2.56, `e1dn.inf` 20.0.1.46 | All 144 in the package's 12.19.2.69 and 20.0.3.35 (140X5) |
| 98DKH `cvusbdrv.inf` 5.14.14.6, `bcmnfcusb.inf` 5.14.1.1 | All 19 in the package's 5.15.19.20 and 5.15.15.3 (M32RD) |
| D4RPV, Intel ME 2433/2435 | Every INF is in the package in a newer release (M6WYJ, 2603/2613). Not covered: one PCI ID (`DEV_D270`) that the newer `heci.inf` no longer lists, and software components (`SWC\…`) of the older release, among them `DAL.inf` |
| 051CR, Intel graphics 31.0.101.4953 | Every INF that has a newer release is in the package (T4V0G, 32.0.101.7092). Not covered: PCI IDs `DEV_4F90`–`4F92` and `DEV_4FA0`–`4FA4` and display audio `DEV_2819`, which the newer release no longer lists |

So all five are older releases of drivers the package has. The hardware IDs the newer releases
dropped are, as far as known, not in a Latitude 5430, but that is not confirmed on a real
machine. The report now makes this comparison in every build, in the hardware ID columns. In the
same build of the Latitude 5430 with them (22 December 2026, 13 minutes), the report said the same
for all five: 78FNP, 904JJ and 98DKH have every hardware ID covered, D4RPV lacks 5 of 182 and 051CR
20 of 289, all of them IDs the newer releases dropped. The report is 50 KB, and the hardware ID
report has 39,281 rows, 620 of them driver pack IDs that no INF in the package lists.

### Configuration Manager (Latitude 5430)

On 22 December 2026 the Latitude 5430 was built as a *Drivers Pilot* package in a Configuration
Manager lab, from a workstation that is not the site server. The first build after the Customer
Kit Tool fix was skipped as unchanged: the incomplete build before it had fingerprinted the same
24 components (see [How it works](#how-it-works)). With *Force Rebuild of
Current Version*:

- 24 of 24 components were downloaded and staged their drivers (265 INF files), in 13 minutes.
- The WIM was 1.79 GB.
- The package was created, moved to *Driver Packages\Dell* and distributed.
- The report and the hardware ID report gave the same result for the five driver pack drivers as
  in the VM.

The same evening it was built again in a second lab, as a *Drivers* package from a dedicated
Windows 11 workstation with the Configuration Manager console, with the build type *Configuration
Manager* and the support page on. The package was created and distributed in 16 minutes, and the
two screenshots above are from that build.

The machine could not reach the CVE sources (CISA KEV and NVD), so the CVE check had nothing to
compare with. That check never stops a build, and it does not depend on this change.

### BIOS

BIOS packages do not use the support page: they come from Driver Automation Tool's own BIOS
catalog (`api.driverautomationtool.com`) whatever the build type. On 19 December 2026 a BIOS
build of the eight models above compared that catalog with the BIOS on each model's support
page. The catalog had the same version for all eight, including the Dell Pro 14 Plus BIOS 2.20.1
that Dell released two days earlier, and every file downloaded from `downloads.dell.com` and
matched its hash. So nothing is changed for BIOS.

## Limits

- The support page's driver list comes from an internal endpoint of Dell's site, which Dell does
  not document. If Dell changes the site, reading the list stops with an error. It does not
  produce a partial list, and DCU-only builds still work with the toggle off.
- The driver pack is downloaded for the report on every build (2.2 GB for the Latitude 5440, about
  four minutes in the test). If it cannot be read, the build goes on without the DriverPack columns.
- Only the SystemID that DCU matches is compared with the support page. A model with several
  SystemIDs (the Latitude 5440 has 0C00, 0C01 and 0D0B) can differ in DCU between them.
- Nothing here checks the package against real hardware yet. That check would list, for a
  reference machine, every hardware ID that no INF in the package covers.

## Changes, for merging

The change is kept small and in separate blocks, so that upstream changes merge easily:

| File | Change |
|---|---|
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psm1` | A new region before `Invoke-DATDellLatestDriverPackage` (the Edge session, the support page list, the driver pack for the report, the comparison of releases, the merge, the hardware IDs of INF files and the report), one block in `Invoke-DATDellLatestDriverPackage` after the DCU selection, one after the extraction that adds the hardware IDs to the report, one line that keeps DCU's `vendorVersion`, the choice of the newest DUP in `Select-DATDellLatestComponent` (the version number before the date), the skip of an unchanged driver set, which now also needs the last build to be complete, and in `Invoke-DATDellLatestComponent` the checks that a DUP is an `.exe` and, with no hash to check against, signed by Dell |
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psd1` | Five exported functions, for testing |
| `UI/MainWindow.xaml` | The toggle, as its own block after Update Cadence |
| `Tests/DellSupportPageMerge.Tests.ps1` | New: tests for the merge, with cases from real Dell data (renames, an older release next to the newer one, changed numbering, DCU newer, a file that is not a Dell Update Package, the driver pack, hardware IDs from an INF and in the report, which product is the model), the version comparison with the version formats of five models, DCU's selection, the unchanged check after an incomplete build, and the report's `Included` and `Source` columns. Plain PowerShell, no Pester: `powershell -NoProfile -File .\Tests\DellSupportPageMerge.Tests.ps1` |
| `Tests/DellDownloadChecks.Tests.ps1` | New: tests for the checks on Dell downloads (the driver pack through the tool's downloader, its MD5 and Dell's signature before it is run, a DUP without a hash only when Dell signed it, and never a file that is not an `.exe`). Offline, and it starts no program: `powershell -NoProfile -File .\Tests\DellDownloadChecks.Tests.ps1` |
| `UI/MainApplication.ps1` | Its own block after the Update Cadence handler. It adds a second handler to the build type combo and leaves the existing handlers untouched |
