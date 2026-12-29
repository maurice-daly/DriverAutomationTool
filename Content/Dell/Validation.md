# Dell build validation

[← Dell guide](../../DELL-SUPPORT-PAGE.md) · [Reports](Reports.md) · [Troubleshooting](Troubleshooting.md) · [Technical](Technical.md)

## Test results

These results compare catalogs, extracted INF files, reports and deployment packages.
Hardware coverage refers to the hardware IDs found in Dell's driver packs. The tests did not
include installing the drivers on physical machines. All dates are in 2026, and each section below
keeps the details of its test as it was run.

| What | Date | Models | Result |
|---|---|---|---|
| [DCU comparison](#dcu-comparison-latitude-5440) | 18 Dec | Latitude 5440 | DCU lacked the chipset software the support page lists |
| [Choice of the newest release](#the-newest-release-on-eight-models) | 18 Dec | 8 | 3–13 faults per model before, 0 now |
| [Full build](#a-full-build-latitude-5440) | 18 and 21 Dec | Latitude 5440 | 27 of 27 components, 6.7 GB WIM |
| [Product lookup](#product-lookup-nine-models) | 19 Dec | 9 | A product chosen for all nine |
| [BIOS](#bios-catalog-against-the-support-page) | 19 Dec | 8 | Same versions, all hashes matched |
| [Version formats](#version-formats-on-six-models) | 22 Dec | 6 | Zero-padded version numbers handle the different lengths |
| [Non-DUP file](#file-that-is-not-a-dell-update-package-latitude-5430) | 22 Dec | Latitude 5430 | Left out; 24 of 24 components |
| [Drivers only in the pack](#drivers-only-in-the-driver-pack-latitude-5430) | 22 Dec | Latitude 5430 | All five are older releases |
| [Configuration Manager](#configuration-manager-latitude-5430) | 22 Dec | Latitude 5430 | Created and distributed in two labs |
| [Configuration Manager and report](#configuration-manager-and-report-dell-pro-14-plus-pb14250) | 23 Dec | Dell Pro 14 Plus PB14250 | 27 drivers; the renamed graphics pair led to the same INF rule |
| [Report, OptiPlex 7080](#report-optiplex-7080) | 23 Dec | OptiPlex 7080 | One driver lost in the merge, fixed; the driver pack check added two older Intel Ethernet drivers |
| [Report, Pro Max 16 Plus](#report-pro-max-16-plus-mb16250) | 23 Dec | Pro Max 16 Plus MB16250 | The package had an older graphics driver than the driver pack for the model's own device, which led to the rule per hardware ID |
| [Reports, two new models](#reports-pro-micro-plus-qbm1250-and-precision-7680) | 23 Dec | Pro Micro Plus QBM1250, Precision 7680 | Every finding fixed by a rule or explained; no driver of the driver pack lost |
| [Reports, the night of 23–24 December](#reports-the-night-of-2324-december) | 23–24 Dec | 17 new models, 4 run again | All checked model IDs covered. Four models had an older graphics driver than the pack |
| [Dry run of the pack rules](#dry-run-of-the-pack-rules-23-models) | 24 Dec | 23 models | Comparison of coverage rules using saved reports |
| [Reports with the rule per hardware ID](#reports-with-the-rule-per-hardware-id-2425-december) | 24–25 Dec | 29: 14 of the dry run's 23 and 6 new on DAT01, the other 9 on their CSV files | No missing or older driver found for the model-specific IDs checked |
| [Several models in one run](#several-models-in-one-run) | 25–26 Dec | Latitude 7450, 5430, 5440 | The same reports as one model per run; a model whose support page fails stops no other, in the window as headless; a build of two models to Configuration Manager runs through |
| [The toggle off against upstream](#the-toggle-off-against-upstream) | 25 Dec | Latitude 7450, ThinkPad T14 Gen 5 | Lenovo Latest and the driver pack the same as upstream; Dell Latest differs only by the version fix |
| [Driver pack that did not extract](#driver-pack-that-did-not-extract-dell-pro-14-plus-pb14250) | 28 Dec | Dell Pro 14 Plus PB14250 | The pack is now extracted as a DUP is, and a pack that cannot be read makes the build incomplete |
| [Rebuild of 13 models](#rebuild-of-13-models) | 28–29 Dec | 13 models | 11 driver packages built; CP3D4 extracted on the second pass. Two faults found and fixed: an application DUP counted as failed, and a model name with two products |
| [Automated tests](Technical.md#changes-for-merging) | Every change | – | 285 checks in eight test files, run offline in Windows PowerShell 5.1 and PowerShell 7 |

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
whole run) stopped it.

On 26 December 2026 the same was tried in the tool's window, driven with Windows UI Automation in the
signed-in session: Dell, Windows 11 26H2, x64, Configuration Manager, Drivers, with the Latitude 5430
and 5440 ticked (*2 of 296 selected*) and **Build Package** clicked, and the support page again made
to fail for the 5430. The 5430 stopped after 18 seconds with *Could not read Dell's support page for
Latitude 5430: Dell's support site lists no downloads for no-such-product*. The same run went straight
on to the 5440: Edge was started again (off screen, its signature checked), the product was found
(*latitude-14-5440-laptop*), and the package was built from 27 of 27 files, scanned by Defender with
no threats, created and distributed in Configuration Manager. The window ended after 39 minutes with
*Build finished with errors: 1 of 2 succeeded, 1 failed*, the 5430 marked *Failed* with the reason and
the 5440 *Updated*. The headless build at that time ended with exit code 0 and *Build completed
successfully* when one model failed. It now ends with exit code 3 and the same count as the window
([exit codes](Troubleshooting.md#how-do-i-check-a-headless-run)), which `Tests/HeadlessExitCode.Tests.ps1`
checks with a stand-in for the module.

Later on 26 December 2026 a headless build to Configuration Manager of the Latitude 7450 and 5430, both
real, ran through to the end in 53 minutes, now that the lab's time limit for the scheduled task
follows the number of models (190 minutes for two). Both packages were created and distributed to
the distribution point: *Drivers - Dell Latitude 5430 - Windows 11 x64* (24122026) and *Drivers -
Dell Latitude 7450 - Windows 11 x64* (25122026), the latter the one whose copy to the site was cut
off the day before. Both WIM files in the package source share passed `wimlib-imagex verify` (5.6 GB
and 13.6 GB of file data), and no path in either WIM names the other model. The 5430's reports, and
the hardware ID report of the 7450, were byte for byte the same as those of the earlier runs. The
7450's driver report differed from the day before only in two Dell Wireless WWAN drivers of the 7450
itself, whose source swapped between *DCU and support page* and *Support page* as Dell Command
Update's catalog changed overnight: nothing of one model came into the other's package or report.

### The toggle off against upstream

On 25 December 2026 the lab machine ran upstream's `master` (aa79f7f, the base of this branch) and
this branch with the toggle off, one after the other with the same settings (Download Only, Windows
11 26H2, for Lenovo 25H2 as its catalog has no 26H2). Upstream ran in an empty temp folder and this
branch after it in the same folder, so that what it does with an earlier build's files shows.

| Build | Upstream | This branch, toggle off |
|---|---|---|
| Dell Latest, Latitude 7450 | 31 DUPs, 2,684 files, 6.8 min | The same DUPs but two: Intel Bluetooth YH9JW 23.160.0.9 (A49) instead of MRWGY 23.150.0.3 (A48), and the Snapdragon X12 firmware 5873G 6.1.5.43 (5825e) instead of X7KP1 1.0.22.31 (5826e), both by [the version fix](Technical.md#intel-bluetooth-on-dell-pro-14-plus-version-against-date). Since that fix compares numbers only within one product, the modem is chosen by date, as upstream (a test, not run again on the machine). Every DUP downloaded again; upstream's two DUPs were left in the folder, not removed. No report. 6.9 min |
| Dell driver pack, Latitude 7450 | 7GMJT A11 (1.5 GB) | The same file; both tools keep a pack whose size matches (the tool's own cache check) |
| Lenovo Latest, ThinkPad T14 Gen 5 21ML/21MM | 27 packages, 2,069 files | The same 27 packages and files, every one downloaded again |

The two Snapdragon X12 DUPs are for different modems (5825e and 5826e) that DCU's name grouping
puts in one driver, upstream as here, so one of them is always left out. Both now keep the one
with the later date.

The merge cases are kept as tests in `Tests/DellSupportPageMerge.Tests.ps1`, the download checks
in `Tests/DellDownloadChecks.Tests.ps1`, the web page in `Tests/DellHtmlReport.Tests.ps1` and the
kept files in `Tests/KeptDownloads.Tests.ps1`. All four pass in Windows PowerShell 5.1. The second
start of Edge is tested in `Tests/EdgeStartRetry.Tests.ps1`, run in PowerShell 7 so far. They also
pass in PowerShell 7 on Linux. No package has been checked against [real hardware](../../DELL-SUPPORT-PAGE.md#known-limitations).

## Technical appendix

Choose a comparison from the [test results](#test-results), then expand its details for the full data.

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
| Version against date | 48 pairs. In 35, Dell's revision agreed with the version number ([Bluetooth](Technical.md#intel-bluetooth-on-dell-pro-14-plus-version-against-date) is one). In 5 the revision was the same. The other 8 are not one driver: DCU's grouping puts Dell Wireless 5826e (`1.0.x`) and 5934e (`0.1.0.x`) together, while the support page lists two drivers, which the merge keeps |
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

SystemIDs 0B04 and 0B05. The [Customer Kit Tool](Technical.md#customer-kit-tool-files-that-are-not-dell-update-packages)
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

On 28 December all four rows still said *Only in driver pack - not in package*, which read as gaps.
They now say what the comparison found: 78FNP, 904JJ and 98DKH *Covered by the package - not
needed*, and D4RPV *Not needed - left out on purpose*, with its five IDs by reason (`DEV_D270`,
which the package's newer `heci.inf` no longer lists, and four iCLS and DAL software components).

</details>

### Driver pack that did not extract, Dell Pro 14 Plus PB14250

<details>
<summary>Build of 28 December 2026</summary>

The pack CP3D4 A09 passed its MD5 and Dell's signature, but its own extractor returned exit code 1
after ten seconds, and the build published the package without the pack's additions. The same
file extracted in the build of 24 December, when W8X2C from it added Intel graphics for eight
hardware IDs, among them `DEV_B640` and `DEV_7D60`; the package of 28 December had no graphics INF
for them. The pack is now extracted as a DUP is (Dell's log, a second pass through a short working
folder, 7-Zip), and a pack that still cannot be read makes the build incomplete, so a deployed
package is kept. The cause of the exit code was not found before the change.

</details>

### Rebuild of 13 models

<details>
<summary>Build of 28 December 2026</summary>

Thirteen Dell models were rebuilt to Configuration Manager in one run of five hours, with each
model's temporary files removed when the model was done
([#1049](https://github.com/maurice-daly/DriverAutomationTool/pull/1049), *Clean after each model*). 11 driver packages and 12 BIOS packages were built, and between 17
and 30 GB was freed after each model, so the temporary storage never ran short.

- **Dell Pro 14 Plus PB14250:** the driver pack CP3D4 that [did not extract](#driver-pack-that-did-not-extract-dell-pro-14-plus-pb14250)
  extracted on the second pass, through a short working folder (exit code of the first pass 0,
  407 INF files, 24 drivers).
- **OptiPlex 7000:** the build was incomplete, so the existing package was kept. The *Dell
  Watchdog Timer Driver* KDC02 holds an installer and no driver. On this machine Dell's helper could
  not write to staging (*User does not have write permission to extraction directory*), as for 89
  other DUPs in the run. The second pass unpacked the installer, but the files were thrown away with
  the work folder because they had no INF, so the DUP was not recognised as an application and
  counted as a failed extraction. On machines where the first pass can write to staging, it was
  left out as an application and the driver pack's driver was packaged. **Fixed:** the second pass
  keeps its files when staging is empty, so the same check decides.
- **Pro Micro Plus QBM1250/Dell Pro Micro QCM1250:** the catalog names two products in one model,
  and the support site lookup searched for the whole name, so it found no product (*Products tried:
  none*). **Fixed:** each name is looked up, and the SystemIDs pick the product, as for any model
  with several products.

Both fixes are covered by `Tests/DellExtractApplicationPayload.Tests.ps1`.

On 29 December both models were built again with the fixes, and both packages were created and
distributed. On the OptiPlex 7000, KDC02 was left out as an application (three files, no INF) and
the driver pack's RWM04 was packaged for `ROOT\WDT`. The Pro Micro name found both products, which
matched the model's BIOS and 59 of 72 downloads alike; *Dell Pro Micro QCM1250* was used. Its
driver pack 8CNXD extracted on the second pass, KDC02 was taken from the pack, and W8X2C added
Intel graphics for two hardware IDs. No report of the two had a driver pack driver left uncovered.

</details>

### Configuration Manager, Latitude 5430

<details>
<summary>Two lab builds, 22 December 2026</summary>

**First lab:** a *Drivers Pilot* package, from a workstation that is not the site server. The first
build after the [Customer Kit Tool](Technical.md#customer-kit-tool-files-that-are-not-dell-update-packages) fix
was skipped as unchanged: the incomplete build before it had fingerprinted the same 24 components
(see [How it works](../../DELL-SUPPORT-PAGE.md#how-it-works)). With *Force Rebuild of Current Version*:

- 24 of 24 components were downloaded and staged their drivers (265 INF files), in 13 minutes.
- The WIM was 1.79 GB.
- The package was created, moved to *Driver Packages\Dell* and distributed.
- Both reports gave the same result for the five driver pack drivers as in the VM.

**Second lab,** the same evening: a *Drivers* package from a dedicated Windows 11 workstation with
the Configuration Manager console, build type *Configuration Manager* and the support page on. It
was created and distributed in 16 minutes. The two
[report screenshots](../../DELL-SUPPORT-PAGE.md#understanding-the-report) are from that build.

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

The check of the report found the [renamed graphics pair](Technical.md#how-the-newest-release-is-chosen):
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
| 151 driver pack IDs not in the package: NVIDIA HV7FV (74 IDs of other Dell models), and older chipset, Bluetooth, Wi-Fi and Intel ME releases | NVIDIA not counted. The six older releases are [replaced](Technical.md#driver-pack-coverage), and the IDs they have and the newer lack are noted on the newer rows |

The ratings were *Critical*, *Recommended* and *Optional* (Dell USB Smartcard Keyboard) on the
support page, and *Urgent* in DCU.

The report took 34 minutes the first time. Run again with the [kept files](Technical.md#downloads), on a VM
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
| **An older Intel ME is added next to the newer**, on seven models: D4RPV 2435 (Latitude 7430, 7330, 5430, Precision 7670), WR6M5 2412 (OptiPlex 7000), 3XG3X 2345 (Precision 7560) and M9F9W 2514 (Latitude 7340), next to M6WYJ 2613. They share 8 INF files with M6WYJ and have 2 to 5 IDs M6WYJ lacks: `PCI\VEN_8086&DEV_D270`, which the newer `heci.inf` no longer lists, and software components (`SWC\…`) of iCLS and DAL. 170 to 177 of their 172 to 182 IDs are in M6WYJ | Not changed: the pack driver is not linked to M6WYJ by name, so the [replaced rule](Technical.md#driver-pack-coverage) does not apply. Two Intel ME releases are packaged, and Windows picks the newer for the shared IDs |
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

The fourth dry run (24 December, evening) is the rule of [step 3 to 5](Technical.md#driver-pack-coverage):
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
[is started once more](Troubleshooting.md#when-the-support-page-cannot-be-read) before the model fails.

**Six models the rule was not built on:**

| Model | SystemID | Code | Drivers packaged | From the driver pack | Findings |
|---|---|---|---|---|---|
| Pro Tower QCT1255 (AMD, NVIDIA, desktop, 2025) | 0D56, 0E6B | 0 | 11 | – | None |
| OptiPlex 5090 (2021) | 0A54, 0A55 | 0 | 23 | DTPC3, RVRV0, TD5RJ, V7D59, VTN7J, and RWM04 for the Watchdog DUP | None. Extra drivers of the kinds the rule accepts: Intel graphics children (`VIDEO\INTC_CTA`), AMD `ROOT\AMDLOG`, an older Wi-Fi (`Netwtw04.INF`), chipset, Realtek card reader |
| XPS 14 9440 (NVIDIA) | 0C6B | 0 | 28 | P6T89 (Intel graphics 8991 for `DEV_7D60` with the model's SUBSYS, which 4NMCR 9150 lacks) | One own device gets an older extension INF: Cirrus `CsGMMuteExt.inf` 1.0.0.22 (KYG9X) against the pack's 1.0.8.0 (09R04), `SNDW\…&SUBSYS_0C6B1028`. By the INF dates 1.0.8.0 (2024-01-16) is the older one, as Windows ranks it, so the report of 25 December with the rule for extension INFs keeps KYG9X alone ([limitations](../../DELL-SUPPORT-PAGE.md#known-limitations)). Four Intel graphics releases are packaged; Windows picks 9150 |
| Pro 13 Premium PA13250 (2025) | 0CE3 | 0 | 24 | – | None |
| Pro 16 Plus PB16255 (AMD) | 0D4D, 0D4E, 0D4F, 0D65 | 0 | 17 | 4GJF8 (AMD NPU, Dell's `SUBSYS_0X0E65…`, as on the PB14255) | None |
| Precision 3591 (NVIDIA RTX Ada) | 0CBB | 0 | 33 | W8X2C (Intel graphics for `DEV_7D60` with the model's SUBSYS, newer than the package's) | None |
