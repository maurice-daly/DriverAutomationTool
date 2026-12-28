<#
    Tests for the CVE check when the startup connectivity check found a feed's host unreachable:
    the feed is not downloaded (the cached copy is used when there is one), and the startup check
    probes CISA and NVD when the CVE check is on and records the hosts that did not answer.
    Plain PowerShell, no Pester needed. Runs offline in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\CveFeedUnreachable.Tests.ps1
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
$needed = 'Get-DATCachedSecurityData', 'Test-DATHostMarkedUnreachable'
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($needed -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

$dataDir = Join-Path ([System.IO.Path]::GetTempPath()) ("DATCveTest_" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dataDir | Out-Null
function Get-DATSecurityDataDirectory { $dataDir }
$script:log = [System.Collections.Generic.List[string]]::new()
function Write-DATLogEntry { param($Value, $Severity) $script:log.Add("$Value") }
function Set-Unreachable([string]$HostName, [bool]$Unreachable) {
    [System.AppDomain]::CurrentDomain.SetData("DAT.UnreachableHost|$HostName", $(if ($Unreachable) { $true } else { $null }))
}

try {
    $script:fetches = 0
    $fetch = { $script:fetches++; @('CVE-2026-0001') }

    # Host not marked: downloaded as before
    Set-Unreachable 'feed.example.test' $false
    $data = Get-DATCachedSecurityData -Name 'feed-a' -SourceHost 'feed.example.test' -Fetch $fetch
    Assert-That ($script:fetches -eq 1 -and @($data) -contains 'CVE-2026-0001') 'a reachable host is downloaded from'

    # Marked unreachable, no cached copy: skipped without a download
    Set-Unreachable 'feed.example.test' $true
    $script:fetches = 0; $script:log.Clear()
    $data = Get-DATCachedSecurityData -Name 'feed-b' -SourceHost 'FEED.example.test' -Fetch $fetch
    Assert-That ($script:fetches -eq 0 -and $null -eq $data) 'an unreachable host is not downloaded from, whatever the case of the name'
    Assert-That (@($script:log | Where-Object { $_ -like '*not reachable in the startup connectivity check*feed-b skipped*' }).Count -eq 1) 'the skip is logged'

    # Marked unreachable, an old cached copy: the copy is used
    $old = [ordered]@{ FetchedUtc = (Get-Date).ToUniversalTime().AddDays(-3).ToString('o'); Data = @('CVE-2025-0002') }
    $old | ConvertTo-Json -Depth 4 -Compress | Set-Content -LiteralPath (Join-Path $dataDir 'feed-a.json') -Encoding UTF8
    $script:fetches = 0
    $data = Get-DATCachedSecurityData -Name 'feed-a' -SourceHost 'feed.example.test' -Fetch $fetch
    Assert-That ($script:fetches -eq 0 -and @($data) -contains 'CVE-2025-0002') 'an unreachable host: the cached copy is used, whatever its age'

    # No -SourceHost (a caller not changed): as before
    $script:fetches = 0
    $null = Get-DATCachedSecurityData -Name 'feed-c' -Fetch $fetch
    Assert-That ($script:fetches -eq 1) 'without -SourceHost the feed is downloaded as before'
    Set-Unreachable 'feed.example.test' $false

    # The CISA and NVD feeds name their hosts
    $text = Get-Content -Raw -LiteralPath $psm1
    Assert-That ($text.Contains("-Name 'cisa-kev' -MaxAgeHours `$maxAge -SourceHost 'www.cisa.gov'")) 'the CISA catalog names www.cisa.gov'
    Assert-That ($text.Contains("-MaxAgeHours `$maxAge -SourceHost 'services.nvd.nist.gov'")) 'the NVD queries name services.nvd.nist.gov'

    # The startup check probes them when the CVE check is on, and records what did not answer
    $ui = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\Driver Automation Tool\UI\MainApplication.ps1')
    Assert-That ($ui.Contains("URL = 'https://www.cisa.gov'") -and $ui.Contains("URL = 'https://services.nvd.nist.gov'")) 'the startup check lists CISA and NVD'
    Assert-That ($ui.Contains('[bool](Get-DATSecuritySettings).CveCheckEnabled')) 'they are probed only when the CVE check is on'
    Assert-That ($ui.Contains('SetData("DAT.UnreachableHost|$connHost"')) 'the startup check records the hosts that did not answer'
} finally {
    Remove-Item -LiteralPath $dataDir -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failed -gt 0) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
