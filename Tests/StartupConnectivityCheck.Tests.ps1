<#
    Tests for the startup connectivity check in MainApplication.ps1: the endpoints are probed at
    the same time, and Entra ID and Graph only when the platform is Intune.
    Plain PowerShell, no Pester needed. Runs offline in Windows PowerShell 5.1 and PowerShell 7:
    the probe script is taken from MainApplication.ps1 and its hosts are pointed at local
    listeners that accept a connection and never answer, like a host behind a firewall that drops
    the traffic. Takes about 15 seconds.
        powershell -NoProfile -File .\Tests\StartupConnectivityCheck.Tests.ps1
#>
$ErrorActionPreference = 'Stop'
$ui = Join-Path $PSScriptRoot '..\Driver Automation Tool\UI\MainApplication.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $ui), [ref]$null, [ref]$null)
$call = $ast.FindAll({ param($n)
    $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
    "$($n.Expression)" -eq '$connPS' -and "$($n.Member)" -eq 'AddScript' }, $true) | Select-Object -First 1
$probeText = $call.Arguments[0].ScriptBlock.Extent.Text
$probeText = $probeText.Substring(1, $probeText.Length - 2)   # the body, without the outer braces

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}
Assert-That ($null -ne $call) 'the startup check runs its probes through $connPS.AddScript'

# One silent listener per host, so .NET's connection limit per host plays no part
$listeners = @{}
$hosts = [regex]::Matches($probeText, "URL = '(https://[^']+)'") | ForEach-Object { $_.Groups[1].Value }
foreach ($h in @($hosts) + 'authority', 'graph') {
    $l = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
    $l.Start(64)
    $listeners[$h] = $l
}
$local = { param($h) "http://127.0.0.1:$($listeners[$h].LocalEndpoint.Port)/" }
foreach ($h in $hosts) { $probeText = $probeText.Replace("'$h'", "'$(& $local $h)'") }

function Invoke-Check([string[]]$AllowedOEMs, [bool]$IncludeIntune, [bool]$IncludeCve = $false) {
    $state = [hashtable]::Synchronized(@{ Current = 0; Total = 0; Url = ''; Done = $false; Results = $null })
    $rs = [runspacefactory]::CreateRunspace(); $rs.Open()
    $rs.SessionStateProxy.SetVariable('ConnState', $state)
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript($probeText).AddArgument((& $local 'authority')).AddArgument((& $local 'graph')).AddArgument($AllowedOEMs).AddArgument($IncludeIntune).AddArgument($IncludeCve)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    [void]$ps.Invoke()
    $sw.Stop()
    $ps.Dispose(); $rs.Dispose()
    [pscustomobject]@{ State = $state; Seconds = $sw.Elapsed.TotalSeconds }
}

# Dell only, ConfigMgr: the shared hosts and Dell's, no Entra ID or Graph
$run = Invoke-Check -AllowedOEMs @('Dell') -IncludeIntune $false
$urls = @($run.State.Results | ForEach-Object { $_.URL })
Assert-That ($run.State.Total -eq 5 -and $urls.Count -eq 5) "5 endpoints probed for Dell without Intune (got $($urls.Count))"
Assert-That (-not ($urls -contains (& $local 'authority')) -and -not ($urls -contains (& $local 'graph'))) 'Entra ID and Graph are not probed without Intune'
Assert-That (@($run.State.Results | Where-Object { $_.Reachable }).Count -eq 0) 'a host that never answers is unreachable'
Assert-That ($run.State.Current -eq 5 -and $run.State.Done) 'progress reaches 5 of 5 and the check is done'
# One endpoint: 8 s, 0.4 s pause, 5 s. One after another this would be 5 x 13.4 = 67 s.
Assert-That ($run.Seconds -lt 25) ("all failing endpoints together took {0:N1} s, about one endpoint's time" -f $run.Seconds)
Assert-That (($urls -join ',') -eq ((@('https://raw.githubusercontent.com', 'https://github.com', 'https://api.driverautomationtool.com', 'https://downloads.dell.com', 'https://dl.dell.com') | ForEach-Object { & $local $_ }) -join ',')) 'results keep the order of the list'

# Intune platform: Entra ID and Graph are probed
$run = Invoke-Check -AllowedOEMs @('Dell') -IncludeIntune $true
$urls = @($run.State.Results | ForEach-Object { $_.URL })
Assert-That ($urls -contains (& $local 'authority') -and $urls -contains (& $local 'graph') -and $urls.Count -eq 7) 'with Intune, Entra ID and Graph are probed too'

# CVE check on: CISA and NVD are probed too
$run = Invoke-Check -AllowedOEMs @('Dell') -IncludeIntune $false -IncludeCve $true
$urls = @($run.State.Results | ForEach-Object { $_.URL })
Assert-That ($urls.Count -eq 7 -and $urls -contains (& $local 'https://www.cisa.gov') -and $urls -contains (& $local 'https://services.nvd.nist.gov')) 'with the CVE check on, CISA and NVD are probed too'

# The caller passes whether the platform is Intune
$uiText = Get-Content -Raw -LiteralPath $ui
Assert-That ($uiText.Contains("[void]`$connPS.AddArgument([bool](`$null -ne `$cmb_Platform.SelectedItem -and [string]`$cmb_Platform.SelectedItem.Content -eq 'Intune'))")) 'the startup check is told whether the platform is Intune'

foreach ($l in $listeners.Values) { $l.Stop() }
if ($script:failed -gt 0) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
