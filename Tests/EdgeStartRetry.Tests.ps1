<#
    Tests for the start of Edge for Dell's support page: New-DATEdgeSession stops an Edge that does
    not open its DevTools endpoint in time and starts it once more, with a new port and profile.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\EdgeStartRetry.Tests.ps1
    Edge is never run: Start-Process is replaced by a stand-in, and the DevTools connection is made
    to a small WebSocket server in the test itself.
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($f.Name -in 'New-DATEdgeSession', 'Close-DATEdgeSession') { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

# Stand-ins for the tool and Windows around the start
function Write-DATLogEntry { param($Value, $Severity) $script:Log.Add("$Severity $Value") }
function Test-DATExternalToolTrusted { param($FilePath, $AllowedPublishers, $Context) $true }
function Start-Sleep { param($Seconds, $Milliseconds) $script:Slept.Add([double]"$Seconds$(if ($Milliseconds) { $Milliseconds / 1000 })") }
function Start-Process {
    param($FilePath, $ArgumentList, [switch]$PassThru)
    $line = "$ArgumentList"
    $start = [pscustomobject]@{
        Id         = 100 + $script:Starts.Count
        HasExited  = $false
        Port       = [regex]::Match($line, '--remote-debugging-port=(\d+)').Groups[1].Value
        ProfileDir = [regex]::Match($line, '--user-data-dir="([^"]+)"').Groups[1].Value
        Line       = $line
    }
    New-Item -Path $start.ProfileDir -ItemType Directory -Force | Out-Null
    $script:Starts.Add($start)
    $start
}
# The endpoint answers from start number $script:AnswersFrom on
function Invoke-RestMethod {
    param($Uri, [switch]$UseBasicParsing, $TimeoutSec)
    if ($script:Starts.Count -lt $script:AnswersFrom) { throw 'connection refused' }
    [pscustomobject]@{ type = 'page'; webSocketDebuggerUrl = "ws://127.0.0.1:$($script:ServerPort)/" }
}
# Each start's child process, and the user's own Edge (900)
function Get-CimInstance {
    param($ClassName, $Filter)
    foreach ($s in $script:Starts) { [pscustomobject]@{ ProcessId = $s.Id + 100; CommandLine = "msedge.exe --type=renderer --user-data-dir=`"$($s.ProfileDir)`"" } }
    [pscustomobject]@{ ProcessId = 900; CommandLine = 'msedge.exe --profile-directory=Default' }
}
function Stop-Process { param($Id, [switch]$Force) $script:Stopped.Add([int]$Id) }

function Reset-Test([int]$AnswersFrom) {
    $script:AnswersFrom = $AnswersFrom
    $script:Log = [System.Collections.Generic.List[string]]::new()
    $script:Slept = [System.Collections.Generic.List[double]]::new()
    $script:Starts = [System.Collections.Generic.List[object]]::new()
    $script:Stopped = [System.Collections.Generic.List[int]]::new()
}

$root = Join-Path ([IO.Path]::GetTempPath()) ("DATEdgeTest-" + [guid]::NewGuid().ToString('N'))
$edgeDir = Join-Path $root 'Microsoft\Edge\Application'
New-Item -Path $edgeDir -ItemType Directory -Force | Out-Null
Set-Content -LiteralPath (Join-Path $edgeDir 'msedge.exe') -Value ''
$savedTemp = $env:TEMP; $savedProgramFiles = $env:ProgramFiles; $savedProgramFilesX86 = ${env:ProgramFiles(x86)}
$env:TEMP = $root; $env:ProgramFiles = $root; ${env:ProgramFiles(x86)} = $root

# The WebSocket server: answers the handshake of every connection and keeps it open
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
$listener.Start()
$script:ServerPort = $listener.LocalEndpoint.Port
$server = [powershell]::Create().AddScript({
        param($Listener)
        $open = @()
        while ($true) {
            $client = $Listener.AcceptTcpClient(); $open += $client
            $stream = $client.GetStream(); $request = ''
            $buffer = New-Object byte[] 4096
            while ($request -notmatch "\r\n\r\n") { $n = $stream.Read($buffer, 0, 4096); if ($n -le 0) { break }; $request += [Text.Encoding]::ASCII.GetString($buffer, 0, $n) }
            $key = [regex]::Match($request, '(?i)Sec-WebSocket-Key:\s*(\S+)').Groups[1].Value
            $hash = [Security.Cryptography.SHA1]::Create().ComputeHash([Text.Encoding]::ASCII.GetBytes($key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11'))
            $answer = "HTTP/1.1 101 Switching Protocols`r`nUpgrade: websocket`r`nConnection: Upgrade`r`nSec-WebSocket-Accept: $([Convert]::ToBase64String($hash))`r`n`r`n"
            $bytes = [Text.Encoding]::ASCII.GetBytes($answer); $stream.Write($bytes, 0, $bytes.Length)
        }
    }).AddArgument($listener)
$null = $server.BeginInvoke()

try {
    Write-Host 'Edge answers the first time'
    Reset-Test -AnswersFrom 1
    $session = New-DATEdgeSession -StartTimeoutSec 5
    Assert-That ($script:Starts.Count -eq 1 -and $session.Socket.State -eq 'Open') 'it is started once and connected'
    Assert-That ($script:Log.Count -eq 0 -and $script:Stopped.Count -eq 0) 'nothing is logged or stopped'
    Assert-That ($script:Starts[0].Line -like '*--lang=en-US*') 'it is started in English'
    Close-DATEdgeSession -Session $session

    Write-Host 'Edge does not answer the first time'
    Reset-Test -AnswersFrom 2
    $session = New-DATEdgeSession -StartTimeoutSec 1
    Assert-That ($script:Starts.Count -eq 2 -and $session.Socket.State -eq 'Open') 'it is started again and connected'
    Assert-That ($session.Process.Id -eq 101 -and $session.ProfileDir -eq $script:Starts[1].ProfileDir) 'the session is the second start''s'
    Assert-That ($script:Starts[0].ProfileDir -ne $script:Starts[1].ProfileDir) 'with a new profile'
    Assert-That (($script:Stopped -join ',') -eq '100,200') 'only the first start''s own processes are stopped, not the user''s Edge'
    Assert-That (-not (Test-Path -LiteralPath $script:Starts[0].ProfileDir)) 'and its profile is removed'
    Assert-That ($script:Slept -contains 5) 'after a pause'
    Assert-That ($script:Log.Count -eq 1 -and $script:Log[0] -match '^2 .*Edge start 1 of 2 failed: Edge did not open its DevTools endpoint within 1 seconds') 'and the log says why'
    Close-DATEdgeSession -Session $session

    Write-Host 'Edge never answers'
    Reset-Test -AnswersFrom 99
    $message = ''
    try { $null = New-DATEdgeSession -StartTimeoutSec 1 } catch { $message = $_.Exception.Message }
    Assert-That ($script:Starts.Count -eq 2) 'it is started twice, not more'
    Assert-That ($message -eq 'Edge did not open its DevTools endpoint within 1 seconds') 'and the reason is thrown as before'
    Assert-That (($script:Stopped -join ',') -eq '100,200,101,201' -and @(Get-ChildItem -LiteralPath $root -Filter 'DATEdge-*').Count -eq 0) 'with nothing left behind'
} finally {
    $listener.Stop()
    $server.Dispose()
    $env:TEMP = $savedTemp; $env:ProgramFiles = $savedProgramFiles; ${env:ProgramFiles(x86)} = $savedProgramFilesX86
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failed) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
