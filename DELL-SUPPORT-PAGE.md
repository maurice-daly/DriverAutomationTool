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
same day:

| Driver | Support page | DCU catalog |
|---|---|---|
| Intel Chipset Device Software | C3XRM 10.1.20579.8853 A04, Aug 2026 | **missing** |
| Intel PPM Provisioning Package | D6RT2 A00 | **missing** |
| Realtek High Definition Audio | J3VXM A88, Jun 2026 | TMP8R A87, Apr 2026 |
| Dell ControlVault3 Driver and Firmware | M32RD A33, Dec 2025 | RKJWJ A32, Sep 2025 |
| Dell Wireless 5823e LTE and GNSS | WDYFN A02 | RH9HM A00 |
| NVIDIA graphics | three more GPU-family variants | fewer variants |

## How to turn it on

In **Common Settings → Build & Packaging**, set *Driver Package Build Type* to **Latest Drivers**, then turn on
**Dell: latest versions from Dell's support page**. The toggle can only be switched on for Latest
Drivers builds.

![The toggle in Common Settings](Content/Screenshots/DellSupportPageToggle.png)

The toggle writes the registry value `DellLatestDriverSource` under
`HKLM\SOFTWARE\DriverAutomationTool`: `SupportPage` turns it on, `DCU` (or no value) turns it off.
Headless and scheduled builds read the same value.

**Requirements**

- Microsoft Edge (built into Windows).
- **A signed-in Windows session.** Dell's site refuses scripted HTTP clients and headless browsers.
  The build therefore opens a normal Edge window, placed off-screen so that nothing shows. A
  window needs a desktop, so the build cannot run in session 0. A service, or a scheduled task set
  to *Run whether user is logged on or not*, cannot use this option. The build stops with a clear
  message if it is tried.
- Internet access to `www.dell.com` and `downloads.dell.com`.
- x64 builds only, which is all the support page lists.
- **Disk space.** The test build below used about 51 GB at its peak (downloads, extracted files
  and the WIM) and left a 7.9 GB WIM. Keep at least 60 GB free on the temp and package drives.
- **Long paths.** Some Dell packages extract to very deep folders. Turn on `LongPathsEnabled`
  (`HKLM\SYSTEM\CurrentControlSet\Control\FileSystem`, value 1) on the build machine; the build
  warns if it is off.

## How it works

1. **DCU runs as before.** The model is matched on its SystemID, and the newest driver of each kind
   is selected from the DCU catalog.
2. **The support page is read.** Edge opens Dell's support site, and the model name (for example
   `Latitude 5440`) is looked up in the site's product list to find Dell's product code
   (`latitude-14-5440-laptop`). The page's own driver list for that product and Windows version is
   then fetched from inside the page. The site sends the list with every letter shifted three
   places, and it is shifted back here the same way the page's own script does.
3. **Selection.** From the support page list, everything of type `DRVR` and `UTIL` is taken.
   The Intel Chipset Device Software is a `UTIL`. Two things are left out: the *Dell Command |
   Deploy* packs (category `SM`), and firmware, applications and BIOS (`FRMW`, `APP` and `BIOS`).
   Every hardware variant is kept: two Realtek Wi-Fi drivers and several NVIDIA drivers for
   different GPUs, so no device in any configuration is left without a driver. Windows picks the
   best match at installation.
4. **Merge.** Drivers are matched across the two sources on the start of the file name, before the
   Dell release ID. `Realtek-High-Definition-Audio-Driver_J3VXM_…` and
   `Realtek-High-Definition-Audio-Driver_TMP8R_…` are the same driver. Then:
   - a driver on both sources gets the support page's version;
   - a driver only on the support page is added;
   - a driver only in DCU is kept, so nothing the catalog has is lost.
5. **Download and check.** The support page links to `dl.dell.com`, whose CDN refuses scripted
   downloads. The same `FOLDER…` path is on `downloads.dell.com`, the server the DCU downloads use,
   so every file is downloaded from there. Each file is checked against the support page's
   **SHA256** before it is used. A file that does not match is skipped and recorded as a failure.
6. **Package.** Extraction, the INF check and the WIM are Driver Automation Tool's existing Latest
   Drivers pipeline, unchanged.

If Dell's product list does not have exactly one product with the model's name, the build stops and
lists the closest products. Set the product code yourself in the registry value
`DellSupportProductCodes`: one `Model=product-code` pair per line, or pairs separated by `;`, for
example `Latitude 5440=latitude-14-5440-laptop`.

## The report: DCU against the support page

Every build writes a CSV to the log folder:

`C:\ProgramData\Driver Automation Tool\Logs\DellDriverSources\<model>_<OS>_<time>.csv`

The build log names the file. There is one row per driver:

| Column | Content |
|---|---|
| `Category`, `Driver` | The driver |
| `Result` | `Same version`, `Replaced by support page`, `Only on support page - added`, `Only in DCU - kept`, or `Replaced by support page - DCU was newer` (not expected; also logged as a warning) |
| `DCU_Id`, `DCU_Version`, `DCU_ReleaseDate` | What the DCU catalog had |
| `SupportPage_Id`, `SupportPage_Version`, `SupportPage_ReleaseDate`, `SupportPage_Type` | What the support page has |
| `InPackage_Id`, `InPackage_File` | What the package got |

![The report for Latitude 5440](Content/Screenshots/DellSupportPageReport.png)

## Tested

On a Windows Server 2025 VM, signed in, Latitude 5440 (SystemID 0C00), Windows 11, *WIM Package Only*:

- The support page listed 75 downloads for the model; 29 were selected (`DRVR` and `UTIL`).
- Report: 19 *Same version*, 3 *Replaced by support page*, 5 *Only on support page - added*,
  2 *Only in DCU - kept*. No row had DCU newer than the support page.
- 31 of 31 components downloaded, and every support page file matched its SHA256.
- 361 INF files and 4,209 files in the package; the WIM is 7.9 GB.
- 48 minutes from start to finished WIM, most of it download and extraction.
- The only warning was `LongPathsEnabled` being off.

## Limits

- The support page's driver list comes from an internal endpoint of Dell's site, which Dell does
  not document. If Dell changes the site, reading the list stops with an error. It does not
  produce a partial list, and DCU-only builds still work with the toggle off.
- Only the SystemID that DCU matches is compared with the support page. A model with several
  SystemIDs (the Latitude 5440 has 0C00, 0C01 and 0D0B) can differ in DCU between them.
- Nothing here checks the package against real hardware yet. That check would list, for a
  reference machine, every hardware ID that no INF in the package covers.

## Changes, for merging

The change is kept small and in separate blocks, so that upstream changes merge easily:

| File | Change |
|---|---|
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psm1` | A new region before `Invoke-DATDellLatestDriverPackage` (the Edge session, the support page list, the merge and the report), and one block in `Invoke-DATDellLatestDriverPackage` after the DCU selection |
| `Modules/DriverAutomationToolCore/DriverAutomationToolCore.psd1` | Two exported functions, for testing |
| `UI/MainWindow.xaml` | The toggle, as its own block after Update Cadence |
| `UI/MainApplication.ps1` | Its own block after the Update Cadence handler. It adds a second handler to the build type combo and leaves the existing handlers untouched |
