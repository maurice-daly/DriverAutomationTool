# MSI release and validation notes

The MSI `ProductVersion` is derived from the DAT module manifest's numeric
`MAJOR.MINOR.PATCH` version. A SemVer prerelease or build-metadata suffix does
not change that MSI version. Consequently, prerelease tags sharing the same
numeric version can produce MSIs with the same `ProductVersion`; Windows
Installer may not treat one such prerelease as an upgrade to another. Do not
rely on same-version prerelease upgrades without verifying the actual installer
behavior.

Pull request builds run a silent lifecycle smoke test on a disposable
GitHub-hosted runner. It builds a previous-patch fixture, verifies install and
major upgrade, preserves DAT settings and ProgramData state during the upgrade,
tests MSI repair, checks Add/Remove Programs metadata, and verifies uninstall
cleanup. This does not test elevation or UAC interactively. Before relying on a
release, test those scenarios on a disposable Windows system, including upgrades
between prereleases with the same numeric version and from prerelease to stable.

Release tags must point to a commit reachable from `main`. The workflow pins
and SHA-256 verifies Master Packager Dev 2.4.0 before building. Push, tag, and
manual builds require `VT_API_KEY`; any malicious or suspicious VirusTotal
finding blocks the release. The unsigned MSI artifact is uploaded only after
the successful validation steps.

The MSI package includes stable upgrade identity, shortcut tooltip text,
branded install-dialog description, and Windows Add/Remove Programs metadata
for name, version, publisher, install location, help, homepage, and update links.

A true uninstall removes the DAT HKLM settings key, the default
`%ProgramData%\DriverAutomationTool` data area, and DAT-owned scheduled tasks.
Custom package/temp storage outside the default ProgramData area is not
automatically deleted. Upgrade cleanup is excluded by MSI conditions so settings
and data remain intact during upgrades.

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
