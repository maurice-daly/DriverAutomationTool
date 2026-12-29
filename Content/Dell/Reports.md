# Reading Dell driver reports

[← Dell guide](../../DELL-SUPPORT-PAGE.md) · [Troubleshooting](Troubleshooting.md) · [Technical](Technical.md) · [Validation](Validation.md)

[HTML](#the-report-as-a-web-page) · [Driver CSV](#driver-csv) · [Hardware ID CSV](#the-hardware-id-report) · [Drivers found only in the pack](#drivers-only-in-the-driver-pack)

DAT writes the first CSV and HTML report after comparing the sources. After extraction it updates
both files and adds the hardware ID CSV. If DAT skips an unchanged build, the initial report has
no hardware IDs. [How to regenerate them](Troubleshooting.md#why-are-hardware-ids-missing).

## The report as a web page

Open `<model>_<OS>_<time>.html` in a browser. The file works offline and can be shared on its own.
[View the Dell Pro 14 Plus example](../../DELL-SUPPORT-PAGE.md#example-dell-pro-14-plus-pb14250) · [Open its web page](../Reports/Pro14PlusPB14250_Windows11_20261228-194910.html)

The three source counts add up to the number of drivers in the package.

- **From DCU** includes releases available from both DCU and the support page. The breakdown
  compares them with the driver pack and distinguishes newer releases, drivers missing from
  the pack and matching releases.
- **From the support page** counts updates to DCU releases and drivers missing from DCU.
- **Taken from the driver pack** counts drivers DAT added from Dell's pack.

The report also shows rows left out and the driver pack version and date.
Select *Only rows where the sources differ* to focus on changes.

- **Green** means DAT used files from this source. **Red** means this source lacks the driver.
- **Yellow** means DAT selected other files. Dell can keep a release ID across revisions.
  When the driver pack cell says *replaced by &lt;id&gt; (same release ID)*, compare the two INF
  versions. DAT used the downloaded Dell Update Package (DUP) instead of the pack's copy.
- Search for a hardware ID or filter for IDs missing from the package.

## Driver CSV

Open `<model>_<OS>_<time>.csv`. When the pack is available, the first row describes the pack
itself. Each subsequent row records a driver and the decision DAT made.

| Column | Content |
|---|---|
| `Category`, `Driver` | The driver |
| `Included` | `Yes` or `No`: whether the package has this driver (a `No` row says why). Empty on the driver pack's own row |
| `Included_Id`, `Included_Version`, `Included_ReleaseDate` | The release the package got. On a row that is left out for a newer release (*Older release on support page*, *Same INF files*, *Covered by a newer release*), the newer release it got instead; on a row of a driver only in the driver pack (*Covered by the package*, *Not needed*, *Only in driver pack*), the components that cover its hardware IDs |
| `Included_Importance` | Dell's rating of that release: the support page's, else DCU's |
| `Included_Source` | Where that release comes from: `DCU`, `Support page`, `DCU and support page` for the same release, or `Driver pack` |
| `Included_File` | Its file |
| `Result` | `Same release`, `Support page newer`, `DCU newer - DCU kept`, `Only on support page - added`, `Only in DCU - kept`, `From the driver pack - the DUP holds no driver`, `From the driver pack - hardware the package lacks`, `From the driver pack - newer extension INF`, `Older release on support page - left out`, `Same INF files as a newer release - left out`, `Covered by a newer release - left out`, `Not a Dell Update Package - left out`, `No driver files (an application) - left out`, `Covered by the package - not needed`, `Not needed - left out on purpose`, or `Only in driver pack - not in package` |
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

![The report for Precision 7680](../Screenshots/DellSupportPageReport.png)

The report for the Precision 7680 of 28 December 2026 (its left part: what the package got and how
it was decided). The two older NVIDIA releases are left out for the same INF files as 0WMKR, and the
older Intel graphics release because the support page lists it next to T4V0G; on those rows
`Included_Id` is the newer release. Two drivers only in the driver pack are *Covered by the package -
not needed*: every hardware ID of theirs is in the package, here in newer releases. The last two
rows, YH9JW and TH1TK, come from the driver pack for hardware the package has no driver for.
`Included_Importance` is Dell's rating, *Optional* for the smartcard keyboard.

## The hardware ID report

A second CSV, `<model>_<OS>_<time>_HardwareIds.csv`, has one row per hardware ID: `HardwareId`,
`Source` (`Driver pack` or `Package`), `Release_Id`, `Inf`, `Inf_Version`, `Inf_Date`
(`yyyy-MM-dd`) and `Included` (`Yes` when an INF in the package lists the ID). An ID that an INF lists
in several sections is one row. Filter on a hardware ID from Device Manager to see which INF in the
driver pack and in the package installs on it.

It is a separate file because one driver can list thousands of IDs (the DisplayLink dock driver
lists over 4,000) and a spreadsheet cell holds 32,767 characters.

![The hardware ID report for Precision 7680, filtered](../Screenshots/DellSupportPageHardwareIds.png)

Filtered on four IDs. The Intel HID Event Filter (`ACPI\INTC1070`) is in the driver pack as 2.2.2.1
and in the package as 2.2.2.18, and the Meteor Lake chipset ID (`DEV_7E7F`) is in both. The
Bluetooth UART `ACPI\INT33E0` and the Panther Lake `DEV_E35D` are in the package only because the
driver pack's YH9JW and TH1TK were [added for them](Technical.md#driver-pack-coverage): no DCU or
support page release in the package lists them. Intel dates its chipset INF files 1968-07-18, so
that any other driver for the same device wins over them.

## Drivers only in the driver pack

A driver that neither the support page nor DCU links to is compared with the package by hardware ID,
as Windows chooses a driver by hardware ID:

- **Covered by the package - not needed:** every ID is covered by the package, usually by a newer
  release of the same driver that Dell published under a new release ID. The note names the
  components that cover it.
- **Not needed - left out on purpose:** some IDs are not in the package, but every one of them has
  a reason that no rule brings a driver in for: a newer INF of the same name in the package no
  longer lists it (Dell dropped it), it is a software component (`SWC\...`, which exists only when
  a driver creates it), or it is another Dell model's (`SUBSYS_<SystemID>1028`). The note gives
  the number and the IDs for each reason. Intel ME D4RPV on Latitude 5430 is one: its newer
  release M6WYJ dropped `PCI\VEN_8086&DEV_D270`, and four of its IDs are iCLS and DAL software
  components.
- **From the driver pack - hardware the package lacks:** it is
  [taken from the driver pack](Technical.md#driver-pack-coverage).
- **Only in driver pack - not in package:** IDs the package lacks with none of these reasons. The
  log and the note warn about it: check whether a device needs this driver.

All of these rows have `Included` `No`, and their IDs are listed in the hardware ID report.

## Report language

DAT requests English from Dell and uses language-independent codes for category and importance.
Driver names retain the language Dell returned. DAT logs a language change and uses release IDs,
file names and versions to match drivers.
