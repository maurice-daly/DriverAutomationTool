<#
    Tests for Invoke-DATLatestDriverExtract when Dell's helper cannot write to the staging folder: the
    second pass, through a short working folder, keeps an application payload (an installer with no
    INF, CAT or SYS) so that it is recognised as one, as it is when the first pass can write to
    staging. Before, the second pass threw such files away, and the DUP was reported as a failed
    extraction that made the build incomplete (Dell Watchdog Timer KDC02 on the OptiPlex 7000).
    The support site lookup is checked too: a catalog model that names two products
    ('Pro Micro Plus QBM1250/Dell Pro Micro QCM1250') looks up each name.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\DellExtractApplicationPayload.Tests.ps1
    Nothing is run: the package, 7-Zip and the work folders are stand-ins.
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($f.Name -eq 'Invoke-DATLatestDriverExtract') { . ([scriptblock]::Create($f.Extent.Text)) }
}
$lookupText = ($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-DATDellSupportDriverList' }, $false) | Select-Object -First 1).Extent.Text

$script:failed = 0
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}
function Write-DATLogEntry { param($Value, $Severity, [switch]$UpdateUI) }

$root = Join-Path ([IO.Path]::GetTempPath()) ("dat-app-" + [guid]::NewGuid())
$script:WorkRootPath = Join-Path $root 'x'
New-Item -Path $script:WorkRootPath -ItemType Directory -Force | Out-Null
# The function has a local $workRoot of its own, so the stand-ins use another name
function Get-DATExtractWorkRoot { $script:WorkRootPath }
function New-DATExtractWorkFolder { param($Root, $GrantSid) $d = Join-Path $Root ([guid]::NewGuid().ToString('N').Substring(0, 6)); New-Item -Path $d -ItemType Directory -Force | Out-Null; $d }
function Remove-DATEmptyExtractWorkRoot { }
function Get-DATInteractiveShellOwner { [pscustomobject]@{ Sid = 'S-1-5-21-1' } }
function Get-DATExtractLogTail { param($LogPath) '*** Error : User does not have write permission to extraction directory' }
function Test-DATLongPathsEnabled { $true }
function Get-DAT7ZipPath { '7z.exe' }

# The package: the first pass (into staging) stages nothing, the second (into the work folder)
# unpacks $script:Payload. 7-Zip unpacks nothing.
$script:Payload = @()
$script:FirstPass = @()
function Start-Process {
    param($FilePath, $ArgumentList, [switch]$Wait, [switch]$PassThru, $WindowStyle)
    if ($FilePath -eq '7z.exe') { return [pscustomobject]@{ ExitCode = 0 } }
    $target = [regex]::Match("$ArgumentList", '/e="([^"]+)"').Groups[1].Value
    $files = if ($target.StartsWith($script:WorkRootPath)) { $script:Payload } else { $script:FirstPass }
    foreach ($name in $files) { $p = Join-Path $target $name; New-Item -Path (Split-Path $p) -ItemType Directory -Force | Out-Null; [IO.File]::WriteAllText($p, 'x') }
    [pscustomobject]@{ ExitCode = 0 }
}
function New-Staging { $d = Join-Path $root ("staging " + [guid]::NewGuid().ToString('N').Substring(0, 6)); New-Item -Path $d -ItemType Directory -Force | Out-Null; $d }
$template = '/s /e="{TARGET}" /l="{LOG}"'

Write-Host 'An installer DUP whose first pass cannot write to staging'
$script:FirstPass = @(); $script:Payload = @('setup.exe', 'WDT\WDTInstaller.msi')
$dest = New-Staging
$r = Invoke-DATLatestDriverExtract -OEM 'Dell' -PackagePath 'KDC02.exe' -Destination $dest -ArgumentTemplate $template -LogPath (Join-Path $root 'log.txt') -SevenZipFallback
Assert-That ($r.Classification -eq 'NonDriverPayload') 'is an application payload, not a failure'
Assert-That (Test-Path -LiteralPath (Join-Path $dest 'WDT\WDTInstaller.msi')) 'its files are in staging'
Assert-That (-not $r.UsedFallback -and [string]::IsNullOrEmpty($r.FallbackMethod)) 'no fallback is named, as no driver came from one'

Write-Host 'A driver DUP whose first pass cannot write to staging'
$script:FirstPass = @(); $script:Payload = @('Drivers\WDTKernel.inf', 'Drivers\WDTKernel.sys', 'Drivers\WDTKernel.cat')
$dest = New-Staging
$r = Invoke-DATLatestDriverExtract -OEM 'Dell' -PackagePath 'D08XF.exe' -Destination $dest -ArgumentTemplate $template -LogPath (Join-Path $root 'log.txt') -SevenZipFallback
Assert-That ($r.Classification -eq 'Extracted' -and $r.InfCount -eq 1) 'extracts'
Assert-That ($r.FallbackMethod -eq 'ShortPath') 'on the second pass, as before'

Write-Host 'A truncated first pass is not replaced by files without INF'
$script:FirstPass = @('Drivers\WDTKernel.sys'); $script:Payload = @('setup.exe')
$dest = New-Staging
$r = Invoke-DATLatestDriverExtract -OEM 'Dell' -PackagePath 'X.exe' -Destination $dest -ArgumentTemplate $template -LogPath (Join-Path $root 'log.txt') -SevenZipFallback
Assert-That (-not (Test-Path -LiteralPath (Join-Path $dest 'setup.exe'))) 'the second pass''s files are not moved in'
Assert-That ($r.Classification -ne 'NonDriverPayload' -and $r.InfCount -eq 0) 'and it is still a failed extraction'

Write-Host 'The support site lookup with two products in one model name'
Assert-That ($lookupText -match "split\('/'\)") 'the model name is split on /'
Assert-That ($lookupText -match "replace\(/\^dell /, ''\)") 'and each name is looked up without Dell in front'
$node = Get-Command node -ErrorAction SilentlyContinue
if ($node) {
    # The name matching, without the fetch: from the names to the close names
    $lines = $lookupText -split "`r?`n"
    $pick = { param($from, $to) $a = [array]::FindIndex($lines, [Predicate[string]]{ param($l) $l -match $from }); $b = [array]::FindIndex($lines, [Predicate[string]]{ param($l) $l -match $to }); $lines[$a..$b] -join "`n" }
    $js = (& $pick '^\s*const norm = ' '^\s*const wants = ') + "`n" + (& $pick '^\s*const has = ' '\.slice\(0, 15\);')
    $script = @"
const all = [{PN:'Dell Pro Micro Plus QBM1250',PC:'a'},{PN:'Dell Pro Micro QCM1250',PC:'b'},{PN:'Dell Pro 14 Plus PB14250',PC:'c'},{PN:'OptiPlex Small Form Factor 7020',PC:'d'}];
function run(modelName) { $($js.Replace('$modelJs', 'modelName')) return { exact: exact.map(p => p.PC).join(','), near: near.map(p => p.PC).join(',') }; }
console.log(JSON.stringify([run('Pro Micro Plus QBM1250/Dell Pro Micro QCM1250'), run('Pro 14 Plus PB14250'), run('OptiPlex SFF 7020')]));
"@
    $out = ($script | & $node.Source) | ConvertFrom-Json
    Assert-That ($out[0].exact -eq 'a,b') 'both products are found by name'
    Assert-That ($out[1].exact -eq 'c') 'a single name finds its product as before'
    Assert-That ($out[2].exact -eq '' -and $out[2].near -eq 'd') 'and a close name still finds the product'
} else { Write-Host '  skip  node is not installed, the lookup script is not run' }

Remove-Item -LiteralPath $root -Recurse -Force
Write-Host ''
if ($script:failed -gt 0) { Write-Host "$script:failed check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All checks passed'
