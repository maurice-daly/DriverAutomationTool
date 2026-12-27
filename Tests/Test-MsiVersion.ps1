$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$resolverPath = Join-Path $repoRoot 'installer\Resolve-MsiVersion.ps1'
$moduleManifestPath = Join-Path $repoRoot 'Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psd1'
$packagePath = Join-Path $repoRoot 'installer\package.json'
$workflowPath = Join-Path $repoRoot '.github\workflows\build-installer.yml'

function Assert-Equal {
    param (
        $Actual,
        $Expected,
        [Parameter(Mandatory)][string]$Description
    )

    if ($Actual -ne $Expected) {
        throw "FAILED: $Description (expected '$Expected', got '$Actual')"
    }
    Write-Host "PASS: $Description"
}

function Assert-Throws {
    param (
        [Parameter(Mandatory)][scriptblock]$Action,
        [Parameter(Mandatory)][string]$ExpectedMessage,
        [Parameter(Mandatory)][string]$Description
    )

    try {
        & $Action | Out-Null
    } catch {
        if ($_.Exception.Message -notlike "*$ExpectedMessage*") {
            throw "FAILED: $Description (unexpected error: $($_.Exception.Message))"
        }
        Write-Host "PASS: $Description"
        return
    }

    throw "FAILED: $Description (no error was thrown)"
}

$currentVersion = & $resolverPath -ManifestPath $moduleManifestPath -RefType 'branch' -RefName 'main'
$moduleManifest = Import-PowerShellDataFile -LiteralPath $moduleManifestPath
$sourceVersion = [version]$moduleManifest.ModuleVersion
$expectedCurrentVersion = '{0}.{1}.{2}' -f $sourceVersion.Major, $sourceVersion.Minor, $sourceVersion.Build
$package = Get-Content -LiteralPath $packagePath -Raw | ConvertFrom-Json
$workflow = Get-Content -LiteralPath $workflowPath -Raw
Assert-Equal -Actual $currentVersion -Expected $expectedCurrentVersion `
    -Description 'manual dispatch resolves the version derived from the module manifest'
Assert-Equal -Actual $package.version -Expected $currentVersion `
    -Description 'standalone package.json version matches the current module version'
if (-not $workflow.Contains('installer\Resolve-MsiVersion.ps1') -or
    -not $workflow.Contains('`$.version=$msiVersion')) {
    throw 'Build installer workflow does not pass the resolved DAT version to mpdev.'
}
Write-Host 'PASS: build workflow derives and passes the resolved DAT version'
Assert-Equal -Actual (& $resolverPath -ManifestPath $moduleManifestPath -RefType 'tag' -RefName "v$currentVersion-rc1") `
    -Expected $currentVersion -Description 'matching prerelease tag resolves to the MSI numeric core version'
Assert-Equal -Actual (& $resolverPath -ManifestPath $moduleManifestPath -RefType 'tag' -RefName "v$currentVersion+build.1") `
    -Expected $currentVersion -Description 'matching build-metadata tag resolves to the MSI numeric core version'

Assert-Throws -Action {
    & $resolverPath -ManifestPath $moduleManifestPath -RefType 'tag' -RefName "v${currentVersion}extra"
} -ExpectedMessage 'Invalid release tag' -Description 'malformed tag is rejected'
Assert-Throws -Action {
    & $resolverPath -ManifestPath $moduleManifestPath -RefType 'tag' -RefName "v$currentVersion-01"
} -ExpectedMessage 'Invalid release tag' -Description 'invalid numeric prerelease identifier is rejected'

$bash = Get-Command bash -ErrorAction Stop
if (-not $workflow.Contains('TAG_VERSION="${TAG%%+*}"') -or
    -not $workflow.Contains('[[ "$TAG_VERSION" == *-* ]] && flags+=(--prerelease)')) {
    throw 'Release workflow does not classify prereleases before build metadata.'
}
$classificationScriptPath = Join-Path ([System.IO.Path]::GetTempPath()) "DATMsiTagClassify_$([guid]::NewGuid().ToString('N')).sh"
$classificationScript = @'
TAG="$DAT_MSI_TEST_TAG"
flags=()
TAG_VERSION="${TAG%%+*}"
[[ "$TAG_VERSION" == *-* ]] && flags+=(--prerelease)
[[ "${#flags[@]}" -eq 1 ]]
'@
$classificationScript = $classificationScript.Replace("`r`n", "`n")
[System.IO.File]::WriteAllText(
    $classificationScriptPath,
    $classificationScript,
    [System.Text.UTF8Encoding]::new($false)
)
$previousTestTag = $env:DAT_MSI_TEST_TAG
try {
    foreach ($case in @(
        @{ Tag = 'v10.5.9'; Expected = $false },
        @{ Tag = 'v10.5.9-rc.1'; Expected = $true },
        @{ Tag = 'v10.5.9+build-1'; Expected = $false },
        @{ Tag = 'v10.5.9-rc.1+build-1'; Expected = $true }
    )) {
        $env:DAT_MSI_TEST_TAG = $case.Tag
        & $bash.Source $classificationScriptPath
        $isPrerelease = $LASTEXITCODE -eq 0
        Assert-Equal -Actual $isPrerelease -Expected $case.Expected `
            -Description "release tag '$($case.Tag)' prerelease classification"
    }
} finally {
    Remove-Item -LiteralPath $classificationScriptPath -Force -ErrorAction SilentlyContinue
    if ($null -eq $previousTestTag) {
        Remove-Item Env:\DAT_MSI_TEST_TAG -ErrorAction SilentlyContinue
    } else {
        $env:DAT_MSI_TEST_TAG = $previousTestTag
    }
}

$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) "DATMsiVersion_$([guid]::NewGuid().ToString('N'))"
New-Item -Path $tempRoot -ItemType Directory -Force | Out-Null
$fixtureManifestPath = Join-Path $tempRoot 'Module.psd1'

function Set-ModuleVersionFixture {
    param (
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Version
    )

    [System.IO.File]::WriteAllText($Path, "@{ ModuleVersion = '$Version' }")
}

try {
    Set-ModuleVersionFixture -Path $fixtureManifestPath -Version '1.0.0.0'
    Assert-Equal -Actual (& $resolverPath -ManifestPath $fixtureManifestPath -RefType 'branch') `
        -Expected '1.0.0' -Description 'minimum supported MSI major version is accepted'
    Assert-Equal -Actual (& $resolverPath -ManifestPath $fixtureManifestPath -RefType 'tag' -RefName 'v1.0.0-rc1') `
        -Expected '1.0.0' -Description 'fixture prerelease maps to the MSI numeric core version'
    Assert-Throws -Action {
        & $resolverPath -ManifestPath $fixtureManifestPath -RefType 'tag' -RefName 'v1.0.1'
    } -ExpectedMessage 'does not match' -Description 'fixture tag cannot override a different source version'

    Set-ModuleVersionFixture -Path $fixtureManifestPath -Version '255.255.65535.0'
    Assert-Equal -Actual (& $resolverPath -ManifestPath $fixtureManifestPath -RefType 'branch') `
        -Expected '255.255.65535' -Description 'maximum MSI version components are accepted'

    foreach ($case in @(
        @{ Version = '0.1.0.0'; Message = 'major component' },
        @{ Version = '256.1.0.0'; Message = 'major component' },
        @{ Version = '1.256.0.0'; Message = 'minor component' },
        @{ Version = '1.1.65536.0'; Message = 'build component' },
        @{ Version = '1.1'; Message = 'three or four' }
    )) {
        Set-ModuleVersionFixture -Path $fixtureManifestPath -Version $case.Version
        Assert-Throws -Action {
            & $resolverPath -ManifestPath $fixtureManifestPath -RefType 'branch'
        } -ExpectedMessage $case.Message -Description "invalid module version '$($case.Version)' is rejected"
    }
} finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force
    }
}

Write-Host 'MSI version regression harness completed successfully.'
