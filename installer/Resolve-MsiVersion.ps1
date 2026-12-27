[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$ManifestPath,

    [Parameter(Mandatory)]
    [ValidateSet('branch', 'tag')]
    [string]$RefType,

    [string]$RefName
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
    throw "DAT module manifest not found: $ManifestPath"
}

try {
    $moduleManifest = Import-PowerShellDataFile -LiteralPath $ManifestPath -ErrorAction Stop
} catch {
    throw "Could not read DAT module manifest '$ManifestPath': $($_.Exception.Message)"
}

if ($null -eq $moduleManifest -or $null -eq $moduleManifest.ModuleVersion) {
    throw "DAT module manifest '$ManifestPath' does not define ModuleVersion."
}

$moduleVersion = [string]$moduleManifest.ModuleVersion
$moduleVersionPattern = '^(?<major>0|[1-9][0-9]*)\.(?<minor>0|[1-9][0-9]*)\.(?<build>0|[1-9][0-9]*)(?:\.(?<revision>0|[1-9][0-9]*))?$'
if ($moduleVersion -notmatch $moduleVersionPattern) {
    throw "DAT ModuleVersion '$moduleVersion' must have three or four nonnegative numeric components."
}

function ConvertTo-MsiVersionComponent {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][int]$Minimum,
        [Parameter(Mandatory)][int]$Maximum,
        [Parameter(Mandatory)][string]$SourceVersion
    )

    if ($Text.Length -gt $Maximum.ToString().Length) {
        throw "DAT ModuleVersion '$SourceVersion' has an MSI-incompatible $Name component '$Text'; expected $Minimum-$Maximum."
    }

    $value = [int]$Text
    if ($value -lt $Minimum -or $value -gt $Maximum) {
        throw "DAT ModuleVersion '$SourceVersion' has an MSI-incompatible $Name component '$Text'; expected $Minimum-$Maximum."
    }

    return $value
}

$major = ConvertTo-MsiVersionComponent -Text $Matches['major'] -Name 'major' -Minimum 1 -Maximum 255 -SourceVersion $moduleVersion
$minor = ConvertTo-MsiVersionComponent -Text $Matches['minor'] -Name 'minor' -Minimum 0 -Maximum 255 -SourceVersion $moduleVersion
$build = ConvertTo-MsiVersionComponent -Text $Matches['build'] -Name 'build' -Minimum 0 -Maximum 65535 -SourceVersion $moduleVersion
$msiVersion = "$major.$minor.$build"

if ($RefType -eq 'tag') {
    $corePattern = '(?<core>(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*))'
    $preReleaseIdentifier = '(?:0|[1-9][0-9]*|[0-9A-Za-z-]*[A-Za-z-][0-9A-Za-z-]*)'
    $tagPattern = '^v' + $corePattern + '(?:-' + $preReleaseIdentifier + '(?:\.' + $preReleaseIdentifier + ')*)?(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$'
    if ([string]::IsNullOrWhiteSpace($RefName)) {
        throw "Invalid release tag '$RefName'; expected vMAJOR.MINOR.PATCH with optional SemVer pre-release/build metadata."
    }

    $tagMatch = [regex]::Match($RefName, $tagPattern)
    if (-not $tagMatch.Success) {
        throw "Invalid release tag '$RefName'; expected vMAJOR.MINOR.PATCH with optional SemVer pre-release/build metadata."
    }

    $tagVersion = $tagMatch.Groups['core'].Value
    if ($tagVersion -ne $msiVersion) {
        throw "Release tag '$RefName' version '$tagVersion' does not match checked-out DAT ModuleVersion '$moduleVersion' (MSI version '$msiVersion')."
    }
}

Write-Output $msiVersion
