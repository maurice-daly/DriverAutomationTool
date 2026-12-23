<#
    Tests for Invoke-DATCurlResume: a curl download that stopped part of the way is resumed with
    --continue-at - instead of being downloaded again from zero, and the caller falls back to
    HttpClient only when the resume does not complete the file.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\CurlResume.Tests.ps1
    curl is replaced by a small .cmd file that records its arguments, appends bytes to the file
    and exits with a chosen code, so the test runs offline and downloads nothing.
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($f.Name -eq 'Invoke-DATCurlResume') { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
function Write-DATLogEntry { param($Value, $Severity) }
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

$dir = Join-Path ([IO.Path]::GetTempPath()) ("DATCurlResume-" + [guid]::NewGuid().ToString('N'))
New-Item -Path $dir -ItemType Directory -Force | Out-Null
$fake = Join-Path $dir 'curl.cmd'
@'
@echo off
echo %*>>"%FAKE_ARGS%"
if not "%FAKE_APPEND%"=="" <nul set /p="%FAKE_APPEND%">>"%FAKE_DEST%"
exit /b %FAKE_EXIT%
'@ | Set-Content -LiteralPath $fake -Encoding ASCII
$dest = Join-Path $dir 'pack.exe'
$argsFile = Join-Path $dir 'args.txt'
$env:FAKE_DEST = $dest; $env:FAKE_ARGS = $argsFile
function Reset-Case([string]$Partial, [string]$Append, [int]$Exit) {
    Remove-Item -LiteralPath $dest, $argsFile -Force -ErrorAction SilentlyContinue
    if ($Partial) { [IO.File]::WriteAllText($dest, $Partial) }
    $env:FAKE_APPEND = $Append; $env:FAKE_EXIT = "$Exit"
}
function Get-Calls { if (Test-Path -LiteralPath $argsFile) { @(Get-Content -LiteralPath $argsFile) } else { @() } }
$curlArgs = "--location --output `"$dest`" --url `"https://downloads.dell.com/x/pack.exe`""

try {
    Write-Host 'A download that stopped part of the way'
    Reset-Case -Partial '12345' -Append '67890' -Exit 0
    $r = Invoke-DATCurlResume -CurlPath $fake -CurlArgs $curlArgs -Destination $dest -ExpectedSize 10
    $calls = @(Get-Calls)
    Assert-That ($r -eq $true) 'curl completes the file, so there is no fallback'
    Assert-That ($calls.Count -eq 1 -and $calls[0].StartsWith('--continue-at - --location')) 'curl is run once, with --continue-at - before the original arguments'
    Assert-That ([IO.File]::ReadAllText($dest) -eq '1234567890') 'the missing bytes are added to the partial file, which is kept'

    Write-Host 'The resume fails every time'
    Reset-Case -Partial '12345' -Append '' -Exit 56
    $r = Invoke-DATCurlResume -CurlPath $fake -CurlArgs $curlArgs -Destination $dest -ExpectedSize 10 -MaxAttempts 3
    Assert-That ($r -eq $false) 'the caller falls back to HttpClient'
    Assert-That ((Get-Calls).Count -eq 3) 'curl is tried MaxAttempts times'

    Write-Host 'curl exits with 0 but the file is still short'
    Reset-Case -Partial '12345' -Append '6' -Exit 0
    $r = Invoke-DATCurlResume -CurlPath $fake -CurlArgs $curlArgs -Destination $dest -ExpectedSize 10 -MaxAttempts 1
    Assert-That ($r -eq $false) 'a file shorter than Content-Length is not complete'

    Write-Host 'Nothing to resume'
    Reset-Case -Partial '' -Append 'x' -Exit 0
    $r = Invoke-DATCurlResume -CurlPath $fake -CurlArgs $curlArgs -Destination $dest -ExpectedSize 10
    Assert-That ($r -eq $false -and (Get-Calls).Count -eq 0) 'with no partial file curl is not run again'

    Write-Host 'The file is already complete, or larger than expected'
    Reset-Case -Partial '1234567890' -Append 'x' -Exit 0
    $r = Invoke-DATCurlResume -CurlPath $fake -CurlArgs $curlArgs -Destination $dest -ExpectedSize 10
    Assert-That ($r -eq $true -and (Get-Calls).Count -eq 0) 'a file of the expected size is complete without running curl'
    Reset-Case -Partial '12345678901' -Append 'x' -Exit 0
    $r = Invoke-DATCurlResume -CurlPath $fake -CurlArgs $curlArgs -Destination $dest -ExpectedSize 10
    Assert-That ($r -eq $false -and (Get-Calls).Count -eq 0) 'a file larger than expected is not resumed and not complete'

    Write-Host 'The size is unknown'
    Reset-Case -Partial '12345' -Append '678' -Exit 0
    $r = Invoke-DATCurlResume -CurlPath $fake -CurlArgs $curlArgs -Destination $dest -ExpectedSize 0
    Assert-That ($r -eq $true) 'curl exiting with 0 completes it (the hash is checked by the caller)'

    Write-Host 'The resume is wired into Invoke-DATContentDownload'
    $download = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-DATContentDownload' }, $false) | Select-Object -First 1
    $text = $download.Extent.Text
    $resumeAt = $text.IndexOf('Invoke-DATCurlResume'); $fallbackAt = $text.IndexOf('Falling back to HttpClient')
    Assert-That ($resumeAt -gt 0 -and $resumeAt -lt $fallbackAt) 'a failed curl is resumed before the fallback to HttpClient'
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item Env:FAKE_DEST, Env:FAKE_ARGS, Env:FAKE_APPEND, Env:FAKE_EXIT -ErrorAction SilentlyContinue
}

if ($script:failed) { Write-Host "$script:failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All tests passed' -ForegroundColor Green
