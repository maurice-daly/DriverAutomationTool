# MSI release and validation notes

The MSI `ProductVersion` is derived from the DAT module manifest's numeric
`MAJOR.MINOR.PATCH` version. A SemVer prerelease or build-metadata suffix does
not change that MSI version. Consequently, prerelease tags sharing the same
numeric version can produce MSIs with the same `ProductVersion`; Windows
Installer may not treat one such prerelease as an upgrade to another. Do not
rely on same-version prerelease upgrades without verifying the actual installer
behavior.

Pull request builds are configured to run a silent lifecycle smoke test on a
disposable GitHub-hosted runner. The test builds an earlier-version fixture and
checks install, upgrade, repair, Add/Remove Programs metadata, shortcuts,
uninstall, and preservation of settings and ProgramData markers. These
scenarios still require a successful runner execution; the test does not cover
interactive elevation or UAC. Also test upgrades between prereleases with the
same numeric version and from prerelease to stable on a disposable system.

Release tags must point to a commit reachable from `master`. The workflow pins
and SHA-256 verifies Master Packager Dev 2.4.0 before building. Push, tag, and
manual builds require `VT_API_KEY`; any malicious or suspicious VirusTotal
finding blocks the release. The unsigned MSI artifact is uploaded only after
the successful validation steps.

The package is configured for a per-machine x64 install, with Start menu and
public desktop shortcuts, an icon, a branded install-dialog description, and
Add/Remove Programs metadata. DAT requires administrator privileges to run;
a per-user installation would not remove that requirement. The generated MSI
and actual Add/Remove Programs values still need runner validation.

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

Installer-related pull requests build an unsigned MSI on GitHub-hosted Windows
runners. They do not invoke VirusTotal or SignPath or publish a release. The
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
