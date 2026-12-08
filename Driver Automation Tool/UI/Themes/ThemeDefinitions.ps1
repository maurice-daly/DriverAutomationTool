<#
    Theme definitions for Driver Automation Tool v10.0
    Provides Dark and Light themes with rounded, modern aesthetics

    Required Notice: Copyright (c) Maurice Daly. All rights reserved.
    License: PolyForm Shield License 1.0.0 (https://polyformproject.org/licenses/shield/1.0.0)
#>

$script:Themes = @{
    Dark = @{
        # Window -- IntuneGuardian dark navy base
        WindowBackground       = "#0F172A"
        WindowForeground       = "#F8FAFC"
        WindowBorder           = "#334155"

        # Sidebar -- IntuneGuardian sidebar dark
        SidebarBackground      = "#1A1A1A"
        SidebarForeground      = "#F5F5F5"
        SidebarHover           = "#334155"
        SidebarActive          = "#1E293B"
        SidebarAccent          = "#0B84F1"

        # Cards / Panels
        CardBackground         = "#1E293B"
        CardBorder             = "#334155"
        CardShadow             = "#0F172A"

        # Buttons
        ButtonPrimary          = "#0B84F1"
        ButtonPrimaryHover     = "#3B82F6"
        ButtonPrimaryForeground = "#FFFFFF"
        ButtonSecondary        = "#334155"
        ButtonSecondaryHover   = "#475569"
        ButtonSecondaryForeground = "#F8FAFC"
        ButtonDanger           = "#E74856"
        ButtonDangerHover      = "#F87171"
        ButtonSuccess          = "#107C10"
        ButtonSuccessHover     = "#16A34A"
        ButtonWarning          = "#FFAA44"
        ButtonWarningHover     = "#E69530"
        ButtonWarningForeground = "#1E293B"

        # DataGrid
        GridBackground         = "#1A1A1A"
        GridAlternate          = "#0F172A"
        GridHeader             = "#282828"
        GridHeaderForeground   = "#F5F5F5"
        GridBorder             = "#334155"
        GridSelection          = "#334155"
        GridSelectionForeground = "#F8FAFC"

        # Input
        InputBackground        = "#141E33"
        InputForeground        = "#F8FAFC"
        InputBorder            = "#334155"
        InputFocusBorder       = "#0B84F1"
        InputPlaceholder       = "#CBD5E1"

        # ComboBox
        ComboBackground        = "#1E293B"
        ComboForeground        = "#F8FAFC"
        ComboBorder            = "#334155"
        ComboDropdownBg        = "#0F172A"
        ComboHover             = "#334155"

        # CheckBox
        CheckBackground        = "#1E293B"
        CheckBorder            = "#334155"
        CheckMark              = "#0B84F1"

        # ProgressBar
        ProgressBackground     = "#334155"
        ProgressForeground     = "#22C55E"

        # Status -- IntuneGuardian semantic colors
        StatusInfo             = "#0B84F1"
        StatusSuccess          = "#4ADE80"
        StatusWarning          = "#FFAA44"
        StatusWarningBackground = "#1AFFAA44"
        StatusError            = "#E74856"
        StatusErrorText        = "#FF6B6B"

        # Known model row text -- cyan-blue in dark mode (green is too harsh)
        KnownModelForeground   = "#22D3EE"

        # Info box callouts (auth cards, notes)
        InfoBoxGreen           = "#4ADE80"
        InfoBoxGreenBg         = "#1A4ADE80"
        InfoBoxAmber           = "#FBBF24"
        InfoBoxAmberBg         = "#1AFBBF24"

        # Driver "N/A" indicator (when no driver package is available for a model)
        DriverNoPackForeground = "#FFAA44"

        # ScrollBar
        ScrollTrack            = "#0F172A"
        ScrollThumb            = "#334155"
        ScrollThumbHover       = "#475569"

        # Tab
        TabInactive            = "#1A1A1A"
        TabActive              = "#1E293B"
        TabBorder              = "#334155"
        TabForeground          = "#A1A1A1"
        TabActiveForeground    = "#F8FAFC"

        # Accent
        AccentColor            = "#0B84F1"
        AccentColorLight       = "#6DB3F2"
        # Accent colour tuned for readable text on dark card backgrounds (the base
        # AccentColor is too dim as text on dark surfaces -- use the lighter blue).
        AccentTextColor        = "#6DB3F2"
        # Strong accent fill for white text (4.9:1) -- the Build Wizard's current step marker
        AccentFillStrong       = "#0A6FD6"
        # Faint accent tint behind a selected option card
        AccentSubtle           = "#1F0B84F1"
        # Secondary text (help lines, answers under a step) on card surfaces
        TextSecondary          = "#94A3B8"

        # Modal / Pipeline
        PipelinePending        = "#4B5563"
        PipelineConnector      = "#374151"
    }
    Light = @{
        # Window -- cool grey surface so white cards stand out
        WindowBackground       = "#EEF2F6"
        WindowForeground       = "#0F172A"
        WindowBorder           = "#CBD5E1"

        # Sidebar -- distinct panel darker than main surface
        SidebarBackground      = "#E0E5EC"
        SidebarForeground      = "#334155"
        SidebarHover           = "#CBD5E1"
        SidebarActive          = "#CDD5DF"
        SidebarAccent          = "#0078D4"

        # Cards / Panels -- white cards pop against grey surface
        CardBackground         = "#FFFFFF"
        CardBorder             = "#C8D1DC"
        CardShadow             = "#D5DBE4"

        # Buttons
        ButtonPrimary          = "#0078D4"
        ButtonPrimaryHover     = "#106EBE"
        ButtonPrimaryForeground = "#F8FAFC"
        ButtonSecondary        = "#DCE2EA"
        ButtonSecondaryHover   = "#CBD5E1"
        ButtonSecondaryForeground = "#1E293B"
        ButtonDanger           = "#E74856"
        ButtonDangerHover      = "#DC2626"
        ButtonSuccess          = "#107C10"
        ButtonSuccessHover     = "#16A34A"
        ButtonWarning          = "#B45309"
        ButtonWarningHover     = "#92400E"
        ButtonWarningForeground = "#FFFFFF"

        # DataGrid
        GridBackground         = "#FFFFFF"
        GridAlternate          = "#F3F6F9"
        GridHeader             = "#E3E8EF"
        GridHeaderForeground   = "#1E293B"
        GridBorder             = "#CBD5E1"
        GridSelection          = "#B3D4F0"
        GridSelectionForeground = "#0A1628"

        # Input -- subtle grey so fields are distinguishable
        InputBackground        = "#F5F7FA"
        InputForeground        = "#0F172A"
        InputBorder            = "#B8C4D0"
        InputFocusBorder       = "#0078D4"
        InputPlaceholder       = "#64748B"

        # ComboBox
        ComboBackground        = "#F5F7FA"
        ComboForeground        = "#0F172A"
        ComboBorder            = "#B8C4D0"
        ComboDropdownBg        = "#F0F3F7"
        ComboHover             = "#E2E8F0"

        # CheckBox
        CheckBackground        = "#F5F7FA"
        CheckBorder            = "#B8C4D0"
        CheckMark              = "#0078D4"

        # ProgressBar
        ProgressBackground     = "#D5DBE4"
        ProgressForeground     = "#107C10"

        # Status -- IntuneGuardian semantic colors. These colour status text on white cards, so each
        # keeps at least 4.5:1 contrast there (the dark theme's amber and red are too light for it).
        StatusInfo             = "#0078D4"
        StatusSuccess          = "#107C10"
        StatusWarning          = "#B45309"
        StatusWarningBackground = "#20FFAA44"
        StatusError            = "#C42B1C"
        StatusErrorText        = "#C0392B"

        # Known model row text -- green reads well on the light surface
        KnownModelForeground   = "#107C10"

        # Info box callouts (auth cards, notes)
        # Text is darker than its tint so it stays readable (4.5:1) on the light callout
        InfoBoxGreen           = "#166534"
        InfoBoxGreenBg         = "#2016A34A"
        InfoBoxAmber           = "#92400E"
        InfoBoxAmberBg         = "#20D97706"

        # Driver "N/A" indicator (when no driver package is available for a model)
        DriverNoPackForeground = "#DC2626"

        # ScrollBar
        ScrollTrack            = "#E8ECF1"
        ScrollThumb            = "#B8C4D0"
        ScrollThumbHover       = "#94A3B8"

        # Tab
        TabInactive            = "#E3E8EF"
        TabActive              = "#FFFFFF"
        TabBorder              = "#CBD5E1"
        TabForeground          = "#64748B"
        TabActiveForeground    = "#0F172A"

        # Accent
        AccentColor            = "#0078D4"
        AccentColorLight       = "#6DB3F2"
        # Accent colour tuned for readable text on light card backgrounds (the lighter
        # accent blue is too faint on white -- keep the darker accent for text).
        AccentTextColor        = "#0078D4"
        # Strong accent fill for white text -- the Build Wizard's current step marker
        AccentFillStrong       = "#0067C0"
        # Faint accent tint behind a selected option card
        AccentSubtle           = "#140078D4"
        # Secondary text (help lines, answers under a step) on card surfaces
        TextSecondary          = "#475569"

        # Modal / Pipeline
        PipelinePending        = "#C8D1DC"
        PipelineConnector      = "#D5DBE4"
    }
}

function Get-DATTheme {
    param ([ValidateSet('Dark', 'Light')][string]$ThemeName = 'Dark')
    return $script:Themes[$ThemeName]
}

function Get-DATThemeResourceDictionary {
    param ([ValidateSet('Dark', 'Light')][string]$ThemeName = 'Dark')

    $theme = $script:Themes[$ThemeName]
    $resources = New-Object System.Windows.ResourceDictionary

    foreach ($key in $theme.Keys) {
        $brush = New-Object System.Windows.Media.SolidColorBrush
        $brush.Color = [System.Windows.Media.ColorConverter]::ConvertFromString($theme[$key])
        $brush.Freeze()
        $resources.Add($key, $brush)
    }

    return $resources
}
