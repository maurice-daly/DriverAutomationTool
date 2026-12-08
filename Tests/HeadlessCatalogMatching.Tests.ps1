BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $headlessPath = Join-Path $repoRoot 'Driver Automation Tool\Start-DATHeadlessBuild.ps1'
    $headlessAst = [Management.Automation.Language.Parser]::ParseFile($headlessPath, [ref]$null, [ref]$null)
    $catalogResolutionNode = $headlessAst.FindAll({
        param($item)
        $item -is [Management.Automation.Language.IfStatementAst] -and
            $item.Extent.Text -like '*Get-DATOEMModelInfo*'
    }, $true) | Sort-Object { $_.Extent.StartOffset } | Select-Object -First 1
    if ($null -eq $catalogResolutionNode) { throw 'Headless catalog version resolution not found' }
    $catalogResolutionBlock = [scriptblock]::Create($catalogResolutionNode.Extent.Text)
    function Get-DATOEMModelInfo { param($RequiredOEMs, $OS, $Architecture) $script:driverCatalog }
}

Describe 'Headless driver catalog version matching' {
    It 'preserves exact-match priority, first-match order, and OEM-scoped baseboard fallback' {
        $script:driverCatalog = @(
            [pscustomobject]@{ OEM = 'Dell'; Model = 'Dell Alias'; Baseboards = 'BOARD-A,BOARD-B'; Version = '2.0' }
            [pscustomobject]@{ OEM = 'Dell'; Model = 'Latitude 7450'; Baseboards = 'BOARD-A'; Version = '1.0' }
            [pscustomobject]@{ OEM = 'Dell'; Model = 'Latitude 7450'; Baseboards = 'BOARD-A'; Version = '1.1' }
            [pscustomobject]@{ OEM = 'Dell'; Model = 'Dell Other Alias'; Baseboards = 'BOARD-A'; Version = '3.0' }
            [pscustomobject]@{ OEM = 'HP'; Model = 'HP Catalog Model'; Baseboards = 'BOARD-A'; Version = '4.0' }
        )
        $config = [pscustomobject]@{
            Platform = 'Configuration Manager'
            PackageType = 'Drivers'
            Architecture = 'x64'
        }
        $headlessModels = @(
            [pscustomobject]@{ OEM = 'DELL'; Model = 'Latitude 7450'; OS = 'Windows 11'; Baseboards = 'BOARD-A'; Version = 'old' }
            [pscustomobject]@{ OEM = 'Dell'; Model = 'Custom Dell'; OS = 'Windows 11'; Baseboards = 'BOARD-B; board-a'; Version = 'old' }
            [pscustomobject]@{ OEM = 'HP'; Model = 'Custom HP'; OS = 'Windows 11'; Baseboards = 'BOARD-A'; Version = 'old' }
            [pscustomobject]@{ OEM = 'Lenovo'; Model = 'Custom Lenovo'; OS = 'Windows 11'; Baseboards = 'BOARD-A'; Version = 'old' }
        )

        . $catalogResolutionBlock

        $headlessModels[0].Version | Should -Be '1.0'
        $headlessModels[1].Version | Should -Be '2.0'
        $headlessModels[2].Version | Should -Be '4.0'
        $headlessModels[3].Version | Should -Be 'old'
    }
}
