[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Repository,
    [Parameter(Mandatory)]
    [string]$Tag,
    [Parameter(Mandatory)]
    [string]$ExpectedCommit
)

$ErrorActionPreference = 'Stop'
if ($ExpectedCommit -notmatch '^[0-9a-fA-F]{40}$') {
    throw 'The expected build commit is not a valid Git SHA.'
}

$tagPath = [Uri]::EscapeDataString($Tag)
$endpoint = "repos/$Repository/git/ref/tags/$tagPath"
for ($depth = 0; $depth -lt 16; $depth++) {
    $response = & gh api $endpoint
    if ($LASTEXITCODE -ne 0) { throw "Unable to resolve release tag $Tag." }
    $object = ($response | ConvertFrom-Json).object
    if ($null -eq $object -or $object.sha -notmatch '^[0-9a-fA-F]{40}$') {
        throw "Invalid Git object returned while resolving release tag $Tag."
    }
    if ($object.type -eq 'commit') {
        if ($object.sha -ine $ExpectedCommit) {
            throw "Release tag $Tag no longer points to the built commit."
        }
        Write-Host "Release tag $Tag points to the built commit."
        return
    }
    if ($object.type -ne 'tag') {
        throw "Release tag $Tag does not resolve to a commit."
    }
    $endpoint = "repos/$Repository/git/tags/$($object.sha)"
}
throw "Release tag $Tag exceeds the supported annotated-tag depth."
