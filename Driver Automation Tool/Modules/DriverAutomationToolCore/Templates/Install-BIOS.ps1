<#
    Driver Automation Tool - BIOS Install Script
    Author: Maurice Daly
    Organization: Maurice Daly
    Required Notice: Copyright (c) Maurice Daly. All rights reserved.
    License: PolyForm Shield License 1.0.0 (https://polyformproject.org/licenses/shield/1.0.0)
    OEM: {{OEM}}
    Model: {{Model}}
    OS: {{OS}}
    Version: {{Version}}
    Generated: {{Generated}}

    Prerequisites:
    - The packaging pipeline must pre-extract HP SoftPaqs and Lenovo self-extracting
      archives before WIM capture so the internal flash utilities (HPFirmwareUpdRec64.exe,
      winuptp.exe, etc.) are discoverable after WIM extraction.
    - Dell BIOS executables are self-contained updaters run directly with /s /l /p switches,
      plus /keeplogo or /DellLogo when a boot logo action was set for the build.
      Flash64W.exe is NOT used (it is a WinPE-only wrapper).
#>
param (
    [switch]$WhatIf,
    # Run as the Intune / ConfigMgr uninstall command. A flashed BIOS cannot be rolled back by
    # this script, so this logs and exits 0 without changing anything.
    [switch]$Uninstall
)

# --- 64-bit Relaunch Guard ---
# The Intune Management Extension may launch PowerShell as a 32-bit process.
# Registry writes from WOW64 land in HKLM\SOFTWARE\WOW6432Node and PNPUtil may
# not work correctly. Relaunch under native 64-bit PowerShell if needed.
if (-not [Environment]::Is64BitProcess -and [Environment]::Is64BitOperatingSystem) {
    Write-Warning "32-bit PowerShell detected -- relaunching under 64-bit PowerShell..."

    $earlyLog = Join-Path $env:ProgramData 'Microsoft\IntuneManagementExtension\Logs\DriverAutomationTool-BIOS.log'

    # Guard: script must have been invoked with -File so the path is resolvable
    $scriptPath = $MyInvocation.MyCommand.Path
    if ([string]::IsNullOrEmpty($scriptPath)) {
        Write-Warning "ERROR: Cannot determine script path -- MyInvocation.MyCommand.Path is empty. Use 'powershell.exe -File <script>' rather than dot-sourcing or &."
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [ERROR] 64-bit relaunch failed: script path is empty (run with -File parameter)" | Out-File -FilePath $earlyLog -Encoding UTF8 -Append
        exit 1
    }

    # IMPORTANT: Do NOT fall back to System32 -- from a 32-bit process, System32 is
    # WOW64-redirected to SysWOW64, which would just relaunch another 32-bit session.
    # SysNative is the WOW64 alias that resolves to the real (64-bit) System32.
    $relaunchPath = "$env:SystemRoot\SysNative\WindowsPowerShell\v1.0\powershell.exe"
    if (-not (Test-Path $relaunchPath)) {
        Write-Warning "ERROR: 64-bit PowerShell not found at '$relaunchPath' -- cannot relaunch."
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [ERROR] 64-bit relaunch failed: SysNative path not accessible" | Out-File -FilePath $earlyLog -Encoding UTF8 -Append
        exit 1
    }

    $relaunchArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$scriptPath`"")
    if ($WhatIf) { $relaunchArgs += '-WhatIf' }
    if ($Uninstall) { $relaunchArgs += '-Uninstall' }
    Write-Host "INFO: Launching 64-bit process: $relaunchPath $($relaunchArgs -join ' ')" -ForegroundColor Cyan
    try {
        $proc = Start-Process -FilePath $relaunchPath -ArgumentList $relaunchArgs -Wait -PassThru -NoNewWindow -ErrorAction Stop
        Write-Host "INFO: 64-bit process exited with code $($proc.ExitCode)" -ForegroundColor Cyan
        exit $proc.ExitCode
    } catch {
        Write-Warning "ERROR: 64-bit relaunch failed: $($_.Exception.Message)"
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [ERROR] 64-bit relaunch failed: $($_.Exception.Message)" | Out-File -FilePath $earlyLog -Encoding UTF8 -Append
        exit 1
    }
}

# --- WinPE Guard ---
# This script flashes and then schedules its own restart (shutdown.exe), which makes sense on an
# installed Windows OS only. WinPE sets the MiniNT key and an installed OS never does, so refuse
# there before anything is logged, flashed or scheduled.
function Test-DATWinPE {
    param ([string]$KeyPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\MiniNT')
    Test-Path -LiteralPath $KeyPath
}
if (Test-DATWinPE) {
    Write-Warning 'WinPE detected -- Install-BIOS.ps1 only runs on an installed Windows OS. Nothing was flashed and no restart was scheduled.'
    exit 1
}

$LogFile = Join-Path $env:ProgramData "Microsoft\IntuneManagementExtension\Logs\DriverAutomationTool-BIOS.log"

function Write-CMTraceLog {
    param (
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('1','2','3')][string]$Severity = '1',
        [string]$Component = 'DriverAutomationTool-BIOS'
    )
    $Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
    $Time = Get-Date -Format "HH:mm:ss.fff"
    $Date = Get-Date -Format "MM-dd-yyyy"
    $LogEntry = "<![LOG[$Timestamp $Message]LOG]!><time=""$Time+000"" date=""$Date"" component=""$Component"" context="""" type=""$Severity"" thread=""$PID"" file="""">"
    $LogDir = Split-Path $LogFile -Parent
    if (-not (Test-Path $LogDir)) { New-Item -Path $LogDir -ItemType Directory -Force | Out-Null }
    Add-Content -Path $LogFile -Value $LogEntry -Encoding UTF8 -ErrorAction SilentlyContinue

    # Console output with severity-appropriate formatting
    switch ($Severity) {
        '1' { Write-Host "[$Timestamp] [INFO] $Message" }
        '2' { Write-Host "[$Timestamp] [WARN] $Message" -ForegroundColor Yellow }
        '3' { Write-Host "[$Timestamp] [ERROR] $Message" -ForegroundColor Red }
    }
}

function Set-DATInstallStatus {
    <#
        Records a machine-readable status record alongside the version marker so custom
        reporting (registry scraping) can see the outcome of the LAST run -- including
        failures, which otherwise leave no registry trace at all. Written on every real
        (non-WhatIf) exit path, success or failure. Exit codes are stored as strings so
        negative / large tool codes (e.g. -1, HRESULTs) survive intact.
    #>
    param (
        [Parameter(Mandatory)][string]$RegPath,
        [Parameter(Mandatory)][ValidateSet('Success','PendingReboot','AlreadyCurrent','NoContent','RetryScheduled','Failed')][string]$Result,
        [int]$ToolExitCode = 0,
        [int]$ScriptExitCode = 0,
        [string]$Phase = '',
        [string]$ErrorMessage = ''
    )
    try {
        if (-not (Test-Path $RegPath)) { New-Item -Path $RegPath -Force | Out-Null }
        $nowUtc = (Get-Date).ToUniversalTime().ToString('o')
        Set-ItemProperty -Path $RegPath -Name 'LastResult'         -Value $Result                   -Force
        Set-ItemProperty -Path $RegPath -Name 'LastRunUtc'         -Value $nowUtc                   -Force
        Set-ItemProperty -Path $RegPath -Name 'LastToolExitCode'   -Value ([string]$ToolExitCode)   -Force
        Set-ItemProperty -Path $RegPath -Name 'LastScriptExitCode' -Value ([string]$ScriptExitCode) -Force
        Set-ItemProperty -Path $RegPath -Name 'LastErrorPhase'     -Value $Phase                    -Force
        Set-ItemProperty -Path $RegPath -Name 'LastError'          -Value $ErrorMessage             -Force
        # Whether this run installed silently during Autopilot provisioning (Test-DATAutopilotProvisioning)
        $installContext = if ($script:DATAutopilot -and $script:DATAutopilot.InProvisioning) { "AutopilotProvisioning:$($script:DATAutopilot.Phase)" } else { 'Standard' }
        Set-ItemProperty -Path $RegPath -Name 'LastInstallContext' -Value $installContext           -Force

        # Running attempt counter -- lets reporting spot devices stuck retrying/failing
        $priorAttempts = 0
        try { $priorAttempts = [int](Get-ItemProperty -Path $RegPath -Name 'AttemptCount' -ErrorAction SilentlyContinue).AttemptCount } catch { $priorAttempts = 0 }
        Set-ItemProperty -Path $RegPath -Name 'AttemptCount' -Value ($priorAttempts + 1) -Type DWord -Force

        if ($Result -in @('Success','PendingReboot','AlreadyCurrent')) {
            Set-ItemProperty -Path $RegPath -Name 'LastSuccessUtc' -Value $nowUtc -Force
            # Successful (or no-op) run -- clear any prior deferral/failure reason so custom
            # reporting reflects the current healthy state rather than a stale cause.
            Remove-ItemProperty -Path $RegPath -Name 'Reason' -Force -ErrorAction SilentlyContinue

            # Clear the toast deferral/snooze counters now the update has been applied, prestaged
            # or confirmed current. Only the "max deferrals reached" path cleared these before, so
            # after a normal "Update Now" / auto-install / already-current completion the old
            # DeferralCount lingered -- polluting custom reporting AND bleeding into the NEXT BIOS
            # version's deferral budget (a device that hit the limit once would force-install the
            # next update on the very first prompt). The counter is scoped per update type
            # (Toast\BIOS); the legacy shared 'Toast' values are also cleared so devices upgraded
            # from the pre-scoping build don't leave stale data behind at the old path.
            foreach ($toastStateKey in @('HKLM:\SOFTWARE\DriverAutomationTool\Toast\BIOS', 'HKLM:\SOFTWARE\DriverAutomationTool\Toast')) {
                if (-not (Test-Path $toastStateKey)) { continue }
                $hadDeferralState = ($null -ne (Get-ItemProperty -Path $toastStateKey -Name 'DeferralCount' -ErrorAction SilentlyContinue).DeferralCount) -or `
                                    ($null -ne (Get-ItemProperty -Path $toastStateKey -Name 'SnoozeUntil'   -ErrorAction SilentlyContinue).SnoozeUntil)
                Remove-ItemProperty -Path $toastStateKey -Name 'DeferralCount' -Force -ErrorAction SilentlyContinue
                Remove-ItemProperty -Path $toastStateKey -Name 'SnoozeUntil'   -Force -ErrorAction SilentlyContinue
                if ($hadDeferralState) {
                    Write-CMTraceLog "Cleared toast deferral state (DeferralCount/SnoozeUntil) under '$toastStateKey' after '$Result' -- reset for the next update cycle"
                }
            }
        } else {
            # Deferral (RetryScheduled) or failure (Failed/NoContent) -- surface a single
            # human-readable reason for reporting. Prefer the supplied message, falling back
            # to the phase, then the raw result label.
            $reasonText = if (-not [string]::IsNullOrEmpty($ErrorMessage)) {
                $ErrorMessage
            } elseif (-not [string]::IsNullOrEmpty($Phase)) {
                "$Result ($Phase)"
            } else {
                $Result
            }
            Set-ItemProperty -Path $RegPath -Name 'Reason' -Value $reasonText -Force
        }
    } catch {
        Write-CMTraceLog "WARNING: Failed to write install status to registry -- $($_.Exception.Message)" -Severity 2
    }
}

function Get-BIOSPasswordFromRegistry {
    <#
    .SYNOPSIS
        Retrieves and decrypts a BIOS password from the registry.
        The password is stored as a DPAPI-encrypted SecureString blob (machine-scope),
        set by Set-DATBIOSPassword or the Intune proactive remediation script.
        Decryption only succeeds when running as SYSTEM on the same machine that encrypted it.
    #>
    $regPath = 'HKLM:\SOFTWARE\DriverAutomationTool\BIOS'
    try {
        $encryptedBlob = (Get-ItemProperty -Path $regPath -Name 'Password' -ErrorAction SilentlyContinue).Password
        if ([string]::IsNullOrEmpty($encryptedBlob)) {
            Write-CMTraceLog "No BIOS password configured in registry -- proceeding without password"
            return $null
        }

        $secureString = ConvertTo-SecureString -String $encryptedBlob -ErrorAction Stop
        $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureString)
        try {
            $plaintext = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
        } finally {
            [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
        }

        Write-CMTraceLog "BIOS password decrypted successfully from registry"
        return $plaintext
    } catch {
        Write-CMTraceLog "WARNING: Failed to decrypt BIOS password -- $($_.Exception.Message). Proceeding without password." -Severity 2
        return $null
    }
}

function Invoke-BIOSFlashUtility {
    <#
    .SYNOPSIS
        Executes a BIOS flash utility and captures output for logging.
    .DESCRIPTION
        Every manufacturer's flash runs through here, so BitLocker protection is confirmed off
        immediately before the tool starts. If it cannot be, the flash is not attempted.
    #>
    param (
        [Parameter(Mandatory)][string]$FilePath,
        [string]$Arguments,
        # Not enforced: the flash tool is started with -Wait and has no time limit from this script.
        # The deployment's maximum run time is the only limit.
        [int]$TimeoutSeconds = 600
    )

    # A restart the deadline task scheduled must not land during the flash
    Stop-DATPendingDeadlineRestart

    if (-not (Confirm-DATBitLockerSuspended -Stage 'Flash')) {
        $script:installPhase = 'BitLocker'
        throw "BitLocker protection on $($env:SystemDrive) is on and could not be suspended, so the firmware was not flashed (flashing would trigger BitLocker recovery at the next restart). It will be retried on the next run."
    }

    Write-CMTraceLog "Executing: $FilePath $Arguments"

    $stdOut = Join-Path $env:TEMP "bios_stdout.txt"
    $stdErr = Join-Path $env:TEMP "bios_stderr.txt"

    $processParams = @{
        FilePath               = $FilePath
        NoNewWindow            = $true
        Wait                   = $true
        PassThru               = $true
        RedirectStandardOutput = $stdOut
        RedirectStandardError  = $stdErr
    }
    if (-not [string]::IsNullOrEmpty($Arguments)) {
        $processParams['ArgumentList'] = $Arguments
    }

    try {
        $process = Start-Process @processParams -ErrorAction Stop
    } catch {
        Write-CMTraceLog "ERROR: Failed to launch BIOS flash utility '$FilePath' -- $($_.Exception.Message)" -Severity 3
        return -1
    }

    if (Test-Path $stdOut) {
        $output = Get-Content $stdOut -ErrorAction SilentlyContinue
        foreach ($line in $output) {
            if (-not [string]::IsNullOrWhiteSpace($line)) { Write-CMTraceLog "BIOS Flash: $line" }
        }
        Remove-Item $stdOut -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path $stdErr) {
        $errOutput = Get-Content $stdErr -ErrorAction SilentlyContinue
        foreach ($line in $errOutput) {
            if (-not [string]::IsNullOrWhiteSpace($line)) { Write-CMTraceLog "BIOS Flash Error: $line" -Severity 2 }
        }
        Remove-Item $stdErr -Force -ErrorAction SilentlyContinue
    }

    Write-CMTraceLog "BIOS flash utility exit code: $($process.ExitCode)"
    return $process.ExitCode
}

function Get-DATBitLockerProtection {
    <#
    .SYNOPSIS
        Reads BitLocker protection on the OS drive.
    .DESCRIPTION
        Reads Win32_EncryptableVolume directly rather than through Get-BitLockerVolume, so a
        missing BitLocker module or a failed query reports Unknown instead of looking like
        "BitLocker is not enabled". State is one of:
          On           -- protectors are active: a firmware change would trigger recovery
          Off          -- not protecting (suspended, or the drive is not encrypted)
          NotAvailable -- BitLocker is not part of this edition of Windows
          Unknown      -- the state could not be read (Detail says why)
        Volume is the WMI instance, for suspending when the state is On.
    #>
    try {
        $vol = Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftVolumeEncryption' -ClassName 'Win32_EncryptableVolume' `
            -Filter "DriveLetter='$($env:SystemDrive)'" -ErrorAction Stop
    } catch {
        if ("$($_.Exception.NativeErrorCode)" -in @('InvalidNamespace', 'InvalidClass')) {
            return [pscustomobject]@{ State = 'NotAvailable'; Volume = $null; Detail = 'BitLocker is not available on this edition of Windows' }
        }
        return [pscustomobject]@{ State = 'Unknown'; Volume = $null; Detail = "query failed: $($_.Exception.Message)" }
    }
    if ($null -eq $vol) {
        return [pscustomobject]@{ State = 'Unknown'; Volume = $null; Detail = "$($env:SystemDrive) is not listed as an encryptable volume" }
    }
    try {
        $status = Invoke-CimMethod -InputObject $vol -MethodName 'GetProtectionStatus' -ErrorAction Stop
        if ($status.ReturnValue -ne 0) {
            return [pscustomobject]@{ State = 'Unknown'; Volume = $vol; Detail = ('GetProtectionStatus returned 0x{0:X8}' -f [uint32]$status.ReturnValue) }
        }
        switch ([int]$status.ProtectionStatus) {
            0       { return [pscustomobject]@{ State = 'Off'; Volume = $vol; Detail = '' } }
            1       { return [pscustomobject]@{ State = 'On';  Volume = $vol; Detail = '' } }
            default { return [pscustomobject]@{ State = 'Unknown'; Volume = $vol; Detail = "protection status $($status.ProtectionStatus) (volume locked?)" } }
        }
    } catch {
        return [pscustomobject]@{ State = 'Unknown'; Volume = $vol; Detail = "GetProtectionStatus failed: $($_.Exception.Message)" }
    }
}

function Confirm-DATBitLockerSuspended {
    <#
    .SYNOPSIS
        Makes sure BitLocker protection on the OS drive is off before a firmware change.
    .DESCRIPTION
        Firmware changes the TPM measurements, so if protection is on when new firmware runs, the
        key is not released and the device boots to the BitLocker recovery screen. Called
        immediately before the flash tool runs and immediately before the restart: anything
        that runs in between (an Intune BitLocker policy, a compliance or remediation script, an
        OEM agent, the user) can turn protection back on.

        Reads the state, suspends for one restart when it is On, and reads it back. A state
        that cannot be read is retried. Returns $true only when protection is confirmed off,
        or BitLocker is not part of this edition of Windows; the caller must not flash or
        restart otherwise.
    #>
    param(
        [Parameter(Mandatory)][ValidateSet('Flash', 'Restart')][string]$Stage,
        [int]$Attempts = 3
    )
    for ($attempt = 1; $attempt -le $Attempts; $attempt++) {
        $state = Get-DATBitLockerProtection
        $detail = if ($state.Detail) { " -- $($state.Detail)" } else { '' }
        switch ($state.State) {
            'NotAvailable' {
                Write-CMTraceLog "[BitLocker] Before the $($Stage.ToLower()): BitLocker is not available on this edition of Windows -- nothing to suspend"
                return $true
            }
            'Off' {
                $how = if ($script:BitLockerSuspended) { 'suspended by this run' } else { 'already off (suspended, or the drive is not encrypted)' }
                Write-CMTraceLog "[BitLocker] Before the $($Stage.ToLower()): protection on $($env:SystemDrive) is OFF -- $how"
                return $true
            }
            'On' {
                try {
                    # One restart, or the count set for this firmware ($script:BitLockerSuspendCount, 2 for
                    # Surface). Unset, 0 or negative falls back to 1, never 0 (indefinite); a value that is
                    # not a number throws here, so nothing is suspended and the caller does not proceed.
                    $suspendCount = $(if ($script:BitLockerSuspendCount -ge 1) { [uint32]$script:BitLockerSuspendCount } else { [uint32]1 })
                    Write-CMTraceLog "[BitLocker] Before the $($Stage.ToLower()): protection on $($env:SystemDrive) is ON -- suspending for $suspendCount restart$(if ($suspendCount -ne 1) { 's' }) (attempt $attempt of $Attempts)"
                    $suspend = Invoke-CimMethod -InputObject $state.Volume -MethodName 'DisableKeyProtectors' -Arguments @{ DisableCount = $suspendCount } -ErrorAction Stop
                    if ($suspend.ReturnValue -eq 0) {
                        $script:BitLockerSuspended = $true
                        Write-CMTraceLog "[BitLocker] Suspend accepted -- reading the state back to confirm"
                    } else {
                        Write-CMTraceLog ("[BitLocker] Suspend was refused: DisableKeyProtectors returned 0x{0:X8}" -f [uint32]$suspend.ReturnValue) -Severity 2
                    }
                } catch {
                    Write-CMTraceLog "[BitLocker] Suspend failed: $($_.Exception.Message)" -Severity 2
                }
                # The next read (next attempt, or the final read below) confirms it took effect
            }
            default {
                Write-CMTraceLog "[BitLocker] Before the $($Stage.ToLower()): protection state could not be read (attempt $attempt of $Attempts)$detail" -Severity 2
                if ($attempt -lt $Attempts) { Start-Sleep -Seconds 3 }
            }
        }
    }
    # Final read: a suspend made on the last attempt is confirmed here
    $final = Get-DATBitLockerProtection
    if ($final.State -in @('Off', 'NotAvailable')) {
        Write-CMTraceLog "[BitLocker] Before the $($Stage.ToLower()): protection on $($env:SystemDrive) is confirmed $($final.State.ToUpper())"
        return $true
    }
    $finalDetail = if ($final.Detail) { " ($($final.Detail))" } else { '' }
    Write-CMTraceLog "[BitLocker] Before the $($Stage.ToLower()): protection on $($env:SystemDrive) is $($final.State.ToUpper())$finalDetail and could not be confirmed as suspended" -Severity 3
    return $false
}

function Test-DATEarlierFirmwareStaged {
    <#
    .SYNOPSIS
        True when an earlier run staged firmware that is still waiting for a restart.
    .DESCRIPTION
        The marker records the boot the firmware was staged in; if the device has not restarted
        since, that firmware applies at the next restart, so BitLocker must stay suspended for it
        even if this run's own flash did not go ahead.
    #>
    try {
        $marker = Get-ItemProperty -Path $VersionRegPath -ErrorAction Stop
        if ($marker.PendingReboot -ne 1 -or -not $marker.PendingRebootBootTime) { return $false }
        $stagedBoot  = [datetime]::Parse($marker.PendingRebootBootTime, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind)
        $currentBoot = (Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime
        return ([math]::Abs(($currentBoot - $stagedBoot).TotalMinutes) -le 1)
    } catch {
        return $false
    }
}

function Resume-BitLockerProtection {
    <#
    .SYNOPSIS
        Turns BitLocker protection back on after this run suspended it but did not flash, so the
        drive is not left unprotected. Not used while earlier staged firmware is still waiting
        for a restart: resuming then would trigger recovery when that firmware applies.
    #>
    if (Test-DATEarlierFirmwareStaged) {
        Write-CMTraceLog "[BitLocker] Leaving protection suspended: firmware staged by an earlier run is still waiting for a restart, and resuming now would trigger recovery when it applies" -Severity 2
        return
    }
    $state = Get-DATBitLockerProtection
    if ($state.State -ne 'Off') { return }
    try {
        $resume = Invoke-CimMethod -InputObject $state.Volume -MethodName 'EnableKeyProtectors' -ErrorAction Stop
        if ($resume.ReturnValue -eq 0) {
            Write-CMTraceLog "[BitLocker] Protection re-enabled -- the firmware was not flashed"
        } else {
            Write-CMTraceLog ("[BitLocker] WARNING: re-enabling protection returned 0x{0:X8}" -f [uint32]$resume.ReturnValue) -Severity 2
        }
    } catch {
        Write-CMTraceLog "[BitLocker] WARNING: Failed to re-enable protection: $($_.Exception.Message)" -Severity 2
    }
}

function Test-DATMaintenanceWindowOpen {
    <#
    .SYNOPSIS
        Whether a restart can start now under the DAT maintenance window schedule in this package.
    .DESCRIPTION
        The schedule is the Intune maintenance window the package was built with (empty for a
        ConfigMgr build, and for a build without one). It is read the same way as the requirement
        script reads it: a window without a Day applies every day, one with a Day starts only on
        that weekday, and a window that ends before it starts runs past midnight, so the part after
        midnight falls on the next day (Friday 22:00-02:00 ends on Saturday). The restart countdown
        (RequiredMinutes) must also finish before the window closes, so the restart never lands
        after it.
    #>
    param (
        [AllowEmptyString()][string]$MaintenanceWindowsJson = '',
        [int]$RequiredMinutes = 0,
        [datetime]$Now = (Get-Date)
    )
    $none = [pscustomobject]@{ Configured = $false; Open = $true; Detail = 'no DAT maintenance window in this package' }
    if ([string]::IsNullOrWhiteSpace($MaintenanceWindowsJson)) { return $none }
    # Assigned before it is made an array: Windows PowerShell 5.1 passes a JSON array down the
    # pipeline as one object, so @($json | ConvertFrom-Json) would merge every window into one.
    try {
        $parsed = $MaintenanceWindowsJson | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $parsed) { $windows = @() } elseif ($parsed -isnot [System.Array]) { $windows = @($parsed) } else { $windows = $parsed }
    } catch {
        return $none
    }
    if ($windows.Count -eq 0) { return $none }

    $nowDay = $Now.DayOfWeek.ToString()
    $previousDay = $Now.AddDays(-1).DayOfWeek.ToString()
    $nowTime = $Now.TimeOfDay
    $closesTooSoon = $false
    foreach ($w in $windows) {
        $day = if ($w.PSObject.Properties['Day']) { [string]$w.Day } else { '' }
        $s = "$($w.Start)".Split(':')
        $e = "$($w.End)".Split(':')
        if ($s.Count -ne 2 -or $e.Count -ne 2) { continue }
        try {
            $start = [timespan]::new([int]$s[0], [int]$s[1], 0)
            $end = [timespan]::new([int]$e[0], [int]$e[1], 0)
        } catch { continue }
        $left = $null
        if ($start -le $end) {
            if (($day -eq '' -or $day -eq $nowDay) -and $nowTime -ge $start -and $nowTime -le $end) { $left = $end - $nowTime }
        } elseif ($nowTime -ge $start) {
            # Runs past midnight, and it is the evening part: the window's own day
            if ($day -eq '' -or $day -eq $nowDay) { $left = ([timespan]::FromDays(1) - $nowTime) + $end }
        } elseif ($nowTime -le $end) {
            # The morning part belongs to the window that started the evening before
            if ($day -eq '' -or $day -eq $previousDay) { $left = $end - $nowTime }
        }
        if ($null -eq $left) { continue }
        if ($left.TotalMinutes -ge $RequiredMinutes) {
            return [pscustomobject]@{ Configured = $true; Open = $true; Detail = "inside the DAT maintenance window $($w.Start)-$($w.End)" }
        }
        $closesTooSoon = $true
    }
    $detail = if ($closesTooSoon) {
        "the DAT maintenance window closes before a $RequiredMinutes-minute restart countdown could finish"
    } else {
        "outside the DAT maintenance window (day=$nowDay, time=$($nowTime.ToString('hh\:mm')))"
    }
    return [pscustomobject]@{ Configured = $true; Open = $false; Detail = $detail }
}

function Get-DATConfigMgrWindowState {
    <#
    .SYNOPSIS
        Whether ConfigMgr maintenance windows allow a restart now.
    .DESCRIPTION
        State is one of:
          NoClient  -- no ConfigMgr client on this device
          NoWindows -- the client has no maintenance window for all deployments
          Open      -- inside such a window, with RequiredMinutes left in it
          Closed    -- outside one, or too close to its end
          Unknown   -- the client could not be asked (Detail says why); the caller waits
        Only "All deployments" windows (type 1) govern applications, which is how the BIOS update
        is deployed; software update and task sequence windows do not apply to it. The client lists
        the window occurrences it has scheduled (CCM_ServiceWindow, with StartTime and EndTime), and
        the time left is worked out from those. CCM_ServiceWindowManager.IsWindowAvailableNow is not
        used: Microsoft documents its MaxRuntime in minutes on that page and in seconds on the page
        for IsFutureWindowAvailable, and a wrong guess would let a restart run past the window.
    #>
    param (
        [int]$RequiredMinutes = 0,
        [datetime]$Now = (Get-Date)
    )
    try {
        $windows = @(Get-CimInstance -Namespace 'root\ccm\ClientSDK' -ClassName 'CCM_ServiceWindow' -ErrorAction Stop)
    } catch {
        if ("$($_.Exception.NativeErrorCode)" -in @('InvalidNamespace', 'InvalidClass')) {
            return [pscustomobject]@{ State = 'NoClient'; Detail = 'no ConfigMgr client' }
        }
        return [pscustomobject]@{ State = 'Unknown'; Detail = "could not read the ConfigMgr maintenance windows: $($_.Exception.Message)" }
    }
    $allDeployments = @($windows | Where-Object { $null -ne $_ -and [int]$_.Type -eq 1 })
    if ($allDeployments.Count -eq 0) {
        return [pscustomobject]@{ State = 'NoWindows'; Detail = 'no ConfigMgr maintenance window for all deployments' }
    }
    $readable = 0
    $closesTooSoon = $false
    $next = $null
    foreach ($w in $allDeployments) {
        try {
            if ($null -eq $w.StartTime -or $null -eq $w.EndTime) { continue }
            $start = [datetime]$w.StartTime
            $end = [datetime]$w.EndTime
        } catch { continue }
        $readable++
        if ($Now -ge $start -and $Now -lt $end) {
            if (($end - $Now).TotalMinutes -ge $RequiredMinutes) {
                return [pscustomobject]@{ State = 'Open'; Detail = "inside the ConfigMgr maintenance window $($start.ToString('yyyy-MM-dd HH:mm'))-$($end.ToString('HH:mm'))" }
            }
            $closesTooSoon = $true
        } elseif ($start -gt $Now -and ($null -eq $next -or $start -lt $next)) {
            $next = $start
        }
    }
    if ($readable -eq 0) {
        return [pscustomobject]@{ State = 'Unknown'; Detail = 'the ConfigMgr maintenance windows have no start or end time' }
    }
    $nextText = if ($null -ne $next) { "; the next one starts $($next.ToString('yyyy-MM-dd HH:mm'))" } else { '' }
    $detail = if ($closesTooSoon) {
        "the ConfigMgr maintenance window closes before a $RequiredMinutes-minute restart countdown could finish$nextText"
    } else {
        "outside the ConfigMgr maintenance windows$nextText"
    }
    return [pscustomobject]@{ State = 'Closed'; Detail = $detail }
}

function Remove-DATRestartDeadline {
    # Removes the restart deadline task, its key and its script, once the staged firmware has
    # applied or the BIOS is current. Safe to call when none of them exists.
    Unregister-ScheduledTask -TaskPath $RestartDeadlineTaskPath -TaskName $RestartDeadlineTaskName -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $RestartDeadlineRegPath -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $RestartDeadlineScriptPath -Force -ErrorAction SilentlyContinue
}

function Set-DATRestartDeadlineBootMarker {
    # Creates the volatile subkey ThisBoot under the deadline key. Windows deletes volatile keys
    # when it restarts, so the key still being there means the device has not restarted, whatever
    # the clock has done in between (LastBootUpTime moves when the system time is changed).
    # Returns $true when the key was created.
    try {
        if ($RestartDeadlineRegPath -notmatch '^(HKLM|HKCU):\\(.+)$') { return $false }
        $hive = if ($Matches[1] -eq 'HKLM') { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }
        $key = $hive.CreateSubKey("$($Matches[2])\ThisBoot", [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [Microsoft.Win32.RegistryOptions]::Volatile)
        if ($null -eq $key) { return $false }
        $key.Close()
        return $true
    } catch {
        return $false
    }
}

function Test-DATRestartDeadlineSameBoot {
    # $true when the device has not restarted since the deadline was set, $false when it has, and
    # $null when that cannot be told. Uses the volatile ThisBoot key when it was created, and the
    # recorded boot time otherwise.
    param ($Deadline)
    if ([string]$Deadline.BootMarker -eq 'Volatile') {
        return (Test-Path -LiteralPath (Join-Path $RestartDeadlineRegPath 'ThisBoot'))
    }
    try {
        $recorded = [datetime]::Parse([string]$Deadline.BootTime, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind)
        $currentBoot = (Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime
        return ([math]::Abs(($currentBoot - $recorded).TotalMinutes) -le 1)
    } catch {
        return $null
    }
}

function Set-DATInstallRunningMarker {
    # Tells the restart deadline task that a BIOS install is running, so it does not schedule a
    # restart that could land during the flash. Needed only while a deadline exists.
    if ($WhatIf -or -not (Test-Path -LiteralPath $RestartDeadlineRegPath)) { return }
    try {
        Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'InstallRunning' -Value "$PID|$((Get-Date).ToUniversalTime().ToString('o'))" -Force -ErrorAction Stop
    } catch { }
}

function Clear-DATInstallRunningMarker {
    # Removes this run's InstallRunning value, and never another run's
    if (-not (Test-Path -LiteralPath $RestartDeadlineRegPath)) { return }
    $current = (Get-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'InstallRunning' -ErrorAction SilentlyContinue).InstallRunning
    if ("$current" -like "$PID|*") {
        Remove-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'InstallRunning' -ErrorAction SilentlyContinue
    }
}

function Test-DATInstallRunning {
    # True when the BIOS install recorded in InstallRunning is still running: its process exists
    # and started before the value was written, and the value is under 4 hours old, so a crashed
    # install whose process ID was reused cannot hold the restart back for long.
    param ($Deadline, [datetime]$NowUtc = (Get-Date).ToUniversalTime())
    $value = [string]$Deadline.InstallRunning
    if ($value -notmatch '^(\d+)\|(.+)$') { return $false }
    try {
        $since = [datetime]::Parse($Matches[2], [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
        if (($NowUtc - $since).TotalHours -gt 4) { return $false }
        $process = Get-Process -Id ([int]$Matches[1]) -ErrorAction Stop
        return ($process.StartTime.ToUniversalTime() -le $since.AddMinutes(1))
    } catch {
        return $false
    }
}

function Stop-DATPendingDeadlineRestart {
    # A restart the deadline task scheduled could land during this flash. It is cancelled first;
    # this install schedules its own restart, or sets the deadline again, once the flash is done.
    # Throws when a pending restart cannot be cancelled, so the flash does not start under it.
    $marker = Get-ItemProperty -LiteralPath $VersionRegPath -ErrorAction SilentlyContinue
    if ($null -eq $marker -or [string]$marker.RestartScheduleResult -ne 'DeadlineScheduled' -or -not $marker.RestartDueUtc) { return }
    try {
        $due = [datetime]::Parse([string]$marker.RestartDueUtc, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
    } catch { return }
    if ((Get-Date).ToUniversalTime() -ge $due) { return }
    shutdown.exe /a
    $abortCode = $LASTEXITCODE
    switch ($abortCode) {
        0 {
            Write-CMTraceLog "[RestartDeadline] Cancelled the restart the deadline task scheduled for $($due.ToLocalTime().ToString('yyyy-MM-dd HH:mm')), so it cannot land during the flash -- this install handles the restart" -Severity 2
            try { Set-ItemProperty -LiteralPath $VersionRegPath -Name 'RestartScheduleResult' -Value 'DeadlineCancelledForInstall' -Force -ErrorAction Stop } catch { }
        }
        1116 {
            # ERROR_SHUTDOWN_NOT_IN_PROGRESS: it was already cancelled
            Write-CMTraceLog "[RestartDeadline] The restart the deadline task scheduled is no longer pending"
        }
        default {
            throw "A restart scheduled by the restart deadline task is due at $($due.ToLocalTime().ToString('yyyy-MM-dd HH:mm')) and could not be cancelled (shutdown.exe /a exit code $abortCode), so the firmware was not flashed. It will be retried on the next run."
        }
    }
}

function Initialize-DATRestartDeadlineFolder {
    # The task runs this folder's script as SYSTEM, so only SYSTEM and Administrators may change
    # it. It sits under Program Files, where standard users cannot create anything; a folder
    # already there but owned by anyone else was not made here and is moved aside, never used.
    $trustedSids = @('S-1-5-18', 'S-1-5-32-544')
    if (Test-Path -LiteralPath $RestartDeadlineScriptDir) {
        $owner = $null
        try { $owner = (Get-Acl -LiteralPath $RestartDeadlineScriptDir).GetOwner([System.Security.Principal.SecurityIdentifier]).Value } catch { }
        if ($trustedSids -notcontains $owner) {
            $asideName = "RestartDeadline.untrusted-$([guid]::NewGuid().ToString('N'))"
            Write-CMTraceLog "[RestartDeadline] '$RestartDeadlineScriptDir' is owned by '$owner', not SYSTEM or Administrators -- moving it aside as $asideName" -Severity 2
            Rename-Item -LiteralPath $RestartDeadlineScriptDir -NewName $asideName -Force -ErrorAction Stop
        }
    }
    if (-not (Test-Path -LiteralPath $RestartDeadlineScriptDir)) { New-Item -Path $RestartDeadlineScriptDir -ItemType Directory -Force -ErrorAction Stop | Out-Null }
    $acl = New-Object System.Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in $trustedSids) {
        $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
            (New-Object System.Security.Principal.SecurityIdentifier($sid)), 'FullControl',
            'ContainerInherit,ObjectInherit', 'None', 'Allow')))
    }
    Set-Acl -LiteralPath $RestartDeadlineScriptDir -AclObject $acl -ErrorAction Stop
}

function Set-DATRestartDeadlineState {
    # Records what the deadline task last found. It logs only when the state changes, so a device
    # that waits days for a maintenance window adds one line, not one every 30 minutes.
    param (
        [Parameter(Mandatory)][string]$State,
        [AllowEmptyString()][string]$Detail = '',
        [ValidateSet('1', '2', '3')][string]$Severity = '1'
    )
    $previous = Get-ItemProperty -LiteralPath $RestartDeadlineRegPath -ErrorAction SilentlyContinue
    if ($null -eq $previous -or [string]$previous.LastState -ne $State) {
        Write-CMTraceLog "[RestartDeadline] $Detail" -Severity $Severity
    }
    try {
        Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'LastState' -Value $State -Force -ErrorAction Stop
        Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'LastDetail' -Value $Detail -Force -ErrorAction Stop
        Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'LastCheckUtc' -Value ((Get-Date).ToUniversalTime().ToString('o')) -Force -ErrorAction Stop
    } catch { }
}

function Invoke-DATRestartDeadline {
    <#
    .SYNOPSIS
        What the restart deadline task does. It runs as SYSTEM at startup and every 30 minutes from
        its first run until the device restarts.
    .DESCRIPTION
        Removes the task once the device has restarted since the deadline was set, or when nothing
        is waiting any more: no staged update is recorded and BitLocker protection is back on (or
        BitLocker is not available).

        Once the deadline has passed, restarts the device when every maintenance window that
        applies is open for long enough (the package's DAT window, and any ConfigMgr window), no
        BIOS install is running, and BitLocker protection is confirmed suspended. The countdown is
        the package's restart delay. A restart cancelled with 'shutdown /a' is scheduled again at
        the next check after its time has passed.

        RestartWhenSuspended (1) is set when the install could not confirm BitLocker as suspended
        and so did not restart. The task then starts at once and keeps trying to suspend it; once
        it can (2), it restarts as the install meant to, still inside the maintenance windows, and
        clears the value (0). Returns what it found.
    #>
    param ([datetime]$Now = (Get-Date))
    $roundTrip = [System.Globalization.DateTimeStyles]::RoundtripKind
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    $deadline = Get-ItemProperty -LiteralPath $RestartDeadlineRegPath -ErrorAction SilentlyContinue
    if ($null -eq $deadline) {
        Write-CMTraceLog "[RestartDeadline] The restart deadline settings are gone -- removing the restart deadline task"
        Remove-DATRestartDeadline
        return 'Removed'
    }
    $sameBoot = Test-DATRestartDeadlineSameBoot -Deadline $deadline
    if ($null -eq $sameBoot) {
        Set-DATRestartDeadlineState -State 'Unknown' -Detail 'Could not tell whether the device has restarted since the restart deadline was set -- trying again in 30 minutes' -Severity 2
        return 'Unknown'
    }
    if (-not $sameBoot) {
        Write-CMTraceLog "[RestartDeadline] The device has restarted since the restart deadline was set -- removing the restart deadline task"
        Remove-DATRestartDeadline
        return 'Removed'
    }

    $marker = Get-ItemProperty -LiteralPath $VersionRegPath -ErrorAction SilentlyContinue
    if ($null -eq $marker -or $marker.PendingReboot -ne 1) {
        # Nothing staged is recorded. The restart is still needed while BitLocker is suspended (a
        # flash tool that reported no restart was needed), but not once protection is back on.
        $protection = Get-DATBitLockerProtection
        if ($protection.State -in @('On', 'NotAvailable')) {
            Write-CMTraceLog "[RestartDeadline] No staged BIOS update is recorded and BitLocker protection is $($protection.State) -- nothing to restart for; removing the restart deadline task"
            Remove-DATRestartDeadline
            return 'Removed'
        }
    }

    $nowUtc = $Now.ToUniversalTime()
    $deadlineUtc = $null
    try { $deadlineUtc = [datetime]::Parse([string]$deadline.DeadlineUtc, $invariant, $roundTrip).ToUniversalTime() } catch { }
    $beforeDeadline = $null -ne $deadlineUtc -and $nowUtc -lt $deadlineUtc
    $restartWhenSuspended = [string]$deadline.RestartWhenSuspended
    if ($beforeDeadline) {
        if ($restartWhenSuspended -eq '1') {
            if (-not (Confirm-DATBitLockerSuspended -Stage 'Restart')) {
                Set-DATRestartDeadlineState -State 'WaitingForBitLocker' -Detail 'BitLocker protection still could not be confirmed as suspended, so any restart now would trigger BitLocker recovery when the staged firmware applies. Trying again in 30 minutes.' -Severity 3
                return 'WaitingForBitLocker'
            }
            try { Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'RestartWhenSuspended' -Value '2' -Force -ErrorAction Stop } catch { }
            $restartWhenSuspended = '2'
            Set-DATRestartDeadlineState -State 'BitLockerSuspended' -Detail 'BitLocker protection is now confirmed suspended -- restarting as the install meant to, inside the maintenance windows'
        } elseif ($restartWhenSuspended -ne '2') {
            return 'NotDue'
        }
    }

    # A restart is still counting down: this task's, or the install's own
    if ([string]$marker.RestartScheduleResult -in @('DeadlineScheduled', 'Scheduled') -and $marker.RestartDueUtc) {
        try {
            if ($nowUtc -lt [datetime]::Parse([string]$marker.RestartDueUtc, $invariant, $roundTrip).ToUniversalTime()) { return 'CountdownRunning' }
        } catch { }
    }

    if (Test-DATInstallRunning -Deadline $deadline -NowUtc $nowUtc) {
        Set-DATRestartDeadlineState -State 'InstallRunning' -Detail 'A BIOS install is running -- not restarting under it; trying again in 30 minutes'
        return 'InstallRunning'
    }

    $requiredMinutes = [int][math]::Ceiling($RestartDelaySeconds / 60) + 1
    $datWindow = Test-DATMaintenanceWindowOpen -MaintenanceWindowsJson $MaintenanceWindowsJson -RequiredMinutes $requiredMinutes -Now $Now
    $cmWindow = Get-DATConfigMgrWindowState -RequiredMinutes $requiredMinutes -Now $Now
    $waitingFor = @()
    if (-not $datWindow.Open) { $waitingFor += $datWindow.Detail }
    if ($cmWindow.State -in @('Closed', 'Unknown')) { $waitingFor += $cmWindow.Detail }
    $why = if ($beforeDeadline) { 'BitLocker is suspended and the update is ready' } else { 'The restart deadline has passed' }
    if ($waitingFor.Count -gt 0) {
        Set-DATRestartDeadlineState -State 'WaitingForWindow' -Detail "$why. Waiting to restart: $($waitingFor -join '; ')" -Severity 2
        return 'WaitingForWindow'
    }

    if (-not (Confirm-DATBitLockerSuspended -Stage 'Restart')) {
        Set-DATRestartDeadlineState -State 'BlockedBitLocker' -Detail 'NOT restarting: BitLocker protection could not be confirmed as suspended, and restarting with protection on would trigger BitLocker recovery when the staged firmware applies. Trying again in 30 minutes.' -Severity 3
        return 'BlockedBitLocker'
    }

    $minutes = [int][math]::Round($RestartDelaySeconds / 60, 0)
    $notice = if ($beforeDeadline) {
        "A BIOS firmware update from Driver Automation Tool is ready to apply. Your device will restart in $minutes minute(s). Please save your work."
    } else {
        "A BIOS firmware update from Driver Automation Tool is waiting for a restart, and its restart deadline has passed. Your device will restart in $minutes minute(s). Please save your work."
    }
    shutdown.exe /r /t $RestartDelaySeconds /c $notice /d p:1:18
    $exitCode = $LASTEXITCODE
    $result = switch ($exitCode) {
        0       { 'DeadlineScheduled' }
        1190    { 'AlreadyScheduledByOther' }
        1115    { 'ShutdownInProgress' }
        default { "DeadlineFailed ($exitCode)" }
    }
    if ($exitCode -eq 0) {
        Write-CMTraceLog "[RestartDeadline] $why and the device has not restarted ($($datWindow.Detail); $($cmWindow.Detail)) -- restart scheduled for $($Now.AddSeconds($RestartDelaySeconds).ToString('yyyy-MM-dd HH:mm:ss')) to apply the staged BIOS update" -Severity 2
    } else {
        # Logged once per state, not at every 30-minute check
        switch ($exitCode) {
            1190    { Set-DATRestartDeadlineState -State $result -Detail 'Another restart is already scheduled (shutdown.exe 1190) -- the BIOS update applies when it runs' -Severity 2 }
            1115    { Set-DATRestartDeadlineState -State $result -Detail 'The device is already shutting down (shutdown.exe 1115) -- the BIOS update applies on this restart' -Severity 2 }
            default { Set-DATRestartDeadlineState -State $result -Detail "shutdown.exe FAILED with exit code $exitCode -- trying again in 30 minutes" -Severity 3 }
        }
    }
    try {
        Set-ItemProperty -LiteralPath $VersionRegPath -Name 'RestartScheduledUtc' -Value $nowUtc.ToString('o') -Force -ErrorAction Stop
        Set-ItemProperty -LiteralPath $VersionRegPath -Name 'RestartScheduleResult' -Value $result -Force -ErrorAction Stop
        if ($exitCode -eq 0) {
            Set-ItemProperty -LiteralPath $VersionRegPath -Name 'RestartDueUtc' -Value $nowUtc.AddSeconds($RestartDelaySeconds).ToString('o') -Force -ErrorAction Stop
            Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'LastState' -Value $result -Force -ErrorAction Stop
            Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'LastCheckUtc' -Value $nowUtc.ToString('o') -Force -ErrorAction Stop
            # The install's restart is done; from here only the deadline applies
            if ($restartWhenSuspended -eq '2') { Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'RestartWhenSuspended' -Value '0' -Force -ErrorAction Stop }
        }
    } catch {
        Write-CMTraceLog "[RestartDeadline] WARNING: Failed to record the restart -- $($_.Exception.Message)" -Severity 2
    }
    return $result
}

function Get-DATRestartDeadlineScript {
    <#
    .SYNOPSIS
        The script the restart deadline task runs: this package's settings, then the functions it
        needs, copied from this script so the task runs the same BitLocker and maintenance window
        code as the install did.
    #>
    $quote = { param ($Value) "'" + ([string]$Value).Replace("'", "''") + "'" }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('# Driver Automation Tool - BIOS restart deadline for {{OEM}} {{Model}} {{Version}}, written by Install-BIOS.ps1.')
    $lines.Add('# Run by the SYSTEM task \Driver Automation Tool\BIOS Restart Deadline. The next BIOS install rewrites it.')
    $lines.Add("`$LogFile = $(& $quote $LogFile)")
    $lines.Add("`$VersionRegPath = $(& $quote $VersionRegPath)")
    $lines.Add("`$RestartDeadlineRegPath = $(& $quote $RestartDeadlineRegPath)")
    $lines.Add("`$RestartDeadlineTaskPath = $(& $quote $RestartDeadlineTaskPath)")
    $lines.Add("`$RestartDeadlineTaskName = $(& $quote $RestartDeadlineTaskName)")
    $lines.Add("`$RestartDeadlineScriptDir = $(& $quote $RestartDeadlineScriptDir)")
    $lines.Add("`$RestartDeadlineScriptPath = $(& $quote $RestartDeadlineScriptPath)")
    $lines.Add("`$RestartDelaySeconds = $([int]$RestartDelaySeconds)")
    $lines.Add("`$MaintenanceWindowsJson = $(& $quote $MaintenanceWindowsJson)")
    $lines.Add("`$script:BitLockerSuspendCount = $([int]$script:BitLockerSuspendCount)")
    $lines.Add('$script:BitLockerSuspended = $false')
    foreach ($name in @('Write-CMTraceLog', 'Get-DATBitLockerProtection', 'Confirm-DATBitLockerSuspended', 'Test-DATMaintenanceWindowOpen',
            'Get-DATConfigMgrWindowState', 'Remove-DATRestartDeadline', 'Set-DATRestartDeadlineState', 'Test-DATRestartDeadlineSameBoot',
            'Test-DATInstallRunning', 'Invoke-DATRestartDeadline')) {
        $lines.Add("function $name {$((Get-Command -Name $name -CommandType Function -ErrorAction Stop).Definition)}")
    }
    $lines.Add('try { [void](Invoke-DATRestartDeadline) } catch { Write-CMTraceLog "[RestartDeadline] FAILED: $($_.Exception.Message)" -Severity 3 }')
    return ($lines -join "`r`n")
}

function Get-DATRestartDeadlineArgument {
    # The task's powershell.exe arguments. -File normally; when Group Policy sets the execution
    # policy to AllSigned, an unsigned -File script is refused (the script is written on the
    # device, so it cannot carry the package's signature), and the same protected file is loaded
    # through -EncodedCommand instead.
    $policy = 'Undefined'
    try { $policy = [string](Get-ExecutionPolicy -Scope MachinePolicy) } catch { }
    if ($policy -eq 'AllSigned') {
        $bootstrap = ". ([scriptblock]::Create([System.IO.File]::ReadAllText('$($RestartDeadlineScriptPath.Replace("'", "''"))')))"
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($bootstrap))
        Write-CMTraceLog "[RestartDeadline] Group Policy sets the execution policy to AllSigned -- the task loads its script through -EncodedCommand"
        return "-NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand $encoded"
    }
    return "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$RestartDeadlineScriptPath`""
}

function Register-DATRestartDeadline {
    <#
    .SYNOPSIS
        Makes sure a staged BIOS update does not wait indefinitely for a restart, with BitLocker
        suspended all that time.
    .DESCRIPTION
        Registers the SYSTEM task '\Driver Automation Tool\BIOS Restart Deadline'. It runs at
        startup, and every 30 minutes from the deadline (RestartDeadlineHours after the first
        registration in this boot), and restarts the device once the maintenance windows allow it
        (Invoke-DATRestartDeadline). It has no end date: it runs until the device restarts, then
        removes itself at startup. Its script is written to a folder under Program Files that only
        SYSTEM and Administrators can change. A later run in the same boot keeps the deadline
        already set, so Intune retries never push it back. RestartDeadlineHours 0 means the
        package has no deadline, and removes one an earlier package set.
    #>
    param (
        [Parameter(Mandatory)][string]$Reason,
        # BitLocker could not be confirmed as suspended: start checking at once and keep trying to
        # suspend it, rather than waiting for the deadline
        [switch]$StartNow
    )
    if ([int]$RestartDeadlineHours -le 0) {
        if (Test-Path -LiteralPath $RestartDeadlineRegPath) {
            Remove-DATRestartDeadline
            Write-CMTraceLog "[RestartDeadline] Removed the restart deadline an earlier package set -- this package has none"
        }
        Write-CMTraceLog "[RestartDeadline] No restart deadline in this package -- the update waits for the next restart, with BitLocker suspended until then"
        return
    }
    $roundTrip = [System.Globalization.DateTimeStyles]::RoundtripKind
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    try {
        $deadlineUtc = $null
        $existing = Get-ItemProperty -LiteralPath $RestartDeadlineRegPath -ErrorAction SilentlyContinue
        if ($existing -and $existing.DeadlineUtc -and (Test-DATRestartDeadlineSameBoot -Deadline $existing) -eq $true) {
            try { $deadlineUtc = [datetime]::Parse([string]$existing.DeadlineUtc, $invariant, $roundTrip).ToUniversalTime() } catch { $deadlineUtc = $null }
        }
        $kept = $null -ne $deadlineUtc
        if (-not $kept) { $deadlineUtc = (Get-Date).ToUniversalTime().AddHours([int]$RestartDeadlineHours) }

        if (-not (Test-Path -LiteralPath $RestartDeadlineRegPath)) { New-Item -Path $RestartDeadlineRegPath -Force -ErrorAction Stop | Out-Null }
        if (-not $kept) {
            foreach ($stale in @('LastState', 'LastDetail', 'LastCheckUtc', 'RestartWhenSuspended', 'BootMarker', 'BootTime', 'Script')) {
                Remove-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name $stale -ErrorAction SilentlyContinue
            }
            Remove-Item -LiteralPath (Join-Path $RestartDeadlineRegPath 'ThisBoot') -Recurse -Force -ErrorAction SilentlyContinue
            $bootTime = ''
            try { $bootTime = (Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime.ToString('o') } catch { }
            $bootMarker = if (Set-DATRestartDeadlineBootMarker) { 'Volatile' } else { 'BootTime' }
            if ($bootMarker -eq 'BootTime' -and -not $bootTime) { throw 'neither the boot marker nor the boot time could be recorded, so the task could not tell when the device has restarted' }
            Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'BootMarker' -Value $bootMarker -Force -ErrorAction Stop
            Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'BootTime' -Value $bootTime -Force -ErrorAction Stop
        }
        Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'DeadlineUtc' -Value $deadlineUtc.ToString('o') -Force -ErrorAction Stop
        Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'Reason' -Value $Reason -Force -ErrorAction Stop
        Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'Package' -Value '{{OEM}} {{Model}} {{Version}}' -Force -ErrorAction Stop
        if ($StartNow) { Set-ItemProperty -LiteralPath $RestartDeadlineRegPath -Name 'RestartWhenSuspended' -Value '1' -Force -ErrorAction Stop }

        Initialize-DATRestartDeadlineFolder
        Set-Content -LiteralPath $RestartDeadlineScriptPath -Value (Get-DATRestartDeadlineScript) -Encoding UTF8 -Force -ErrorAction Stop

        $action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument (Get-DATRestartDeadlineArgument)
        # First check at the deadline, or in two minutes when checking starts now (or the kept
        # deadline has already passed). A daily trigger repeating every 30 minutes for a day has no
        # end date, unlike a one-off trigger's repetition.
        $soon = (Get-Date).AddMinutes(2)
        $firstRun = $deadlineUtc.ToLocalTime()
        if ($StartNow -or $firstRun -lt $soon) { $firstRun = $soon }
        $repeating = New-ScheduledTaskTrigger -Daily -At $firstRun
        $repeating.Repetition = (New-ScheduledTaskTrigger -Once -At $firstRun -RepetitionInterval (New-TimeSpan -Minutes 30) -RepetitionDuration (New-TimeSpan -Days 1)).Repetition
        # At startup the task finds the device has restarted and removes itself
        $atStartup = New-ScheduledTaskTrigger -AtStartup
        $principal = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
            -ExecutionTimeLimit (New-TimeSpan -Minutes 10) -MultipleInstances IgnoreNew
        Register-ScheduledTask -TaskPath $RestartDeadlineTaskPath -TaskName $RestartDeadlineTaskName -Action $action -Trigger @($repeating, $atStartup) `
            -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null
        try { Set-ItemProperty -LiteralPath $VersionRegPath -Name 'RestartDeadlineUtc' -Value $deadlineUtc.ToString('o') -Force -ErrorAction Stop } catch { }
        $how = if ($kept) { 'set by an earlier run since the last restart' } else { "$RestartDeadlineHours hour(s) from now" }
        Write-CMTraceLog "[RestartDeadline] If the device has not restarted by $($deadlineUtc.ToLocalTime().ToString('yyyy-MM-dd HH:mm')) ($how), the '$RestartDeadlineTaskPath$RestartDeadlineTaskName' task restarts it to apply the update, inside a maintenance window when one applies"
        if ($StartNow) {
            Write-CMTraceLog "[RestartDeadline] The task starts checking now: it keeps trying to suspend BitLocker, and once it can, restarts the device inside the maintenance windows" -Severity 2
        }
    } catch {
        Write-CMTraceLog "[RestartDeadline] Could not schedule the restart deadline ($($_.Exception.Message)) -- the update waits for the next restart, with BitLocker suspended until then" -Severity 2
    }
}

function Test-LenovoFlashNotRequired {
    <#
    .SYNOPSIS
        True when WinUPTP's own log says this run found the BIOS already installed.
    .DESCRIPTION
        WinUPTP exits -1 when it declines an update it considers unnecessary -- the same code it
        uses for real failures -- but its log is explicit:
          ThinkPad System Firmware update is not required, BIOS: N4MET30W -> N4MET30W, ...
        Treating that as a failure looped forever (#966). Only a log written during this run
        counts, and only when the BIOS it names is unchanged and is the BIOS the device is running,
        so a genuine failure is never read as success.
    #>
    param (
        [Parameter(Mandatory)][string]$LogDirectory,
        [Parameter(Mandatory)][datetime]$Since,
        [Parameter(Mandatory)][AllowEmptyString()][string]$CurrentBiosId
    )

    if ([string]::IsNullOrWhiteSpace($CurrentBiosId)) { return $false }
    $logs = @(Get-ChildItem -Path $LogDirectory -Filter 'winuptp*.log' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -ge $Since })
    foreach ($log in $logs) {
        foreach ($line in @(Get-Content -LiteralPath $log.FullName -ErrorAction SilentlyContinue)) {
            if ($line -match 'update is not required.*?\bBIOS:\s*([A-Za-z0-9]+)\s*->\s*([A-Za-z0-9]+)') {
                if ($Matches[1] -eq $Matches[2] -and $Matches[1] -eq $CurrentBiosId) {
                    Write-CMTraceLog "WinUPTP log ($($log.Name)): $($line.Trim())"
                    return $true
                }
            }
        }
    }
    return $false
}

function Compare-BIOSVersion {
    <#
    .SYNOPSIS
        Compares the current installed BIOS version against the available version.
        Returns $true if the available version is newer (update needed).
    #>
    param (
        [Parameter(Mandatory)][string]$AvailableBIOSVersion,
        [Parameter(Mandatory)][string]$Manufacturer,
        [string]$AvailableReleaseDate
    )

    $currentBIOS = $null
    try {
        $currentBIOS = Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop
    } catch {
        Write-CMTraceLog "ERROR: Failed to query Win32_BIOS via WMI -- $($_.Exception.Message)" -Severity 3
        return $true  # Proceed with update if we cannot determine current version
    }
    $currentVersion = $currentBIOS.SMBIOSBIOSVersion.Trim()

    Write-CMTraceLog "Current BIOS version: $currentVersion"
    Write-CMTraceLog "Available BIOS version: $AvailableBIOSVersion"

    switch -Wildcard ($Manufacturer) {
        '*Dell*' {
            try {
                # Validate that both versions are in x.y.z format before comparing
                $availableIsVersion = $AvailableBIOSVersion -match '^\d+(\.\d+){1,3}$'
                $currentIsVersion = $currentVersion -like '*.*.*'

                if ($currentIsVersion -and $availableIsVersion) {
                    # x.y.z format -- use System.Version comparison
                    if ([System.Version]$AvailableBIOSVersion -gt [System.Version]$currentVersion) {
                        Write-CMTraceLog "Dell: Newer BIOS available ($AvailableBIOSVersion > $currentVersion)"
                        return $true
                    }
                } elseif ($currentVersion -like 'A*') {
                    # Legacy Axx format
                    if ($availableIsVersion) {
                        # Moving from Axx to x.y.z -- treat as upgrade
                        Write-CMTraceLog "Dell: Format change detected (A-series to versioned) -- update available"
                        return $true
                    } elseif ($AvailableBIOSVersion -gt $currentVersion) {
                        Write-CMTraceLog "Dell: Newer BIOS available ($AvailableBIOSVersion > $currentVersion)"
                        return $true
                    }
                } else {
                    # Available version is a DAT package date stamp (ddMMyyyy) -- cannot compare
                    Write-CMTraceLog "Dell: Package version '$AvailableBIOSVersion' is not a BIOS version -- skipping comparison, proceeding with update" -Severity 2
                    return $true
                }
            } catch {
                Write-CMTraceLog "WARNING: Dell BIOS version comparison failed -- $($_.Exception.Message). Proceeding with update." -Severity 2
                return $true
            }
        }
        '*Lenovo*' {
            try {
                # Lenovo ships BIOS updates as two different package types, and the catalog stores
                # whichever version string the package declared:
                #   BIOS_* packages -- the version IS the UEFI BIOS version the device reports in
                #                      SMBIOSBIOSVersion, e.g. "N4BET77W (1.47 )" -> 1.47.
                #   FWU_*  packages -- the version is the System Firmware (UEFI capsule) version,
                #                      which runs on a completely separate counter. n4buj30w, for
                #                      example, is System Firmware 1.29 and contains UEFI BIOS 1.47.
                # The two scales are not interchangeable, so read both versions off the device and
                # only decide when they agree. Release dates cannot settle this on their own:
                # Win32_BIOS.ReleaseDate is the firmware BUILD date while the catalog carries the
                # PUBLICATION date, so a device running exactly the BIOS inside the package still
                # looks weeks out of date -- which is what prompted users to flash a BIOS they
                # already had, every single Intune cycle.
                $currentUefiVersion     = ConvertTo-BIOSVersionObject -Value (Get-LenovoUefiBiosVersion -BIOS $currentBIOS)
                $currentFirmwareVersion = ConvertTo-BIOSVersionObject -Value (Get-LenovoSystemFirmwareVersion)
                $availableVersion       = ConvertTo-BIOSVersionObject -Value $AvailableBIOSVersion
                $deviceVersions         = @(@($currentUefiVersion, $currentFirmwareVersion) | Where-Object { $null -ne $_ })

                if ($null -ne $availableVersion -and $deviceVersions.Count -gt 0) {
                    $versionDetail = @()
                    if ($null -ne $currentUefiVersion)     { $versionDetail += "UEFI BIOS $currentUefiVersion" }
                    if ($null -ne $currentFirmwareVersion) { $versionDetail += "System Firmware $currentFirmwareVersion" }
                    $versionSummary = $versionDetail -join ' / '
                    Write-CMTraceLog "Lenovo: Device reports $versionSummary | package version $AvailableBIOSVersion"

                    if ($deviceVersions -contains $availableVersion) {
                        Write-CMTraceLog "Lenovo: Package version $AvailableBIOSVersion is already installed ($versionSummary) -- no update required"
                        return $false
                    }
                    if (-not ($deviceVersions | Where-Object { $_ -ge $availableVersion })) {
                        Write-CMTraceLog "Lenovo: Newer BIOS available (package $AvailableBIOSVersion is ahead of $versionSummary)"
                        return $true
                    }
                    if (-not ($deviceVersions | Where-Object { $_ -le $availableVersion })) {
                        Write-CMTraceLog "Lenovo: Device firmware ($versionSummary) is ahead of package $AvailableBIOSVersion -- no update required"
                        return $false
                    }
                    Write-CMTraceLog "Lenovo: Package version $AvailableBIOSVersion falls between the device's own versions ($versionSummary) -- cannot tell which scale it is on, falling back to release date" -Severity 2
                }

                # Guard a null/absent BIOS release date, and require a strict 8-digit yyyyMMdd on
                # BOTH sides before comparing. The compare is ordinal (culture-independent).
                $currentReleaseDate = if ($null -ne $currentBIOS.ReleaseDate) {
                    ([datetime]$currentBIOS.ReleaseDate).ToString('yyyyMMdd')
                } else { '' }
                Write-CMTraceLog "Lenovo: Current BIOS release date: $currentReleaseDate"
                Write-CMTraceLog "Lenovo: Available BIOS version: $AvailableBIOSVersion"

                # Use release date comparison only when both dates are valid 8-digit stamps
                # (version strings like M43KT32A are not reliably sortable). This is a last
                # resort: the catalog date is a publication date and the device date is a build
                # date, so it is biased towards reporting an update.
                $datesComparable = ($AvailableReleaseDate -match '^\d{8}$') -and ($currentReleaseDate -match '^\d{8}$')
                if ($datesComparable) {
                    Write-CMTraceLog "Lenovo: Available BIOS release date: $AvailableReleaseDate"
                    if ([string]::CompareOrdinal($AvailableReleaseDate, $currentReleaseDate) -gt 0) {
                        Write-CMTraceLog "Lenovo: Newer BIOS available (release date $AvailableReleaseDate > $currentReleaseDate)"
                        return $true
                    }
                } else {
                    Write-CMTraceLog "Lenovo: No usable release date -- falling back to version string comparison" -Severity 2
                    if ($AvailableBIOSVersion -gt $currentVersion) {
                        Write-CMTraceLog "Lenovo: Newer BIOS available (version $AvailableBIOSVersion > $currentVersion)"
                        return $true
                    }
                }
            } catch {
                Write-CMTraceLog "WARNING: Lenovo BIOS version comparison failed -- $($_.Exception.Message). Proceeding with update." -Severity 2
                return $true
            }
        }
        '*HP*' {
            try {
                $AvailableBIOSVersion = $AvailableBIOSVersion.TrimEnd('.').Split(' ')[0]

                switch -Wildcard ($currentVersion) {
                    '*ver*' {
                        # Older HP format: "68xxx Ver. F.xx"
                        if ($currentVersion -match '\.F\.\d+$') {
                            $parsedCurrent = ($currentVersion -split 'Ver\.')[1].Trim()
                            if ([int]($AvailableBIOSVersion.TrimStart('F.')) -gt [int]($parsedCurrent.TrimStart('F.'))) {
                                Write-CMTraceLog "HP: Newer BIOS available (F-series format)"
                                return $true
                            }
                        } else {
                            $parsedCurrent = [System.Version](($currentVersion).TrimStart($currentVersion.Split('.')[0]).TrimStart('.').Trim().Split(' ')[0])
                            if ([System.Version]$AvailableBIOSVersion -gt $parsedCurrent) {
                                Write-CMTraceLog "HP: Newer BIOS available (versioned format)"
                                return $true
                            }
                        }
                    }
                    default {
                        # Newer HP format: Major.Minor from SystemBiosMajorVersion/SystemBiosMinorVersion
                        $currentFormatted = "$($currentBIOS.SystemBiosMajorVersion).$($currentBIOS.SystemBiosMinorVersion)"
                        if ([System.Version]$AvailableBIOSVersion -gt [System.Version]$currentFormatted) {
                            Write-CMTraceLog "HP: Newer BIOS available ($AvailableBIOSVersion > $currentFormatted)"
                            return $true
                        }
                    }
                }
            } catch {
                Write-CMTraceLog "WARNING: HP BIOS version comparison failed -- $($_.Exception.Message). Proceeding with update." -Severity 2
                return $true
            }
        }
        '*Microsoft*' {
            try {
                # Surface firmware -- version comparison
                if ([System.Version]$AvailableBIOSVersion -gt [System.Version]$currentVersion) {
                    Write-CMTraceLog "Microsoft: Newer firmware available ($AvailableBIOSVersion > $currentVersion)"
                    return $true
                }
            } catch {
                Write-CMTraceLog "WARNING: Microsoft BIOS version comparison failed -- $($_.Exception.Message). Proceeding with update." -Severity 2
                return $true
            }
        }
        '*Acer*' {
            try {
                # Acer BIOS versions are clean dotted values (e.g. 1.05, 1.27) -- use System.Version.
                # Fall back to release-date comparison (yyyyMMdd, ordinal) when either side is not
                # a parseable version.
                $availableIsVersion = $AvailableBIOSVersion -match '^\d+(\.\d+){1,3}$'
                $currentIsVersion   = $currentVersion -match '^\d+(\.\d+){1,3}$'
                if ($availableIsVersion -and $currentIsVersion) {
                    if ([System.Version]$AvailableBIOSVersion -gt [System.Version]$currentVersion) {
                        Write-CMTraceLog "Acer: Newer BIOS available ($AvailableBIOSVersion > $currentVersion)"
                        return $true
                    }
                } else {
                    $currentReleaseDate = if ($null -ne $currentBIOS.ReleaseDate) {
                        ([datetime]$currentBIOS.ReleaseDate).ToString('yyyyMMdd')
                    } else { '' }
                    $datesComparable = ($AvailableReleaseDate -match '^\d{8}$') -and ($currentReleaseDate -match '^\d{8}$')
                    if ($datesComparable) {
                        if ([string]::CompareOrdinal($AvailableReleaseDate, $currentReleaseDate) -gt 0) {
                            Write-CMTraceLog "Acer: Newer BIOS available (release date $AvailableReleaseDate > $currentReleaseDate)"
                            return $true
                        }
                    } else {
                        Write-CMTraceLog "Acer: Version/date not comparable -- proceeding with update" -Severity 2
                        return $true
                    }
                }
            } catch {
                Write-CMTraceLog "WARNING: Acer BIOS version comparison failed -- $($_.Exception.Message). Proceeding with update." -Severity 2
                return $true
            }
        }
        '*Fujitsu*' {
            try {
                # The catalog carries the BIOS release as "1.16" (LIFEBOOK, CELSIUS H) or
                # "V5.0.0.26 - R3.20.0" (ESPRIMO, CELSIUS W/J), and the device's SMBIOS string
                # wraps it in text (e.g. "Version 1.16", "V5.0.0.26 R3.20.0 for D4022-A3x").
                # Compare the release number: the R-number when there is one, otherwise the
                # first dotted number. Falls back to release date when either cannot be read.
                $fujitsuRelease = {
                    param([string]$Value)
                    if ($Value -match '\bR(\d+(?:\.\d+){1,3})\b') { return [System.Version]$Matches[1] }
                    if ($Value -match '(\d+(?:\.\d+){1,3})') { return [System.Version]$Matches[1] }
                    return $null
                }
                $availableRelease = & $fujitsuRelease $AvailableBIOSVersion
                $currentRelease   = & $fujitsuRelease $currentVersion
                if ($null -ne $availableRelease -and $null -ne $currentRelease) {
                    Write-CMTraceLog "Fujitsu: Device BIOS release $currentRelease | package release $availableRelease"
                    if ($availableRelease -gt $currentRelease) {
                        Write-CMTraceLog "Fujitsu: Newer BIOS available ($availableRelease > $currentRelease)"
                        return $true
                    }
                } else {
                    $currentReleaseDate = if ($null -ne $currentBIOS.ReleaseDate) {
                        ([datetime]$currentBIOS.ReleaseDate).ToString('yyyyMMdd')
                    } else { '' }
                    $datesComparable = ($AvailableReleaseDate -match '^\d{8}$') -and ($currentReleaseDate -match '^\d{8}$')
                    if ($datesComparable) {
                        if ([string]::CompareOrdinal($AvailableReleaseDate, $currentReleaseDate) -gt 0) {
                            Write-CMTraceLog "Fujitsu: Newer BIOS available (release date $AvailableReleaseDate > $currentReleaseDate)"
                            return $true
                        }
                    } else {
                        Write-CMTraceLog "Fujitsu: Version/date not comparable -- proceeding with update" -Severity 2
                        return $true
                    }
                }
            } catch {
                Write-CMTraceLog "WARNING: Fujitsu BIOS version comparison failed -- $($_.Exception.Message). Proceeding with update." -Severity 2
                return $true
            }
        }
        default {
            Write-CMTraceLog "Unknown manufacturer '$Manufacturer' -- skipping version comparison, proceeding with update" -Severity 2
            return $true
        }
    }

    Write-CMTraceLog "BIOS is already up to date -- no update required"
    return $false
}

function ConvertTo-BIOSVersionObject {
    <#
    .SYNOPSIS
        Parses a plain dotted numeric version ("1.29", "1.47", "1.24.0") into [System.Version].
    .DESCRIPTION
        Returns $null for anything that is not a plain dotted number -- Lenovo dual-BIOS catalog
        entries ("1.68_1.57"), BIOS ID strings and DAT date stamps included -- so callers treat an
        unparseable value as "no usable version" rather than guessing at one.
    #>
    param ([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
    $trimmed = $Value.Trim()
    if ($trimmed -notmatch '^\d+(\.\d+){1,3}$') { return $null }
    $parsed = $null
    if ([System.Version]::TryParse($trimmed, [ref]$parsed)) { return $parsed }
    return $null
}

function Get-LenovoUefiBiosVersion {
    <#
    .SYNOPSIS
        Returns the UEFI BIOS version a Lenovo device reports, as a dotted string ("1.47").
    .DESCRIPTION
        Lenovo formats SMBIOSBIOSVersion as "<BIOS ID> (<version> )" -- e.g. "N4BET77W (1.47 )" --
        and it is the bracketed value that Lenovo publishes as "UEFI BIOS" in its package readmes.
        When the string is not in that form, fall back to the SMBIOS major/minor pair, which
        carries the same number (1 and 47 for the example above).
    #>
    param ($BIOS)

    if ($null -eq $BIOS) { return '' }
    $raw = [string]$BIOS.SMBIOSBIOSVersion
    if ($raw -match '\(\s*(\d+(?:\.\d+){1,3})\s*\)') { return $Matches[1] }
    if ($null -ne $BIOS.SystemBiosMajorVersion -and $null -ne $BIOS.SystemBiosMinorVersion) {
        return "$($BIOS.SystemBiosMajorVersion).$($BIOS.SystemBiosMinorVersion)"
    }
    return ''
}

function Get-LenovoSystemFirmwareVersion {
    <#
    .SYNOPSIS
        Returns the Lenovo System Firmware (UEFI capsule) version from the device's ESRT, as "1.29".
    .DESCRIPTION
        Lenovo's FWU_* packages gate themselves on the EFI System Resource Table rather than on the
        BIOS string: n4buj30w (ThinkPad X1 Carbon Gen 13) declares
        <Version hex2dec="True">1001D^</Version> for its UEFI\RES_{...} resource, and 0x1001D
        decodes as major 1 / minor 0x1D -- "System Firmware 1.29", exactly the version its readme
        lists and the version the DAT catalog stores for that package. Windows exposes the same
        DWORD under HKLM:\SYSTEM\CurrentControlSet\Control\FirmwareResources\{GUID}\Version.

        The high-word/low-word split is Lenovo's convention (other OEMs pack the same DWORD
        differently), so this is only ever called from the Lenovo comparison. Returns an empty
        string when the system firmware resource cannot be identified, leaving the caller to fall
        back rather than compare against another component's firmware.

        The resource is identified by its PnP compatible ID, never by position or display name
        (#966). ESRT firmware type 1 (system firmware) surfaces as UEFI\CC_00010001; device
        firmware -- TrackPoint, docks, retimers, NVMe -- as UEFI\CC_00010002. FirmwareResources
        lists only the resources Windows has installed an update for, so a lone key there can be a
        TrackPoint (a ThinkPad X1 2-in-1 Gen 10 read 0x0043D518 as "System Firmware 67.54552"), and
        the display name is localised ("Systemfirmware" on German Windows).

        The version comes from the device's hardware ID, UEFI\RES_{GUID}&REV_<hex>, which carries
        the ESRT version even when FirmwareResources has no key for the system firmware at all.
    #>

    try {
        $systemFirmware = @(Get-CimInstance -ClassName Win32_PnPEntity -Filter "PNPClass='Firmware'" -ErrorAction Stop |
            Where-Object { @($_.CompatibleID) -contains 'UEFI\CC_00010001' })
        if ($systemFirmware.Count -ne 1) { return '' }

        $raw = $null
        foreach ($hardwareId in @($systemFirmware[0].HardwareID)) {
            if ($hardwareId -match '&REV_([0-9A-Fa-f]{1,8})$') {
                $raw = [Convert]::ToUInt32($Matches[1], 16)
                break
            }
        }
        if ($null -eq $raw -and $systemFirmware[0].DeviceID -match '(\{[0-9A-Fa-f\-]{36}\})') {
            $resourceKey = Join-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FirmwareResources' $Matches[1]
            $raw = (Get-ItemProperty -Path $resourceKey -Name 'Version' -ErrorAction SilentlyContinue).Version
        }
        if ($null -eq $raw) { return '' }

        $value = [uint32]$raw
        $major = [int]($value -shr 16)
        $minor = [int]($value -band 0xFFFF)
        # Lenovo encodes System Firmware 1.18 as 0x00010012. A minor above 0xFF is not a Lenovo
        # system firmware version, so refuse it rather than compare against it.
        if ($major -lt 1 -or $minor -gt 0xFF) { return '' }
        return "$major.$minor"
    } catch {
        return ''
    }
}

function Test-DATBiosConfirmedCurrent {
    <#
    .SYNOPSIS
        True when the OEM flash tool confirmed on an earlier run that this package's BIOS is
        already installed, and the device still runs the exact BIOS it confirmed.
    .DESCRIPTION
        A safety net for when Compare-BIOSVersion misjudges a device: the installer then runs the
        flash tool, the tool refuses because there is nothing to do, and without this the
        requirement, install and detection steps keep agreeing that an update is needed -- an
        endless Intune retry loop of toasts, BitLocker suspensions and failed flashes (#966).

        Written only by the installer, and only from the flash tool's own explicit report. Tied to
        both the package version and the full SMBIOS BIOS string, so it stops counting the moment
        either changes: a later flash, a rollback or a new package all invalidate it. Unlike the
        plain Version marker, it can therefore be trusted while the live BIOS is readable.
    #>
    param (
        [Parameter(Mandatory)][string]$RegPath,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Version
    )

    try {
        $marker = Get-ItemProperty -Path $RegPath -ErrorAction SilentlyContinue
        if ($null -eq $marker) { return $false }
        $confirmedBios = [string]$marker.ConfirmedCurrentBiosId
        if ([string]::IsNullOrWhiteSpace($confirmedBios) -or [string]$marker.ConfirmedCurrentVersion -ne $Version) { return $false }
        $liveBios = ([string](Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SMBIOSBIOSVersion).Trim()
        return ($liveBios -eq $confirmedBios)
    } catch {
        return $false
    }
}
{{TOAST_FUNCTIONS}}
{{PROGRESS_FUNCTIONS}}
{{PROVISIONING_FUNCTIONS}}
# Uninstall command. Older builds pointed the Intune uninstall command at this script without a
# switch, so an uninstall assignment re-ran the flash. A BIOS cannot be rolled back from here
# (most OEMs block downgrades), so record the request and leave the firmware alone.
if ($Uninstall) {
    Write-CMTraceLog "=========================================="
    Write-CMTraceLog "Driver Automation Tool - BIOS Uninstall Requested"
    Write-CMTraceLog "OEM: {{OEM}} | Model: {{Model}} | Package Version: {{Version}}"
    Write-CMTraceLog "BIOS updates cannot be rolled back by the Driver Automation Tool -- nothing was changed. Use the OEM's own tooling if a downgrade is required and permitted." -Severity 2
    Write-CMTraceLog "=========================================="
    exit 0
}

try {
    Write-CMTraceLog "=========================================="
    if ($WhatIf) { Write-CMTraceLog "*** WHATIF MODE -- no BIOS changes will be applied ***" -Severity 2 }
    Write-CMTraceLog "Driver Automation Tool - BIOS Install Starting"
    Write-CMTraceLog "OEM: {{OEM}} | Model: {{Model}}"
    Write-CMTraceLog "OS: {{OS}} | Package Version: {{Version}}"
    Write-CMTraceLog "Script Generated: {{Generated}}"
    Write-CMTraceLog "=========================================="

    # -- Verbose device / environment context (aids Intune and custom log troubleshooting) --
    # The current BIOS version and release date are logged explicitly because the requirement
    # rule now gates applicability on the BIOS release date -- this makes the comparison auditable.
    try {
        $ctxCs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        $ctxOs = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        $ctxBios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop
        $ctxBiosDate = if ($ctxBios.ReleaseDate) { ([datetime]$ctxBios.ReleaseDate).ToString('yyyy-MM-dd') } else { 'unknown' }
        Write-CMTraceLog "Device: $($ctxCs.Manufacturer) | Model: $($ctxCs.Model) | SKU: $($ctxCs.SystemSKUNumber)"
        Write-CMTraceLog "OS: $($ctxOs.Caption) ($($ctxOs.Version)) | Build: $($ctxOs.BuildNumber)"
        Write-CMTraceLog "Current BIOS: version '$($ctxBios.SMBIOSBIOSVersion)' | release date $ctxBiosDate"
        Write-CMTraceLog "Package BIOS: version '{{Version}}' | release date '{{ReleaseDate}}'"
        Write-CMTraceLog "PowerShell: $($PSVersionTable.PSVersion) | 64-bit process: $([Environment]::Is64BitProcess)"
    } catch {
        Write-CMTraceLog "WARNING: Could not gather full device context -- $($_.Exception.Message)" -Severity 2
    }

    $ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
    $WimFile = Join-Path $ScriptDir "DriverPackage.wim"
    $ExtractPath = Join-Path $env:ProgramData "DriverAutomationTool\Extract"
    $VersionRegPath = 'HKLM:\SOFTWARE\DriverAutomationTool\BIOS\{{OEM}}\{{ModelKey}}'
    # Restart deadline (Register-DATRestartDeadline). A device has one BIOS, so one key and one task.
    $RestartDeadlineRegPath = 'HKLM:\SOFTWARE\DriverAutomationTool\BIOSRestartDeadline'
    $RestartDeadlineTaskPath = '\Driver Automation Tool\'
    $RestartDeadlineTaskName = 'BIOS Restart Deadline'
    $RestartDeadlineScriptDir = Join-Path $env:ProgramFiles 'Driver Automation Tool\RestartDeadline'
    $RestartDeadlineScriptPath = Join-Path $RestartDeadlineScriptDir 'Invoke-DATRestartDeadline.ps1'
    # While a deadline exists, its task must not restart the device under this install
    Set-DATInstallRunningMarker
    $Manufacturer = '{{OEM}}'
    $installPhase = 'Init'
    $flashExitCode = $null
    # Overwritten by Show-DATStatusToast; this default stands only when the package was built
    # with toast notifications disabled (so the function never runs).
    $script:DATLastStatusToastOutcome = 'NotShown: toast notifications disabled for this package'

    Write-CMTraceLog "Script directory: $ScriptDir"
    Write-CMTraceLog "WIM file path: $WimFile"
    Write-CMTraceLog "Extract target: $ExtractPath"
    Write-CMTraceLog "Version registry path: $VersionRegPath"
    Write-CMTraceLog "Manufacturer: $Manufacturer"

    # Intune packages carry the BIOS payload as DriverPackage.wim. A ConfigMgr Application shares
    # its source folder with the legacy BIOS package, which holds the payload as loose files
    # because the task sequence BIOS script reads them directly -- so loose files are accepted
    # when there is no WIM. The DAT scripts and the HP password file are never payload.
    $datContentFiles = @('Install-BIOS.ps1', 'Show-ToastNotification.ps1', 'Show-ProgressToast.ps1', 'HPPasswordFile.bin')
    $looseContent = @()
    if (Test-Path $WimFile) {
        $wimSize = [math]::Round((Get-Item $WimFile).Length / 1MB, 2)
        Write-CMTraceLog "WIM file size: $wimSize MB"
    } else {
        $looseContent = @(Get-ChildItem -Path $ScriptDir -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notin $datContentFiles -and $_.Name -notlike 'Show-StatusToast-*.ps1' })
        if ($looseContent.Count -eq 0) {
            Write-CMTraceLog "ERROR: No WIM file at $WimFile and no BIOS payload files in $ScriptDir" -Severity 3
            throw "WIM file not found at $WimFile"
        }
        Write-CMTraceLog "No WIM file -- using $($looseContent.Count) loose payload item(s) from $ScriptDir"
    }

    # -- BIOS Version Check ------------------------------------------------------
    # Compare versions BEFORE prompting the user -- no point showing a toast if
    # the BIOS is already current.
    Write-CMTraceLog "Performing BIOS version comparison..."
    $installPhase = 'VersionCheck'
    $updateNeeded = Compare-BIOSVersion -AvailableBIOSVersion '{{Version}}' -Manufacturer $Manufacturer -AvailableReleaseDate '{{ReleaseDate}}'
    if ($updateNeeded -and (Test-DATBiosConfirmedCurrent -RegPath $VersionRegPath -Version '{{Version}}')) {
        Write-CMTraceLog "The version comparison reports an update, but the flash tool confirmed on an earlier run that this package's BIOS is installed and the BIOS has not changed since -- treating as current" -Severity 2
        $updateNeeded = $false
    }

    if (-not $updateNeeded) {
        Write-CMTraceLog "BIOS is current -- no update will be applied"

        # Write version marker to registry so detection script sees the package as installed
        if (-not (Test-Path $VersionRegPath)) {
            New-Item -Path $VersionRegPath -Force | Out-Null
        }
        Set-ItemProperty -Path $VersionRegPath -Name 'Version' -Value '{{Version}}' -Force
        Set-ItemProperty -Path $VersionRegPath -Name 'InstalledDate' -Value (Get-Date -Format 'o') -Force
        Set-ItemProperty -Path $VersionRegPath -Name 'OS' -Value '{{OS}}' -Force
        # Real hardware confirms the BIOS is current -- clear any stale PendingReboot marker
        # left over from a prior staged update whose reboot has since completed.
        $hadPendingRestart = $null -ne (Get-ItemProperty -Path $VersionRegPath -Name 'PendingReboot' -ErrorAction SilentlyContinue).PendingReboot
        foreach ($pendingValue in @('PendingReboot', 'PendingRebootBootTime', 'RestartScheduledUtc', 'RestartDueUtc', 'RestartScheduleResult', 'RestartNotice', 'RestartDeadlineUtc')) {
            Remove-ItemProperty -Path $VersionRegPath -Name $pendingValue -ErrorAction SilentlyContinue
        }
        if ($hadPendingRestart) {
            Write-CMTraceLog "[RestartAudit] A previously prestaged BIOS update has now been applied -- the pending restart completed"
        }
        if (Test-Path -LiteralPath $RestartDeadlineRegPath) {
            Remove-DATRestartDeadline
            Write-CMTraceLog "[RestartDeadline] Removed the restart deadline task -- the BIOS is current"
        }
        Write-CMTraceLog "Version marker written to registry (already current): $VersionRegPath"

        Set-DATInstallStatus -RegPath $VersionRegPath -Result 'AlreadyCurrent' -ScriptExitCode 0 -Phase 'VersionCheck'

        Write-CMTraceLog "=========================================="
        Write-CMTraceLog "BIOS update skipped -- already up to date"
        Write-CMTraceLog "=========================================="
        exit 0
    }

    # -- Previous restart audit ----------------------------------------------------
    # An update is still needed. If an earlier run prestaged this BIOS, say what became of the
    # restart it relied on: never happened (aborted with 'shutdown /a', suppressed, or the user
    # has not restarted) versus happened but the firmware did not take. Diagnostic only -- the
    # run carries on to prompt and flash as normal.
    try {
        $prevRestart = Get-ItemProperty -Path $VersionRegPath -ErrorAction SilentlyContinue
        if ($prevRestart -and $prevRestart.PendingReboot -eq 1) {
            Write-CMTraceLog "[RestartAudit] A previous run prestaged BIOS '$($prevRestart.Version)' and was waiting for a restart"
            Write-CMTraceLog "[RestartAudit] Previous outcome: phase '$($prevRestart.LastErrorPhase)' | restart schedule: '$($prevRestart.RestartScheduleResult)' | due (UTC): '$($prevRestart.RestartDueUtc)' | restart deadline (UTC): '$($prevRestart.RestartDeadlineUtc)' | user notice: '$($prevRestart.RestartNotice)'"
            $currentBoot = (Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime
            if ($prevRestart.PendingRebootBootTime) {
                $stagedBoot = [datetime]::Parse($prevRestart.PendingRebootBootTime, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind)
                if ([math]::Abs(($currentBoot - $stagedBoot).TotalMinutes) -gt 1) {
                    Write-CMTraceLog "[RestartAudit] The device HAS restarted since the prestage (booted $($currentBoot.ToString('yyyy-MM-dd HH:mm:ss'))) but the firmware still reports an older BIOS -- the prestaged update did not apply during that restart" -Severity 2
                } elseif ($prevRestart.RestartDueUtc) {
                    $prevDue = [datetime]::Parse($prevRestart.RestartDueUtc, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind)
                    if ((Get-Date).ToUniversalTime() -gt $prevDue.ToUniversalTime()) {
                        Write-CMTraceLog "[RestartAudit] The restart scheduled for $($prevDue.ToLocalTime().ToString('yyyy-MM-dd HH:mm:ss')) never happened -- the device has not rebooted since the prestage (restart aborted, e.g. 'shutdown /a', or blocked)" -Severity 2
                    } else {
                        Write-CMTraceLog "[RestartAudit] The scheduled restart is still pending (due $($prevDue.ToLocalTime().ToString('yyyy-MM-dd HH:mm:ss')))"
                    }
                } else {
                    Write-CMTraceLog "[RestartAudit] The device has not rebooted since the prestage, and no automatic restart was scheduled -- waiting on the user to restart" -Severity 2
                }
            }
        }
    } catch {
        Write-CMTraceLog "[RestartAudit] Could not audit the previous restart: $($_.Exception.Message)" -Severity 2
    }

    # -- Autopilot provisioning -------------------------------------------------
    # Decided once, before the toast gate. Nobody can answer a prompt while the Enrollment Status
    # Page runs, so the gate (prompt, deferrals, snooze) is skipped, the progress notification and
    # status toasts stay hidden, and the firmware is staged without a self-scheduled restart (see
    # the restart decision below). Deferral state is left untouched.
    $script:DATAutopilot = Test-DATAutopilotProvisioning

    # -- Toast Notification Gate (only reached when an update IS needed) ----------
    if ($script:DATAutopilot.InProvisioning) {
        Write-CMTraceLog "[Autopilot] Installing without prompting during Autopilot provisioning ($($script:DATAutopilot.Phase))"
    } else {
{{TOAST_BLOCK}}
    }

    # Optional install progress notification (no-op unless enabled for this package)
    Start-DATInstallProgress -ToastScript (Join-Path $ScriptDir 'Show-ProgressToast.ps1')

    # -- Extract WIM -------------------------------------------------------------
    if (Test-Path $ExtractPath) {
        Write-CMTraceLog "Removing previous BIOS extraction at $ExtractPath"
        Remove-Item -Path $ExtractPath -Recurse -Force -ErrorAction SilentlyContinue
    }

    New-Item -Path $ExtractPath -ItemType Directory -Force | Out-Null
    Write-CMTraceLog "Created extraction directory: $ExtractPath"

    # Extract WIM contents directly using Expand-WindowsImage (DISM /Apply-Image)
    # This avoids mounting entirely, bypassing WOF overlay issues where
    # WIM-mounted files have FILE_ATTRIBUTE_RECALL_ON_DATA_ACCESS causing
    # both Copy-Item and robocopy to fail with error 4350 / 0x10FE
    $installPhase = 'Extraction'
    if ($looseContent.Count -gt 0) {
        try {
            Write-CMTraceLog "Copying loose BIOS payload to: $ExtractPath"
            foreach ($item in $looseContent) {
                Copy-Item -Path $item.FullName -Destination $ExtractPath -Recurse -Force -ErrorAction Stop
            }
            Write-CMTraceLog "Payload copy completed successfully"
        } catch [System.Exception] {
            Write-CMTraceLog "ERROR: Failed to copy BIOS payload. Error: $($_.Exception.Message)" -Severity 3
            throw "Failed to copy BIOS payload: $($_.Exception.Message)"
        }
    } else {
        try {
            Write-CMTraceLog "Extracting BIOS package WIM directly to: $ExtractPath"
            Set-DATInstallProgress -Step 1 -MeasurePath $ExtractPath -WimFile $WimFile
            Expand-WindowsImage -ImagePath $WimFile -ApplyPath $ExtractPath -Index 1 -ErrorAction Stop
            Write-CMTraceLog "WIM extraction completed successfully"
        } catch [System.Exception] {
            Write-CMTraceLog "ERROR: Failed to extract BIOS package WIM file. Error: $($_.Exception.Message)" -Severity 3
            throw "Failed to extract BIOS package WIM file: $($_.Exception.Message)"
        }
    }

    $extractedFiles = (Get-ChildItem -Path $ExtractPath -Recurse -File -ErrorAction SilentlyContinue).Count
    Write-CMTraceLog "WIM extraction complete. Files extracted: $extractedFiles"

    # -- BitLocker ---------------------------------------------------------------
    # Protection is confirmed off immediately before the flash tool starts (in
    # Invoke-BIOSFlashUtility) and again immediately before the restart, rather than here: the
    # AC power, password and HPCMSL steps in between can take minutes or exit early, and
    # suspending here only to resume on those exits could turn protection back on while firmware
    # from an earlier run is still waiting for a restart.
    Set-DATInstallProgress -Step 2
    $script:BitLockerSuspended = $false
    # Microsoft's BitLocker guidance for Surface UEFI / TPM firmware updates is a suspend count of
    # 2 or more, as the update can take more than one restart. Fujitsu packs that carry an Intel ME
    # firmware update also take an extra restart-and-update cycle. Every other OEM stays at 1.
    $script:BitLockerSuspendCount = if ($Manufacturer -like '*Microsoft*' -or $Manufacturer -like '*Fujitsu*') { 2 } else { 1 }
    $script:FlashSucceeded = $false
    $flashExitCode = $null
    # Set by a flash tool that reports success with exit code 0 even though the new firmware only
    # takes effect after a restart (Fujitsu DskFlash run with /NRB).
    $flashNeedsRestart = $false

    if ($WhatIf) {
        Write-CMTraceLog "WHATIF: Would confirm BitLocker protection is suspended immediately before the flash and again before the restart" -Severity 2
    }

    # -- Retrieve BIOS Password (if configured) ---------------------------------
    $biosPassword = Get-BIOSPasswordFromRegistry

    # -- Manufacturer-Specific BIOS Flash ----------------------------------------

    $installPhase = 'Flash'
    Set-DATInstallProgress -Step 3
    switch -Wildcard ($Manufacturer) {

        # -- Dell ----------------------------------------------------------------
        # Dell BIOS downloads are self-contained executables (e.g. Latitude_5x40_1.25.0.exe).
        # They are run directly -- Flash64W.exe is a WinPE-only wrapper and is NOT used here.
        # Switches: /s = silent, /l=<log> = log file, /p=<pwd> = BIOS password
        '*Dell*' {
            Write-CMTraceLog "Dell BIOS update detected -- searching for BIOS executable"

            # Dell BIOS packages contain a single self-contained updater executable
            $allExes = @(Get-ChildItem -Path $ExtractPath -Recurse -Filter "*.exe" -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -ne 'Flash64W.exe' })

            if ($allExes.Count -eq 1) {
                $biosExe = $allExes[0]
            } elseif ($allExes.Count -gt 1) {
                # Multiple exes -- pick the largest (the BIOS updater is typically the biggest file)
                $biosExe = $allExes | Sort-Object Length -Descending | Select-Object -First 1
                Write-CMTraceLog "Dell: Multiple executables found -- using largest as BIOS updater: $($biosExe.Name) ($([math]::Round($biosExe.Length / 1MB, 2)) MB)" -Severity 2
            } else {
                $biosExe = $null
            }

            if (-not $biosExe) {
                Write-CMTraceLog "ERROR: No Dell BIOS executable found in extracted content" -Severity 3
                throw "No Dell BIOS executable found in extracted content"
            }

            Write-CMTraceLog "Dell BIOS executable found: $($biosExe.FullName)"

            # -- AC power check -- Dell BIOS updaters refuse to flash on battery (exit code 10) --
            if (-not $WhatIf) {
                try {
                    $battery = Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($battery) {
                        # BatteryStatus 2 = AC power connected
                        if ($battery.BatteryStatus -ne 2) {
                            Write-CMTraceLog "AC power adapter not detected (BatteryStatus=$($battery.BatteryStatus)). Dell BIOS updates require AC power -- will retry on next Intune cycle." -Severity 2
                            Set-DATInstallStatus -RegPath $VersionRegPath -Result 'RetryScheduled' -Phase 'ACPower' -ScriptExitCode 1618 -ErrorMessage 'AC power adapter not connected -- deferred to next Intune cycle'
{{STATUS_TOAST_ACPOWER_BLOCK}}
                            exit 1618  # ERROR_INSTALL_ALREADY_RUNNING -- tells Intune to retry
                        }
                        Write-CMTraceLog "AC power confirmed (BatteryStatus=$($battery.BatteryStatus))"
                    } else {
                        Write-CMTraceLog "No battery detected -- assuming desktop, skipping AC power check"
                    }
                } catch {
                    Write-CMTraceLog "WARNING: Could not check AC power status -- $($_.Exception.Message). Proceeding with flash." -Severity 2
                }
            }

            # Build arguments: /s = silent, /l = log output
            $dellLogFile = Join-Path $env:ProgramData 'Microsoft\IntuneManagementExtension\Logs\DellBIOSFlash.log'
            $flashArgs = "/s /l=$dellLogFile"
            # Boot logo switch chosen when the package was built: /keeplogo keeps a custom logo
            # through the flash, /DellLogo puts the Dell logo back. Empty adds no switch.
            $dellLogoSwitch = '{{DELL_LOGO_SWITCH}}'
            if (-not [string]::IsNullOrEmpty($dellLogoSwitch)) {
                $flashArgs += " $dellLogoSwitch"
                Write-CMTraceLog "Dell boot logo switch $dellLogoSwitch will be applied to flash command"
            }
            if (-not [string]::IsNullOrEmpty($biosPassword)) {
                $flashArgs += " /p=$biosPassword"
                Write-CMTraceLog "BIOS password will be applied to flash command"
            }

            if ($WhatIf) {
                Write-CMTraceLog "WHATIF: Would execute Dell BIOS update: $($biosExe.FullName) $flashArgs" -Severity 2
                $flashExitCode = 0
            } else {
                $flashExitCode = Invoke-BIOSFlashUtility -FilePath $biosExe.FullName -Arguments $flashArgs
            }

            # Dell exit codes:
            #   0 = success (no reboot needed)
            #   1 = success (soft reboot required)
            #   2 = success (hard reboot required)
            #   6 = already up to date (treat as success)
            #  10 = AC power not detected (should be pre-empted by the check above, but handle defensively)
            if ($flashExitCode -in @(0, 1, 2, 6)) {
                Write-CMTraceLog "Dell BIOS update completed successfully (exit code: $flashExitCode)"
            } elseif ($flashExitCode -eq 10) {
                Write-CMTraceLog "Dell BIOS update returned exit code 10 -- AC power adapter not connected. Will retry on next Intune cycle." -Severity 2
                Set-DATInstallStatus -RegPath $VersionRegPath -Result 'RetryScheduled' -Phase 'ACPower' -ToolExitCode 10 -ScriptExitCode 1618 -ErrorMessage 'Dell updater reported exit code 10 (AC power not connected) -- deferred to next Intune cycle'
{{STATUS_TOAST_ACPOWER_BLOCK}}
                exit 1618  # ERROR_INSTALL_ALREADY_RUNNING -- tells Intune to retry
            } else {
                Write-CMTraceLog "ERROR: Dell BIOS update failed with exit code: $flashExitCode" -Severity 3
                throw "Dell BIOS update failed with exit code: $flashExitCode"
            }
        }

        # -- HP / Hewlett-Packard ------------------------------------------------
        '*HP*' {
            Write-CMTraceLog "HP BIOS update detected -- searching for flash utility"

            # HP uses HPFirmwareUpdRec64.exe or HPBIOSUPDREC64.exe
            $flashUtil = Get-ChildItem -Path $ExtractPath -Recurse -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '^(HPFirmwareUpdRec64|HPBIOSUPDREC64|HPQFlash64)\.exe$' } |
                Select-Object -First 1

            if (-not $flashUtil) {
                # Fallback: locate any HP BIOS-related exe
                $flashUtil = Get-ChildItem -Path $ExtractPath -Recurse -Filter "*.exe" -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -match 'HP|BIOS|Firmware' } | Select-Object -First 1
            }

            if (-not $flashUtil) {
                Write-CMTraceLog "ERROR: No HP BIOS flash utility found in extracted content" -Severity 3
                throw "No HP BIOS flash utility found in extracted content"
            }

            Write-CMTraceLog "HP flash utility found: $($flashUtil.FullName)"

            # -- AC power check -- HP BIOS updaters may refuse to flash on battery --
            if (-not $WhatIf) {
                try {
                    $battery = Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($battery) {
                        # BatteryStatus 2 = AC power connected
                        if ($battery.BatteryStatus -ne 2) {
                            Write-CMTraceLog "AC power adapter not detected (BatteryStatus=$($battery.BatteryStatus)). HP BIOS updates require AC power -- will retry on next Intune cycle." -Severity 2
                            Set-DATInstallStatus -RegPath $VersionRegPath -Result 'RetryScheduled' -Phase 'ACPower' -ScriptExitCode 1618 -ErrorMessage 'AC power adapter not connected -- deferred to next Intune cycle'
{{STATUS_TOAST_ACPOWER_BLOCK}}
                            exit 1618  # ERROR_INSTALL_ALREADY_RUNNING -- tells Intune to retry
                        }
                        Write-CMTraceLog "AC power confirmed (BatteryStatus=$($battery.BatteryStatus))"
                    } else {
                        Write-CMTraceLog "No battery detected -- assuming desktop, skipping AC power check"
                    }
                } catch {
                    Write-CMTraceLog "WARNING: Could not check AC power status -- $($_.Exception.Message). Proceeding with flash." -Severity 2
                }
            }

            # Build arguments: -s = silent, -r = do not reboot, -b = suspend BitLocker if needed
            # -f = folder containing firmware update files
            $flashArgs = "-s -r -b -f`"$($flashUtil.DirectoryName)`""

            # HP flash utilities require a BIN password file (not a plaintext password).
            # If a pre-existing BIN file was bundled with the package, use it directly.
            # Otherwise, generate one at runtime using Write-HPFirmwarePasswordFile from HP CMSL.
            $hpPasswordBinFile = $null
            $hpBundledBinFile = Join-Path $ScriptDir 'HPPasswordFile.bin'

            if (Test-Path $hpBundledBinFile) {
                # Pre-existing BIN file was provided by the admin and embedded in the package
                $hpPasswordBinFile = $hpBundledBinFile
                Write-CMTraceLog "Using bundled HP password BIN file: $hpPasswordBinFile"
                $flashArgs += " -p`"$hpPasswordBinFile`""
                Write-CMTraceLog "BIOS password BIN file will be applied to flash command"
            } elseif (-not [string]::IsNullOrEmpty($biosPassword)) {
                $hpPasswordBinFile = Join-Path $env:TEMP 'DAT_BIOSPassword.bin'
                try {
                    # Check for HP CMSL module availability
                    if (-not (Get-Command -Name 'Write-HPFirmwarePasswordFile' -ErrorAction SilentlyContinue)) {
                        Write-CMTraceLog "HP CMSL module not found -- attempting to install HPCMSL" -Severity 2
                        # HPCMSL requires licence acceptance on PowerShellGet 2.x; 1.0.0.1 has no such parameter (#962).
                        $licenseParam = @{}
                        if ((Get-Command -Name Install-Module).Parameters.ContainsKey('AcceptLicense')) { $licenseParam.AcceptLicense = $true }
                        Install-Module -Name 'HPCMSL' -Force -Scope AllUsers -ErrorAction Stop @licenseParam
                        Import-Module -Name 'HPCMSL' -ErrorAction Stop
                        Write-CMTraceLog "HPCMSL module installed and imported successfully"
                    }

                    Write-CMTraceLog "Generating HP firmware password BIN file"
                    Write-HPFirmwarePasswordFile -Password $biosPassword -OutputFile $hpPasswordBinFile -ErrorAction Stop
                    Write-CMTraceLog "HP password BIN file created at: $hpPasswordBinFile"

                    $flashArgs += " -p`"$hpPasswordBinFile`""
                    Write-CMTraceLog "BIOS password BIN file will be applied to flash command"
                } catch {
                    Write-CMTraceLog "ERROR: Failed to generate HP firmware password BIN file -- $($_.Exception.Message)" -Severity 3
                    # Clean up partial file if it exists
                    if (Test-Path $hpPasswordBinFile) { Remove-Item $hpPasswordBinFile -Force -ErrorAction SilentlyContinue }
                    throw "Failed to generate HP firmware password BIN file: $($_.Exception.Message)"
                }
            }

            if ($WhatIf) {
                Write-CMTraceLog "WHATIF: Would execute HP BIOS flash: $($flashUtil.FullName) $flashArgs" -Severity 2
                $flashExitCode = 0
            } else {
                $flashExitCode = Invoke-BIOSFlashUtility -FilePath $flashUtil.FullName -Arguments $flashArgs
            }

            # Clean up the password BIN file if it was generated at runtime (not the bundled one)
            if ($hpPasswordBinFile -and $hpPasswordBinFile -ne $hpBundledBinFile -and (Test-Path $hpPasswordBinFile)) {
                Remove-Item $hpPasswordBinFile -Force -ErrorAction SilentlyContinue
                Write-CMTraceLog "HP password BIN file cleaned up"
            }

            # HP exit codes: 0 = success, 3010 = success (reboot required)
            if ($flashExitCode -in @(0, 3010)) {
                Write-CMTraceLog "HP BIOS flash completed successfully (exit code: $flashExitCode)"
            } else {
                Write-CMTraceLog "ERROR: HP BIOS flash failed with exit code: $flashExitCode" -Severity 3
                throw "HP BIOS flash failed with exit code: $flashExitCode"
            }
        }

        # -- Lenovo --------------------------------------------------------------
        '*Lenovo*' {
            Write-CMTraceLog "Lenovo BIOS update detected -- searching for flash utility"

            # -- AC power check -- Lenovo BIOS updaters may refuse to flash on battery --
            if (-not $WhatIf) {
                try {
                    $battery = Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($battery) {
                        # BatteryStatus 2 = AC power connected
                        if ($battery.BatteryStatus -ne 2) {
                            Write-CMTraceLog "AC power adapter not detected (BatteryStatus=$($battery.BatteryStatus)). Lenovo BIOS updates require AC power -- will retry on next Intune cycle." -Severity 2
                            Set-DATInstallStatus -RegPath $VersionRegPath -Result 'RetryScheduled' -Phase 'ACPower' -ScriptExitCode 1618 -ErrorMessage 'AC power adapter not connected -- deferred to next Intune cycle'
{{STATUS_TOAST_ACPOWER_BLOCK}}
                            exit 1618  # ERROR_INSTALL_ALREADY_RUNNING -- tells Intune to retry
                        }
                        Write-CMTraceLog "AC power confirmed (BatteryStatus=$($battery.BatteryStatus))"
                    } else {
                        Write-CMTraceLog "No battery detected -- assuming desktop, skipping AC power check"
                    }
                } catch {
                    Write-CMTraceLog "WARNING: Could not check AC power status -- $($_.Exception.Message). Proceeding with flash." -Severity 2
                }
            }

            # Lenovo ThinkPad uses WinUPTP64.exe (64-bit) or WinUPTP.exe (32-bit)
            $flashUtil = $null
            $flashType = $null

            if ([Environment]::Is64BitOperatingSystem) {
                $flashUtil = Get-ChildItem -Path $ExtractPath -Recurse -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -eq 'WinUPTP64.exe' } | Select-Object -First 1
            }
            if (-not $flashUtil) {
                $flashUtil = Get-ChildItem -Path $ExtractPath -Recurse -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -eq 'WinUPTP.exe' } | Select-Object -First 1
            }
            if ($flashUtil) { $flashType = 'WinUPTP' }

            # Lenovo ThinkCentre/ThinkStation use Flash64.cmd (64-bit) or Flash.cmd
            if (-not $flashUtil) {
                $flashCmd = $null
                if ([Environment]::Is64BitOperatingSystem) {
                    $flashCmd = Get-ChildItem -Path $ExtractPath -Recurse -Filter "Flash64.cmd" -File -ErrorAction SilentlyContinue |
                        Select-Object -First 1
                }
                if (-not $flashCmd) {
                    $flashCmd = Get-ChildItem -Path $ExtractPath -Recurse -Filter "Flash.cmd" -File -ErrorAction SilentlyContinue |
                        Select-Object -First 1
                }

                if ($flashCmd) {
                    $flashType = 'FlashCmd'
                    Write-CMTraceLog "Lenovo Flash.cmd found: $($flashCmd.FullName)"

                    # Flash.cmd switches: /quiet = silent, /sccm = SCCM/Intune mode, /ign = ignore errors
                    $cmdArgs = "/quiet /sccm /ign"
                    if (-not [string]::IsNullOrEmpty($biosPassword)) {
                        $cmdArgs += " /pass:$biosPassword"
                        Write-CMTraceLog "BIOS password will be applied to Flash.cmd command"
                    }

                    if ($WhatIf) {
                        Write-CMTraceLog "WHATIF: Would execute Lenovo Flash.cmd: $($flashCmd.FullName) $cmdArgs" -Severity 2
                        $flashExitCode = 0
                    } else {
                        $flashExitCode = Invoke-BIOSFlashUtility -FilePath "cmd.exe" -Arguments "/c `"$($flashCmd.FullName)`" $cmdArgs"
                    }

                    if ($flashExitCode -in @(0, 1)) {
                        Write-CMTraceLog "Lenovo BIOS flash (Flash.cmd) completed successfully (exit code: $flashExitCode)"
                    } else {
                        Write-CMTraceLog "ERROR: Lenovo BIOS flash (Flash.cmd) failed with exit code: $flashExitCode" -Severity 3
                        throw "Lenovo BIOS flash (Flash.cmd) failed with exit code: $flashExitCode"
                    }
                    break
                }

                # Fallback: any BIOS-related exe
                $flashUtil = Get-ChildItem -Path $ExtractPath -Recurse -Filter "*.exe" -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -match 'Flash|BIOS|winuptp' } | Select-Object -First 1
                if ($flashUtil) { $flashType = 'WinUPTP' }
            }

            if (-not $flashUtil) {
                Write-CMTraceLog "ERROR: No Lenovo BIOS flash utility found in extracted content" -Severity 3
                throw "No Lenovo BIOS flash utility found in extracted content"
            }

            Write-CMTraceLog "Lenovo flash utility found: $($flashUtil.FullName) (type: $flashType)"

            # WinUPTP switches: /S = silent (capital S, forward slash per Lenovo documentation)
            $flashArgs = '/S'
            if (-not [string]::IsNullOrEmpty($biosPassword)) {
                $flashArgs += " /pass:$biosPassword"
                Write-CMTraceLog "BIOS password will be applied to flash command"
            }

            $flashStartTime = Get-Date
            if ($WhatIf) {
                Write-CMTraceLog "WHATIF: Would execute Lenovo BIOS flash: $($flashUtil.FullName) $flashArgs" -Severity 2
                $flashExitCode = 0
            } else {
                $flashExitCode = Invoke-BIOSFlashUtility -FilePath $flashUtil.FullName -Arguments $flashArgs
            }

            # Lenovo exit codes: 0 = success, 1 = success (reboot required)
            if ($flashExitCode -in @(0, 1)) {
                Write-CMTraceLog "Lenovo BIOS flash completed successfully (exit code: $flashExitCode)"
            } else {
                # WinUPTP also exits non-zero when it declines a BIOS that is already installed.
                # Recording that as a failure made every Intune cycle retry the same flash (#966).
                $liveBiosFull = ''
                try { $liveBiosFull = ([string](Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SMBIOSBIOSVersion).Trim() } catch { }
                $liveBiosId = ($liveBiosFull -split '\s+')[0]
                if (Test-LenovoFlashNotRequired -LogDirectory $flashUtil.DirectoryName -Since $flashStartTime -CurrentBiosId $liveBiosId) {
                    Write-CMTraceLog "Lenovo: WinUPTP reports BIOS $liveBiosId is already installed (exit code $flashExitCode) -- recording this package as current; nothing was flashed and no restart is needed" -Severity 2
                    if (-not (Test-Path $VersionRegPath)) { New-Item -Path $VersionRegPath -Force | Out-Null }
                    Set-ItemProperty -Path $VersionRegPath -Name 'Version' -Value '{{Version}}' -Force
                    Set-ItemProperty -Path $VersionRegPath -Name 'InstalledDate' -Value (Get-Date -Format 'o') -Force
                    Set-ItemProperty -Path $VersionRegPath -Name 'OS' -Value '{{OS}}' -Force
                    # Read by Test-DATBiosConfirmedCurrent in the installer and the detection rule.
                    # Both values must still match for it to count.
                    Set-ItemProperty -Path $VersionRegPath -Name 'ConfirmedCurrentVersion' -Value '{{Version}}' -Force
                    Set-ItemProperty -Path $VersionRegPath -Name 'ConfirmedCurrentBiosId' -Value $liveBiosFull -Force
                    foreach ($pendingValue in @('PendingReboot', 'PendingRebootBootTime', 'RestartScheduledUtc', 'RestartDueUtc', 'RestartScheduleResult', 'RestartNotice', 'RestartDeadlineUtc')) {
                        Remove-ItemProperty -Path $VersionRegPath -Name $pendingValue -ErrorAction SilentlyContinue
                    }
                    if (Test-Path -LiteralPath $RestartDeadlineRegPath) { Remove-DATRestartDeadline }
                    Set-DATInstallStatus -RegPath $VersionRegPath -Result 'AlreadyCurrent' -ToolExitCode $flashExitCode -ScriptExitCode 0 -Phase 'FlashToolConfirmedCurrent'
                    # BitLocker is resumed by the finally block: FlashSucceeded is still false.
                    Write-CMTraceLog "=========================================="
                    Write-CMTraceLog "BIOS update skipped -- the flash tool confirmed the BIOS is already installed"
                    Write-CMTraceLog "=========================================="
                    exit 0
                }
                Write-CMTraceLog "ERROR: Lenovo BIOS flash failed with exit code: $flashExitCode" -Severity 3
                throw "Lenovo BIOS flash failed with exit code: $flashExitCode"
            }
        }

        # -- Microsoft (Surface) ------------------------------------------------
        '*Microsoft*' {
            Write-CMTraceLog "Microsoft Surface firmware update detected -- searching for MSI package"

            # Surface firmware is delivered as an MSI
            $msiFile = Get-ChildItem -Path $ExtractPath -Recurse -Filter "*.msi" -File -ErrorAction SilentlyContinue |
                Select-Object -First 1

            if (-not $msiFile) {
                Write-CMTraceLog "ERROR: No MSI firmware package found in extracted content" -Severity 3
                throw "No MSI firmware package found in extracted content"
            }

            Write-CMTraceLog "Surface firmware MSI found: $($msiFile.FullName)"

            $msiLog = Join-Path $env:ProgramData "Microsoft\IntuneManagementExtension\Logs\DAT_SurfaceFirmware.log"
            $flashArgs = "/i `"$($msiFile.FullName)`" /quiet /norestart /l*v `"$msiLog`""

            if ($WhatIf) {
                Write-CMTraceLog "WHATIF: Would execute Surface firmware install: msiexec.exe $flashArgs" -Severity 2
                $flashExitCode = 0
            } else {
                $flashExitCode = Invoke-BIOSFlashUtility -FilePath "msiexec.exe" -Arguments $flashArgs
            }

            # MSI exit codes: 0 = success, 3010 = success (reboot required)
            if ($flashExitCode -in @(0, 3010)) {
                Write-CMTraceLog "Surface firmware install completed successfully (exit code: $flashExitCode)"
            } else {
                Write-CMTraceLog "ERROR: Surface firmware install failed with exit code: $flashExitCode" -Severity 3
                Write-CMTraceLog "MSI log available at: $msiLog" -Severity 2
                throw "Surface firmware install failed with exit code: $flashExitCode"
            }
        }

        # -- Fujitsu ------------------------------------------------------------
        # Fujitsu BIOS Admin Pack (LIFEBOOK notebooks, CELSIUS H mobile workstations): DskFlash.exe
        # plus a <model>.bup image. Fujitsu's own SilentUpdate.bat runs
        #   DskFlash.exe /UPD /W /OV /O=<image>.bup /ARB /BPC=26 /IAC
        # Switches, from DskFlash's built-in help: /UPD update the system BIOS, /O= the image,
        # /S /W no dialogs or warnings, /OV allow overwriting the current BIOS, /BPC= minimum battery
        # charge, /IAC do not demand AC power on notebooks, /LF= log file, /WD= working folder,
        # /NRB suppress DskFlash's own restart. /NRB replaces Fujitsu's /ARB so the restart goes
        # through this script's BitLocker-aware restart handling instead of DskFlash rebooting.
        # The new BIOS only takes effect after a restart, so success always schedules one.
        '*Fujitsu*' {
            Write-CMTraceLog "Fujitsu BIOS update detected -- searching for DskFlash and the BIOS image"

            $dskFlash = Get-ChildItem -Path $ExtractPath -Recurse -Filter 'DskFlash.exe' -File -ErrorAction SilentlyContinue |
                Select-Object -First 1
            $bupFile = if ($dskFlash) {
                Get-ChildItem -Path $dskFlash.DirectoryName -Filter '*.bup' -File -ErrorAction SilentlyContinue |
                    Sort-Object Length -Descending | Select-Object -First 1
            }
            if (-not $dskFlash -or -not $bupFile) {
                Write-CMTraceLog "ERROR: No Fujitsu DskFlash.exe and .bup BIOS image found in extracted content" -Severity 3
                throw "No Fujitsu DskFlash.exe and .bup BIOS image found in extracted content"
            }
            Write-CMTraceLog "Fujitsu DskFlash found: $($dskFlash.FullName) | BIOS image: $($bupFile.Name)"

            if (-not [string]::IsNullOrEmpty($biosPassword)) {
                Write-CMTraceLog "WARNING: A BIOS password is configured, but DskFlash takes no password on the command line -- flashing without it. A password-protected BIOS may refuse the update." -Severity 2
            }

            $fujitsuLogFile = Join-Path $env:ProgramData 'Microsoft\IntuneManagementExtension\Logs\DAT_FujitsuDskFlash.log'
            $flashArgs = "/UPD /S /W /OV /O=`"$($bupFile.FullName)`" /WD=`"$($dskFlash.DirectoryName)`" /NRB /BPC=26 /IAC /LF=`"$fujitsuLogFile`""

            if ($WhatIf) {
                Write-CMTraceLog "WHATIF: Would execute Fujitsu BIOS update: $($dskFlash.FullName) $flashArgs" -Severity 2
                $flashExitCode = 0
            } else {
                $flashExitCode = Invoke-BIOSFlashUtility -FilePath $dskFlash.FullName -Arguments $flashArgs
            }

            # DskFlash exit codes. 0 is taken as success; the others below are the numbered
            # messages in DskFlash's own message table (DskFlash.dat). Confirm on hardware.
            #    301      = a restart is needed before DskFlash can run
            #   1044      = BIOS access is blocked until the next restart
            #   1025-1033 = battery too low, not recognised or missing, or AC adapter not connected
            #   1049      = rollback to an older BIOS is forbidden by the BIOS setup
            if ($flashExitCode -eq 0) {
                Write-CMTraceLog "Fujitsu BIOS update staged successfully (exit code: 0) -- the new BIOS applies at the next restart"
                $flashNeedsRestart = $true
            } elseif ($flashExitCode -in @(301, 1044)) {
                Write-CMTraceLog "Fujitsu DskFlash reports a restart is needed before it can flash (exit code: $flashExitCode). Will retry after the next restart." -Severity 2
                Set-DATInstallStatus -RegPath $VersionRegPath -Result 'RetryScheduled' -Phase 'RestartBeforeFlash' -ToolExitCode $flashExitCode -ScriptExitCode 1618 -ErrorMessage "DskFlash exit code $flashExitCode (restart needed before flashing) -- deferred to a later cycle"
                exit 1618  # ERROR_INSTALL_ALREADY_RUNNING -- tells Intune to retry
            } elseif ($flashExitCode -ge 1025 -and $flashExitCode -le 1033) {
                Write-CMTraceLog "Fujitsu DskFlash refused to flash on battery power (exit code: $flashExitCode) -- connect AC power or charge the battery. Will retry on next Intune cycle." -Severity 2
                Set-DATInstallStatus -RegPath $VersionRegPath -Result 'RetryScheduled' -Phase 'ACPower' -ToolExitCode $flashExitCode -ScriptExitCode 1618 -ErrorMessage "DskFlash exit code $flashExitCode (battery/AC power) -- deferred to next Intune cycle"
{{STATUS_TOAST_ACPOWER_BLOCK}}
                exit 1618  # ERROR_INSTALL_ALREADY_RUNNING -- tells Intune to retry
            } else {
                Write-CMTraceLog "ERROR: Fujitsu BIOS update failed with DskFlash exit code: $flashExitCode (log: $fujitsuLogFile)" -Severity 3
                throw "Fujitsu BIOS update failed with DskFlash exit code: $flashExitCode"
            }
        }

        default {
            Write-CMTraceLog "ERROR: Unsupported manufacturer '$Manufacturer' for BIOS update" -Severity 3
            throw "Unsupported manufacturer '$Manufacturer' for BIOS update"
        }
    }

    $script:FlashSucceeded = $true

    # -- Write version marker to registry for detection --------------------------------------
    # Dell exit codes 1/2, HP/MSI/Surface 3010, and Lenovo 1 all mean the BIOS was staged
    # successfully but requires a reboot before it actually takes effect. Until that reboot
    # happens, the physical BIOS chip still reports the OLD version -- so the marker below is
    # tagged as "PendingReboot" and the detection script will not trust it as installed until it
    # can confirm (via LastBootUpTime) that a reboot has actually occurred since it was staged.
    # Without this, a device whose reboot never happens (Focus Assist, "Disable Automatic
    # Restart" policy, or a user who never restarts) would report as Installed in Intune forever
    # despite never actually running the new BIOS.
    $rebootRequiredForMarker = $flashNeedsRestart -or ($flashExitCode -in @(1, 2, 3010))
    if ($WhatIf) {
        Write-CMTraceLog "WHATIF: Would write version '{{Version}}' to registry at $VersionRegPath" -Severity 2
    } else {
        $installPhase = 'RegistryMarker'
        if (-not (Test-Path $VersionRegPath)) {
            New-Item -Path $VersionRegPath -Force | Out-Null
        }
        Set-ItemProperty -Path $VersionRegPath -Name 'Version' -Value '{{Version}}' -Force
        Set-ItemProperty -Path $VersionRegPath -Name 'InstalledDate' -Value (Get-Date -Format 'o') -Force
        Set-ItemProperty -Path $VersionRegPath -Name 'OS' -Value '{{OS}}' -Force
        if ($rebootRequiredForMarker) {
            try {
                $bootTimeNow = (Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime
                Set-ItemProperty -Path $VersionRegPath -Name 'PendingReboot' -Value 1 -Type DWord -Force
                Set-ItemProperty -Path $VersionRegPath -Name 'PendingRebootBootTime' -Value $bootTimeNow.ToString('o') -Force
                Write-CMTraceLog "Version marker written to registry: $VersionRegPath = {{Version}} (PendingReboot -- not yet applied)"
            } catch {
                Write-CMTraceLog "WARNING: Failed to record PendingReboot boot time -- $($_.Exception.Message)" -Severity 2
                Write-CMTraceLog "Version marker written to registry: $VersionRegPath = {{Version}} (PendingReboot -- not yet applied)"
            }
        } elseif (Test-DATEarlierFirmwareStaged) {
            # This flash needs no restart, but firmware an earlier run staged in this boot still
            # does: clearing the marker would let detection and the restart deadline forget it
            Write-CMTraceLog "Version marker written to registry: $VersionRegPath = {{Version}} (PendingReboot kept -- firmware staged by an earlier run is still waiting for a restart)" -Severity 2
        } else {
            Remove-ItemProperty -Path $VersionRegPath -Name 'PendingReboot' -ErrorAction SilentlyContinue
            Remove-ItemProperty -Path $VersionRegPath -Name 'PendingRebootBootTime' -ErrorAction SilentlyContinue
            Write-CMTraceLog "Version marker written to registry: $VersionRegPath = {{Version}}"
        }
    }

    # -- Clean up extracted files ----------------------------------------------------
    Write-CMTraceLog "BIOS update complete. Cleaning up extracted files..."
    Remove-Item -Path $ExtractPath -Recurse -Force -ErrorAction SilentlyContinue
    Write-CMTraceLog "Cleanup complete."

    Complete-DATInstallProgress -Outcome Success
{{STATUS_TOAST_BLOCK}}
    Write-CMTraceLog "=========================================="
    if ($WhatIf) {
        Write-CMTraceLog "WHATIF: BIOS update simulation completed -- no changes were made"
    } else {
        Write-CMTraceLog "BIOS firmware prestaged successfully"
        $DisableRestart = {{DISABLE_RESTART}}
        $RestartDelaySeconds = {{RESTART_DELAY_SECONDS}}
        $RestartDelayMinutes = [math]::Round($RestartDelaySeconds / 60, 0)
        # Hours a staged update may wait for a restart before DAT restarts the device (0 = no
        # deadline), and the DAT maintenance window that restart must fall in (Intune builds)
        $RestartDeadlineHours = {{RESTART_DEADLINE_HOURS}}
        $MaintenanceWindowsJson = '{{RESTART_WINDOWS_JSON}}'
        if ($flashNeedsRestart -or ($flashExitCode -in @(2, 1, 3010))) {

            # -- What was the user told? --
            # Recorded on every restart outcome below (and in the registry for reporting) so a
            # device that restarted -- or never restarted -- can be traced back to whether the
            # user actually saw DAT's prestaged/restart notice, and if not, why not.
            $restartNotice = "$script:DATLastStatusToastOutcome"
            $restartNoticeShown = $restartNotice -eq 'Shown'
            Write-CMTraceLog "[RestartNotice] Prestaged/restart notice to user: $restartNotice" -Severity $(if ($restartNoticeShown) { 1 } else { 2 })
            try { Set-ItemProperty -Path $VersionRegPath -Name 'RestartNotice' -Value $restartNotice -Force -ErrorAction Stop } catch { }
            # Clear the previous cycle's schedule so the next-run audit never reads a stale time
            foreach ($staleRestartValue in @('RestartScheduledUtc', 'RestartDueUtc', 'RestartScheduleResult')) {
                Remove-ItemProperty -Path $VersionRegPath -Name $staleRestartValue -ErrorAction SilentlyContinue
            }

            # -- Autopilot provisioning: leave the restart to the Enrollment Status Page --
            # A restart scheduled from here could land part-way through setup or BitLocker
            # preparation. The firmware is staged and the PendingReboot marker written above, so it
            # applies at the restart the ESP performs (exit 3010) or the next one after it. The ESP
            # does not always restart after the account phase, so the restart deadline still applies:
            # provisioning is long over by the deadline, and a restart at startup removes it.
            if ($script:DATAutopilot -and $script:DATAutopilot.InProvisioning) {
                Write-CMTraceLog "[Autopilot] Autopilot provisioning ($($script:DATAutopilot.Phase)) -- no restart scheduled. The BIOS update applies at the next restart."
                Write-CMTraceLog "NOTE: BitLocker protection remains suspended until the device is restarted."
                Register-DATRestartDeadline -Reason 'Autopilot'
                Set-DATInstallStatus -RegPath $VersionRegPath -Result 'PendingReboot' -ToolExitCode $flashExitCode -ScriptExitCode 3010 -Phase 'RestartDeferredAutopilot'
                Write-CMTraceLog "=========================================="
                exit 3010
            }

            # -- Admin-configured: Disable Automatic Restart --
            # When enabled, the BIOS update is prestaged but no restart is initiated. BitLocker
            # remains suspended until the device restarts: the user's restart, or the restart
            # deadline's when the package has one.
            if ($DisableRestart) {
                Write-CMTraceLog "Automatic BIOS restart is DISABLED by admin policy. The update will apply on the next manual reboot."
                Write-CMTraceLog "NOTE: BitLocker protection remains suspended until the device is restarted."
                if (-not $restartNoticeShown) {
                    Write-CMTraceLog "[RestartNotice] The user was NOT shown the 'restart to apply' notice -- the update will wait for a restart they have not been asked for" -Severity 2
                }
                Register-DATRestartDeadline -Reason 'RestartDisabled'
                Set-DATInstallStatus -RegPath $VersionRegPath -Result 'PendingReboot' -ToolExitCode $flashExitCode -ScriptExitCode 3010 -Phase 'RestartSuppressed'
                Write-CMTraceLog "=========================================="
                exit 3010
            }

            # -- Focus Assist / DND Check Before Restart --
            # If the signed-in user genuinely has Focus Assist / Do Not Disturb engaged we do
            # not restart, regardless of deferral count. The BIOS update is already prestaged
            # and will apply on the next natural reboot.
            #
            # IMPORTANT: SHQueryUserNotificationState reports the notification state of the
            # window station the CALLING process is attached to -- NOT the state of the console
            # user's desktop. This script normally runs as SYSTEM in session 0 (Intune Win32
            # default, and required for BIOS flashing), where it is attached to the
            # non-interactive service window station with no shell to query, and the API
            # reports QUNS_BUSY (2). That is an artefact of the calling context, not a user who
            # has switched on Do Not Disturb. Acting on it suppressed the automatic restart on
            # effectively every SYSTEM run, leaving the BIOS prestaged but never applied, while
            # the toast -- running in the user's real session moments earlier -- correctly
            # reported QUNS_ACCEPTS_NOTIFICATIONS (5) on the same machine.
            #
            # So the state is only ever acted on when it was measured inside a real user
            # session: either because this script is itself running interactively, or via the
            # reading the toast recorded for us in DAT_FocusState.txt.
            $CriticalNotification = {{ALARM_MODE}}
            $focusAssistBlocking = $false
            # QUNS_NOT_PRESENT (1) and QUNS_ACCEPTS_NOTIFICATIONS (5) both permit the restart.
            $focusBlockingStates = @(2, 3, 4, 6, 7)
            $focusStateNames = @{
                1 = 'QUNS_NOT_PRESENT'; 2 = 'QUNS_BUSY'; 3 = 'QUNS_RUNNING_D3D_FULL_SCREEN'
                4 = 'QUNS_PRESENTATION_MODE'; 5 = 'QUNS_ACCEPTS_NOTIFICATIONS'
                6 = 'QUNS_QUIET_TIME'; 7 = 'QUNS_APP'
            }

            if ($CriticalNotification) {
                Write-CMTraceLog "[FocusAssist] Update is flagged as a critical notification (bypass Focus Assist) -- DND will not suppress the restart"
            } else {
                $focusState  = $null
                $focusSource = ''
                $sessionId   = 0
                try { $sessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId } catch { }

                if ($sessionId -ne 0) {
                    # Running in an interactive session -- the API result describes the real desktop.
                    try {
                        $focusAssistCSharp = 'using System; using System.Runtime.InteropServices; public class DATFocusAssistRestart { [DllImport("shell32.dll")] public static extern int SHQueryUserNotificationState(out int state); }'
                        Add-Type -TypeDefinition $focusAssistCSharp -ErrorAction SilentlyContinue
                        $queriedState = 0
                        [void][DATFocusAssistRestart]::SHQueryUserNotificationState([ref]$queriedState)
                        $focusState  = $queriedState
                        $focusSource = "queried directly in session $sessionId"
                    } catch {
                        Write-CMTraceLog "[FocusAssist] Check failed: $($_.Exception.Message) -- proceeding with restart" -Severity 2
                    }
                } else {
                    # Session 0: querying here would always report QUNS_BUSY. Use the reading the
                    # toast took in the user's session instead (written seconds ago, just before
                    # this restart decision). Timestamp is round-trip 'o' format and parsed with
                    # InvariantCulture so it is unaffected by the device's regional settings.
                    Write-CMTraceLog "[FocusAssist] Running in session 0 (SYSTEM) -- a direct query here cannot see the user's desktop; using the state recorded by the toast"
                    $focusStatePath = Join-Path $env:ProgramData 'DriverAutomationTool\DAT_FocusState.txt'
                    if (Test-Path $focusStatePath) {
                        try {
                            $focusRaw   = ((Get-Content -Path $focusStatePath -TotalCount 1 -ErrorAction Stop) -join '').Trim()
                            # <timestamp>|<state>[|<toast type>] -- the type field was added so this
                            # log shows whether the reading came from the restart notice shown
                            # moments ago (BIOSSuccess) or an older prompt earlier in the run.
                            $focusParts = $focusRaw -split '\|'
                            if ($focusParts.Count -in @(2, 3)) {
                                $focusStamp = [datetime]::Parse($focusParts[0], [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind)
                                $focusAgeMinutes = ((Get-Date) - $focusStamp).TotalMinutes
                                $focusToastType = if ($focusParts.Count -eq 3 -and $focusParts[2]) { "the $($focusParts[2]) toast" } else { 'the toast' }
                                if ($focusAgeMinutes -ge 0 -and $focusAgeMinutes -le 15) {
                                    $focusState  = [int]$focusParts[1]
                                    $focusSource = "recorded by $focusToastType $([math]::Round($focusAgeMinutes, 1)) minute(s) ago"
                                } else {
                                    Write-CMTraceLog "[FocusAssist] Recorded user-session state is stale ($([math]::Round($focusAgeMinutes, 1)) minutes old) -- ignoring it and proceeding with restart" -Severity 2
                                }
                            } else {
                                Write-CMTraceLog "[FocusAssist] Recorded user-session state is malformed -- ignoring it and proceeding with restart" -Severity 2
                            }
                        } catch {
                            Write-CMTraceLog "[FocusAssist] Could not read recorded user-session state: $($_.Exception.Message) -- proceeding with restart" -Severity 2
                        }
                    } else {
                        Write-CMTraceLog "[FocusAssist] No user-session state recorded (toast disabled or no user signed in) -- proceeding with restart"
                    }
                }

                if ($null -ne $focusState) {
                    $focusStateName = if ($focusStateNames.ContainsKey($focusState)) { $focusStateNames[$focusState] } else { "Unknown ($focusState)" }
                    Write-CMTraceLog "[FocusAssist] User notification state: $focusState ($focusStateName) -- $focusSource"
                    if ($focusBlockingStates -contains $focusState) {
                        $focusAssistBlocking = $true
                        Write-CMTraceLog "[FocusAssist] Focus Assist / DND is active ($focusStateName) -- suppressing automatic restart to avoid interrupting the user" -Severity 2
                    } else {
                        Write-CMTraceLog "[FocusAssist] State $focusStateName does not block restart -- proceeding with automatic restart"
                    }
                }
            }

            if ($focusAssistBlocking) {
                Write-CMTraceLog "BIOS update prestaged but restart suppressed due to Focus Assist. The update will apply on the next manual reboot."
                if (-not $restartNoticeShown) {
                    Write-CMTraceLog "[RestartNotice] The user was NOT shown the 'restart to apply' notice either -- nothing on screen tells them a restart is pending" -Severity 2
                }
                Register-DATRestartDeadline -Reason 'FocusAssist'
                Set-DATInstallStatus -RegPath $VersionRegPath -Result 'PendingReboot' -ToolExitCode $flashExitCode -ScriptExitCode 3010 -Phase 'RestartSuppressedFocusAssist'
                Write-CMTraceLog "=========================================="
                # Exit 3010 signals soft-reboot-needed to Intune without forcing a restart
                exit 3010
            }

            Write-CMTraceLog "Scheduling system restart in $RestartDelayMinutes minute(s) ($RestartDelaySeconds seconds) to apply BIOS update"

            # -- Re-evaluate BitLocker immediately before the restart command ---------------
            # Between the flash and this restart a user action or an external management /
            # compliance script may have re-enabled (resumed) BitLocker protection. If
            # protection is active when the firmware applies during the reboot, the changed
            # TPM PCR measurements prevent the key from being released and the device drops to
            # the BitLocker recovery screen. Confirm it is off now, re-suspending if needed; if
            # that cannot be confirmed, do not restart -- the firmware stays staged and the next
            # run suspends and restarts once protection can be managed.
            if (-not (Confirm-DATBitLockerSuspended -Stage 'Restart')) {
                Write-CMTraceLog "NOT restarting: BitLocker protection could not be confirmed as suspended, and restarting with protection on would trigger BitLocker recovery when the staged firmware applies. Suspend BitLocker on this device before it next restarts." -Severity 3
                try { Set-ItemProperty -Path $VersionRegPath -Name 'RestartScheduleResult' -Value 'BlockedBitLocker' -Force -ErrorAction Stop } catch { }
                # The deadline task tries again, re-suspending first, every 30 minutes once it is due
                # The task starts at once and keeps trying to suspend BitLocker, then restarts as
                # this install meant to, inside the maintenance windows
                Register-DATRestartDeadline -Reason 'BitLockerNotConfirmed' -StartNow
                Set-DATInstallStatus -RegPath $VersionRegPath -Result 'PendingReboot' -ToolExitCode $flashExitCode -ScriptExitCode 3010 -Phase 'RestartBlockedBitLocker' -ErrorMessage 'BitLocker protection could not be confirmed as suspended -- restart not scheduled'
                Write-CMTraceLog "=========================================="
                exit 3010
            }

            if (-not $restartNoticeShown) {
                Write-CMTraceLog "[RestartNotice] Restarting WITHOUT DAT's restart notice having been shown ($restartNotice) -- the only warning the user gets is the Windows shutdown message" -Severity 2
            }

            $restartScheduledAt = Get-Date
            shutdown.exe /r /t $RestartDelaySeconds /c "BIOS firmware update prestaged by Driver Automation Tool. Your system will restart in $RestartDelayMinutes minute(s) to apply the update. Please save your work." /d p:1:18
            $shutdownExitCode = $LASTEXITCODE
            $restartDueAt = $restartScheduledAt.AddSeconds($RestartDelaySeconds)
            $restartPhase = 'RestartScheduled'
            switch ($shutdownExitCode) {
                0 {
                    Write-CMTraceLog "Restart scheduled for $($restartDueAt.ToString('yyyy-MM-dd HH:mm:ss')) -- shutdown.exe exit code: 0"
                    $restartScheduleResult = 'Scheduled'
                }
                1190 {
                    # ERROR_SHUTDOWN_IS_SCHEDULED -- ours was not registered; whatever is already
                    # pending (e.g. Windows Update) will restart the device and apply the BIOS.
                    Write-CMTraceLog "shutdown.exe exit code 1190 (ERROR_SHUTDOWN_IS_SCHEDULED) -- another restart was already scheduled, so this one was NOT registered. The BIOS will apply when that restart runs." -Severity 2
                    $restartScheduleResult = 'AlreadyScheduledByOther'
                }
                1115 {
                    Write-CMTraceLog "shutdown.exe exit code 1115 (ERROR_SHUTDOWN_IN_PROGRESS) -- the device is already shutting down; the BIOS will apply on this restart." -Severity 2
                    $restartScheduleResult = 'ShutdownInProgress'
                }
                default {
                    Write-CMTraceLog "shutdown.exe FAILED with exit code $shutdownExitCode -- NO restart is scheduled. The BIOS update will apply on the next manual reboot." -Severity 3
                    $restartScheduleResult = "Failed ($shutdownExitCode)"
                    $restartPhase = 'RestartScheduleFailed'
                }
            }
            # Recorded so the next run (and custom reporting) can tell whether the restart
            # actually happened -- a scheduled restart can still be aborted with 'shutdown /a'.
            try {
                Set-ItemProperty -Path $VersionRegPath -Name 'RestartScheduledUtc'   -Value $restartScheduledAt.ToUniversalTime().ToString('o') -Force -ErrorAction Stop
                Set-ItemProperty -Path $VersionRegPath -Name 'RestartScheduleResult' -Value $restartScheduleResult -Force -ErrorAction Stop
                if ($shutdownExitCode -eq 0) {
                    Set-ItemProperty -Path $VersionRegPath -Name 'RestartDueUtc' -Value $restartDueAt.ToUniversalTime().ToString('o') -Force -ErrorAction Stop
                }
            } catch {
                Write-CMTraceLog "WARNING: Failed to record the restart schedule -- $($_.Exception.Message)" -Severity 2
            }
            # A backstop: the restart can still be cancelled ('shutdown /a') or fail to schedule.
            # Once the device restarts, the task finds nothing waiting and removes itself.
            Register-DATRestartDeadline -Reason 'RestartScheduled'
            Set-DATInstallStatus -RegPath $VersionRegPath -Result 'PendingReboot' -ToolExitCode $flashExitCode -ScriptExitCode 3010 -Phase $restartPhase
            Write-CMTraceLog "=========================================="
            exit 3010
        }

        # Reached only when the flash needed no reboot (exit code 0 or 6) -- record success.
        # BitLocker stays suspended (FlashSucceeded): resuming it would trigger recovery if the
        # firmware does apply at the next restart, whatever the tool reported. The restart deadline
        # bounds how long it stays suspended.
        if ($script:BitLockerSuspended) {
            Write-CMTraceLog "[BitLocker] The flash tool reported that no restart is needed. BitLocker protection, suspended by this run, stays suspended until the next restart." -Severity 2
            Register-DATRestartDeadline -Reason 'NoRestartReported'
        }
        Set-DATInstallStatus -RegPath $VersionRegPath -Result 'Success' -ToolExitCode $flashExitCode -ScriptExitCode 0 -Phase 'Complete'
    }
    Write-CMTraceLog "=========================================="

    exit 0
}
catch {
    Write-CMTraceLog "FATAL ERROR: $($_.Exception.Message)" -Severity 3
    Write-CMTraceLog "Stack: $($_.ScriptStackTrace)" -Severity 3
    if (-not $WhatIf -and $VersionRegPath) {
        $phaseForStatus = if ($installPhase) { $installPhase } else { 'Unknown' }
        $toolCodeForStatus = if ($null -ne $flashExitCode) { $flashExitCode } else { 0 }
        Set-DATInstallStatus -RegPath $VersionRegPath -Result 'Failed' -Phase $phaseForStatus -ToolExitCode $toolCodeForStatus -ScriptExitCode 1 -ErrorMessage $_.Exception.Message
    }
    Complete-DATInstallProgress -Outcome Failed
{{STATUS_TOAST_ERROR_BLOCK}}
    exit 1
}
finally {
    # Closes the progress notification on any exit path that did not report an outcome
    Stop-DATInstallProgress
    if ($RestartDeadlineRegPath) { Clear-DATInstallRunningMarker }
    # Re-enable BitLocker if this run suspended it but did not flash (Resume-BitLockerProtection
    # leaves it suspended while an earlier run's firmware is still waiting for a restart)
    if ($script:BitLockerSuspended -and -not $script:FlashSucceeded) {
        Resume-BitLockerProtection
    }

    # Clean up temp files that may have been left behind on any exit path
    foreach ($tmpFile in @("$env:TEMP\dism_stdout.txt", "$env:TEMP\dism_stderr.txt",
                           "$env:TEMP\robocopy_stdout.txt",
                           "$env:TEMP\bios_stdout.txt", "$env:TEMP\bios_stderr.txt")) {
        if (Test-Path $tmpFile) { Remove-Item $tmpFile -Force -ErrorAction SilentlyContinue }
    }
}
