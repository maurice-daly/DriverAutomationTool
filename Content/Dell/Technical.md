# Dell driver selection and packaging

[← Dell guide](../../DELL-SUPPORT-PAGE.md) · [Reports](Reports.md) · [Troubleshooting](Troubleshooting.md) · [Validation](Validation.md)

[Flowchart](../../DELL-SUPPORT-PAGE.md#how-it-works) · [Toggle off](#with-the-toggle-off) · [Model lookup](#which-product-is-the-model) · [Release selection](#how-the-newest-release-is-chosen) · [Driver pack](#driver-pack-coverage) · [Downloads](#downloads) · [BIOS](#bios)

## Selection rules

DAT first selects drivers from DCU and the support page, then compares the extracted files
with the model's driver pack if available. The pack provides a reference for hardware coverage.

1. **Select DCU candidates.** The model is matched on its SystemID, and the newest driver of each kind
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
   and Windows picks the best match at installation.
4. **Merge:** [the newest release of every driver](#how-the-newest-release-is-chosen).
5. **Download and check.** The support page links to `dl.dell.com`, whose CDN refuses scripted
   downloads, so every file is fetched by the same `FOLDER…` path from `downloads.dell.com`, the
   server the DCU downloads use, with the same downloader (it follows *Download Engine*). DAT
   checks the published hash (SHA256 for support page downloads). A mismatch causes DAT to
   skip the file and record a failure. If a hash is unavailable or cannot be computed, DAT
   verifies the DUP's Dell signature (*Dell Technologies Inc.* or *Dell Inc.*) before extraction.
6. **Package.** Extraction, the INF check and the WIM are the tool's existing Latest Drivers
   pipeline. Between extraction and the WIM, older components that a newer one covers are taken
   out, and drivers from the driver pack are added where the package lacks them
   ([the driver pack](#driver-pack-coverage)).

A model whose driver set is unchanged since its last build is skipped, as before, but now only if
that build was complete. An incomplete build (a component staged no drivers) fingerprints only the
components that worked, and its package is usually not published. This fix is in the upstream check,
so it covers every Dell Latest Drivers build. Lenovo's Latest Drivers have the same check and are
not changed here.

With the toggle on, the set must also match in what the release IDs do not show. The manifest entry
keeps a second key (`supportBuildKey`, from `Get-DATDellSupportBuildKey`) of the file name of every
DUP, as Dell can publish a new version under the same release ID, the driver pack the gaps are
filled from, and a version of the rules for that (`$script:DATDellSupportBuildRules`, raised when
they change). If any of them differs, the model is built again and the package gets a new version.
An entry written without the key is built again once. With the toggle off the key plays no part.

### With the toggle off

The build then takes the same path as upstream: the DCU selection, the download, the extraction and
the package. The support page and the driver pack are not read, no driver is added or taken out by
the rules above, no report is written, and the files of an earlier build are handled as upstream
does: every file is downloaded again, and no DUP is removed. The [check of the result against
upstream](Validation.md#the-toggle-off-against-upstream) is under Validation. Lenovo builds never use the toggle. What differs from upstream is three fixes, which apply whatever the toggle says:

- [The version number picks the newest DUP](#intel-bluetooth-on-dell-pro-14-plus-version-against-date)
  of a product in the DCU selection, before the release date.
- An incomplete build is never taken as current (the paragraph above).
- A DUP with no hash to check against is extracted only when it is signed by Dell.

### The driver pack and hardware IDs

The pack is found in the DriverPackCatalog the tool already read for Model Selection, downloaded by
the tool's own downloader (it follows *Download Engine* and the proxy), checked against the
catalog's MD5, and extracted into the model's temp folder (`DriverPackDrivers`), from where drivers
can be [added to the package](#driver-pack-coverage). An `.exe` pack must also carry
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
   family and numbers (*OptiPlex … 7020*). A model name that names several products, as the catalog's
   *Pro Micro Plus QBM1250/Dell Pro Micro QCM1250*, is split on `/` and each name is looked up.
2. Each product's download list, Dell's older releases included, is compared with the DCU catalog
   for the model's SystemIDs. The BIOS decides first, since every platform has its own. Among
   products whose BIOS matches, the one sharing the most release IDs with DCU wins, and on a tie the
   one whose name is closest to the model's.
3. A product that shares nothing with DCU is never used. If none matches, the model stops with an
   error that lists the products tried and how each matched.

Nothing has to be set by hand. The registry value `DellSupportProductCodes` (`Model=product-code`
pairs, one per line or separated by `;`) still overrides the lookup if Dell's product list does not
find a model. See [the tested models](Validation.md#product-lookup-nine-models).

### Customer Kit Tool: files that are not Dell Update Packages

Only Dell Update Packages (`.exe`) are taken, as every DCU component is one. Dell also types other
files as `DRVR`: the Latitude 5430 lists *Dell Wireless 5820e/Intel XMM 7360 Customer Kit Tool*
(499RV), a zip with a program in it. Such a file is left out by its format, for every model, and
shown in the report. With the toggle on, a file that is not an `.exe` is never run, even when its hash
matches.

Before this check, a [Latitude 5430 build](Validation.md#file-that-is-not-a-dell-update-package-latitude-5430)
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

### Driver pack coverage

When DAT can read the model's driver pack, it checks for gaps in three steps after extraction.
The pack is extracted through the same steps as a DUP (`Invoke-DATLatestDriverExtract`: Dell's
log, a second pass through a short working folder, 7-Zip). If the catalog has a pack for the model
but it cannot be downloaded or extracted, the build counts as incomplete, as when a DUP stages no
drivers: a deployed package is kept, the failure is listed in View Failures, and the next run
builds again. If the catalog has no pack for the model, the build continues
[without this comparison](../../DELL-SUPPORT-PAGE.md#known-limitations).

1. **A DUP that holds no driver.** A DUP that extracts to no INF, CAT or SYS is an application,
   and the build leaves it out (`No driver files (an application) - left out`). When the driver
   pack has the release as a driver (`DriverPack_Id` on the row), that is packaged instead (`From
   the driver pack - the DUP holds no driver`, `Included_Source` *Driver pack*). On the QBM1250 the
   *Dell Watchdog Timer Driver* KDC02 DUP holds an installer, while the driver pack's KDC02 has
   `WDTKernel.inf` (`ROOT\WDT`). When Dell's helper cannot write to staging, the second pass through a
   short working folder keeps such files too, so the DUP is recognised as an application there as
   well.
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

A download that curl stopped part of the way is resumed by upstream itself since 10.5.10, for
every download. The two changes here apply only with the toggle on:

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
[matched the support page](Validation.md#bios-catalog-against-the-support-page), so nothing is changed for BIOS.

### Coverage and SystemIDs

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

## Changes for merging

<details>
<summary>Implementation and offline tests by file</summary>

| File | Change |
|---|---|
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psm1` | A new region before `Invoke-DATDellLatestDriverPackage` (the Edge session, the support page list, the driver pack for the report, the comparison of releases, the merge, the hardware IDs of INF files and the report), one block in `Invoke-DATDellLatestDriverPackage` after the DCU selection, one after the extraction that takes out older components a newer one covers, adds drivers from the driver pack and adds the hardware IDs to the report, one line that keeps DCU's `vendorVersion`, the choice of the newest DUP in `Select-DATDellLatestComponent` (the version number before the date), the skip of an unchanged driver set, which now also needs the last build to be complete, and in `Invoke-DATDellLatestComponent` the checks that a DUP is an `.exe` (with the toggle on) and, with no hash to check against, signed by Dell |
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psm1`, outside the support page | In `Invoke-DATConcurrentDriverDownload`, the files an earlier build left are kept, only in a Dell build with the toggle on (see [Downloads](#downloads)) |
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psd1` | Five exported functions, for testing |
| `UI/MainWindow.xaml` | The toggle, as its own block after Update Cadence |
| `UI/MainApplication.ps1` | Its own block after the Update Cadence handler. It adds a second handler to the build type combo and leaves the existing handlers untouched |
| `Tests/DellSupportPageMerge.Tests.ps1` | New: tests for the merge with cases from real Dell data (renames, an older release next to the newer one, changed numbering, DCU newer, a file that is not a Dell Update Package, the driver pack, hardware IDs from an INF and in the report, which product is the model), the version comparison with the formats of five models, DCU's selection, the unchanged check after an incomplete build, and the report's columns: the same names and order on every row. Plain PowerShell, no Pester: `powershell -NoProfile -File .\Tests\DellSupportPageMerge.Tests.ps1` |
| `Tests/DellDownloadChecks.Tests.ps1` | New: tests for the checks on Dell downloads (the driver pack through the tool's downloader, its MD5 and Dell's signature before it is run, a DUP without a hash only when Dell signed it, never a file that is not an `.exe`). Offline, and it starts no program: `powershell -NoProfile -File .\Tests\DellDownloadChecks.Tests.ps1` |
| `Tests/DellHtmlReport.Tests.ps1` | New: the web page's colors, filter and counts (DCU, the support page and the driver pack sum to the package), every text encoded, nothing fetched, and written only with the toggle on. Offline |
| `Tests/KeptDownloads.Tests.ps1` | New: with the toggle on, a file an earlier build left is kept when its size matches, and downloaded again when it does not. With it off, and for Lenovo, every file is downloaded again and nothing is removed. Offline |
| `Tests/DellDriverPackExtract.Tests.ps1` | New: the driver pack runs through the DUP extraction (Dell's log beside the pack, the second pass and 7-Zip), a pack that extracts nothing says why, and a pack that cannot be read makes the build incomplete. Offline |
| `Tests/DellExtractApplicationPayload.Tests.ps1` | New: an application DUP whose first pass cannot write to staging is recognised as an application after the second pass, a driver DUP still extracts on the second pass, and a model name with two products (`Pro Micro Plus QBM1250/Dell Pro Micro QCM1250`) looks up each name. Offline |
| `Tests/EdgeStartRetry.Tests.ps1` | New: an Edge that does not answer in time is stopped and started once more with a new port and profile, and the user's own Edge is left alone. Offline |

</details>
