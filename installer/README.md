# MSI release and validation notes

## Package and operations

| Setting | Intended behavior |
| --- | --- |
| Scope and architecture | Per-machine x64; installs under `%ProgramFiles%\Driver Automation Tool`. DAT itself requires administrator privileges. This MSI does not provide per-user or native Arm64 installation. |
| Identity | Product name and publisher: `Driver Automation Tool`; version: manifest's first three numeric components; stable upgrade code. |
| Discovery | MSI-managed Add/Remove Programs entry, product code and version; icon, support link, homepage, documentation and release URL are configured. |
| Shortcuts | Start menu and public desktop shortcuts launch the graphical tool with elevation. |
| Operations | MSI install, repair, major upgrade and uninstall are intended to work through Windows Installer; quiet deployment uses `/qn /norestart`. |
| Application mode | MSI quiet mode suppresses installer UI only. It does not start DAT or configure scheduled/headless builds. |
| Data | Uninstall preserves DAT settings, generated data, custom paths and scheduled tasks. |
| Updates | In-place ZIP self-updates are disabled for MSI installations; install a newer approved MSI separately. |

These are configuration and design intentions. A disposable hosted runner
checks the MSI lifecycle for pull requests; a passing run applies only to
that tested revision. Interactive UAC, shortcut launches,
and management-system detection need separate validation before production use.

## Versioning and build

The MSI `ProductVersion` is derived from the DAT module manifest's numeric
`MAJOR.MINOR.PATCH` version. A SemVer prerelease or build-metadata suffix does
not change that MSI version. Consequently, prerelease tags sharing the same
numeric version can produce MSIs with the same `ProductVersion`. The build
configures Windows Installer to reject another ProductCode with the same or a
newer numeric version, rather than treating it as an upgrade. Increment the
numeric version when shipping a new release; an equal-version rebuild is not
an upgrade.

Pull request builds are configured to run a silent lifecycle smoke test on a
disposable GitHub-hosted runner. The test builds an earlier-version fixture and
checks install, upgrade, repair, Add/Remove Programs metadata, shortcuts,
uninstall, and preservation of settings and ProgramData markers. It also checks
the registered Windows Installer cache, reinstalls the same MSI, observes
repair without the original source, and repairs and re-caches from that exact
source. Require a successful runner execution for the revision being evaluated;
the test also attempts a same-version install with a distinct ProductCode and
injects a test-only failure after removal of the prior version, checking
rollback of installed file hashes, product registration, shortcuts and shared
test markers. It also checks that the older fixture rejects a downgrade. The
test exercises an upgrade with a locked launcher and records the exit code; it
uses distinct launcher bytes for the older fixture and checks either immediate
replacement or a pending replacement containing the current launcher. It does
not check post-reboot completion or interactive elevation and UAC.

The UpgradeCode identifies the product family and must remain stable for major
upgrades. The ProductCode identifies a product release; the PackageCode
identifies an MSI package. Windows Installer registers these identities when
installing; there is no central GUID reservation. Different builds can have
different ProductCodes even when their numeric versions match. Equal-version
packages are not major upgrades, and a distinct ProductCode is configured to be
rejected. Publish and retain one exact artifact per release; repairing or
reinstalling that exact MSI is a separate maintenance operation.

The build adjusts the unsigned MSI database before scanning: the detect-only
upgrade range includes its lower bound, and `RemoveExistingProducts` runs just
after `InstallInitialize` so removal participates in rollback. It assigns a
new PackageCode after the database change. The build rejects unexpected input
table layouts instead of silently applying these changes. Validate a passing
hosted-runner lifecycle on the specific release revision, and sign and validate
the final artifact before publication.

Pull requests affecting the application, installer or MSI
tests run the regression harnesses and build an unsigned MSI. Tag pushes
matching `v*` and manual dispatches also build; only tag runs publish releases.
Release tags must point to a commit reachable from `master` and match the
manifest's numeric version. The workflow pins
and SHA-256 verifies Master Packager Dev 2.4.0 before building. Defender scans
the unsigned MSI. The workflow does not submit installer contents to external
scanning or signing services.
Release checksums use the published MSI filename. The workflow currently
produces unsigned packages; an approved signing process and validation of the
final signed artifact are required before treating them as production-ready.
Automatic unsigned release creation is blocked unless the repository owner
explicitly sets `DAT_ALLOW_UNSIGNED_RELEASE` to `true`. Even with this opt-in,
the workflow creates only a draft release; it does not sign the MSI.
Immediately before release creation, the workflow checks that the current tag
still resolves to the commit that was built. Protect release tags against
changes: this check cannot prevent a tag from moving after it runs.

The package is configured for a per-machine x64 install, with Start menu and
public desktop shortcuts, an icon, a branded install-dialog description, and
Add/Remove Programs metadata. DAT requires administrator privileges to run;
a per-user installation would not remove that requirement. The MSI marks the
installation as MSI-managed, disabling the standalone in-place updater and
directing administrators to the releases page for approved MSI updates. Its
version check compares the source version, not MSI release availability.
The upstream API configuration contains authentication material and is not
bundled; on a fresh machine without a cached configuration, API-dependent
features may be unavailable when the configuration cannot be downloaded.
This requires a maintainer-approved configuration design. The smoke test checks
the generated MSI and selected Add/Remove Programs values on the runner.

Uninstall is intended to remove MSI-managed files and shortcuts only. It does
not deliberately delete DAT's HKLM settings, ProgramData, generated packages,
custom storage or scheduled tasks. These can be shared with other deployments;
administrators should assess dependencies before manually removing them.

Windows Installer supports optional logging for each operation. For example:

```powershell
msiexec.exe /i "DAT.msi" /qn /norestart /l*v "C:\Temp\DAT-install.log"
msiexec.exe /fa "DAT.msi" /qn /norestart /l*v "C:\Temp\DAT-repair.log"
msiexec.exe /x "{PRODUCT-CODE}" /qn /norestart /l*v "C:\Temp\DAT-uninstall.log"
```

Replace the product code with the installed MSI's product code and ensure the
log directory exists. Use `/l*` instead of `/l*v` for non-verbose logging.
Logging is not enabled automatically by this package.

Windows Installer manages its own cache, normally `%windir%\Installer`; do not
copy files there or delete its contents. Its registered source list normally
starts with the original MSI location. A cache entry does not guarantee that
the file payload is available for offline repair, so retain the exact released
MSI in a trusted, access-controlled location. With that original source
available, `msiexec /fvomus "DAT.msi" /qn /norestart /l*v "C:\Temp\DAT-recache.log"`
requests repair and re-caching. Do not use the `v` option for first install.
`REINSTALLMODE=vamus` additionally forces every file to be reinstalled; it is
not the default and may overwrite newer files. Re-caching does not guarantee
recovery from a damaged or missing Windows Installer cache.

The MSI sets `REBOOT=ReallySuppress` and
`MSIRESTARTMANAGERCONTROL=DisableShutdown`. Windows Installer can detect files
in use but is not configured to close applications via Restart Manager. A
suppressed restart can still be required. Deployment systems should interpret
`3010` as success requiring restart, `1641` as success with restart initiated,
and `1618` as another installation in progress. The hosted locked-file test
observed 3010, but post-restart completion still requires testing.

Installer-related pull requests build an unsigned MSI on GitHub-hosted Windows
runners. They do not publish a release. The
uploaded unsigned artifact is untrusted PR output and is not a release.
The guards in a pull request's workflow cannot defend against someone who can
modify that workflow and is trusted to run same-repository workflows with
secrets. Protect workflow changes and restrict that access; fork pull requests
receive GitHub's reduced token permissions and no repository secrets by default.

The Defender gate fails if signature update, scan, or threat-history retrieval
fails. For the observed signature-update RPC failure, or a specific WMI
provider failure, a GitHub-hosted runner attempts at most one signed Defender
WMI schema registration and retries the failed operation once. If that retry
reports Defender service-unavailable (`0x800106ba`), the runner starts
`WinDefend` only when it is stopped, then retries the signature update once;
it never restarts a running service. The update, original scan, and
threat-history check must all succeed; registration or service-start success
alone is never treated as a successful scan. Schema registration or starting
the service may not resolve the runner failure.
