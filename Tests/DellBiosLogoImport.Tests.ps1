BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $corePath = Join-Path $repoRoot 'Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
    $uiPath = Join-Path $repoRoot 'Driver Automation Tool\UI\MainApplication.ps1'
    $coreAst = [Management.Automation.Language.Parser]::ParseFile($corePath, [ref]$null, [ref]$null)
    $converter = $coreAst.Find({
        param($item)
        $item -is [Management.Automation.Language.FunctionDefinitionAst] -and
            $item.Name -eq 'ConvertTo-DATDellBiosLogoAction'
    }, $true)
    if ($null -eq $converter) { throw 'Dell BIOS logo action converter not found' }
    . ([scriptblock]::Create($converter.Extent.Text))

    $uiAst = [Management.Automation.Language.Parser]::ParseFile($uiPath, [ref]$null, [ref]$null)
    foreach ($name in @('Set-DATDellBIOSLogoAction', 'Sync-DATDellBIOSLogoActionFromImport')) {
        $node = $uiAst.Find({
            param($item)
            $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name
        }.GetNewClosure(), $true)
        if ($null -eq $node) { throw "Dell BIOS logo UI function not found: $name" }
        . ([scriptblock]::Create($node.Extent.Text))
    }

    $script:registryWrites = @()
    $script:activityEntries = @()
    function Set-DATRegistryValue {
        param ([string]$Name, [object]$Value, [string]$Type)
        $script:registryWrites += [pscustomobject]@{ Name = $Name; Value = $Value; Type = $Type }
    }
    function Write-DATActivityLog {
        param ([string]$Message, [string]$Level)
        $script:activityEntries += [pscustomobject]@{ Message = $Message; Level = $Level }
    }
}

Describe 'Dell BIOS logo configuration import' {
    BeforeEach {
        $script:registryWrites = @()
        $script:activityEntries = @()
        $script:cmb_DellBIOSLogoAction = [pscustomobject]@{
            Items = @(
                [pscustomobject]@{ Tag = 'None' }
                [pscustomobject]@{ Tag = 'Preserve' }
                [pscustomobject]@{ Tag = 'Restore' }
            )
            SelectedItem = [pscustomobject]@{ Tag = 'None' }
        }
        $script:txt_DellBIOSLogoHint = [pscustomobject]@{ Text = '' }
        $script:DellBIOSLogoHints = @{ None = 'none'; Preserve = 'preserve'; Restore = 'restore' }
    }

    It 'updates the selector and hint when the imported file specifies a valid action' {
        $result = Sync-DATDellBIOSLogoActionFromImport -ConfigContent '"DellBIOSLogoAction"="Preserve"' `
            -ImportedAction 'Preserve'

        $script:cmb_DellBIOSLogoAction.SelectedItem.Tag | Should -BeExactly 'Preserve'
        $script:txt_DellBIOSLogoHint.Text | Should -BeExactly 'preserve'
        $result.WasInvalid | Should -BeFalse
    }

    It 'leaves the current selection unchanged when the imported file omits the action' {
        $script:cmb_DellBIOSLogoAction.SelectedItem = $script:cmb_DellBIOSLogoAction.Items[2]
        $script:txt_DellBIOSLogoHint.Text = 'restore'

        $result = Sync-DATDellBIOSLogoActionFromImport -ConfigContent '"DisableRestart"=dword:00000000' `
            -ImportedAction $null

        $result | Should -BeNullOrEmpty
        $script:cmb_DellBIOSLogoAction.SelectedItem.Tag | Should -BeExactly 'Restore'
        $script:txt_DellBIOSLogoHint.Text | Should -BeExactly 'restore'
        $script:registryWrites | Should -BeNullOrEmpty
    }

    It 'resets an invalid imported action and records a warning' {
        $result = Sync-DATDellBIOSLogoActionFromImport -ConfigContent '"DellBIOSLogoAction"="Apply"' `
            -ImportedAction 'Apply'

        $script:cmb_DellBIOSLogoAction.SelectedItem.Tag | Should -BeExactly 'None'
        $script:txt_DellBIOSLogoHint.Text | Should -BeExactly 'none'
        $script:registryWrites[-1].Value | Should -BeExactly 'None'
        $result.WasInvalid | Should -BeTrue
        $script:activityEntries[-1].Level | Should -BeExactly 'Warn'
    }
}
