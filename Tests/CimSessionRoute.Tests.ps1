<#
    Tests for New-DATCimSession: the way that reached a site server is remembered until DAT is
    closed, so WSMAN is not tried again (and its timeout not paid again) on every query, and WSMAN
    is skipped when the WinRM port does not answer.
    Plain PowerShell, no Pester needed. Runs offline in Windows PowerShell 5.1 and PowerShell 7,
    with New-CimSession and the port check replaced by stand-ins:
        powershell -NoProfile -File .\Tests\CimSessionRoute.Tests.ps1
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
$needed = 'New-DATCimSession', 'Get-DATCimSessionRoute', 'Set-DATCimSessionRoute'
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($needed -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

# Stand-ins. $script:works lists the ways that succeed, as 'Protocol|Name'.
$script:calls = [System.Collections.Generic.List[string]]::new()
$script:probes = [System.Collections.Generic.List[string]]::new()
$script:works = @()
$script:portOpen = $false
$script:log = [System.Collections.Generic.List[string]]::new()
function Write-DATLogEntry { param($Value, $Severity) $script:log.Add("$Value") }
function New-CimSessionOption { param($Protocol) "option:$Protocol" }
function Test-DATTcpPortOpen { param($ComputerName, $Port, $TimeoutMilliseconds) $script:probes.Add("$ComputerName`:$Port"); $script:portOpen }
function New-CimSession {
    param($ComputerName, $SessionOption, $OperationTimeoutSec, $ErrorAction)
    $way = if ($SessionOption) { "Dcom|$ComputerName" } else { "Wsman|$ComputerName" }
    $script:calls.Add($way)
    if ($script:works -contains $way) { return "session:$way" }
    throw "WinRM cannot complete the operation ($way)"
}
function Reset-Case([string[]]$Works, [bool]$PortOpen) {
    $script:calls.Clear(); $script:probes.Clear(); $script:log.Clear()
    $script:works = $Works; $script:portOpen = $PortOpen
    $global:DATUseLegacyWmi = $false
}

$server = 'site.example.test'
Set-DATCimSessionRoute -ComputerName $server -Route ''

# 1. The WinRM port is closed and DCOM works: WSMAN is not tried, and DCOM is remembered
Reset-Case -Works @("Dcom|$server") -PortOpen $false
$s = New-DATCimSession -ComputerName $server
Assert-That ($s -eq "session:Dcom|$server") 'closed WinRM port: the DCOM session is returned'
Assert-That (($script:calls -join ',') -eq "Dcom|$server") 'closed WinRM port: no WSMAN attempt is made'
Assert-That ((Get-DATCimSessionRoute -ComputerName $server) -eq "Dcom|$server") 'DCOM is remembered for the server'
Reset-Case -Works @("Dcom|$server") -PortOpen $false
$s = New-DATCimSession -ComputerName $server.ToUpperInvariant()
Assert-That (($script:calls -join ',') -eq "Dcom|$server" -and $script:probes.Count -eq 0) 'the next session goes straight to DCOM, without a port check, whatever the case of the name'

# 2. The port answers but WSMAN fails (the case in the log: about 20 s each time): paid once only
Set-DATCimSessionRoute -ComputerName $server -Route ''
Reset-Case -Works @("Dcom|$server") -PortOpen $true
$null = New-DATCimSession -ComputerName $server
Assert-That (($script:calls -join ',') -eq "Wsman|$server,Dcom|$server") 'first session: WSMAN, then DCOM'
Reset-Case -Works @("Dcom|$server") -PortOpen $true
foreach ($i in 1..5) { $null = New-DATCimSession -ComputerName $server }
Assert-That ($script:calls.Count -eq 5 -and @($script:calls | Where-Object { $_ -like 'Wsman|*' }).Count -eq 0) 'five later sessions: DCOM only, WSMAN never again'

# 3. WSMAN works: it stays the first choice, and the port is checked once per call that has no route
Set-DATCimSessionRoute -ComputerName $server -Route ''
Reset-Case -Works @("Wsman|$server", "Dcom|$server") -PortOpen $true
$null = New-DATCimSession -ComputerName $server
$null = New-DATCimSession -ComputerName $server
Assert-That (($script:calls -join ',') -eq "Wsman|$server,Wsman|$server") 'working WSMAN is used both times'
Assert-That ($script:probes.Count -eq 1) 'the port is checked only before the first session'

# 4. The remembered way stops working: it is forgotten and the others are tried
Set-DATCimSessionRoute -ComputerName $server -Route "Dcom|$server"
Reset-Case -Works @("Wsman|$server") -PortOpen $true
$s = New-DATCimSession -ComputerName $server
Assert-That ($s -eq "session:Wsman|$server") 'a failing remembered DCOM falls back to WSMAN'
Assert-That (($script:calls -join ',') -eq "Dcom|$server,Wsman|$server") 'the failed way is not tried twice'
Assert-That ((Get-DATCimSessionRoute -ComputerName $server) -eq "Wsman|$server") 'the way that worked is remembered instead'

# 5. The short name works (SPN mismatch): remembered under the name that was asked for
Set-DATCimSessionRoute -ComputerName $server -Route ''
Reset-Case -Works @('Dcom|site') -PortOpen $false
$s = New-DATCimSession -ComputerName $server
Assert-That ($s -eq 'session:Dcom|site') 'the short name over DCOM is returned'
Assert-That ((Get-DATCimSessionRoute -ComputerName $server) -eq 'Dcom|site') 'and remembered for the full name'
Reset-Case -Works @('Dcom|site') -PortOpen $false
$null = New-DATCimSession -ComputerName $server
Assert-That (($script:calls -join ',') -eq 'Dcom|site') 'the next session uses the short name at once'

# 6. Nothing works: legacy WMI as before, and nothing is remembered, so the next call tries again
Set-DATCimSessionRoute -ComputerName $server -Route ''
Reset-Case -Works @() -PortOpen $true
$s = New-DATCimSession -ComputerName $server
Assert-That ($null -eq $s -and $global:DATUseLegacyWmi) 'no way works: $null and the Get-WmiObject fallback'
Assert-That ($script:calls.Count -eq 4) 'all four ways are tried'
Assert-That ($null -eq (Get-DATCimSessionRoute -ComputerName $server)) 'a server no way reached is not remembered'

# 7. The route is shared with background runspaces of the same process
Set-DATCimSessionRoute -ComputerName $server -Route "Dcom|$server"
$ps = [powershell]::Create()
[void]$ps.AddScript({ param($n) "$([System.AppDomain]::CurrentDomain.GetData("DAT.CimSessionRoute|$n"))" }).AddArgument($server)
$seen = $ps.Invoke(); $ps.Dispose()
Assert-That ("$seen" -eq "Dcom|$server") 'a background runspace sees the remembered route'
Set-DATCimSessionRoute -ComputerName $server -Route ''

# 8. The package refresh runspace in the UI, which cannot load the module, reads the same key
$ui = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\Driver Automation Tool\UI\MainApplication.ps1')
Assert-That ($ui.Contains('GetData("DAT.CimSessionRoute|$($SiteServer.ToLowerInvariant())")')) 'the UI package refresh reads the remembered route'

if ($script:failed -gt 0) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
