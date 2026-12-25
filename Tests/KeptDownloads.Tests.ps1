<#
    Tests for the files an earlier build left behind, when "Clean temporary storage on exit" is
    turned off: in a Dell build with the support page on, Invoke-DATConcurrentDriverDownload keeps
    a file whose size matches the server's instead of downloading it again, and downloads one that
    does not. With the toggle off, and for Lenovo, every file is downloaded again, as upstream does.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\KeptDownloads.Tests.ps1
    curl is never run: Start-Process is replaced by a stand-in that writes the file, so the test
    runs offline and downloads nothing.
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($f.Name -eq 'Invoke-DATConcurrentDriverDownload') { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

# Stand-ins for the tool around the download
function Write-DATLogEntry { param($Value, $Severity) }
function Set-DATRegistryValue { param($Name, $Value, $Type) }
function Test-DATBuildAbortRequested { param($State) $false }
function Test-DATHttpClientEngineSelected { $false }
function New-DATCurlProxyConfigFile { $null }
function Get-DATCurlProxyArgs { '' }
function Disable-DATCurlConsoleQuickEdit { param($CurlPath) }
function Add-DATDriverDownloadFailure { param($OEM, $Model, $Driver, $Reason) $script:Failures.Add("$Driver") }
function Invoke-DATContentDownload { param($DownloadURL, $DownloadDestination) throw 'the sequential path was used' }
# The server's sizes: 3 bytes ('new' or 'old'), unknown for NOSIZE.EXE
function Get-DATRemoteFileSize { param($Url) if ($Url -like '*NOSIZE*') { 0 } else { 3 } }
# The toggle, Dell: latest versions from Dell's support page
$script:Source = 'SupportPage'
function Get-DATDellLatestDriverSource { $script:Source }
function Start-Sleep { param($Seconds) }
# curl: writes 'new' to the --output file and has exited with 0
function Start-Process {
    param($FilePath, $ArgumentList, $WindowStyle, [switch]$PassThru)
    $out = [regex]::Match("$ArgumentList", '--output "([^"]+)"').Groups[1].Value
    $script:Fetched.Add([IO.Path]::GetFileName($out))
    [IO.File]::WriteAllText($out, 'new')
    [pscustomobject]@{ HasExited = $true; ExitCode = 0; Id = 1 }
}

$root = Join-Path ([IO.Path]::GetTempPath()) ("DATKept-" + [guid]::NewGuid().ToString('N'))
$dest = Join-Path $root 'DUPs'
New-Item -Path $dest, (Join-Path $root 'System32') -ItemType Directory -Force | Out-Null
Set-Content -LiteralPath (Join-Path $root 'System32\curl.exe') -Value ''
$savedRoot = $env:SystemRoot
$env:SystemRoot = $root
$global:RegPath = 'HKCU:\Software\DATKeptDownloadsTest'

try {
    $script:Fetched = [System.Collections.Generic.List[string]]::new()
    $script:Failures = [System.Collections.Generic.List[string]]::new()
    [IO.File]::WriteAllText((Join-Path $dest 'KEPT.EXE'), 'old')
    [IO.File]::WriteAllText((Join-Path $dest 'STALE.EXE'), 'broken')
    $items = @(
        [pscustomobject]@{ Url = 'https://dl.dell.com/KEPT.EXE'; FileName = 'KEPT.EXE'; Name = 'Kept' }
        [pscustomobject]@{ Url = 'https://dl.dell.com/STALE.EXE'; FileName = 'STALE.EXE'; Name = 'Stale' }
        [pscustomobject]@{ Url = 'https://dl.dell.com/NOSIZE.EXE'; FileName = 'NOSIZE.EXE'; Name = 'No size' }
        [pscustomobject]@{ Url = 'https://dl.dell.com/NEW.EXE'; FileName = 'NEW.EXE'; Name = 'New' }
    )
    [IO.File]::WriteAllText((Join-Path $dest 'NOSIZE.EXE'), 'old')
    $landed = [System.Collections.Generic.List[string]]::new()
    $names = @(Invoke-DATConcurrentDriverDownload -Items $items -DestinationDirectory $dest -OEM 'Dell' -Model 'Test' -MaxConcurrency 4 `
            -OnDownloaded { param($Item, $State) $State.Add("$($Item.FileName)") } -OnDownloadedState $landed)

    Write-Host 'A file left by an earlier build'
    Assert-That ($script:Fetched -notcontains 'KEPT.EXE' -and [IO.File]::ReadAllText((Join-Path $dest 'KEPT.EXE')) -eq 'old') 'it is kept when its size matches the server''s'
    Assert-That ($names -contains 'KEPT.EXE' -and $landed -contains 'KEPT.EXE') 'and counts as downloaded, with -OnDownloaded run for it'
    Assert-That ($script:Fetched -contains 'STALE.EXE' -and [IO.File]::ReadAllText((Join-Path $dest 'STALE.EXE')) -eq 'new') 'a file of another size (a partial download) is downloaded again'
    Assert-That ($script:Fetched -contains 'NOSIZE.EXE' -and [IO.File]::ReadAllText((Join-Path $dest 'NOSIZE.EXE')) -eq 'new') 'a file whose size the server does not give is downloaded again'
    Assert-That ($script:Fetched -contains 'NEW.EXE' -and $names.Count -eq 4 -and $script:Failures.Count -eq 0) 'a new file is downloaded, and nothing failed'

    foreach ($case in @(
            @{ Source = 'DCU'; OEM = 'Dell'; What = 'Dell with the toggle off' }
            @{ Source = 'SupportPage'; OEM = 'Lenovo'; What = 'Lenovo, also with the toggle on' })) {
        Write-Host $case.What
        $script:Source = $case.Source
        $script:Fetched.Clear()
        [IO.File]::WriteAllText((Join-Path $dest 'KEPT.EXE'), 'old')
        $names = @(Invoke-DATConcurrentDriverDownload -Items @($items[0], $items[3]) -DestinationDirectory $dest -OEM $case.OEM -Model 'Test' -MaxConcurrency 4)
        Assert-That ($script:Fetched -contains 'KEPT.EXE' -and [IO.File]::ReadAllText((Join-Path $dest 'KEPT.EXE')) -eq 'new' -and $names.Count -eq 2) 'a file of the same size is downloaded again, as upstream does'
    }

    Write-Host 'DUPs of an earlier build that are no longer selected'
    $build = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-DATDellLatestDriverPackage' }, $false) | Select-Object -First 1
    $removal = $build.Find({ param($n) $n -is [System.Management.Automation.Language.IfStatementAst] -and $n.Clauses[0].Item1.Extent.Text -eq '$merge' -and $n.Extent.Text -like '*$oldFiles*' }, $true)
    Assert-That ($null -ne $removal) 'the removal is inside if ($merge), so only a support page build does it'
    Assert-That (([regex]::Matches($build.Extent.Text, 'foreach \(\$old in')).Count -eq 1) 'and nowhere else in the build'
    if ($removal) {
        $dupDir = $dest
        $selected = @([pscustomobject]@{ FileName = 'NEW.EXE' })
        $run = [scriptblock]::Create($removal.Extent.Text)
        $merge = $null; . $run
        Assert-That (Test-Path -LiteralPath (Join-Path $dest 'KEPT.EXE')) 'with the toggle off nothing is removed'
        $merge = [pscustomobject]@{ Selected = $selected }; . $run
        Assert-That (-not (Test-Path -LiteralPath (Join-Path $dest 'KEPT.EXE')) -and (Test-Path -LiteralPath (Join-Path $dest 'NEW.EXE'))) 'with it on only the selected DUPs stay'
    }
} finally {
    $env:SystemRoot = $savedRoot
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failed) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
