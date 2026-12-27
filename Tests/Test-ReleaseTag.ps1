$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'installer\Assert-ReleaseTag.ps1'
$commit = '1111111111111111111111111111111111111111'
$tagObject = '2222222222222222222222222222222222222222'
$global:ReleaseTagTestObjects = @{}
function gh {
    param([string]$Command, [string]$Endpoint)
    if ($Command -ne 'api' -or -not $global:ReleaseTagTestObjects.ContainsKey($Endpoint)) {
        $global:LASTEXITCODE = 1
        return
    }
    $global:LASTEXITCODE = 0
    @{ object = $global:ReleaseTagTestObjects[$Endpoint] } | ConvertTo-Json -Compress
}
function Assert-Fails {
    param([scriptblock]$Action, [string]$ExpectedMessage)
    try {
        & $Action
    } catch {
        if ($_.Exception.Message -like "*$ExpectedMessage*") { return }
        throw
    }
    throw "Expected an error containing: $ExpectedMessage"
}

$ref = 'repos/owner/repo/git/ref/tags/v1%2Ftest'
$global:ReleaseTagTestObjects[$ref] = @{ type = 'commit'; sha = $commit }
& $scriptPath -Repository 'owner/repo' -Tag 'v1/test' -ExpectedCommit $commit
$global:ReleaseTagTestObjects[$ref] = @{ type = 'tag'; sha = $tagObject }
$global:ReleaseTagTestObjects["repos/owner/repo/git/tags/$tagObject"] = @{ type = 'commit'; sha = $commit }
& $scriptPath -Repository 'owner/repo' -Tag 'v1/test' -ExpectedCommit $commit
Assert-Fails { & $scriptPath -Repository 'owner/repo' -Tag 'v1/test' -ExpectedCommit ('3' * 40) } 'no longer points'
Assert-Fails { & $scriptPath -Repository 'owner/repo' -Tag 'v1/test' -ExpectedCommit 'invalid' } 'valid Git SHA'
$global:ReleaseTagTestObjects[$ref] = @{ type = 'tree'; sha = $commit }
Assert-Fails { & $scriptPath -Repository 'owner/repo' -Tag 'v1/test' -ExpectedCommit $commit } 'does not resolve to a commit'
$global:ReleaseTagTestObjects[$ref] = @{ type = 'commit'; sha = 'invalid' }
Assert-Fails { & $scriptPath -Repository 'owner/repo' -Tag 'v1/test' -ExpectedCommit $commit } 'Invalid Git object'
Assert-Fails { & $scriptPath -Repository 'owner/repo' -Tag 'missing' -ExpectedCommit $commit } 'Unable to resolve'
$global:ReleaseTagTestObjects[$ref] = @{ type = 'tag'; sha = $tagObject }
$global:ReleaseTagTestObjects["repos/owner/repo/git/tags/$tagObject"] = @{ type = 'tag'; sha = $tagObject }
Assert-Fails { & $scriptPath -Repository 'owner/repo' -Tag 'v1/test' -ExpectedCommit $commit } 'annotated-tag depth'
Write-Host 'PASS: release tag provenance checks.'
