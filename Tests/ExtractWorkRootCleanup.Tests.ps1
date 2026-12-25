<#
    Tests for Remove-DATEmptyExtractWorkRoot: at the end of a build the extraction work root
    %ProgramData%\DriverAutomationTool\x is removed when it is empty, and DriverAutomationTool with
    it when that is empty too. Nothing that holds a file or a folder is removed.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\ExtractWorkRootCleanup.Tests.ps1
    A temporary folder stands in for ProgramData, so the test touches nothing on the machine.
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($f.Name -eq 'Remove-DATEmptyExtractWorkRoot') { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
$script:logged = @()
function Write-DATLogEntry { param($Value, $Severity) $script:logged += $Value }
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}

$programData = Join-Path ([IO.Path]::GetTempPath()) ("DATWorkRoot-" + [guid]::NewGuid().ToString('N'))
$parent = Join-Path $programData 'DriverAutomationTool'
$root = Join-Path $parent 'x'
$toolFolder = Join-Path $programData 'Driver Automation Tool'
function Reset-Case {
    Remove-Item -LiteralPath $programData -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -Path $root -ItemType Directory -Force | Out-Null
    New-Item -Path (Join-Path $toolFolder 'Logs') -ItemType Directory -Force | Out-Null
    $script:logged = @()
}

try {
    Write-Host 'Both folders are empty after the build'
    Reset-Case
    Remove-DATEmptyExtractWorkRoot -ProgramDataPath $programData
    Assert-That (-not (Test-Path -LiteralPath $root)) 'x is removed'
    Assert-That (-not (Test-Path -LiteralPath $parent)) 'DriverAutomationTool is removed'
    Assert-That (Test-Path -LiteralPath (Join-Path $toolFolder 'Logs')) "the tool's own folder with the logs is left alone"

    Write-Host 'An extraction folder is still under x'
    Reset-Case
    $work = Join-Path $root 'a1b2c3'
    New-Item -Path $work -ItemType Directory -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $work 'driver.inf'), 'x')
    Remove-DATEmptyExtractWorkRoot -ProgramDataPath $programData
    Assert-That (Test-Path -LiteralPath (Join-Path $work 'driver.inf')) 'x and what is in it are kept'
    Assert-That (Test-Path -LiteralPath $parent) 'DriverAutomationTool is kept'

    Write-Host 'x is empty but DriverAutomationTool holds something else'
    Reset-Case
    [IO.File]::WriteAllText((Join-Path $parent 'other.txt'), 'x')
    Remove-DATEmptyExtractWorkRoot -ProgramDataPath $programData
    Assert-That (-not (Test-Path -LiteralPath $root)) 'the empty x is removed'
    Assert-That (Test-Path -LiteralPath (Join-Path $parent 'other.txt')) 'DriverAutomationTool and its file are kept'

    Write-Host 'Nothing to clean up'
    Remove-Item -LiteralPath $programData -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -Path $programData -ItemType Directory -Force | Out-Null
    $script:logged = @()
    $threw = $false
    try { Remove-DATEmptyExtractWorkRoot -ProgramDataPath $programData } catch { $threw = $true }
    Assert-That (-not $threw -and $script:logged.Count -eq 0) 'no folder is not an error and logs nothing'
    $threw = $false
    try { Remove-DATEmptyExtractWorkRoot -ProgramDataPath '' } catch { $threw = $true }
    Assert-That (-not $threw) 'no ProgramData is not an error'

    Write-Host 'The cleanup is wired into Start-DATModelProcessing'
    $processing = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Start-DATModelProcessing' }, $false) | Select-Object -First 1
    $finally = $processing.FindAll({ param($n) $n -is [System.Management.Automation.Language.TryStatementAst] -and $null -ne $n.Finally }, $true) |
        Where-Object { $_.Finally.Extent.Text.Contains('Remove-DATEmptyExtractWorkRoot') }
    Assert-That (@($finally).Count -eq 1) 'it runs in the finally block, after every model, on every exit path'
} finally {
    Remove-Item -LiteralPath $programData -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failed) { Write-Host "$script:failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All tests passed' -ForegroundColor Green
