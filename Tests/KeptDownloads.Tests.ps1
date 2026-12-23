<#
    Tests for the files an earlier build left behind, when "Clean temporary storage on exit" is
    turned off: Invoke-DATConcurrentDriverDownload keeps a file that matches its hash instead of
    downloading it again, and downloads one that does not.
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
function Get-DATVerificationHash { param($FilePath, $Algorithm) (Get-FileHash -LiteralPath $FilePath -Algorithm $Algorithm).Hash }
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
$sha = { param($t) (Get-FileHash -InputStream ([IO.MemoryStream]::new([Text.Encoding]::ASCII.GetBytes($t))) -Algorithm SHA256).Hash }

try {
    $script:Fetched = [System.Collections.Generic.List[string]]::new()
    $script:Failures = [System.Collections.Generic.List[string]]::new()
    [IO.File]::WriteAllText((Join-Path $dest 'KEPT.EXE'), 'old')
    [IO.File]::WriteAllText((Join-Path $dest 'STALE.EXE'), 'broken')
    $items = @(
        [pscustomobject]@{ Url = 'https://dl.dell.com/KEPT.EXE'; FileName = 'KEPT.EXE'; Name = 'Kept'; Hash = (& $sha 'old'); HashAlgorithm = 'SHA256' }
        [pscustomobject]@{ Url = 'https://dl.dell.com/STALE.EXE'; FileName = 'STALE.EXE'; Name = 'Stale'; Hash = (& $sha 'new'); HashAlgorithm = 'SHA256' }
        [pscustomobject]@{ Url = 'https://dl.dell.com/NOHASH.EXE'; FileName = 'NOHASH.EXE'; Name = 'No hash' }
        [pscustomobject]@{ Url = 'https://dl.dell.com/NEW.EXE'; FileName = 'NEW.EXE'; Name = 'New'; Hash = (& $sha 'new'); HashAlgorithm = 'SHA256' }
    )
    [IO.File]::WriteAllText((Join-Path $dest 'NOHASH.EXE'), 'old')
    $landed = [System.Collections.Generic.List[string]]::new()
    $names = @(Invoke-DATConcurrentDriverDownload -Items $items -DestinationDirectory $dest -OEM 'Dell' -Model 'Test' -MaxConcurrency 4 `
            -OnDownloaded { param($Item, $State) $State.Add("$($Item.FileName)") } -OnDownloadedState $landed)

    Write-Host 'A file left by an earlier build'
    Assert-That ($script:Fetched -notcontains 'KEPT.EXE' -and [IO.File]::ReadAllText((Join-Path $dest 'KEPT.EXE')) -eq 'old') 'it is kept when it matches its hash'
    Assert-That ($names -contains 'KEPT.EXE' -and $landed -contains 'KEPT.EXE') 'and counts as downloaded, with -OnDownloaded run for it'
    Assert-That ($script:Fetched -contains 'STALE.EXE' -and [IO.File]::ReadAllText((Join-Path $dest 'STALE.EXE')) -eq 'new') 'a file that does not match its hash is downloaded again'
    Assert-That ($script:Fetched -contains 'NOHASH.EXE' -and [IO.File]::ReadAllText((Join-Path $dest 'NOHASH.EXE')) -eq 'new') 'a file without a hash to check is downloaded again'
    Assert-That ($script:Fetched -contains 'NEW.EXE' -and $names.Count -eq 4 -and $script:Failures.Count -eq 0) 'a new file is downloaded, and nothing failed'
} finally {
    $env:SystemRoot = $savedRoot
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failed) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
