# Troubleshooting Dell support page builds

[← Dell guide](../../DELL-SUPPORT-PAGE.md) · [Reports](Reports.md) · [Technical](Technical.md) · [Validation](Validation.md)

## Can I schedule a build?

Yes. Use **Run only when user is logged on** in Task Scheduler. DAT can run without its own
window, but Dell's site requires a normal Edge window. A service, SYSTEM in session 0 or a task
set to *Run whether user is logged on or not* lacks the interactive desktop Edge needs.

The GUI and headless script both read `DellLatestDriverSource` under
`HKLM\SOFTWARE\DriverAutomationTool`. Enabling the option sets it to `SupportPage`.
Selecting `DCU` or leaving the value unset keeps the [support page off](Technical.md#with-the-toggle-off).

## When the support page cannot be read

1. Find the model in the build log and failure report. For *Access Denied*, open
   [Dell Support](https://www.dell.com/support) in Edge in the same Windows session.
2. If Edge timed out, check the second attempt. After 30 seconds DAT stops only the Edge
   processes using its temporary profile, waits five seconds and retries with a new profile
   and port.
3. If the site opens but DAT still cannot read the list, check the product and Windows version.
   Dell may have changed the undocumented endpoint its site uses. To use DCU alone, explicitly
   turn the option off and rerun the model.

4. If the error says *No product on Dell's support site matches* and *Products tried: none*, the
   model's name found no product in Dell's list. Set the product code in `DellSupportProductCodes`
   (see [Which product is the model](Technical.md#which-product-is-the-model)).

DAT stops the affected model, including its BIOS package with *All*, and continues with the
remaining models. [See the multi-model test](Validation.md#several-models-in-one-run).

## How do I check a headless run?

`Start-DATHeadlessBuild.ps1` ends with an exit code that a scheduled task, ConfigMgr or a CI job
can act on:

| Exit code | Meaning |
|---|---|
| 0 | Every model succeeded. A model that completed with warnings counts as succeeded |
| 1 | The build could not start or stopped with an error |
| 2 | This version of DAT is no longer supported and must be upgraded |
| 3 | Some models failed and the others succeeded |
| 4 | Every model failed |

With 3 or 4 the output and the log end with *Build finished with errors* and the same count as the
window, for example *Completed with errors: 1 of 2 succeeded, 1 failed*. As in that count, a model
fails when its processing stops with an error. A package that is only logged as a warning, for
example *BIOS packaging failed*, does not change the exit code, so check the log for warnings too.
DAT writes the initial CSV before extraction, so its presence alone cannot confirm a completed build.

## Why are hardware IDs missing?

- **No hardware ID CSV.** Check the log for an unchanged driver set. DAT skips extraction
  after a complete, unchanged build. Select **Force Update** to rebuild and populate the IDs.
  If extraction did run, look for *The hardware IDs could not be added to the report*.
- **No driver pack data.** Look for *The driver pack could not be read*. The pack is extracted as
  a DUP is: Dell's log beside the pack (`<pack>.packlog.txt` in `Catalog\DriverPack`), a second
  pass through a short working folder, then 7-Zip, and the warning gives the exit code, the reason
  and the log. Check access to `downloads.dell.com` and review the
  [pack checks](Technical.md#the-driver-pack-and-hardware-ids). The build counts as incomplete:
  a deployed package is kept, and the next run builds again.
- **A specific ID is missing.** Copy the hardware ID from Device Manager and look it up in
  [the hardware ID CSV](Reports.md#the-hardware-id-report). Check its model and subsystem before
  concluding that the device lacks a driver. Some IDs belong to other models.

## What if a download fails?

Check the filename and reason in the failure report. For a connection reset, inspect the
[download retries](Technical.md#downloads). For a hash mismatch, DAT skips the file and records a failure.
If no hash comparison is possible, DAT requires a valid Dell signature before extracting a DUP.
Resolve the download or verification error and rerun the affected model.

To avoid downloading a large pack repeatedly, keep the temporary storage: turn off *Clean temporary storage on exit* (with [#1049](https://github.com/maurice-daly/DriverAutomationTool/pull/1049), choose *Keep temporary files*).
DAT can reuse the pack until Dell replaces it and checks the catalog hash again when available.
The Latitude 5440 pack alone took about four minutes to download (2.2 GB). The kept files take
15-20 GB per model, though, and in a rebuild on 28 December only 6 of 27 DUPs could be reused,
which saved under a minute: where builds are rare or the drive is small, leave the setting on.

## Why is an older release included?

Check `Match_Driver`, `Match_Newest` and `Note` in the [driver CSV](Reports.md#driver-csv).
An older release can cover devices missing from a newer one. For example, the Latitude 7450
kept Intel graphics files from `T43TD` for `DEV_7D60` with that model's subsystem ID.
The newer `4NMCR` lacked that match. See the [driver pack rules](Technical.md#driver-pack-coverage).
