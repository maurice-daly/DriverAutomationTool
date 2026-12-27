$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$modulePath = Join-Path $repoRoot 'Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$tokens = $null
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($modulePath, [ref]$tokens, [ref]$errors)
if ($errors.Count -gt 0) { throw 'Core module has PowerShell parse errors.' }
foreach ($name in @('Get-DATInstallInfo', 'Update-DATApplication', 'ConvertTo-DATFourPartVersion', 'Get-DATAvailableUpdate')) {
    $definition = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
    if ($null -eq $definition) { throw "Missing function $name" }
    Invoke-Expression $definition.Extent.Text
}
function Write-DATLogEntry { param ($Value, $Severity) $script:updateLog = $Value }
function Get-DATWebRequestProxy { return @{} }
function Invoke-WebRequest { param ($Uri, [switch]$UseBasicParsing, $TimeoutSec) return [pscustomobject]@{ Content = '10.6.0' } }
$script:DATGalleryModuleName = 'DriverAutomationTool'
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('DAT-MsiInstallInfo-' + [guid]::NewGuid().ToString('N'))
New-Item -Path $testRoot -ItemType Directory -ErrorAction Stop | Out-Null
try {
    $global:DataDirectory = $testRoot
    $standalone = Get-DATInstallInfo -ProgramDirectory $testRoot
    if ($standalone.InstallType -ne 'Standalone' -or -not $standalone.CanSelfUpdate) { throw 'Standalone classification failed.' }
    New-Item -Path (Join-Path $testRoot 'DriverAutomationTool.psd1') -ItemType File | Out-Null
    $module = Get-DATInstallInfo -ProgramDirectory $testRoot
    if ($module.InstallType -ne 'Module' -or -not $module.IsModuleInstall -or $module.CanSelfUpdate) { throw 'Module classification failed.' }
    New-Item -Path (Join-Path $testRoot 'PSGetModuleInfo.xml') -ItemType File | Out-Null
    $gallery = Get-DATInstallInfo -ProgramDirectory $testRoot
    if ($gallery.InstallType -ne 'Gallery' -or -not $gallery.IsModuleInstall -or $gallery.CanSelfUpdate) { throw 'Gallery classification failed.' }
    New-Item -Path (Join-Path $testRoot 'DAT-MSI.txt') -ItemType File | Out-Null
    $msi = Get-DATInstallInfo -ProgramDirectory $testRoot
    if ($msi.InstallType -ne 'MSI' -or $msi.IsModuleInstall -or $msi.CanSelfUpdate -or
        $msi.UpdateCommand -notlike '*maurice-daly/DriverAutomationTool/releases*') {
        throw 'MSI classification or update guidance failed.'
    }
    $update = Update-DATApplication -InstallDirectory $testRoot
    if ($update.Success -or $update.Error -notlike '*managed by MSI*') { throw 'MSI in-place update was not blocked.' }
    $global:ScriptDirectory = $testRoot
    $global:ScriptRelease = [version]'10.5.9'
    $available = Get-DATAvailableUpdate
    if (-not $available.UpdateAvailable -or $available.InstallType -ne 'MSI' -or
        $script:updateLog -notlike '*Source version*availability of a corresponding MSI has not been checked*') {
        throw 'MSI source-version check was not accurately reported.'
    }
    Write-Host 'PASS: standalone, module, Gallery and MSI detection; MSI self-update blocked.'
} finally {
    Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction Stop
}
