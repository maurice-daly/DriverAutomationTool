<#
.SYNOPSIS
	Download driver package (regular package) matching computer model, manufacturer and operating system.
	
.DESCRIPTION
    This script will determine the model of the computer, manufacturer and operating system being deployed and then query 
    the specified AdminService endpoint for a list of Packages. It then sets the OSDDownloadDownloadPackages variable 
    to include the PackageID property of a package matching the computer model. If multiple packages are detect, it will select
	most current one by the creation date of the packages.

.PARAMETER BareMetal
	Set the script to operate in 'BareMetal' deployment type mode.

.PARAMETER DriverUpdate
	Set the script to operate in 'DriverUpdate' deployment type mode.

.PARAMETER OSUpgrade
	Set the script to operate in 'OSUpgrade' deployment type mode.
	
.PARAMETER PreCache
	Set the script to operate in 'PreCache' deployment type mode.
	
.PARAMETER XMLPackage
	Set the script to operate in 'XMLPackage' deployment type mode.

.PARAMETER DebugMode
	Set the script to operate in 'DebugMode' deployment type mode.

.PARAMETER Endpoint
	Specify the internal fully qualified domain name of the server hosting the AdminService, e.g. CM01.domain.local.

.PARAMETER XMLDeploymentType
	Specify the deployment type mode for XML based driver package deployments, e.g. 'BareMetal', 'OSUpdate', 'DriverUpdate', 'PreCache'.

.PARAMETER UserName
	Specify the service account user name used for authenticating against the AdminService endpoint.

.PARAMETER Password
	Specify the service account password used for authenticating against the AdminService endpoint.
	
.PARAMETER Filter
	Define a filter used when calling ConfigMgr WebService to only return objects matching the filter.

.PARAMETER SiteCode
	Specify the site code of the site that created the driver packages, e.g. 'P01', for a hierarchy with a central administration site (CAS) and multiple primary sites.
	Packages are global data, so the AdminService on any site returns the packages created at every site in the hierarchy. When a site code is set, only packages created at that site (their SourceSite, which is also the PackageID prefix) are considered, so a device cannot select a package created at another primary site whose content is not on its distribution points.
	When the parameter is not passed, the value is read from the 'MDMSiteCode' task sequence variable. When neither is set, packages from every site are considered, as before.

.PARAMETER TargetOSName
	Define the value that will be used as the target operating system name e.g. 'Windows 10'.

.PARAMETER TargetOSVersion
	Define the value that will be used as the target operating system version e.g. '2004'.

.PARAMETER TargetOSArchitecture
	Define the value that will be used as the target operating system architecture e.g. 'x64', 'x86' or 'Arm64'.

.PARAMETER OperationalMode
	Define the operational mode, either Production or Pilot, for when calling ConfigMgr WebService to only return objects matching the selected operational mode.

.PARAMETER UseDriverFallback
	Specify if the script is to be used with a driver fallback package when a driver package for SystemSKU or computer model could not be detected.

.PARAMETER DriverInstallMode
	Specify whether to install drivers using DISM.exe with recurse option or spawn a new process for each driver.

.PARAMETER PreCachePath
	Specify a custom path for the PreCache directory, overriding the default CCMCache directory.

.PARAMETER Manufacturer
	Override the automatically detected computer manufacturer when running in debug mode.

.PARAMETER ComputerModel
	Override the automatically detected computer model when running in debug mode.

.PARAMETER SystemSKU
	Override the automatically detected SystemSKU when running in debug mode.

.PARAMETER OSVersionFallback
	Use this switch to check for drivers packages that matches earlier versions of Windows than what's specified as input for TargetOSVersion.
	It is tried only when no package matches the target version, and the package for the latest earlier version is used, the most recently created one if there are several.
	It works with -XMLPackage too, using the packages in the XML logic file. -TargetOSVersion is optional with -XMLPackage, but this switch needs it, except with -XMLDeploymentType DriverUpdate, which reads the version from the running operating system.

.PARAMETER AllowVirtualMachine
	Allow the script to run its normal matching, download and install process on a virtual machine. Without this switch virtual machines are handled exactly as before.
	When the switch is passed and a virtual machine is detected, the hypervisor (Hyper-V, VMware, VirtualBox, Parallels, KVM, Xen or Nutanix) is identified and only virtual machine driver packages are considered, never a physical OEM package:
	 - A hypervisor specific package: Manufacturer set to the hypervisor name, e.g. 'VMware', named like 'Drivers - VMware Virtual Machine - Windows 11 x64'
	 - A generic package for any hypervisor: Manufacturer set to 'Generic', named like 'Drivers - Generic Virtual Machine - Windows 11 x64'
	A hypervisor specific package is preferred over a generic one. Both need a non-empty description, as every driver package does. QEMU and Proxmox virtual machines are identified as 'KVM'.
	Driver fallback packages are not used for virtual machines; the generic virtual machine package takes that role. On a physical device the switch has no effect.

.PARAMETER AllowNoDriverPackage
	Allow the run to finish successfully without drivers when no driver package is available. Without this switch a missing package stops the task sequence, as before.
	It applies when no package matches the device after -OSVersionFallback and -UseDriverFallback have been tried, when no driver packages are returned at all, and when the selected package cannot be downloaded, e.g. because it is not on a distribution point. A warning is logged and the install phase is skipped.
	Failing to reach the AdminService, an unreadable XML logic file and any failure after a successful download still stop the run. Note that a wrong -Filter or site code also returns no packages, so with this switch it is logged as a warning rather than stopping the run.
	A failed download is only reported once its retries have finished. The script sets SMSTSDownloadRetryCount to 1000 for the attempt, which at the default 15 second SMSTSDownloadRetryDelay can be several hours.
	A virtual machine that is refused without -AllowVirtualMachine is still refused; pass both switches for a task sequence that also runs on virtual machines.
	When the switch is not passed, the value is read from the 'MDMAllowNoDriverPackage' task sequence variable: 'True' or '1' turns it on, 'False', '0' or blank leaves it off, and any other value stops the run.
	A run that finishes without drivers sets the 'MDMDriverPackageSkipped' task sequence variable to 'True', so a later step can react to it. It is 'False' on any other run with this option on, and is not set without it.

.EXAMPLE
	# Detect, download and apply drivers during OS deployment with ConfigMgr:
	.\Invoke-CMApplyDriverPackage.ps1 -BareMetal -Endpoint 'CM01.domain.com' -TargetOSName 'Windows 10' -TargetOSVersion '1909'

	# Detect, download and apply drivers during OS deployment with ConfigMgr and use a driver fallback package if no matching driver package can be found:
	.\Invoke-CMApplyDriverPackage.ps1 -BareMetal -Endpoint 'CM01.domain.com' -TargetOSName 'Windows 10' -TargetOSVersion '1909' -UseDriverFallback

	# Detect, download and apply drivers during OS deployment with ConfigMgr and check for driver packages that matches an earlier version than what's specified for TargetOSVersion:
	.\Invoke-CMApplyDriverPackage.ps1 -BareMetal -Endpoint 'CM01.domain.com' -TargetOSName 'Windows 10' -TargetOSVersion 1909 -OSVersionFallback

	# Detect and download drivers during OS upgrade with ConfigMgr:
	.\Invoke-CMApplyDriverPackage.ps1 -OSUpgrade -Endpoint 'CM01.domain.com' -TargetOSName 'Windows 10' -TargetOSVersion '1909'
    
	# Detect, download and update a device with latest drivers for an running operating system using ConfigMgr:
	.\Invoke-CMApplyDriverPackage.ps1 -DriverUpdate -Endpoint 'CM01.domain.com'

	# Detect and download (pre-caching content) during OS upgrade with ConfigMgr:
	.\Invoke-CMApplyDriverPackage.ps1 -PreCache -Endpoint 'CM01.domain.com' -TargetOSName 'Windows 10' -TargetOSVersion '1909'

	# Detect and download (pre-caching content) to a custom path during OS upgrade with ConfigMgr:
	.\Invoke-CMApplyDriverPackage.ps1 -PreCache -Endpoint 'CM01.domain.com' -TargetOSName 'Windows 10' -TargetOSVersion '1909' -PreCachePath 'C:\Windows\Temp\DriverPackage'

	# Run in a debug mode for testing purposes (to be used locally on the computer model):
	.\Invoke-CMApplyDriverPackage.ps1 -DebugMode -Endpoint 'CM01.domain.com' -UserName 'svc@domain.com' -Password 'svc-password' -TargetOSName 'Windows 10' -TargetOSVersion '1909'

	# Run in a debug mode for testing purposes and overriding the automatically detected computer details (could be executed basically anywhere):
	.\Invoke-CMApplyDriverPackage.ps1 -DebugMode -Endpoint 'CM01.domain.com' -UserName 'svc@domain.com' -Password 'svc-password' -TargetOSName 'Windows 10' -TargetOSVersion '1909' -Manufacturer 'Dell' -ComputerModel 'Precision 5520' -SystemSKU '07BF'

	# Detect, download and apply drivers during OS deployment on a virtual machine, using a package for its hypervisor or a generic virtual machine package:
	.\Invoke-CMApplyDriverPackage.ps1 -BareMetal -Endpoint 'CM01.domain.com' -TargetOSName 'Windows 11' -TargetOSVersion '25H2' -AllowVirtualMachine

	# Detect, download and apply drivers during OS deployment in a hierarchy (CAS and multiple primary sites), only considering driver packages created at primary site P01:
	.\Invoke-CMApplyDriverPackage.ps1 -BareMetal -Endpoint 'CM01.domain.com' -TargetOSName 'Windows 11' -TargetOSVersion '25H2' -SiteCode 'P01'

	# Detect, download and apply drivers during OS deployment, and finish without drivers instead of failing when no driver package is available for the device:
	.\Invoke-CMApplyDriverPackage.ps1 -BareMetal -Endpoint 'CM01.domain.com' -TargetOSName 'Windows 11' -TargetOSVersion '25H2' -AllowNoDriverPackage

	# Detect, download and apply drivers during OS deployment with ConfigMgr and use an XML package as the source of driver package details instead of the AdminService:
	.\Invoke-CMApplyDriverPackage.ps1 -XMLPackage -XMLDeploymentType BareMetal -TargetOSName 'Windows 10' -TargetOSVersion '1909' -TargetOSArchitecture 'x64'

	# As above, and use a driver package for an earlier version of Windows when the device has none for the target version:
	.\Invoke-CMApplyDriverPackage.ps1 -XMLPackage -XMLDeploymentType BareMetal -TargetOSName 'Windows 11' -TargetOSVersion '25H2' -TargetOSArchitecture 'x64' -OSVersionFallback

.NOTES
    FileName:    Invoke-CMApplyDriverPackage.ps1
	Author:      Nickolaj Andersen / Maurice Daly
    Contact:     @NickolajA / @MoDaly_IT
    Created:     2017-03-27
    Updated:     2026-10-08

    Required Notice: Copyright (c) Nickolaj Andersen and Maurice Daly. All rights reserved.
    License:     PolyForm Shield License 1.0.0 (https://polyformproject.org/licenses/shield/1.0.0)

	Contributors: @CodyMathis123, @JamesMcwatty @EdenNelson
    
    Version history:
    1.0.0 - (2017-03-27) - Script created
    1.0.1 - (2017-04-18) - Updated script with better support for multiple vendor entries
    1.0.2 - (2017-04-22) - Updated script with support for multiple operating systems driver packages, e.g. Windows 8.1 and Windows 10	
    1.0.3 - (2017-05-03) - Updated script with support for manufacturer specific Windows 10 versions for HP and Microsoft
    1.0.4 - (2017-05-04) - Updated script to trim any white spaces trailing the computer model detection from WMI
    1.0.5 - (2017-05-05) - Updated script to pull the model for Lenovo systems from the correct WMI class
    1.0.6 - (2017-05-22) - Updated script to detect the proper package based upon OS Image version referenced in task sequence when multiple packages are detected
    1.0.7 - (2017-05-26) - Updated script to filter OS when multiple model matches are found for different OS platforms
    1.0.8 - (2017-06-26) - Updated script with improved computer name matching when filtering out packages returned from the web service
    1.0.9 - (2017-08-25) - Updated script to read package description for Microsoft models in order to match the WMI value contained within
    1.1.0 - (2017-08-29) - Updated script to only check for the OS build version instead of major, minor, build and revision for HP systems. $OSImageVersion will now only contain the most recent version if multiple OS images is referenced in the Task Sequence
    1.1.1 - (2017-09-12) - Updated script to match the system SKU for Dell, Lenovo and HP models. Added architecture check for matching packages
    1.1.2 - (2017-09-15) - Replaced computer model matching with SystemSKU. Added script with support for different exit codes
    1.1.3 - (2017-09-18) - Added support for downloading package content instead of setting OSDDownloadDownloadPackages variable
    1.1.4 - (2017-09-19) - Added support for installing driver package directly from this script instead of running a seperate DISM command line step
    1.1.5 - (2017-10-12) - Added support for in full OS driver maintenance updates
    1.1.6 - (2017-10-29) - Fixed an issue when detecting Microsoft manufacturer information
    1.1.7 - (2017-10-29) - Changed the OSMaintenance parameter from a string to a switch object, make sure that your implementation of this is amended in any task sequence steps
    1.1.8 - (2017-11-07) - Added support for driver fallback packages when the UseDriverFallback param is used
	1.1.9 - (2017-12-12) - Added additional output for failure to detect system SKU value from WMI
    1.2.0 - (2017-12-14) - Fixed an issue where the HP packages would not properly be matched against the OS image version returned by the web service
    1.2.1 - (2018-01-03) - IMPORTANT - OSMaintenance switch has been replaced by the DeploymentType parameter. In order to support the default behavior (BareMetal), OSUpgrade and DriverUpdate operational
                           modes for the script, this change was required. Update your task sequence configuration before you use this update.
	2.0.0 - (2018-01-10) - Updates include support for machines with blank system SKU values and the ability to run BIOS & driver updates in the FULL OS
	2.0.1 - (2018-01-18) - Fixed a regex issue when attempting to fallback to computer model instead of SystemSKU
	2.0.2 - (2018-01-24) - Re-constructed the logic for matching driver package to begin with computer model or SystemSKU (SystemSKU takes precedence before computer model) and improved the logging when matching for driver packages
	2.0.3 - (2018-01-25) - Added a fix for multiple manufacturer package matches not working for Windows 7. Fixed an issue where SystemSKU was used and multiple driver packages matched. Added script line logging when the script cought an exception.
	2.0.4 - (2018-01-26) - Changed from using a foreach loop to a for loop in reverse to remove driver packages that was matched by SystemSKU but does not match the computer model
	2.0.5 - (2018-01-29) - Replaced Add-Content with Out-File for issue with file lock causing not all log entries to be written to the ApplyDriverPackage.log file
	2.0.6 - (2018-02-21) - Updated to cater for the presence of underscores in Microsoft Surface models
	2.0.7 - (2018-02-25) - Added support for a DebugMode switch for running script outside of a task sequence for driver package detection
	2.0.8 - (2018-02-25) - Added a check to bail out the script if computer model and SystemSKU are null or an empty string
	2.0.9 - (2018-05-07) - Removed exit code 34 event. DISM will now continue to process drivers if a single or multiple failures occur in order to proceed with the task sequence
	2.1.0 - (2018-06-01) - IMPORTANT: From this version, ConfigMgr WebService 1.6 is required. Added a new parameter named OSImageTSVariableName that accepts input of a task sequence variable. This task sequence variable should contain the OS Image package ID of 
						   the desired Operating System Image selected in an Apply Operating System step. This new functionality allows for using multiple Apply Operating System steps in a single task sequence. Added Panasonic for manufacturer detection.
						   Improved logic with fallback from SystemSKU to computer model. Script will now fall back to computer model if there was no match to the SystemSKU. This still requires that the SystemSKU contains a value and is not null or empty, otherwise 
						   the logic will directly fall back to computer model. A new parameter named DriverInstallMode has been added to control how drivers are installed for BareMetal deployment. Valid inputs are Single or Recurse.
	2.1.1 - (2018-08-28) - Code tweaks and changes for Windows build to version switch in the Driver Automation Tool. Improvements to the SystemSKU reverse section for HP models and multiple SystemSKU values from WMI
	2.1.2 - (2018-08-29) - Added code to handle Windows 10 version specific matching and also support matching for the name only
	2.1.3 - (2018-09-03) - Code tweak to Windows 10 version matching process
	2.1.4 - (2018-09-18) - Added support to override the task sequence package ID retrieved from _SMSTSPackageID when the Apply Operating System step is in a child task sequence
	2.1.5 - (2018-09-18) - Updated the computer model detection logic that replaces parts of the string from the PackageName property to retrieve the computer model only
	2.1.6 - (2019-01-28) - Fixed an issue with the recurse injection of drivers for a single detected driver package that was using an unassigned variable
	2.1.7 - (2019-02-13) - Added support for Windows 10 version 1809 in the Get-OSDetails function
	2.1.8 - (2019-02-13) - Added trimming of manufacturer and models data gathering from WMI
	2.1.9 - (2019-03-06) - Added support for non-terminating error when no matching driver packages where detected for OSUpgrade and DriverUpdate deployment types
	2.2.0 - (2019-03-08) - Fixed an issue when attempting to run the script with -DebugMode switch that would cause it to break when it couldn't load the TS environment
	2.2.1 - (2019-03-29) - New deployment type named 'PreCache' that allows the script to run in a pre-caching mode in a content pre-cache task sequence. When this deployment type is used, content will only be downloaded if it doesn't already
						   exist in the CCMCache. New parameter OperationalMode (defaults to Production) for better handling driver packages set for Pilot or Production deployment.
	2.2.2 - (2019-05-14) - Improved the Surface model detection from WMI
	2.2.3 - (2019-05-14) - Fixed an issue when multiple matching driver packages for a given model would only attempt to format the computer model name correctly for HP computers
	2.2.4 - (2019-08-09) - Fixed an issue on OperationalMode Production to filter out pilot and retired packages
	2.2.5 - (2019-12-02) - Added support for Windows 10 1903, 1909 and additional matching for Microsoft Surface devices (DAT 6.4.0 or neweer)
	2.2.6 - (2020-02-06) - Fixed an issue where the single driver injection mode for BareMetal deployments would fail if there was a space in the driver inf name
	2.2.7 - (2020-02-10) - Added a new parameter named TargetOSVersion. Use this parameter when DeploymentType is OSUpgrade and you don't want to rely on the OS version detected from the imported Operating System Upgrade Package or Operating System Image objects.
						   This parameter should mainly be used as an override and was implemented due to drivers for Windows 10 1903 were incorrectly detected when deploying or upgrading to Windows 10 1909 using imported source files, not for a 
                           reference image for Windows 10 1909 as the Enablement Package would have flipped the build change to 18363 in such an image.
	3.0.0 - (2020-03-14) - A complete re-written version of the script. Includes a much improved logging functionality. Script is now divided into phases, which are represented in the ApplyDriverPackage.log that will provide a better troubleshooting experience.
						   Added support for AZW and Fujitsu computer manufacturer by request from the community. Extended DebugMode to allow for overriding computer details, which allows the script to be tested against any model and it doesn't require to be tested
						   directly on the model itself.
	3.0.1 - (2020-03-25) - Added TargetOSVersion parameter to be allowed to used in DebugMode. 
						 - Fixed an issue where DebugMode would not be allowed to run on virtual machines. Fixed an issue where ComputerDetectionMethod script variable would be set to ComputerModel from
						   SystemSKU in case it couldn't match on the first driver package, leading to HP driver packages would always fail since they barely never match on the ComputerModel (they include 'Base Model', 'Notebook PC' etc.)
	3.0.2 - (2020-03-29) - Fixed a spelling mistake in the Manufacturer parameter.
	3.0.3 - (2020-03-31) - Small update to the Filter parameter's default value, it's now 'Drivers' instead of 'Driver'. Also added '64 bits' and '32 bits' to the translation function for the OS architecture of the current running task sequence.
	3.0.4 - (2020-04-09) - Changed the translation function for the OS architecture of the current running task sequence into using wildcard support instead of adding language specified values
	3.0.5 - (2020-04-30) - Added 7-Zip self extracting exe support for compressed driver packages
	4.0.0 - (2020-06-29) - IMPORTANT: From this version and onwards, usage of the ConfigMgr WebService has been deprecated. This version will only work with the built-in AdminService in ConfigMgr.
						   Removed the DeploymentType parameter and replaced each deployment type with it's own switch parameter, e.g. -BareMetal, -DriverUpdate etc. Additional new parameters have been added, including the requirements of pre-defined Task Sequence variables 
						   that the script requires. For more information, please refer to the embedded examples of how to use this script or refer to the official documentation at https://www.msendpointmgr.com/modern-driver-management.
	4.0.1 - (2020-07-24) - Fixed an issue where an improper variable name was used instead of $DriverPackageCompressedFile
	4.0.2 - (2020-08-07) - Fixed an issue where the Confirm-SystemSKU function would cause the script to crash if the SystemSKU data was improperly conformed, e.g. with spaces as a delimiter or with duplicate entries
	4.0.3 - (2020-08-28) - Fixed an issue where the script would fail in case the driver package was missing SystemSKU values
	4.0.4 - (2020-09-10) - IMPORTANT: This update addresses a change in Driver Automation Tool version 6.4.9 that comes with a change in naming HP driver packages such as 'Drivers - HP EliteBook x360 1030 G2 Base Model - Windows 10 1909 x64' instead of Hewlett-Packard in the name.
						   Before changing to version 4.0.4 of this script, ensure Driver Automation Tool have been executed and all HP driver packages now reflect these changes.
						 - Added support for decompressing WIM driver packages.
	4.0.5 - (2020-09-16) - Fixed an issue for driver package compressed WIM support where it could not mount the file as the location was not empty, thanks to @SuneThomsenDK for reporting this.
	4.0.6 - (2020-10-11) - Improved the AdminServiceEndpointType detection logic to mainly use the 'InInternet' property from ClientInfo WMI class together with if any detected type of active MP candidate was detected.
	4.0.7 - (2020-10-27) - Updated with support for Windows 10 version 2009.
	4.0.8 - (2020-12-09) - Added new functionality to be able to read a custom Application ID URI, if the default of https://ConfigMgrService is not defined on the ServerApp.
	4.0.9 - (2020-12-10) - Fixed default parameter set to "BareMetal"
	4.1.0 - (2021-02-16) - Added support for new Windows 10 build version naming scheme, such as 20H2, 21H1 and so on.
	4.1.1 - (2021-03-17) - Fixed issue with driver package detection logic where null value could cause a matched entry
	4.1.2 - (2021-05-14) - Fixed bug for Driver Update process on 20H2
	4.1.3 - (2021-05-28) - Added support for Windows 10 21H1
	4.2.0 - (2022-03-05) - This release contains several new features and is the first release to support Windows 11:
						 - New mandatory parameter TargetOSName added to separate between Windows 10 or Windows 11
						 - Improved driver package matching output to show if the operating system name was a match or not
						 - Added support for Getac manufacturer
						 - Extended the SystemSKU unwanted character cleanup process to include null and whitespaces
						 - Fixed several issues related to the Fallback Driver Package functionality where old code was left behind from the webservice days
	4.2.1 - (2022-09-22) - Added support for Windows 10 22H2
	4.2.2 - (2023-06-23) - Fixed Windows 10 22H2 missing switch value.
 	4.2.3 - (2024-02-06) - Added support for Windows 11 23H2
  	4.2.4 - (2025-01-15) - Added support for Windows 11 24H2
	4.2.5 - (2025-01-15) - Added support for Windows 11 25H2, added Support for NUC devices from Intel/ASUS w/ ByteSpeed manufacturer. Added basica matching for manufacturer not explicitly supported.
    4.2.6 - (2025-11-28) - Improved logic when multiple driver packages are detected with different SystemSKU values by falling back to the most recently created package.
    4.2.7 - (2026-06-19) - Added support for Arm64 (ARM64) driver packages and devices:
						 - TargetOSArchitecture now accepts 'Arm64' in addition to 'x64' and 'x86'
						 - Get-OSArchitecture translates the WMI 'ARM 64-bit Processor' value to 'Arm64' for DriverUpdate mode
						 - Driver package name parsing now recognises the 'Arm64' architecture token
						 - Fixed root cause where packages matched via computer model fallback carried a null SystemSKU, causing same-device packages to be treated as having different SystemSKU values
						 - Switched exact comparisons (OS name, architecture, OS version, computer model) from -like to -eq to avoid wildcard misinterpretation of values containing bracket characters
    4.2.8 - (2026-08-05) - Documented the Get-ComputerData default branch with a placeholder/template describing how to add support for custom/unlisted manufacturers (WMI/CIM property sources, the Manufacturer-match requirement in Confirm-DriverPackage, and the -Manufacturer debug ValidateSet).
						 - Logging improvements for troubleshooting: Invoke-Executable launch failures are now written to the log file (Severity 3) instead of only Write-Warning, and return -1 rather than silently continuing; Get-ComputerData wraps manufacturer detection in try/catch that logs the manufacturer context on failure and degrades gracefully; the unlisted-manufacturer default branch now logs a warning; and a script version + key parameter banner is written at startup.
	4.2.9 - (2026-09-03) - Fixed "most recently created package" selection sorting SourceDate as text rather than as a date:
						 - DateCreated was populated with the raw SourceDate value, which is always a string when read from the XML package logic file. Sort-Object therefore compared text, so with a culture formatted stamp ('03/09/2026 12:00:00') an older driver package could be selected whenever multiple packages matched a device. New ConvertTo-PackageSourceDate helper normalises ISO 8601, WMI DMTF, culture formatted and DateTime values to a sortable [datetime] (unparsable values sort last), and DateCreated is now populated through it -- fixing every Confirm-DriverPackageList / fallback sort that consumes it.
	4.3.0 - (2026-09-03) - Added support for Windows 11 26H1 (Arm64 devices):
						 - TargetOSVersion now accepts '26H1', so BareMetal/OSUpgrade/PreCache/XMLPackage runs can target driver packages built for the release.
						 - Get-OSBuild translates OS build 28000 to '26H1' (per the Microsoft Windows 11 release information page; 26H1 reached general availability on 2026-02-10 and ships on new devices only -- it is not offered as an in-place update from 24H2 or 25H2).
						 - Get-OSBuild also no longer fails outright on a Windows 11 build number it has no entry for. It now falls back to the DisplayVersion value under HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion, which is the authoritative feature update token on every build from 20H2 onwards, so DriverUpdate mode keeps resolving future releases without waiting for a script update per build number. An unreadable or non-conforming DisplayVersion still raises the original unsupported-OS terminating error.
						 - No change was needed for package matching: the OSVersion parser already recognises the NNHN token, the Arm64 architecture token was added in 4.2.7, and the OSVersionFallback comparison already orders 26H1 (2605) above 25H2 (2510).
	4.3.1 - (2026-09-03) - Added AdminService authentication resiliency for the ConfigMgr 2603 security changes:
						 - ConfigMgr 2603 rejects AdminService authentication that uses a bare service account user name (e.g. 'svc-osd'), a configuration that worked on earlier builds, so existing task sequences began failing with 401 Unauthorized. Get-AuthCredential now warns when the configured user name is not in UPN format and recommends updating it, naming the alternative formats that will be attempted.
						 - Get-AuthDomainName resolves the Active Directory DNS domain from, in order: the OSDDOMAINNAME / OSDJoinDomainName task sequence variables, the domain membership of the running device (full OS only), and the DNS suffix of the AdminService endpoint or management point host name (the only sources available in WinPE).
						 - Get-AdminServiceItem now retries the request with the UPN form (user@domain.com) and then the down-level form (DOMAIN\user) when, and only when, the AdminService responds with 401 Unauthorized. The configured value is always attempted first so a working environment is unchanged, the working credential is reused for the remainder of the run, and a run where every format is rejected logs explicit guidance to move the account to UPN format.
						 - The self-signed certificate callback was moved into Set-CertificateValidationCallback and is now only registered once per run. Previously Add-Type ran on every certificate failure, so a second AdminService call hitting the same condition failed with a duplicate type error.
	4.3.2 - (2026-09-21) - Security: removed the blanket TLS certificate validation bypass from the AdminService connection path:
						 - Set-CertificateValidationCallback installed a callback that returned true for every certificate presented by any host, for the remainder of the process, and the service account credential was then sent over that connection. Any machine able to answer for the endpoint address (DNS, DHCP or ARP spoofing on the deployment network) could therefore collect the AdminService service account password. That callback and its base64 encoded type definition have been removed.
						 - Set-PinnedCertificateValidationCallback replaces it. A certificate that does not chain to a trusted root is now accepted only when its SHA1 thumbprint matches the value supplied through the 'MDMCertificateThumbprint' task sequence variable or the new CertificateThumbprint parameter. Every other validation failure remains a failure, and a certificate that already validates normally is unaffected.
						 - When no thumbprint is configured the request is not retried and the credential is not sent. The log names both remedies: trust the issuing CA on the machine (import the root certificate into the boot image for WinPE), or configure the expected thumbprint. BREAKING: an environment that relied on the old bypass to reach a self-signed AdminService binding must do one of those two before this version will connect.
						 - Driver package archives are now expanded through Expand-ArchiveSafely, which rejects any entry whose path resolves outside the destination directory (Zip Slip). Windows PowerShell 5.1 Expand-Archive accepts a traversing entry, and this script expands vendor-supplied content while running as SYSTEM in WinPE and the full OS.
	4.3.3 - (2026-09-22) - Fixed Fujitsu SystemSKU detection, contributed by 7heMas7er (issue #945, PR #946):
						 - The Fujitsu branch of Get-ComputerData read Win32_BaseBoard.SKU and called Trim() on it without a guard. That property is empty on several models, the ESPRIMO D757 among them, so the run stopped in the prerequisite phase with "You cannot call a method on a null-valued expression".
						 - It now reads MS_SystemInformation.BaseBoardProduct, falling back to Win32_BaseBoard.Product. That is also the value matching requires: the build writes the Fujitsu catalog's SupportedDevices -- mainboard IDs such as D3531-A1 -- into the package description and the Intune detection rule, so a SystemSKU taken from SKU would never have matched the package the tool itself created, crash or no crash. Confirmed on an ESPRIMO D757 by the contributor.
						 - The Viglen branch had the same unguarded Trim() and is now guarded too. Its property source is left as SKU, because which value Viglen reports has not been verified on hardware and changing it blind would risk trading a crash for a silent no-match.
						 - Where neither property returns a value, SystemSKU is left unset and matching falls back to computer model, as before.
	4.3.4 - (2026-09-30) - Added support for Windows 11 26H2:
						 - TargetOSVersion now accepts '26H2', so BareMetal/OSUpgrade/PreCache/XMLPackage runs can target driver packages built for the release.
						 - Get-OSBuild translates OS build 26300 to '26H2' (per the Microsoft Windows 11 release information page; 26H2 reached general availability on 2026-09-29 and is serviced alongside 25H2).
						 - No change was needed for package matching: the OSVersionFallback comparison already orders 26H2 (2610) above 26H1 (2605) and 25H2 (2510).
						 - The startup banner now reports the current script version (it still said 4.3.2).
	4.3.5 - (2026-10-06) - Added opt-in virtual machine support (ModernDriverManagement issue #334):
						 - New -AllowVirtualMachine switch. Without it nothing changes: the same virtual machine models are refused, and DebugMode still lets them through for testing.
						 - With it, a virtual machine runs the normal matching, download and install process. The hypervisor is identified from Win32_ComputerSystem (Hyper-V, VMware, VirtualBox, Parallels, KVM for QEMU and Proxmox, Xen, Nutanix) and logged with the raw manufacturer and model values.
						 - A virtual machine is matched by its hypervisor, never by the hardware it imitates, so it cannot select a physical OEM package. This matters most for Hyper-V and Azure, which report Microsoft Corporation and would otherwise be matched against Surface packages.
						 - A package whose Manufacturer is the hypervisor name is preferred, then a package whose Manufacturer is 'Generic'; the model token is 'Virtual Machine' for both. With OSVersionFallback, both are tried at the target version before either is tried at an earlier one.
						 - Driver fallback packages are not used for virtual machines, and the selected package is checked against the virtual machine package manufacturers before download, so a run that finds no virtual machine package fails with guidance instead of installing something else.
						 - In DebugMode, passing -Manufacturer, -ComputerModel or -SystemSKU simulates that physical device as before and virtual machine matching is not used.
						 - Driver package WIM files are now mounted read-only (MSEndpointMgr/ModernDriverManagement PR #339, contributed by Nodiaque). A read-write mount fails on some devices with "You do not have permissions to mount and modify this image", and the content is only copied out, so nothing needs write access.
	4.3.6 - (2026-10-08) - Added support for a hierarchy with a central administration site and multiple primary sites (issue #967):
						 - New -SiteCode parameter, with the 'MDMSiteCode' task sequence variable used when the parameter is not passed. Packages are global data, so the AdminService on any site returns the packages created at every site, and when the same model has a package at more than one primary the newest one was selected, whichever site created it. Its content is often not on the distribution points the device can reach, so the download failed or crossed the WAN.
						 - With a site code set, the AdminService driver package and driver fallback package queries also filter on SourceSite, and the XMLPackage logic file entries are filtered on the PackageID prefix, so only packages created at that site are considered.
						 - The site code must be three letters or digits. An invalid value read from the task sequence variable stops the run with guidance rather than silently matching nothing.
						 - Without a site code nothing changes: packages from every site are considered, as before.
	4.3.7 - (2026-10-17) - Made matching explicit for driver packages built for a model with no baseboard IDs (issue #979):
						 - The Driver Automation Tool now builds a package for a model whose OEM catalog published no baseboard/SKU IDs, instead of failing, and writes 'no baseboard IDs published, matched on model name' into the description where the list would be. In SystemSKU detection mode such a package now goes straight to the computer model match, with a log line saying why, rather than reaching it only because its description happened not to match the device SKU.
						 - The detection result is reset for each package. A package skipped for missing SystemSKU values in its description previously kept the result of the package processed before it, so it could be selected on that package's match.
	4.3.8 - (2026-11-04) - Added an opt-in way to finish without drivers when no driver package is available (issue #988):
						 - New -AllowNoDriverPackage switch, with the 'MDMAllowNoDriverPackage' task sequence variable used when the switch is not passed. 'True' or '1' turns it on, 'False', '0' or blank leaves it off, and any other value stops the run with guidance.
						 - Without either, nothing changes: a missing driver package stops the task sequence.
						 - With it, the run finishes successfully with a warning when no package matches after -OSVersionFallback and -UseDriverFallback have been tried, when no driver packages are returned at all, or when the selected package cannot be downloaded.
						 - Failing to reach the AdminService, an unreadable XML logic file and failures after a successful download still stop the run, and a virtual machine still needs -AllowVirtualMachine.
						 - A run that finishes without drivers sets the 'MDMDriverPackageSkipped' task sequence variable to 'True', so a later step can react to it. It is 'False' on any other run with the option on, and is not set without it.
						 - Every failure now ends the log with 'Apply Driver Package process failed'. Errors raised in functions with no parameters left the script without reaching its catch block: the run still failed with exit code 1, but the log did not record that it had.
	4.3.9 - (2026-11-11) - Fixed Panasonic driver packages built by the Driver Automation Tool never matching (DriverAutomationTool issue #980):
						 - The detected manufacturer is now 'Panasonic', the Manufacturer the Driver Automation Tool sets on the packages it builds. It was 'Panasonic Corporation', so every package was filtered out before matching began. Packages whose Manufacturer is 'Panasonic Corporation' are still accepted.
						 - A Panasonic package now matches when the board (MS_SystemInformation.BaseBoardProduct) is a model ID from its description, or that ID followed by letters only: FZ55-3 matches an FZ55-3H board. This is the pairing Panasonic publishes, and the test its own detection rules and the Driver Automation Tool's Intune scripts make. The SystemSKU check required the description to contain the board instead, and the computer model fallback compared the model name from the package name (FZ-55 (mk3)) with Win32_ComputerSystem.Model (FZ55-3), so neither could match.
						 - Existing packages do not need to be rebuilt. Other manufacturers are matched as before.
	4.3.10 - (2026-11-11) - Added -OSVersionFallback to the XMLPackage deployment type (DriverAutomationTool issue #998):
						 - The switch was only accepted with the AdminService parameter sets, so a task sequence using the XML logic file could not use a driver package built for an earlier version of Windows. Passing it with -XMLPackage failed parameter binding before the script started.
						 - It now works the same way with -XMLPackage: when no package matches the target version, the packages already read from DriverPackages.xml are matched again against earlier versions, and the package for the latest earlier version is used. Nothing more is read from the XML logic file or the AdminService.
						 - With -XMLPackage the switch needs -TargetOSVersion, which is optional in that parameter set, except with -XMLDeploymentType DriverUpdate, which reads the version from the running operating system. Without one the run stops at the start with guidance, as there is no version to fall back from.
						 - Without the switch nothing changes.
	4.3.11 - (2026-11-27) - Shows the device and the selected driver package in the task sequence progress window (ModernDriverManagement issue #347):
						 - Before the download the second line of the progress window reads, for example, 'Downloading Dell Latitude 7440 Windows 11 24H2 x64 driver pack (A05)', and before the install 'Installing ...' ('Staging ...' with -OSUpgrade). PreCache runs show only the download message.
						 - The make and model are what the device reported. The Windows version, architecture and package version are the selected package's, so a package chosen by -OSVersionFallback shows its own Windows version, and a fallback package reads 'fallback driver pack'.
						 - The message only appears when the task sequence shows its progress window. Failing to show it adds a line to the log and never stops the run. Debug mode logs the message instead.
						 - New task sequence variables for later steps, such as a custom error dialog: MDMDetectedManufacturer, MDMDetectedModel and MDMDetectedSystemSKU hold what the device reported and are set before matching, so they are there when no package matches. MDMDriverPackageID, MDMDriverPackageName and MDMDriverPackageVersion hold the selected package and are set before the download.
	4.3.12 - (2026-12-21) - Fixed Surface devices whose SystemSKU contains a colon or a plus sign not being matched by SystemSKU:
						 - The SystemSKU list in the package description was cut off at the second colon, so 'Surface_Laptop_4_1950:1951' and every SystemSKU after it were lost. The computer model fallback could not help where the package name says more than the device does, such as 'Surface Laptop 4 with AMD Processor' for a 'Surface Laptop 4', so Surface Laptop 4 and Surface Laptop 3 with Intel processors found no package.
						 - A description with one SystemSKU was compared with the device value as a regular expression, so 'Surface_Pro_7+_1960' or 'Surface_Studio_2+_2028' did not match itself. The value is now compared as plain text.
						 - Existing packages do not need to be rebuilt. The description of other manufacturers' packages is read as before.
#>
[CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = "BareMetal")]
param(
	[parameter(Mandatory = $true, ParameterSetName = "BareMetal", HelpMessage = "Set the script to operate in 'BareMetal' deployment type mode.")]
	[switch]$BareMetal,
	
	[parameter(Mandatory = $true, ParameterSetName = "DriverUpdate", HelpMessage = "Set the script to operate in 'DriverUpdate' deployment type mode.")]
	[switch]$DriverUpdate,
	
	[parameter(Mandatory = $true, ParameterSetName = "OSUpgrade", HelpMessage = "Set the script to operate in 'OSUpgrade' deployment type mode.")]
	[switch]$OSUpgrade,
	
	[parameter(Mandatory = $true, ParameterSetName = "PreCache", HelpMessage = "Set the script to operate in 'PreCache' deployment type mode.")]
	[switch]$PreCache,
	
	[parameter(Mandatory = $true, ParameterSetName = "XMLPackage", HelpMessage = "Set the script to operate in 'XMLPackage' deployment type mode.")]
	[switch]$XMLPackage,
	
	[parameter(Mandatory = $true, ParameterSetName = "Debug", HelpMessage = "Set the script to operate in 'DebugMode' deployment type mode.")]
	[switch]$DebugMode,
	
	[parameter(Mandatory = $true, ParameterSetName = "BareMetal", HelpMessage = "Specify the internal fully qualified domain name of the server hosting the AdminService, e.g. CM01.domain.local.")]
	[parameter(Mandatory = $true, ParameterSetName = "DriverUpdate")]
	[parameter(Mandatory = $true, ParameterSetName = "OSUpgrade")]
	[parameter(Mandatory = $true, ParameterSetName = "PreCache")]
	[parameter(Mandatory = $true, ParameterSetName = "Debug")]
	[ValidateNotNullOrEmpty()]
	[string]$Endpoint,
	
	[parameter(Mandatory = $false, ParameterSetName = "XMLPackage", HelpMessage = "Specify the deployment type mode for XML based driver package deployments, e.g. 'BareMetal', 'OSUpdate', 'DriverUpdate', 'PreCache'.")]
	[ValidateNotNullOrEmpty()]
	[ValidateSet("BareMetal", "OSUpdate", "DriverUpdate", "PreCache")]
	[string]$XMLDeploymentType = "BareMetal",
	
	[parameter(Mandatory = $true, ParameterSetName = "Debug", HelpMessage = "Specify the service account user name used for authenticating against the AdminService endpoint.")]
	[ValidateNotNullOrEmpty()]
	[string]$UserName = "",
	
	[parameter(Mandatory = $true, ParameterSetName = "Debug", HelpMessage = "Specify the service account password used for authenticating against the AdminService endpoint.")]
	[ValidateNotNullOrEmpty()]
	[string]$Password = "",
	
	[parameter(Mandatory = $false, HelpMessage = "Specify the expected SHA1 thumbprint of the AdminService certificate. Only required when that certificate does not chain to a root this machine trusts, such as a ConfigMgr self-signed binding.")]
	[AllowEmptyString()]
	[string]$CertificateThumbprint = "",
	
	[parameter(Mandatory = $false, ParameterSetName = "BareMetal", HelpMessage = "Define a filter used when calling the AdminService to only return objects matching the filter.")]
	[parameter(Mandatory = $false, ParameterSetName = "DriverUpdate")]
	[parameter(Mandatory = $false, ParameterSetName = "OSUpgrade")]
	[parameter(Mandatory = $false, ParameterSetName = "PreCache")]
	[parameter(Mandatory = $false, ParameterSetName = "Debug")]
	[parameter(Mandatory = $false, ParameterSetName = "XMLPackage")]
	[ValidateNotNullOrEmpty()]
	[string]$Filter = "Drivers",

	[parameter(Mandatory = $false, HelpMessage = "Specify the site code of the site that created the driver packages, e.g. 'P01', to only consider packages created at that site in a hierarchy with a central administration site.")]
	[AllowEmptyString()]
	[ValidatePattern('^([A-Za-z0-9]{3})?$')]
	[string]$SiteCode = "",

	[parameter(Mandatory = $true, ParameterSetName = "BareMetal", HelpMessage = "Define the value that will be used as the target operating system name e.g. 'Windows 10'.")]
	[parameter(Mandatory = $true, ParameterSetName = "DriverUpdate")]
	[parameter(Mandatory = $true, ParameterSetName = "OSUpgrade")]
	[parameter(Mandatory = $true, ParameterSetName = "PreCache")]
	[parameter(Mandatory = $true, ParameterSetName = "Debug")]
	[parameter(Mandatory = $true, ParameterSetName = "XMLPackage")]
	[ValidateNotNullOrEmpty()]
	[ValidateSet("Windows 11", "Windows 10")]
	[string]$TargetOSName,
	
	[parameter(Mandatory = $true, ParameterSetName = "BareMetal", HelpMessage = "Define the value that will be used as the target operating system version e.g. '2004'.")]
	[parameter(Mandatory = $true, ParameterSetName = "OSUpgrade")]
	[parameter(Mandatory = $true, ParameterSetName = "PreCache")]
	[parameter(Mandatory = $true, ParameterSetName = "Debug")]
	[parameter(Mandatory = $false, ParameterSetName = "XMLPackage")]
	[ValidateNotNullOrEmpty()]
	[ValidateSet("26H2", "26H1", "25H2", "24H2", "23H2", "22H2", "21H2", "21H1", "20H2", "2004", "1909", "1903", "1809", "1803", "1709", "1703", "1607")]
	[string]$TargetOSVersion,
	
	[parameter(Mandatory = $false, ParameterSetName = "BareMetal", HelpMessage = "Define the value that will be used as the target operating system architecture e.g. 'x64', 'x86' or 'Arm64'.")]
	[parameter(Mandatory = $false, ParameterSetName = "OSUpgrade")]
	[parameter(Mandatory = $false, ParameterSetName = "PreCache")]
	[parameter(Mandatory = $false, ParameterSetName = "Debug")]
	[parameter(Mandatory = $false, ParameterSetName = "XMLPackage")]
	[ValidateNotNullOrEmpty()]
	[ValidateSet("x64", "x86", "Arm64")]
	[string]$TargetOSArchitecture = "x64",
	
	[parameter(Mandatory = $false, ParameterSetName = "BareMetal", HelpMessage = "Define the operational mode, either Production or Pilot, for when calling ConfigMgr WebService to only return objects matching the selected operational mode.")]
	[parameter(Mandatory = $false, ParameterSetName = "DriverUpdate")]
	[parameter(Mandatory = $false, ParameterSetName = "OSUpgrade")]
	[parameter(Mandatory = $false, ParameterSetName = "PreCache")]
	[parameter(Mandatory = $false, ParameterSetName = "Debug")]
	[parameter(Mandatory = $false, ParameterSetName = "XMLPackage")]
	[ValidateNotNullOrEmpty()]
	[ValidateSet("Production", "Pilot")]
	[string]$OperationalMode = "Production",
	
	[parameter(Mandatory = $false, ParameterSetName = "BareMetal", HelpMessage = "Specify if the script is to be used with a driver fallback package when a driver package for SystemSKU or computer model could not be detected.")]
	[parameter(Mandatory = $false, ParameterSetName = "DriverUpdate")]
	[parameter(Mandatory = $false, ParameterSetName = "OSUpgrade")]
	[parameter(Mandatory = $false, ParameterSetName = "PreCache")]
	[parameter(Mandatory = $false, ParameterSetName = "Debug")]
	[switch]$UseDriverFallback,
	
	[parameter(Mandatory = $false, ParameterSetName = "BareMetal", HelpMessage = "Specify whether to install drivers using DISM.exe with recurse option or spawn a new process for each driver.")]
	[parameter(Mandatory = $false, ParameterSetName = "DriverUpdate")]
	[parameter(Mandatory = $false, ParameterSetName = "OSUpgrade")]
	[parameter(Mandatory = $false, ParameterSetName = "PreCache")]
	[parameter(Mandatory = $false, ParameterSetName = "XMLPackage")]
	[ValidateNotNullOrEmpty()]
	[ValidateSet("Single", "Recurse")]
	[string]$DriverInstallMode = "Recurse",
	
	[parameter(Mandatory = $false, ParameterSetName = "PreCache", HelpMessage = "Specify a custom path for the PreCache directory, overriding the default CCMCache directory.")]
	[ValidateNotNullOrEmpty()]
	[string]$PreCachePath,
	
	[parameter(Mandatory = $false, ParameterSetName = "Debug", HelpMessage = "Override the automatically detected computer manufacturer when running in debug mode.")]
	[ValidateNotNullOrEmpty()]
	[ValidateSet("HP", "Hewlett-Packard", "Dell", "Lenovo", "Microsoft", "Fujitsu", "Panasonic", "Viglen", "AZW", "Getac", "Intel", "ByteSpeed", "ASUS")]
	[string]$Manufacturer,
	
	[parameter(Mandatory = $false, ParameterSetName = "Debug", HelpMessage = "Override the automatically detected computer model when running in debug mode.")]
	[ValidateNotNullOrEmpty()]
	[string]$ComputerModel,
	
	[parameter(Mandatory = $false, ParameterSetName = "Debug", HelpMessage = "Override the automatically detected SystemSKU when running in debug mode.")]
	[ValidateNotNullOrEmpty()]
	[string]$SystemSKU,
	
	[parameter(Mandatory = $false, ParameterSetName = "BareMetal", HelpMessage = "Use this switch to check for drivers packages that matches earlier versions of Windows than what's specified as input for TargetOSVersion.")]
	[parameter(Mandatory = $false, ParameterSetName = "DriverUpdate")]
	[parameter(Mandatory = $false, ParameterSetName = "OSUpgrade")]
	[parameter(Mandatory = $false, ParameterSetName = "PreCache")]
	[parameter(Mandatory = $false, ParameterSetName = "Debug")]
	[parameter(Mandatory = $false, ParameterSetName = "XMLPackage")]
	[switch]$OSVersionFallback,

	[parameter(Mandatory = $false, ParameterSetName = "BareMetal", HelpMessage = "Allow the normal matching, download and install process on a virtual machine, using a package for its hypervisor or a generic virtual machine package.")]
	[parameter(Mandatory = $false, ParameterSetName = "DriverUpdate")]
	[parameter(Mandatory = $false, ParameterSetName = "OSUpgrade")]
	[parameter(Mandatory = $false, ParameterSetName = "PreCache")]
	[parameter(Mandatory = $false, ParameterSetName = "Debug")]
	[parameter(Mandatory = $false, ParameterSetName = "XMLPackage")]
	[switch]$AllowVirtualMachine,

	[parameter(Mandatory = $false, HelpMessage = "Finish successfully without drivers when no driver package is available or it cannot be downloaded, instead of failing the task sequence.")]
	[switch]$AllowNoDriverPackage
)
Begin {
	# Load Microsoft.SMS.TSEnvironment COM object
	if ($PSCmdLet.ParameterSetName -notlike "Debug") {
		try {
			$TSEnvironment = New-Object -ComObject "Microsoft.SMS.TSEnvironment" -ErrorAction Stop
		}
		catch [System.Exception] {
			Write-Warning -Message "Unable to construct Microsoft.SMS.TSEnvironment object"; exit
		}
	}
	
	# Enable TLS 1.2 support for downloading modules from PSGallery
	[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}
Process {
	# Set Log Path
	switch ($PSCmdLet.ParameterSetName) {
		"Debug" {
			$LogsDirectory = Join-Path -Path $env:SystemRoot -ChildPath "Temp"
		}
		default {
			$LogsDirectory = $Script:TSEnvironment.Value("_SMSTSLogPath")
		}
	}
	
	# Functions
	function Write-CMLogEntry {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Value added to the log file.")]
			[ValidateNotNullOrEmpty()]
			[string]$Value,
			
			[parameter(Mandatory = $true, HelpMessage = "Severity for the log entry. 1 for Informational, 2 for Warning and 3 for Error.")]
			[ValidateNotNullOrEmpty()]
			[ValidateSet("1", "2", "3")]
			[string]$Severity,
			
			[parameter(Mandatory = $false, HelpMessage = "Name of the log file that the entry will written to.")]
			[ValidateNotNullOrEmpty()]
			[string]$FileName = "ApplyDriverPackage.log"
		)
		# Determine log file location
		$LogFilePath = Join-Path -Path $LogsDirectory -ChildPath $FileName
		
		# Construct time stamp for log entry
		if (-not (Test-Path -Path 'variable:global:TimezoneBias')) {
			[string]$global:TimezoneBias = [System.TimeZoneInfo]::Local.GetUtcOffset((Get-Date)).TotalMinutes
			if ($TimezoneBias -match "^-") {
				$TimezoneBias = $TimezoneBias.Replace('-', '+')
			}
			else {
				$TimezoneBias = '-' + $TimezoneBias
			}
		}
		$Time = -join @((Get-Date -Format "HH:mm:ss.fff"), $TimezoneBias)
		
		# Construct date for log entry
		$Date = (Get-Date -Format "MM-dd-yyyy")
		
		# Construct context for log entry
		$Context = $([System.Security.Principal.WindowsIdentity]::GetCurrent().Name)
		
		# Construct final log entry
		$LogText = "<![LOG[$($Value)]LOG]!><time=""$($Time)"" date=""$($Date)"" component=""ApplyDriverPackage"" context=""$($Context)"" type=""$($Severity)"" thread=""$($PID)"" file="""">"
		
		# Add value to log file
		try {
			Out-File -InputObject $LogText -Append -NoClobber -Encoding Default -FilePath $LogFilePath -ErrorAction Stop
		}
		catch [System.Exception] {
			Write-Warning -Message "Unable to append log entry to ApplyDriverPackage.log file. Error message at line $($_.InvocationInfo.ScriptLineNumber): $($_.Exception.Message)"
		}
	}
	
	function Invoke-Executable {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the file name or path of the executable to be invoked, including the extension")]
			[ValidateNotNullOrEmpty()]
			[string]$FilePath,
			
			[parameter(Mandatory = $false, HelpMessage = "Specify arguments that will be passed to the executable")]
			[ValidateNotNull()]
			[string]$Arguments
		)
		
		# Construct a hash-table for default parameter splatting
		$SplatArgs = @{
			FilePath = $FilePath
			NoNewWindow = $true
			Passthru = $true
			ErrorAction = "Stop"
		}
		
		# Add ArgumentList param if present
		if (-not([System.String]::IsNullOrEmpty($Arguments))) {
			$SplatArgs.Add("ArgumentList", $Arguments)
		}
		
		# Invoke executable and wait for process to exit
		try {
			$Invocation = Start-Process @SplatArgs
			# Access .Handle to cache the process handle so WaitForExit()/ExitCode work reliably
			$null = $Invocation.Handle
			$Invocation.WaitForExit()
		}
		catch [System.Exception] {
			# Log to the CMTrace log file -- Write-Warning alone is not captured in a task sequence,
			# so a failure to even launch the executable would otherwise leave no trace in the log.
			Write-CMLogEntry -Value " - Failed to invoke executable '$($FilePath)'. Error message: $($_.Exception.Message)" -Severity 3
			return -1
		}
		
		return $Invocation.ExitCode
	}
	
	function Invoke-CMDownloadContent {
		param(
			[parameter(Mandatory = $true, ParameterSetName = "NoPath", HelpMessage = "Specify a PackageID that will be downloaded.")]
			[Parameter(ParameterSetName = "CustomPath")]
			[ValidateNotNullOrEmpty()]
			[ValidatePattern("^[A-Z0-9]{3}[A-F0-9]{5}$")]
			[string]$PackageID,
			
			[parameter(Mandatory = $true, ParameterSetName = "NoPath", HelpMessage = "Specify the download location type.")]
			[Parameter(ParameterSetName = "CustomPath")]
			[ValidateNotNullOrEmpty()]
			[ValidateSet("Custom", "TSCache", "CCMCache")]
			[string]$DestinationLocationType,
			
			[parameter(Mandatory = $true, ParameterSetName = "NoPath", HelpMessage = "Save the download location to the specified variable name.")]
			[Parameter(ParameterSetName = "CustomPath")]
			[ValidateNotNullOrEmpty()]
			[string]$DestinationVariableName,
			
			[parameter(Mandatory = $true, ParameterSetName = "CustomPath", HelpMessage = "When location type is specified as Custom, specify the custom path.")]
			[ValidateNotNullOrEmpty()]
			[string]$CustomLocationPath
		)
		# Set OSDDownloadDownloadPackages
		Write-CMLogEntry -Value " - Setting task sequence variable OSDDownloadDownloadPackages to: $($PackageID)" -Severity 1
		$TSEnvironment.Value("OSDDownloadDownloadPackages") = "$($PackageID)"
		
		# Set OSDDownloadDestinationLocationType
		Write-CMLogEntry -Value " - Setting task sequence variable OSDDownloadDestinationLocationType to: $($DestinationLocationType)" -Severity 1
		$TSEnvironment.Value("OSDDownloadDestinationLocationType") = "$($DestinationLocationType)"
		
		# Set OSDDownloadDestinationVariable
		Write-CMLogEntry -Value " - Setting task sequence variable OSDDownloadDestinationVariable to: $($DestinationVariableName)" -Severity 1
		$TSEnvironment.Value("OSDDownloadDestinationVariable") = "$($DestinationVariableName)"
		
		# Set OSDDownloadDestinationPath
		if ($DestinationLocationType -like "Custom") {
			Write-CMLogEntry -Value " - Setting task sequence variable OSDDownloadDestinationPath to: $($CustomLocationPath)" -Severity 1
			$TSEnvironment.Value("OSDDownloadDestinationPath") = "$($CustomLocationPath)"
		}
		
		# Set SMSTSDownloadRetryCount to 1000 to overcome potential BranchCache issue that will cause 'SendWinHttpRequest failed. 80072efe'
		$TSEnvironment.Value("SMSTSDownloadRetryCount") = 1000
		
		# Invoke download of package content
		try {
			if ($TSEnvironment.Value("_SMSTSInWinPE") -eq $false) {
				Write-CMLogEntry -Value " - Starting package content download process (FullOS), this might take some time" -Severity 1
				$ReturnCode = Invoke-Executable -FilePath (Join-Path -Path $env:windir -ChildPath "CCM\OSDDownloadContent.exe")
			}
			else {
				Write-CMLogEntry -Value " - Starting package content download process (WinPE), this might take some time" -Severity 1
				$ReturnCode = Invoke-Executable -FilePath "OSDDownloadContent.exe"
			}
			
			# Reset SMSTSDownloadRetryCount to 5 after attempted download
			$TSEnvironment.Value("SMSTSDownloadRetryCount") = 5
			
			# Match on return code
			if ($ReturnCode -eq 0) {
				Write-CMLogEntry -Value " - Successfully downloaded package content with PackageID: $($PackageID)" -Severity 1
			}
			elseif ($Script:AllowNoDriverPackageEnabled) {
				# The caller sees the return code and treats the package as missing
				Write-CMLogEntry -Value " - Failed to download package content with PackageID '$($PackageID)'. Return code was: $($ReturnCode)" -Severity 2
			}
			else {
				Write-CMLogEntry -Value " - Failed to download package content with PackageID '$($PackageID)'. Return code was: $($ReturnCode)" -Severity 3
				
				# Throw terminating error				
				$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
			}
		}
		catch [System.Exception] {
			Write-CMLogEntry -Value " - An error occurred while attempting to download package content. Error message: $($_.Exception.Message)" -Severity 3
			
			# Throw terminating error			
			$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
		}
		
		return $ReturnCode
	}
	
	function Invoke-CMResetDownloadContentVariables {
		# Set OSDDownloadDownloadPackages
		Write-CMLogEntry -Value " - Setting task sequence variable OSDDownloadDownloadPackages to a blank value" -Severity 1
		$TSEnvironment.Value("OSDDownloadDownloadPackages") = [System.String]::Empty
		
		# Set OSDDownloadDestinationLocationType
		Write-CMLogEntry -Value " - Setting task sequence variable OSDDownloadDestinationLocationType to a blank value" -Severity 1
		$TSEnvironment.Value("OSDDownloadDestinationLocationType") = [System.String]::Empty
		
		# Set OSDDownloadDestinationVariable
		Write-CMLogEntry -Value " - Setting task sequence variable OSDDownloadDestinationVariable to a blank value" -Severity 1
		$TSEnvironment.Value("OSDDownloadDestinationVariable") = [System.String]::Empty
		
		# Set OSDDownloadDestinationPath
		Write-CMLogEntry -Value " - Setting task sequence variable OSDDownloadDestinationPath to a blank value" -Severity 1
		$TSEnvironment.Value("OSDDownloadDestinationPath") = [System.String]::Empty
	}

	function Set-TSVariableList {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the task sequence variable names and the values to set them to.")]
			[ValidateNotNull()]
			[System.Collections.Specialized.OrderedDictionary]$Variables
		)
		foreach ($Name in $Variables.Keys) {
			Write-CMLogEntry -Value " - Setting task sequence variable $($Name) to: $($Variables[$Name])" -Severity 1
			$TSEnvironment.Value($Name) = [string]$Variables[$Name]
		}
	}

	function Test-TSProgressUIVisible {
		# Microsoft's rule for when a custom action shows progress: in WinPE, back in the full operating system after
		# setup, from boot media, in stand-alone mode, or when the deployment shows the progress window. Showing a
		# message otherwise could open the window on a deployment set to hide it
		if ([string]$TSEnvironment.Value("TSDisableProgressUI") -eq "True") {
			return $false
		}
		foreach ($VariableName in @("_SMSTSInWinPE", "_SMSTSReturnToGINA", "_SMSTSStandAloneMode", "_SMSTSShowProgressUI")) {
			if ([string]$TSEnvironment.Value($VariableName) -eq "True") {
				return $true
			}
		}
		return ([string]$TSEnvironment.Value("_SMSTSLaunchMode") -in @("CD", "DVD", "USB"))
	}

	function Show-TSProgressMessage {
		param(
			[parameter(Mandatory = $false, HelpMessage = "Specify the text for the second line of the task sequence progress window. Nothing is shown when it is blank.")]
			[AllowNull()]
			[AllowEmptyString()]
			[string]$Message,

			[parameter(Mandatory = $true, HelpMessage = "Specify how far through the step the run is, out of MaxStep.")]
			[uint32]$Step,

			[parameter(Mandatory = $true, HelpMessage = "Specify the number of parts the step is split into.")]
			[uint32]$MaxStep
		)
		if ([string]::IsNullOrEmpty($Message)) {
			return
		}

		# Best effort (ModernDriverManagement issue #347): the message only helps whoever is watching the deployment,
		# so failing to show it is logged as information and never stops the run. The progress window cannot be
		# reached in the full operating system when nobody is logged on, for example
		try {
			if (-not (Test-TSProgressUIVisible)) {
				Write-CMLogEntry -Value " - Progress window is hidden for this run, so this message is not shown: $($Message)" -Severity 1
				return
			}
			if ($null -eq $Script:TSProgressUI) {
				$Script:TSProgressUI = New-Object -ComObject "Microsoft.SMS.TsProgressUI" -ErrorAction Stop
			}

			# The task sequence step number and step count keep the window's overall progress bar where it was
			[uint32]$CurrentStep = 0
			[uint32]$StepCount = 0
			[uint32]::TryParse([string]$TSEnvironment.Value("_SMSTSNextInstructionPointer"), [ref]$CurrentStep) | Out-Null
			[uint32]::TryParse([string]$TSEnvironment.Value("_SMSTSInstructionTableSize"), [ref]$StepCount) | Out-Null

			$Script:TSProgressUI.ShowActionProgress([string]$TSEnvironment.Value("_SMSTSOrgName"), [string]$TSEnvironment.Value("_SMSTSPackageName"), [string]$TSEnvironment.Value("_SMSTSCustomProgressDialogMessage"), [string]$TSEnvironment.Value("_SMSTSCurrentActionName"), $CurrentStep, $StepCount, $Message, $Step, $MaxStep)
			Write-CMLogEntry -Value " - Progress window message: $($Message)" -Severity 1
		}
		catch [System.Exception] {
			Write-CMLogEntry -Value " - Unable to show the progress window message '$($Message)', continuing without it. Error message: $($_.Exception.Message)" -Severity 1
		}
	}

	function Get-DriverPackageProgressMessage {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the phase the message is for.")]
			[ValidateSet("Download", "Install")]
			[string]$Phase,

			[parameter(Mandatory = $false, HelpMessage = "Specify the computer details object from Get-ComputerData function.")]
			[AllowNull()]
			[PSCustomObject]$ComputerData,

			[parameter(Mandatory = $false, HelpMessage = "Specify the selected driver package object. Nothing is returned when there is none.")]
			[AllowNull()]
			[PSCustomObject]$DriverPackage
		)
		if (($null -eq $ComputerData) -or ($null -eq $DriverPackage)) {
			return
		}

		# An OSUpgrade run stages the drivers for setup.exe. PreCache only downloads, and an XML OSUpdate run has no
		# install phase, so neither gets an install message
		$Action = "Downloading"
		if ($Phase -like "Install") {
			switch ($Script:DeploymentMode) {
				"OSUpgrade" { $Action = "Staging" }
				{ $_ -in @("BareMetal", "DriverUpdate") } { $Action = "Installing" }
				default { return }
			}
		}

		# Reads 'Installing Dell Latitude 7440 Windows 11 24H2 x64 driver pack (A05)' (ModernDriverManagement issue #347).
		# The make and model are what the device reported. The operating system is the selected package's, which is an
		# earlier version than TargetOSVersion when -OSVersionFallback selected it
		$Manufacturer = ([string]$ComputerData.Manufacturer).Trim()
		$DeviceName = ([string]$ComputerData.Model).Trim()
		if ((-not [string]::IsNullOrEmpty($Manufacturer)) -and ($DeviceName -ne $Manufacturer) -and (-not $DeviceName.StartsWith("$($Manufacturer) ", [System.StringComparison]::OrdinalIgnoreCase))) {
			# HP models already start with the make ('HP EliteBook 840 G9'), Dell and Lenovo models do not
			$DeviceName = "$($Manufacturer) $($DeviceName)".Trim()
		}
		$PackageKind = "driver pack"
		if ([string]$DriverPackage.PackageName -match "Driver Fallback Package") {
			$PackageKind = "fallback driver pack"
		}
		$MessageParts = @($Action, $DeviceName, $DriverPackage.OSName, $DriverPackage.OSVersion, $DriverPackage.Architecture, $PackageKind) | Where-Object { -not [string]::IsNullOrEmpty($_) }
		$Message = $MessageParts -join " "
		if (-not [string]::IsNullOrEmpty($DriverPackage.PackageVersion)) {
			$Message = "$($Message) ($($DriverPackage.PackageVersion))"
		}
		return $Message
	}

	function New-TerminatingErrorRecord {
		param(
			[parameter(Mandatory = $false, HelpMessage = "Specify the exception message details.")]
			[ValidateNotNullOrEmpty()]
			[string]$Message = "InnerTerminatingFailure",
			
			[parameter(Mandatory = $false, HelpMessage = "Specify the violation exception causing the error.")]
			[ValidateNotNullOrEmpty()]
			[string]$Exception = "System.Management.Automation.RuntimeException",
			
			[parameter(Mandatory = $false, HelpMessage = "Specify the error category of the exception causing the error.")]
			[ValidateNotNullOrEmpty()]
			[System.Management.Automation.ErrorCategory]$ErrorCategory = [System.Management.Automation.ErrorCategory]::NotImplemented,
			
			[parameter(Mandatory = $false, HelpMessage = "Specify the target object causing the error.")]
			[ValidateNotNullOrEmpty()]
			[string]$TargetObject = ([string]::Empty)
		)
		# Construct new error record to be returned from function based on parameter inputs
		$SystemException = New-Object -TypeName $Exception -ArgumentList $Message
		$ErrorRecord = New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList @($SystemException, $ErrorID, $ErrorCategory, $TargetObject)
		
		# Handle return value
		return $ErrorRecord
	}

	function ConvertTo-PackageSourceDate {
		<#
		.SYNOPSIS
			Normalise a package SourceDate value into a sortable [datetime].

		.DESCRIPTION
			Driver package selection sorts on the DateCreated property (populated from SourceDate) to
			pick the most recently created package. From the AdminService the value arrives as an ISO
			8601 string or a DateTime, but from the XML package logic file it is always a string -- so
			an unconverted Sort-Object compares text rather than time. With a culture formatted stamp
			such as '03/09/2026 12:00:00' that ordering is simply wrong ('12/01/2026' sorts above
			'03/09/2026'), and an older driver package can win the selection. Handles ISO 8601, WMI
			DMTF datetime, culture formatted strings and DateTime input, and returns
			[datetime]::MinValue for missing or unparsable values so those packages sort last (oldest)
			instead of winning by accident.
		#>
		param (
			[parameter(Mandatory = $false, HelpMessage = "The SourceDate value to normalise.")]
			$Value
		)
		if ($null -eq $Value) { return [datetime]::MinValue }
		if ($Value -is [datetime]) { return $Value }

		$DateString = ([string]$Value).Trim()
		if ([string]::IsNullOrEmpty($DateString)) { return [datetime]::MinValue }

		# WMI DMTF datetime, e.g. 20260801120000.000000+000
		if ($DateString -match '^\d{14}\.') {
			try { return [System.Management.ManagementDateTimeConverter]::ToDateTime($DateString) } catch { }
		}

		# Current culture first: logic files written by earlier versions of the Driver Automation Tool
		# carry a culture formatted stamp, and only the local culture reads day/month order correctly.
		# ISO 8601 (written by current versions) parses identically under either culture, so the
		# invariant fallback only ever catches formats the local culture cannot read.
		$ParsedDate = [datetime]::MinValue
		if ([datetime]::TryParse($DateString, [System.Globalization.CultureInfo]::CurrentCulture, [System.Globalization.DateTimeStyles]::None, [ref]$ParsedDate)) { return $ParsedDate }
		if ([datetime]::TryParse($DateString, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$ParsedDate)) { return $ParsedDate }

		return [datetime]::MinValue
	}

	function Get-DeploymentType {
		[CmdletBinding()]
		param ()

		switch ($Script:PSCmdlet.ParameterSetName) {
			"XMLPackage" {
				# Set required variables for XMLPackage parameter set
				$Script:DeploymentMode = $Script:XMLDeploymentType
				$Script:PackageSource = "XML Package Logic file"
				
				# Define the path for the pre-downloaded XML Package Logic file called DriverPackages.xml
				$script:XMLPackageLogicFile = (Join-Path -Path $TSEnvironment.Value("MDMXMLPackage01") -ChildPath "DriverPackages.xml")
				if (-not (Test-Path -Path $XMLPackageLogicFile)) {
					Write-CMLogEntry -Value " - Failed to locate required 'DriverPackages.xml' logic file for XMLPackage deployment type, ensure it has been pre-downloaded in a Download Package Content step before running this script" -Severity 3
					
					# Throw terminating error					$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
				}
			}
			default {
				$Script:DeploymentMode = $Script:PSCmdlet.ParameterSetName
				$Script:PackageSource = "AdminService"
			}
		}
	}

	function Test-OSVersionFallbackTarget {
		[CmdletBinding()]
		param ()

		# OSVersionFallback looks for packages built for an earlier Windows version than the target, so it needs
		# one. Every deployment type takes it from -TargetOSVersion except DriverUpdate, which reads the running
		# operating system. The parameter is mandatory in the AdminService parameter sets but optional with
		# XMLPackage, and with no target the version comparison would throw (DriverAutomationTool issue #998)
		if ($OSVersionFallback.IsPresent -and ($Script:PSCmdlet.ParameterSetName -like "XMLPackage") -and ($Script:DeploymentMode -notlike "DriverUpdate") -and ([string]::IsNullOrEmpty($TargetOSVersion))) {
			Write-CMLogEntry -Value " - OSVersionFallback needs a target operating system version to fall back from, and none was given. Add -TargetOSVersion to the command line, or use -XMLDeploymentType DriverUpdate, which reads the version from the running operating system" -Severity 3

			# Throw terminating error
			$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
		}
	}

	function Get-PackageSiteCode {
		[CmdletBinding()]
		param ()

		# Packages are global data in a hierarchy (CAS with multiple primary sites), so the AdminService on
		# any site returns the packages created at every site. When a site code is set, only packages created
		# at that site are considered, so a device cannot select a package from another primary site whose
		# content is not on the distribution points it can reach.
		$Script:PackageSiteCode = [string]::Empty
		$Script:PackageSiteCodeFilter = [string]::Empty
		$SiteCodeSource = "parameter input"
		if (-not ([string]::IsNullOrWhiteSpace($SiteCode))) {
			$Script:PackageSiteCode = $SiteCode
		}
		elseif ($Script:PSCmdLet.ParameterSetName -notlike "Debug") {
			$Script:PackageSiteCode = $TSEnvironment.Value("MDMSiteCode")
			$SiteCodeSource = "TS environment variable 'MDMSiteCode'"
		}

		if ([string]::IsNullOrWhiteSpace($Script:PackageSiteCode)) {
			$Script:PackageSiteCode = [string]::Empty
			Write-CMLogEntry -Value " - No site code specified, packages created at any site will be considered" -Severity 1
		}
		else {
			$Script:PackageSiteCode = $Script:PackageSiteCode.Trim().ToUpper()
			if ($Script:PackageSiteCode -notmatch '^[A-Z0-9]{3}$') {
				Write-CMLogEntry -Value " - Site code '$($Script:PackageSiteCode)' from $($SiteCodeSource) is not valid. A ConfigMgr site code is three letters or digits, e.g. 'P01'" -Severity 3

				# Throw terminating error
				$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
			}

			# Appended to the AdminService OData filter; the value is validated above so it cannot alter the query
			$Script:PackageSiteCodeFilter = " and SourceSite eq '$($Script:PackageSiteCode)'"
			Write-CMLogEntry -Value " - Site code '$($Script:PackageSiteCode)' read from $($SiteCodeSource), only packages created at this site will be considered" -Severity 1
		}
	}

	function Get-AllowNoDriverPackage {
		[CmdletBinding()]
		param ()

		# Opt-in: a device with no driver package, or whose package cannot be downloaded, finishes without
		# drivers instead of failing the task sequence. A task sequence variable is always a string, so the
		# value is compared rather than tested directly: 'False' and '0' are both true in PowerShell.
		$Script:AllowNoDriverPackageEnabled = $AllowNoDriverPackage.IsPresent
		$AllowNoDriverPackageSource = "parameter input"
		if ((-not $Script:AllowNoDriverPackageEnabled) -and ($Script:PSCmdLet.ParameterSetName -notlike "Debug")) {
			$AllowNoDriverPackageSource = "TS environment variable 'MDMAllowNoDriverPackage'"
			$AllowNoDriverPackageValue = ([string]$TSEnvironment.Value("MDMAllowNoDriverPackage")).Trim()
			if ($AllowNoDriverPackageValue -in "True", "1") {
				$Script:AllowNoDriverPackageEnabled = $true
			}
			elseif ($AllowNoDriverPackageValue -notin "False", "0", "") {
				Write-CMLogEntry -Value " - Value '$($AllowNoDriverPackageValue)' from $($AllowNoDriverPackageSource) is not valid. Use 'True' or '1' to allow a run without a driver package, or 'False' or '0' to leave it off" -Severity 3

				# Throw terminating error
				$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
			}
		}

		if ($Script:AllowNoDriverPackageEnabled) {
			Write-CMLogEntry -Value " - AllowNoDriverPackage enabled from $($AllowNoDriverPackageSource), the run finishes without drivers if no driver package is available or it cannot be downloaded" -Severity 1

			# A later step can test this variable. It starts at False so a rerun does not inherit an earlier result
			if ($Script:PSCmdLet.ParameterSetName -notlike "Debug") {
				Write-CMLogEntry -Value " - Setting task sequence variable MDMDriverPackageSkipped to: False" -Severity 1
				$TSEnvironment.Value("MDMDriverPackageSkipped") = "False"
			}
		}
	}

	function ConvertTo-ObfuscatedUserName {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the user name string to be obfuscated for log output.")]
			[ValidateNotNullOrEmpty()]
			[string]$InputObject
		)
		# Convert input object to a character array
		$UserNameArray = $InputObject.ToCharArray()
		
		# Loop through each character obfuscate every second item, with exceptions of the @ character if present
		for ($i = 0; $i -lt $UserNameArray.Count; $i++) {
			if ($UserNameArray[$i] -notmatch "@") {
				if ($i % 2) {
					$UserNameArray[$i] = "*"
				}
			}
		}
		
		# Join character array and return value
		return -join @($UserNameArray)
	}
	
	function Test-AdminServiceData {
		[CmdletBinding()]
		param ()

		# Validate correct value have been either set as a TS environment variable or passed as parameter input for service account user name used to authenticate against the AdminService
		if ([string]::IsNullOrEmpty($Script:UserName)) {
			switch ($Script:PSCmdLet.ParameterSetName) {
				"Debug" {
					Write-CMLogEntry -Value " - Required service account user name could not be determined from parameter input" -Severity 3
					
					# Throw terminating error					
					$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
				}
				default {
					# Attempt to read TSEnvironment variable MDMUserName
					$Script:UserName = $TSEnvironment.Value("MDMUserName")
					if (-not ([string]::IsNullOrEmpty($Script:UserName))) {
						# Obfuscate user name
						$ObfuscatedUserName = ConvertTo-ObfuscatedUserName -InputObject $Script:UserName
						
						Write-CMLogEntry -Value " - Successfully read service account user name from TS environment variable 'MDMUserName': $($ObfuscatedUserName)" -Severity 1
					}
					else {
						Write-CMLogEntry -Value " - Required service account user name could not be determined from TS environment variable" -Severity 3
						
						# Throw terminating error						
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
				}
			}
		}
		else {
			# Obfuscate user name
			$ObfuscatedUserName = ConvertTo-ObfuscatedUserName -InputObject $Script:UserName
			
			Write-CMLogEntry -Value " - Successfully read service account user name from parameter input: $($ObfuscatedUserName)" -Severity 1
		}
		
		# Validate correct value have been either set as a TS environment variable or passed as parameter input for service account password used to authenticate against the AdminService
		if ([string]::IsNullOrEmpty($Script:Password)) {
			switch ($Script:PSCmdLet.ParameterSetName) {
				"Debug" {
					Write-CMLogEntry -Value " - Required service account password could not be determined from parameter input" -Severity 3
				}
				default {
					# Attempt to read TSEnvironment variable MDMPassword
					$Script:Password = $TSEnvironment.Value("MDMPassword")
					if (-not([string]::IsNullOrEmpty($Script:Password))) {
						Write-CMLogEntry -Value " - Successfully read service account password from TS environment variable 'MDMPassword': ********" -Severity 1
					}
					else {
						Write-CMLogEntry -Value " - Required service account password could not be determined from TS environment variable" -Severity 3
						
						# Throw terminating error						
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
				}
			}
		}
		else {
			Write-CMLogEntry -Value " - Successfully read service account password from parameter input: ********" -Severity 1
		}
		
		# Resolve the optional AdminService certificate thumbprint. It is only needed when the
		# AdminService certificate does not chain to a root this machine trusts, and it is what lets
		# a self-signed binding be accepted without also trusting every other certificate presented.
		if ((-not ([string]::IsNullOrWhiteSpace($CertificateThumbprint))) -or ($Script:PSCmdLet.ParameterSetName -like "Debug")) {
			$Script:CertificateThumbprint = $CertificateThumbprint
		}
		else {
			$Script:CertificateThumbprint = $TSEnvironment.Value("MDMCertificateThumbprint")
		}
		if (-not ([string]::IsNullOrWhiteSpace($Script:CertificateThumbprint))) {
			Write-CMLogEntry -Value " - An AdminService certificate thumbprint is configured and will be used if the endpoint certificate does not validate normally" -Severity 1
		}
		
		# Validate that if determined AdminService endpoint type is external, that additional required TS environment variables are available
		if ($Script:AdminServiceEndpointType -like "External") {
			if ($Script:PSCmdLet.ParameterSetName -notlike "Debug") {
				# Attempt to read TSEnvironment variable MDMExternalEndpoint
				$Script:ExternalEndpoint = $TSEnvironment.Value("MDMExternalEndpoint")
				if (-not([string]::IsNullOrEmpty($Script:ExternalEndpoint))) {
					Write-CMLogEntry -Value " - Successfully read external endpoint address for AdminService through CMG from TS environment variable 'MDMExternalEndpoint': $($Script:ExternalEndpoint)" -Severity 1
				}
				else {
					Write-CMLogEntry -Value " - Required external endpoint address for AdminService through CMG could not be determined from TS environment variable" -Severity 3
					
					# Throw terminating error					
					$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
				}
				
				# Attempt to read TSEnvironment variable MDMClientID
				$Script:ClientID = $TSEnvironment.Value("MDMClientID")
				if (-not([string]::IsNullOrEmpty($Script:ClientID))) {
					Write-CMLogEntry -Value " - Successfully read client identification for AdminService through CMG from TS environment variable 'MDMClientID': $($Script:ClientID)" -Severity 1
				}
				else {
					Write-CMLogEntry -Value " - Required client identification for AdminService through CMG could not be determined from TS environment variable" -Severity 3
					
					# Throw terminating error					
					$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
				}
				
				# Attempt to read TSEnvironment variable MDMTenantName
				$Script:TenantName = $TSEnvironment.Value("MDMTenantName")
				if (-not([string]::IsNullOrEmpty($Script:TenantName))) {
					Write-CMLogEntry -Value " - Successfully read client identification for AdminService through CMG from TS environment variable 'MDMTenantName': $($Script:TenantName)" -Severity 1
				}
				else {
					Write-CMLogEntry -Value " - Required client identification for AdminService through CMG could not be determined from TS environment variable" -Severity 3
					
					# Throw terminating error					
					$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
				}
				
				# Attempt to read TSEnvironment variable MDMApplicationIDURI
				$Script:ApplicationIDURI = $TSEnvironment.Value("MDMApplicationIDURI")
				if (-not([string]::IsNullOrEmpty($Script:ApplicationIDURI))) {
					Write-CMLogEntry -Value " - Successfully read Application ID URI from TS environment variable 'MDMApplicationIDURI': $($Script:ApplicationIDURI)" -Severity 1
				}
				else {
					Write-CMLogEntry -Value " - Using standard Application ID URI value: https://ConfigMgrService" -Severity 2
					$Script:ApplicationIDURI = "https://ConfigMgrService"
				}
			}
		}
	}
	
	function Get-AdminServiceEndpointType {
		[CmdletBinding()]
		param ()

		switch ($Script:DeploymentMode) {
			"BareMetal" {
				$SMSInWinPE = $TSEnvironment.Value("_SMSTSInWinPE")
				if ($SMSInWinPE -eq $true) {
					Write-CMLogEntry -Value " - Detected that script was running within a task sequence in WinPE phase, automatically configuring AdminService endpoint type" -Severity 1
					$Script:AdminServiceEndpointType = "Internal"
				}
				else {
					Write-CMLogEntry -Value " - Detected that script was not running in WinPE of a bare metal deployment type, this is not a supported scenario" -Severity 3
					
					# Throw terminating error					
					$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
				}
			}
			"Debug" {
				$Script:AdminServiceEndpointType = "Internal"
			}
			default {
				Write-CMLogEntry -Value " - Attempting to determine AdminService endpoint type based on current active Management Point candidates and from ClientInfo class" -Severity 1
				
				# Determine active MP candidates and if 
				$ActiveMPCandidates = Get-WmiObject -Namespace "root\ccm\LocationServices" -Class "SMS_ActiveMPCandidate"
				$ActiveMPInternalCandidatesCount = ($ActiveMPCandidates | Where-Object {
						$PSItem.Type -like "Assigned"
					} | Measure-Object).Count
				$ActiveMPExternalCandidatesCount = ($ActiveMPCandidates | Where-Object {
						$PSItem.Type -like "Internet"
					} | Measure-Object).Count
				
				# Determine if ConfigMgr client has detected if the computer is currently on internet or intranet
				$CMClientInfo = Get-WmiObject -Namespace "root\ccm" -Class "ClientInfo"
				switch ($CMClientInfo.InInternet) {
					$true {
						if ($ActiveMPExternalCandidatesCount -ge 1) {
							$Script:AdminServiceEndpointType = "External"
						}
						else {
							Write-CMLogEntry -Value " - Detected as an Internet client but unable to determine External AdminService endpoint, bailing out" -Severity 3
							
							# Throw terminating error							
							$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
						}
					}
					$false {
						if ($ActiveMPInternalCandidatesCount -ge 1) {
							$Script:AdminServiceEndpointType = "Internal"
						}
						else {
							Write-CMLogEntry -Value " - Detected as an Intranet client but unable to determine Internal AdminService endpoint, bailing out" -Severity 3
							
							# Throw terminating error							
							$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
						}
					}
				}
			}
		}
		Write-CMLogEntry -Value " - Determined AdminService endpoint type as: $($AdminServiceEndpointType)" -Severity 1
	}
	
	function Set-AdminServiceEndpointURL {
		switch ($Script:AdminServiceEndpointType) {
			"Internal" {
				$Script:AdminServiceURL = "https://{0}/AdminService/wmi" -f $Endpoint
			}
			"External" {
				$Script:AdminServiceURL = "{0}/wmi" -f $ExternalEndpoint
			}
		}
		Write-CMLogEntry -Value " - Setting 'AdminServiceURL' variable to: $($Script:AdminServiceURL)" -Severity 1
	}
	
	function Read-AuthErrorDetail {
		<#
		.SYNOPSIS
			Return the reason Microsoft Entra ID rejected a token request.

		.DESCRIPTION
			Entra returns the reason as JSON in the response body, while the exception message alone
			is only the HTTP status, e.g. "The remote server returned an error: (400) Bad Request".
			The body carries an AADSTS code that names the actual cause, which is the difference
			between a diagnosable task sequence failure and a dead end:

			  AADSTS50126    the user name or password is wrong
			  AADSTS50076    the account requires multi-factor authentication
			  AADSTS50079    the account must enrol for multi-factor authentication
			  AADSTS53003    access blocked by a Conditional Access policy
			  AADSTS65001    the client app has no consent for the requested resource
			  AADSTS7000218  the client app is not enabled for public client flows

			Falls back to the exception message when the body cannot be read.
		#>
		param (
			[parameter(Mandatory = $true, HelpMessage = "Specify the error record captured from the token request.")]
			[ValidateNotNullOrEmpty()]
			$ErrorRecord
		)
		try {
			$ResponseStream = $ErrorRecord.Exception.Response.GetResponseStream()
			$ResponseStream.Position = 0
			$StreamReader = New-Object -TypeName System.IO.StreamReader -ArgumentList $ResponseStream
			$ErrorDetail = $StreamReader.ReadToEnd() | ConvertFrom-Json

			# error_description is multi-line; the first line carries the AADSTS code and the reason
			$Description = ($ErrorDetail.error_description -split "`r?`n")[0]

			# Handle return value
			return "$($ErrorDetail.error): $($Description)"
		}
		catch [System.Exception] {
			# Handle return value
			return $ErrorRecord.Exception.Message
		}
	}

	function Get-AuthToken {
		<#
		.SYNOPSIS
			Retrieve an access token for the AdminService from Microsoft Entra ID.

		.DESCRIPTION
			Requests the token directly from the Entra ID token endpoint. This previously ran through
			the PSIntuneAuth module, which loads ADAL out of the AzureAD module and installs both from
			the PSGallery on demand. The AzureAD module was retired in October 2025, so that path no
			longer works at all -- and installing modules inside WinPE required the NuGet provider, a
			reachable PSGallery and a writable module path, three failure modes in the most fragile
			part of a deployment, to obtain what is a single HTTPS POST.

			The grant is unchanged: a delegated (user) token requested by the CMG native client app,
			for the CMG server app as the audience, using the v1.0 endpoint and a 'resource' value.
			That is precisely what the module was doing underneath, so no app registration or task
			sequence variable has to change.
		#>
		[CmdletBinding()]
		param ()

		# Reuse a cached token while more than five minutes of its lifetime remain. A driver package
		# phase on a slow link can outlive a token, and nothing here refreshed one previously.
		if (($null -ne $Script:AuthTokenExpiry) -and ((Get-Date) -lt $Script:AuthTokenExpiry.AddMinutes(-5))) {
			Write-CMLogEntry -Value " - Reusing cached authentication token, valid until $($Script:AuthTokenExpiry.ToString("u"))" -Severity 1
			return
		}

		$TokenEndpointUri = "https://login.microsoftonline.com/$($TenantName)/oauth2/token"
		$TokenRequestBody = @{
			grant_type = "password"
			client_id  = $ClientID
			resource   = $ApplicationIDURI
			username   = $Credential.UserName
			password   = $Credential.GetNetworkCredential().Password
		}

		try {
			# Retrieve authentication token
			Write-CMLogEntry -Value " - Attempting to retrieve authentication token using native client with ID: $($ClientID)" -Severity 1
			Write-CMLogEntry -Value " - Requesting token for resource: $($ApplicationIDURI)" -Severity 1
			$TokenResponse = Invoke-RestMethod -Method Post -Uri $TokenEndpointUri -Body $TokenRequestBody -ContentType "application/x-www-form-urlencoded" -UseBasicParsing -ErrorAction Stop

			# Headers only -- every value in this table is sent as an HTTP header on each AdminService
			# call, so the token expiry is held separately rather than added here
			$Script:AuthToken = @{
				"Content-Type"  = "application/json"
				"Authorization" = "Bearer $($TokenResponse.access_token)"
			}
			$Script:AuthTokenExpiry = (Get-Date).AddSeconds([int]$TokenResponse.expires_in)
			Write-CMLogEntry -Value " - Successfully retrieved authentication token, valid until $($Script:AuthTokenExpiry.ToString("u"))" -Severity 1
		}
		catch [System.Exception] {
			Write-CMLogEntry -Value " - Failed to retrieve authentication token. Error message: $(Read-AuthErrorDetail -ErrorRecord $PSItem)" -Severity 3

			# Throw terminating error
			$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
		}
	}
	
	function Get-AuthDomainName {
		<#
		.SYNOPSIS
			Determine the Active Directory DNS domain name used to qualify a non-UPN service account.

		.DESCRIPTION
			Returns an empty string when no domain name can be determined, in which case the configured
			user name is used exactly as supplied. Sources are attempted in order of how explicitly they
			state the AD DNS domain, so a value the operator has configured always wins over one that is
			inferred from a host name.
		#>
		# 1. Task sequence domain join variables -- these are the AD DNS domain by definition
		if ($null -ne $Script:TSEnvironment) {
			foreach ($VariableName in @("OSDDOMAINNAME", "OSDJoinDomainName")) {
				try {
					$VariableValue = $Script:TSEnvironment.Value($VariableName)
				}
				catch [System.Exception] {
					$VariableValue = [string]::Empty
				}
				if ((-not [string]::IsNullOrWhiteSpace($VariableValue)) -and ($VariableValue -match "\.")) {
					return $VariableValue.Trim()
				}
			}
		}

		# 2. Domain membership of the running device -- available in full OS deployment types, but not
		#    in WinPE where the computer is always reported as a workgroup member
		try {
			$ComputerSystem = Get-WmiObject -Class Win32_ComputerSystem -ErrorAction Stop
			if (($ComputerSystem.PartOfDomain -eq $true) -and ($ComputerSystem.Domain -match "\.")) {
				return $ComputerSystem.Domain
			}
		}
		catch [System.Exception] {
			# Fall through to the host name based sources below
		}

		# 3. DNS suffix of the site server hosting the AdminService and of the management point, e.g.
		#    'CM01.corp.contoso.com' yields 'corp.contoso.com'. Available in WinPE, where neither of
		#    the sources above is, and correct wherever the site server shares the account's domain.
		$HostNameSources = New-Object -TypeName System.Collections.ArrayList
		foreach ($EndpointValue in @($Script:Endpoint, $Script:ExternalEndpoint)) {
			if (-not [string]::IsNullOrWhiteSpace($EndpointValue)) {
				$null = $HostNameSources.Add($EndpointValue)
			}
		}
		if ($null -ne $Script:TSEnvironment) {
			try {
				$ManagementPoint = $Script:TSEnvironment.Value("_SMSTSMP")
			}
			catch [System.Exception] {
				$ManagementPoint = [string]::Empty
			}
			if (-not [string]::IsNullOrWhiteSpace($ManagementPoint)) {
				$null = $HostNameSources.Add($ManagementPoint)
			}
		}
		foreach ($HostNameSource in $HostNameSources) {
			$HostName = ((($HostNameSource -replace "^https?://", "") -split "/")[0] -split ":")[0]
			if ($HostName -match "^[^\.]+\.(?<Suffix>.+)$") {
				return $Matches.Suffix
			}
		}

		return [string]::Empty
	}

	function Get-AuthUserNameCandidate {
		<#
		.SYNOPSIS
			Build the ordered list of user name formats to attempt against the AdminService.

		.DESCRIPTION
			The configured value is always first, so an environment that authenticates today is never
			altered. It is followed by the UPN form (user@domain.com) and then the down-level logon
			form (DOMAIN\user), both built from the detected AD DNS domain. Duplicates are removed, so
			a value already in UPN form simply yields fewer candidates.
		#>
		param (
			[parameter(Mandatory = $true, HelpMessage = "Specify the configured service account user name.")]
			[ValidateNotNullOrEmpty()]
			[string]$UserName
		)
		$Candidates = New-Object -TypeName System.Collections.ArrayList
		$null = $Candidates.Add($UserName)

		# Split the configured value into its account name and whatever domain qualifier it carries
		$DomainName = Get-AuthDomainName
		if ($UserName -match "^(?<Domain>[^\\]+)\\(?<Account>.+)$") {
			$AccountName = $Matches.Account
			$NetBIOSName = $Matches.Domain
		}
		elseif ($UserName -match "^(?<Account>[^@]+)@(?<Suffix>.+)$") {
			$AccountName = $Matches.Account
			$NetBIOSName = ($Matches.Suffix -split "\.")[0]
			if ([string]::IsNullOrWhiteSpace($DomainName)) {
				$DomainName = $Matches.Suffix
			}
		}
		else {
			$AccountName = $UserName
			$NetBIOSName = [string]::Empty
		}

		# UPN form -- the format required from ConfigMgr 2603 onwards
		if (-not [string]::IsNullOrWhiteSpace($DomainName)) {
			$UserPrincipalName = "$($AccountName)@$($DomainName)"
			if ($Candidates -notcontains $UserPrincipalName) {
				$null = $Candidates.Add($UserPrincipalName)
			}
			if ([string]::IsNullOrWhiteSpace($NetBIOSName)) {
				$NetBIOSName = ($DomainName -split "\.")[0]
			}
		}

		# Down-level logon form, for sites that still accept it
		if (-not [string]::IsNullOrWhiteSpace($NetBIOSName)) {
			$DownLevelName = "$($NetBIOSName)\$($AccountName)"
			if ($Candidates -notcontains $DownLevelName) {
				$null = $Candidates.Add($DownLevelName)
			}
		}

		# Handle return value
		return $Candidates
	}

	function New-AuthCredential {
		param (
			[parameter(Mandatory = $true, HelpMessage = "Specify the user name to construct a credential object for.")]
			[ValidateNotNullOrEmpty()]
			[string]$UserName
		)
		$EncryptedPassword = ConvertTo-SecureString -String $Script:Password -AsPlainText -Force

		# Handle return value
		return (New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList @($UserName, $EncryptedPassword))
	}

	function Expand-ArchiveSafely {
		<#
		.SYNOPSIS
			Expands a .zip after verifying that no entry escapes the destination directory.

		.DESCRIPTION
			A zip entry may carry a traversing relative path ("..\..\Windows\System32\evil.dll").
			Windows PowerShell 5.1's Expand-Archive does not reject one, so an archive can write
			outside the folder it is expanded into, the flaw known as Zip Slip. This script runs as
			SYSTEM in WinPE and in the full OS, so such a write lands with full privilege.

			Every entry is resolved against the destination and the archive is rejected outright
			unless all of them stay underneath it. Validation completes before anything is written,
			so a rejected archive leaves no partial tree behind.
		#>
		param (
			[parameter(Mandatory = $true)]
			[ValidateNotNullOrEmpty()]
			[string]$Path,

			[parameter(Mandatory = $true)]
			[ValidateNotNullOrEmpty()]
			[string]$DestinationPath
		)

		Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue

		$ArchivePath = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).Path
		if (-not (Test-Path -LiteralPath $DestinationPath)) {
			New-Item -Path $DestinationPath -ItemType Directory -Force | Out-Null
		}
		$ResolvedDestination = (Resolve-Path -LiteralPath $DestinationPath -ErrorAction Stop).Path
		$Separator = [System.IO.Path]::DirectorySeparatorChar
		$DestinationRoot = [System.IO.Path]::GetFullPath($ResolvedDestination.TrimEnd('\', '/') + $Separator)

		$Archive = [System.IO.Compression.ZipFile]::OpenRead($ArchivePath)
		try {
			foreach ($Entry in $Archive.Entries) {
				$Candidate = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($DestinationRoot, $Entry.FullName))
				if (-not $Candidate.StartsWith($DestinationRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
					throw "Archive entry '$($Entry.FullName)' resolves outside the destination directory and was rejected."
				}
			}

			foreach ($Entry in $Archive.Entries) {
				$Target = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($DestinationRoot, $Entry.FullName))
				if ([string]::IsNullOrEmpty($Entry.Name)) {
					if (-not (Test-Path -LiteralPath $Target)) {
						New-Item -Path $Target -ItemType Directory -Force | Out-Null
					}
					continue
				}
				$Parent = Split-Path -Parent $Target
				if ((-not [string]::IsNullOrEmpty($Parent)) -and (-not (Test-Path -LiteralPath $Parent))) {
					New-Item -Path $Parent -ItemType Directory -Force | Out-Null
				}
				[System.IO.Compression.ZipFileExtensions]::ExtractToFile($Entry, $Target, $true)
			}
		}
		finally {
			$Archive.Dispose()
		}
	}

	function Set-PinnedCertificateValidationCallback {
		<#
		.SYNOPSIS
			Pin AdminService TLS validation to one expected certificate thumbprint.

		.DESCRIPTION
			This replaces the previous behaviour, which installed a callback that returned true for
			every certificate presented by any host for the remainder of the process. Any machine that
			could answer for the endpoint address was therefore trusted, and the service account
			credential was sent to it, so that behaviour has been removed.

			Pinning is the only supported way to keep using a certificate that does not chain to a
			trusted root. The expected thumbprint comes from the MDMCertificateThumbprint task
			sequence variable or the CertificateThumbprint parameter. When neither supplies one this
			function changes nothing and returns false, so the caller fails with guidance instead of
			authenticating to an endpoint whose identity it could not verify.

			A certificate that already validates normally is unaffected -- the callback only rescues
			the one pinned certificate, and every other validation failure stays a failure.
		#>
		if ([string]::IsNullOrWhiteSpace($Script:CertificateThumbprint)) {
			return $false
		}
		if ($Script:CertificateValidationCallbackEnabled -eq $true) {
			return $true
		}

		# Thumbprints are routinely copied out of the certificate UI carrying spaces and a leading
		# invisible mark, so reduce the value to hex characters before checking its length
		$ExpectedThumbprint = ($Script:CertificateThumbprint -replace '[^0-9A-Fa-f]', '').ToUpper()
		if ($ExpectedThumbprint -notmatch '^[0-9A-F]{40}$') {
			Write-CMLogEntry -Value " - The configured AdminService certificate thumbprint is not a 40 character SHA1 thumbprint and will be ignored" -Severity 3
			return $false
		}

		$PinnedValidationType = @'
using System;
using System.Net;
using System.Net.Security;
using System.Security.Cryptography.X509Certificates;
public class DATPinnedCertificateValidation
{
    public static string ExpectedThumbprint = String.Empty;
    public static void Enable(string thumbprint)
    {
        ExpectedThumbprint = thumbprint;
        ServicePointManager.ServerCertificateValidationCallback =
            delegate(Object sender, X509Certificate certificate, X509Chain chain, SslPolicyErrors errors)
            {
                if (errors == SslPolicyErrors.None) { return true; }
                if (certificate == null) { return false; }
                if (String.IsNullOrEmpty(ExpectedThumbprint)) { return false; }
                return String.Equals(certificate.GetCertHashString(), ExpectedThumbprint, StringComparison.OrdinalIgnoreCase);
            };
    }
}
'@

		if (-not ("DATPinnedCertificateValidation" -as [type])) {
			Add-Type -TypeDefinition $PinnedValidationType
		}
		[DATPinnedCertificateValidation]::Enable($ExpectedThumbprint)
		$Script:CertificateValidationCallbackEnabled = $true
		Write-CMLogEntry -Value " - AdminService certificate validation is pinned to thumbprint: $($ExpectedThumbprint)" -Severity 1

		# Handle return value
		return $true
	}

	function Test-AuthenticationFailure {
		<#
		.SYNOPSIS
			Determine whether an AdminService request failed because the credentials were rejected.

		.DESCRIPTION
			Only a rejected authentication justifies retrying with a different user name format. The
			HTTP status code is used where the exception carries a response; the message is only
			inspected as a fallback, since its wording is localised.
		#>
		param (
			[parameter(Mandatory = $false, HelpMessage = "Specify the error record from the failed AdminService request.")]
			$ErrorRecord
		)
		if ($null -eq $ErrorRecord) {
			return $false
		}
		try {
			$Response = $ErrorRecord.Exception.Response
			if (($null -ne $Response) -and ($null -ne $Response.StatusCode)) {
				if ([int]$Response.StatusCode -eq 401) {
					return $true
				}

				# A response carrying any other status code is a definitive non-authentication failure
				return $false
			}
		}
		catch [System.Exception] {
			# Fall through to the message based check below
		}

		# Handle return value
		return ($ErrorRecord.Exception.Message -match "\(401\)|Unauthorized")
	}
	function Get-AuthCredential {
		# Construct PSCredential object for authentication
		$Script:Credential = New-AuthCredential -UserName $Script:UserName

		# Build the ordered list of user name formats to attempt against the AdminService. ConfigMgr
		# 2603 introduced security changes that reject a service account supplied as a bare user name,
		# a configuration that worked on earlier builds, so warn when the configured value is not a UPN
		# and prepare the domain qualified alternatives for Get-AdminServiceItem to fall back on.
		$Script:CredentialCandidates = Get-AuthUserNameCandidate -UserName $Script:UserName
		if ($Script:UserName -notmatch "@") {
			Write-CMLogEntry -Value " - WARNING: The service account user name is not in UPN format. ConfigMgr 2603 and later reject AdminService authentication that uses a bare user name, it is recommended that the service account is specified in the UPN format (user@domain.com)" -Severity 2
			if (($Script:CredentialCandidates | Measure-Object).Count -gt 1) {
				$AlternativeNames = ($Script:CredentialCandidates | Select-Object -Skip 1 | ForEach-Object { ConvertTo-ObfuscatedUserName -InputObject $PSItem }) -join ", "
				Write-CMLogEntry -Value " - Alternative user name formats will be attempted automatically if the configured value is rejected: $($AlternativeNames)" -Severity 2
			}
			else {
				Write-CMLogEntry -Value " - Unable to determine the Active Directory DNS domain name, no alternative user name formats can be attempted if the configured value is rejected" -Severity 2
			}
		}
	}
	
	function Get-AdminServiceItem {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the resource for the AdminService API call, e.g. '/SMS_Package'.")]
			[ValidateNotNullOrEmpty()]
			[string]$Resource
		)
		# Construct array object to hold return value
		$PackageArray = New-Object -TypeName System.Collections.ArrayList
		
		switch ($Script:AdminServiceEndpointType) {
			"External" {
				try {
					$AdminServiceUri = $AdminServiceURL + $Resource
					Write-CMLogEntry -Value " - Calling AdminService endpoint with URI: $($AdminServiceUri)" -Severity 1
					$AdminServiceResponse = Invoke-RestMethod -Method Get -Uri $AdminServiceUri -Headers $AuthToken -ErrorAction Stop
				}
				catch [System.Exception] {
					Write-CMLogEntry -Value " - Failed to retrieve available package items from AdminService endpoint. Error message: $($PSItem.Exception.Message)" -Severity 3
					
					# Throw terminating error					
					$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
				}
			}
			"Internal" {
				$AdminServiceUri = $AdminServiceURL + $Resource
				Write-CMLogEntry -Value " - Calling AdminService endpoint with URI: $($AdminServiceUri)" -Severity 1

				# Attempt each user name format in turn. The configured value is always first, so a
				# working environment is unaffected; the domain qualified alternatives are only used
				# after the AdminService rejects the credentials with 401 Unauthorized, which is what
				# ConfigMgr 2603 and later return for a service account supplied as a bare user name.
				$CandidateList = @($Script:CredentialCandidates)
				if ($CandidateList.Count -eq 0) {
					$CandidateList = @($Script:UserName)
				}
				$RequestSucceeded = $false
				$LastErrorRecord = $null

				for ($CandidateIndex = 0; $CandidateIndex -lt $CandidateList.Count; $CandidateIndex++) {
					$CandidateUserName = $CandidateList[$CandidateIndex]
					$CandidateCredential = New-AuthCredential -UserName $CandidateUserName
					$LastErrorRecord = $null
					if ($CandidateIndex -gt 0) {
						Write-CMLogEntry -Value " - Retrying AdminService endpoint connection using alternative user name format: $(ConvertTo-ObfuscatedUserName -InputObject $CandidateUserName)" -Severity 2
					}

					try {
						# Call AdminService endpoint to retrieve package data
						$AdminServiceResponse = Invoke-RestMethod -Method Get -Uri $AdminServiceUri -Credential $CandidateCredential -ErrorAction Stop
						$RequestSucceeded = $true
					}
					catch [System.Security.Authentication.AuthenticationException] {
						Write-CMLogEntry -Value " - The remote AdminService endpoint certificate is invalid according to the validation procedure. Error message: $($PSItem.Exception.Message)" -Severity 2
						if (Set-PinnedCertificateValidationCallback) {
							Write-CMLogEntry -Value " - Retrying the AdminService endpoint connection against the pinned certificate thumbprint" -Severity 2

							try {
								# Call AdminService endpoint to retrieve package data
								$AdminServiceResponse = Invoke-RestMethod -Method Get -Uri $AdminServiceUri -Credential $CandidateCredential -ErrorAction Stop
								$RequestSucceeded = $true
							}
							catch [System.Exception] {
								$LastErrorRecord = $PSItem
							}
						}
						else {
							Write-CMLogEntry -Value " - The AdminService endpoint identity could not be verified, so the service account credential was not sent. Trust the issuing CA on this machine (import the root certificate into the boot image for WinPE), or set the 'MDMCertificateThumbprint' task sequence variable to the expected AdminService certificate thumbprint" -Severity 3
							$LastErrorRecord = $PSItem
						}
					}
					catch {
						$LastErrorRecord = $PSItem
					}

					if ($RequestSucceeded -eq $true) {
						# Persist the working credential so any further calls in this run authenticate directly
						$Script:Credential = $CandidateCredential
						if ($CandidateIndex -gt 0) {
							Write-CMLogEntry -Value " - Successfully authenticated against the AdminService using user name format: $(ConvertTo-ObfuscatedUserName -InputObject $CandidateUserName)" -Severity 2
							Write-CMLogEntry -Value " - WARNING: Update the service account user name to the UPN format (user@domain.com) to avoid these additional authentication attempts" -Severity 2
						}
						break
					}

					# Only a rejected authentication justifies attempting another user name format
					if (-not (Test-AuthenticationFailure -ErrorRecord $LastErrorRecord)) {
						break
					}
					Write-CMLogEntry -Value " - AdminService endpoint rejected the credentials for user name: $(ConvertTo-ObfuscatedUserName -InputObject $CandidateUserName)" -Severity 2
				}

				if ($RequestSucceeded -eq $false) {
					$FailureMessage = if ($null -ne $LastErrorRecord) { $LastErrorRecord.Exception.Message } else { "No response was returned from the AdminService endpoint" }
					Write-CMLogEntry -Value " - Failed to retrieve available package items from AdminService endpoint. Error message: $($FailureMessage)" -Severity 3
					if (Test-AuthenticationFailure -ErrorRecord $LastErrorRecord) {
						Write-CMLogEntry -Value " - All attempted user name formats were rejected by the AdminService. ConfigMgr 2603 introduced security changes that require the service account to be specified in UPN format (user@domain.com), update the MDMUserName task sequence variable or the UserName parameter accordingly" -Severity 3
					}

					# Throw terminating error
					$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
				}
			}
		}

		# Add returned driver package objects to array list
		if ($AdminServiceResponse.value -ne $null) {
			foreach ($Package in $AdminServiceResponse.value) {
				$PackageArray.Add($Package) | Out-Null
			}
		}
		
		# Handle return value
		return $PackageArray
	}
	
	function Get-OSImageDetails {
		switch ($Script:DeploymentMode) {
			"DriverUpdate" {
				$OSImageDetails = [PSCustomObject]@{
					Architecture = Get-OSArchitecture -InputObject (Get-WmiObject -Class Win32_OperatingSystem | Select-Object -ExpandProperty OSArchitecture)
					Name = $Script:TargetOSName
					Version = Get-OSBuild -InputObject (Get-WmiObject -Class Win32_OperatingSystem | Select-Object -ExpandProperty Version) -OSName $Script:TargetOSName
				}
			}
			default {
				$OSImageDetails = [PSCustomObject]@{
					Architecture = $Script:TargetOSArchitecture
					Name = $Script:TargetOSName
					Version = $Script:TargetOSVersion
				}
			}
		}
		
		# Handle output to log file for OS image details
		Write-CMLogEntry -Value " - Target operating system name configured as: $($OSImageDetails.Name)" -Severity 1
		Write-CMLogEntry -Value " - Target operating system architecture configured as: $($OSImageDetails.Architecture)" -Severity 1
		Write-CMLogEntry -Value " - Target operating system version configured as: $($OSImageDetails.Version)" -Severity 1
		
		# Handle return value
		return $OSImageDetails
	}
	
	function Get-OSBuild {
		param(
			[parameter(Mandatory = $true, HelpMessage = "OS version data to be translated.")]
			[ValidateNotNullOrEmpty()]
			[string]$InputObject,

			[parameter(Mandatory = $true, HelpMessage = "OS name data to differentiate builds.")]
			[ValidateNotNullOrEmpty()]
			[string]$OSName	
		)
		switch ($OSName) {
			"Windows 11" {
				switch (([System.Version]$InputObject).Build) {
					"28000" {
						$OSVersion = '26H1'
					}
					"26300" {
						$OSVersion = '26H2'
					}
					"26200" {
						$OSVersion = '25H2'
					}
        			"26100" {
						$OSVersion = '24H2'
					}
    				"22631" {
						$OSVersion = '23H2'
					}
					"22621" {
						$OSVersion = '22H2'
					}
					"22000" {
						$OSVersion = '21H2'
					}
					default {
						# Build number not in the table above. New Windows 11 releases keep arriving, so
						# rather than failing on every build this script version predates, read the
						# authoritative feature update token from the DisplayVersion value under
						# CurrentVersion. It is present on every build from 20H2 onwards and always
						# reflects the enablement package that is actually installed, which is exactly
						# what driver package names are stamped with (e.g. 'Drivers - Dell Latitude
						# 7455 - Windows 11 26H1 Arm64').
						$DisplayVersion = $null
						try {
							$DisplayVersion = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -Name "DisplayVersion" -ErrorAction Stop).DisplayVersion
						}
						catch [System.Exception] {
							Write-CMLogEntry -Value " - Unable to read DisplayVersion from registry to translate OS version. Error message: $($_.Exception.Message)" -Severity 2
						}

						if ($DisplayVersion -match "^\d{2}H\d$") {
							$OSVersion = $DisplayVersion
							Write-CMLogEntry -Value " - Translated OS version '$($OSVersion)' from registry DisplayVersion value, as build $(([System.Version]$InputObject).Build) is not known to this script version" -Severity 2
						}
						else {
							Write-CMLogEntry -Value " - Unable to translate OS version using input object: $($InputObject)" -Severity 3
							Write-CMLogEntry -Value " - Unsupported OS version detected, please reach out to the developers of this script" -Severity 3

							# Throw terminating error
							$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
						}
					}
				}
			}
			"Windows 10" {
				switch (([System.Version]$InputObject).Build) {
					"19045" {
						$OSVersion = '22H2'
					}
					"19044" {
						$OSVersion = '21H2'
					}
					"19043" {
						$OSVersion = '21H1'
					}
					"19042" {
						$OSVersion = '20H2'
					}
					"19041" {
						$OSVersion = 2004
					}
					"18363" {
						$OSVersion = 1909
					}
					"18362" {
						$OSVersion = 1903
					}
					"17763" {
						$OSVersion = 1809
					}
					"17134" {
						$OSVersion = 1803
					}
					"16299" {
						$OSVersion = 1709
					}
					"15063" {
						$OSVersion = 1703
					}
					"14393" {
						$OSVersion = 1607
					}
					default {
						Write-CMLogEntry -Value " - Unable to translate OS version using input object: $($InputObject)" -Severity 3
						Write-CMLogEntry -Value " - Unsupported OS version detected, please reach out to the developers of this script" -Severity 3
						
						# Throw terminating error						
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
				}
			}
		}
		
		# Handle return value from function
		return [string]$OSVersion
	}
	
	function Get-OSArchitecture {
		param(
			[parameter(Mandatory = $true, HelpMessage = "OS architecture data to be translated.")]
			[ValidateNotNullOrEmpty()]
			[string]$InputObject
		)
		switch -Wildcard ($InputObject) {
			"9" {
				$OSArchitecture = "x64"
			}
			"0" {
				$OSArchitecture = "x86"
			}
			"*ARM*" {
				$OSArchitecture = "Arm64"
			}
			"64*" {
				$OSArchitecture = "x64"
			}
			"32*" {
				$OSArchitecture = "x86"
			}
			default {
				Write-CMLogEntry -Value " - Unable to translate OS architecture using input object: $($InputObject)" -Severity 3
				
				# Throw terminating error				
				$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
			}
		}
		
		# Handle return value from function
		return $OSArchitecture
	}
	
	function Get-DriverPackages {
		[CmdletBinding()]
		param ()

		try {
			# Retrieve driver packages but filter out matches depending on script operational mode
			switch ($OperationalMode) {
				"Production" {
					if ($Script:PSCmdlet.ParameterSetName -like "XMLPackage") {
						Write-CMLogEntry -Value " - Reading XML content logic file driver package entries" -Severity 1
						# The PackageID prefix is the site that created the package; with no site code '*' matches every package
						$Packages = (([xml]$(Get-Content -Path $XMLPackageLogicFile -Raw)).ArrayOfCMPackage).CMPackage | Where-Object {
							$_.Name -notmatch "Pilot" -and $_.Name -notmatch "Legacy" -and $_.Name -match $Filter -and $_.PackageID -like "$($Script:PackageSiteCode)*"
						}
					}
					else {
						Write-CMLogEntry -Value " - Querying AdminService for driver package instances" -Severity 1
						$Packages = Get-AdminServiceItem -Resource "/SMS_Package?`$filter=contains(Name,'$($Filter)')$($Script:PackageSiteCodeFilter)" | Where-Object {
							$_.Name -notmatch "Pilot" -and $_.Name -notmatch "Retired"
						}
					}
					
				}
				"Pilot" {
					if ($Script:PSCmdlet.ParameterSetName -like "XMLPackage") {
						Write-CMLogEntry -Value " - Reading XML content logic file driver package entries" -Severity 1
						$Packages = (([xml]$(Get-Content -Path $XMLPackageLogicFile -Raw)).ArrayOfCMPackage).CMPackage | Where-Object {
							$_.Name -match "Pilot" -and $_.Name -match $Filter -and $_.PackageID -like "$($Script:PackageSiteCode)*"
						}
					}
					else {
						Write-CMLogEntry -Value " - Querying AdminService for driver package instances" -Severity 1
						$Packages = Get-AdminServiceItem -Resource "/SMS_Package?`$filter=contains(Name,'$($Filter)')$($Script:PackageSiteCodeFilter)" | Where-Object {
							$_.Name -match "Pilot"
						}
					}
				}
			}
			
			# Handle return value
			if ($Packages -ne $null) {
				Write-CMLogEntry -Value " - Retrieved a total of '$(($Packages | Measure-Object).Count)' driver packages from $($Script:PackageSource) matching operational mode: $($OperationalMode)" -Severity 1
				return $Packages
			}
			else {
				$NoPackagesSeverity = if ($Script:AllowNoDriverPackageEnabled) { 2 } else { 3 }
				Write-CMLogEntry -Value " - Retrieved a total of '0' driver packages from $($Script:PackageSource) matching operational mode: $($OperationalMode)" -Severity $NoPackagesSeverity
				if (-not ([string]::IsNullOrEmpty($Script:PackageSiteCode))) {
					Write-CMLogEntry -Value " - Only packages created at site '$($Script:PackageSiteCode)' were considered. Check that the site code is the site where the driver packages were created" -Severity $NoPackagesSeverity
				}

				# Reaching here means the query worked and found nothing. A failed query goes to the catch block below
				if ($Script:AllowNoDriverPackageEnabled) {
					Write-CMLogEntry -Value " - AllowNoDriverPackage is enabled, so the run continues. If every device reports this, check the Filter parameter and the site code" -Severity 2
					return
				}

				# Throw terminating error				
				$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
			}
		}
		catch [System.Exception] {
			Write-CMLogEntry -Value " - An error occurred while calling $($Script:PackageSource) for a list of available driver packages. Error message: $($_.Exception.Message)" -Severity 3
			
			# Throw terminating error			
			$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
		}
	}
	
	function Get-ComputerData {
		# Create a custom object for computer details gathered from local WMI
		$ComputerDetails = [PSCustomObject]@{
			Manufacturer = $null
			Model = $null
			SystemSKU = $null
			FallbackSKU = $null
		}

		# A virtual machine allowed by -AllowVirtualMachine is identified by its hypervisor, not by the
		# hardware it imitates. The OEM branches below are skipped: Hyper-V reports Microsoft Corporation
		# and would be matched against Surface packages, and no SystemSKU is read, so matching is by
		# model ('Virtual Machine') within the hypervisor or Generic manufacturer only.
		if ($null -ne $Script:VirtualMachine) {
			$ComputerDetails.Manufacturer = $Script:VirtualMachine.PackageManufacturers[0]
			$ComputerDetails.Model = $Script:VirtualMachine.Model
			Write-CMLogEntry -Value " - Computer manufacturer determined as: $($ComputerDetails.Manufacturer) (virtual machine, hypervisor: $($Script:VirtualMachine.Hypervisor))" -Severity 1
			Write-CMLogEntry -Value " - Computer model determined as: $($ComputerDetails.Model)" -Severity 1
			Write-CMLogEntry -Value " - Computer SystemSKU not used for virtual machine matching" -Severity 1
			return $ComputerDetails
		}

		# Gather computer details based upon specific computer manufacturer
		$ComputerManufacturer =(Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Manufacturer).Trim()
		
		# Wrapped in try/catch so a failure in any manufacturer-specific WMI/parse step (e.g. a null
		# BaseBoardProduct, a short Lenovo Model for SubString, or a Dell OEMString without a bracketed
		# SKU) is logged with the manufacturer context, instead of surfacing only as a generic error
		# later, and so a non-critical sub-step failure does not abort detection before
		# Test-ComputerDetails can run.
		try {
		switch -Wildcard ($ComputerManufacturer) {
			"*Microsoft*" {
				$ComputerDetails.Manufacturer = "Microsoft"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				$ComputerDetails.SystemSKU = Get-WmiObject -Namespace "root\wmi" -Class "MS_SystemInformation" | Select-Object -ExpandProperty SystemSKU
			}
			"*HP*" {
				$ComputerDetails.Manufacturer = "HP"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				$ComputerDetails.SystemSKU = (Get-CIMInstance -ClassName "MS_SystemInformation" -NameSpace "root\WMI").BaseBoardProduct.Trim()
			}
			"*Hewlett-Packard*" {
				$ComputerDetails.Manufacturer = "HP"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				$ComputerDetails.SystemSKU = (Get-CIMInstance -ClassName "MS_SystemInformation" -NameSpace "root\WMI").BaseBoardProduct.Trim()
			}
			"*Dell*" {
				$ComputerDetails.Manufacturer = "Dell"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				$ComputerDetails.SystemSKU = (Get-CIMInstance -ClassName "MS_SystemInformation" -NameSpace "root\WMI").SystemSku.Trim()
				[string]$OEMString = Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty OEMStringArray
				$ComputerDetails.FallbackSKU = [regex]::Matches($OEMString, '\[\S*]')[0].Value.TrimStart("[").TrimEnd("]")
			}
			"*Lenovo*" {
				$ComputerDetails.Manufacturer = "Lenovo"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystemProduct" | Select-Object -ExpandProperty Version).Trim()
				$ComputerDetails.SystemSKU = ((Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).SubString(0, 4)).Trim()
			}
			"*Panasonic*" {
				# The Driver Automation Tool sets 'Panasonic' as the Manufacturer of the packages it builds, so that
				# is the name used here. Confirm-DriverPackage also accepts 'Panasonic Corporation', the name this
				# script used before, so packages renamed by hand to match it still match (DriverAutomationTool issue #980)
				$ComputerDetails.Manufacturer = "Panasonic"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				# The board reports the catalog's model ID followed by a variant letter (FZ55-3 reports FZ55-3H);
				# Confirm-SystemSKU matches the two for Panasonic
				$ComputerDetails.SystemSKU = (Get-CIMInstance -ClassName "MS_SystemInformation" -NameSpace "root\WMI").BaseBoardProduct.Trim()
			}
			"*Viglen*" {
				$ComputerDetails.Manufacturer = "Viglen"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				# Same unguarded Trim() as the Fujitsu branch above, so an empty SKU stops the run in
				# the prerequisite phase. The property is only guarded here, not changed: whether
				# Viglen reports its identifier in SKU or in BaseBoardProduct is unverified, and
				# swapping it blind could trade a crash for a silent no-match. An empty value now
				# leaves SystemSKU unset and falls back to computer model matching, as it does
				# everywhere else.
				$ViglenSystemSKU = (Get-WmiObject -Class "Win32_BaseBoard" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty SKU -ErrorAction SilentlyContinue)
				if (-not [string]::IsNullOrWhiteSpace($ViglenSystemSKU)) {
					$ComputerDetails.SystemSKU = $ViglenSystemSKU.Trim()
				}
			}
			"*AZW*" {
				$ComputerDetails.Manufacturer = "AZW"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				$ComputerDetails.SystemSKU = (Get-CIMInstance -ClassName "MS_SystemInformation" -NameSpace root\WMI).BaseBoardProduct.Trim()
			}
			"*Fujitsu*" {
				$ComputerDetails.Manufacturer = "Fujitsu"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				# Win32_BaseBoard.SKU is empty on several Fujitsu models (ESPRIMO D757 among them), so
				# Trim() threw and the run stopped in the prerequisite phase (#945, PR #946).
				#
				# BaseBoardProduct is also the value that has to be read here for matching to work at
				# all: the build writes the Fujitsu catalog's SupportedDevices -- mainboard IDs such as
				# D3531-A1 -- into the package description and the Intune detection rule, and that is
				# BaseBoardProduct, not SKU. Guarding the Trim() alone would have turned the crash into
				# a silent no-match against the package the tool itself created.
				$FujitsuSystemSKU = (Get-CimInstance -ClassName "MS_SystemInformation" -NameSpace "root\WMI" -ErrorAction SilentlyContinue).BaseBoardProduct
				if ([string]::IsNullOrWhiteSpace($FujitsuSystemSKU)) {
					$FujitsuSystemSKU = (Get-WmiObject -Class "Win32_BaseBoard" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Product -ErrorAction SilentlyContinue)
				}
				if (-not [string]::IsNullOrWhiteSpace($FujitsuSystemSKU)) {
					$ComputerDetails.SystemSKU = $FujitsuSystemSKU.Trim()
				}
			}
			"*ASUS*" {
				# ASUS commercial (ExpertBook/ExpertCenter) packages are matched by ComputerModel;
				# WMI reports Manufacturer 'ASUSTeK COMPUTER INC.' and Model as the model code (e.g. B5405CVA).
				$ComputerDetails.Manufacturer = "ASUS"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
			}
			"*Getac*" {
				$ComputerDetails.Manufacturer = "Getac"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				$ComputerDetails.SystemSKU = (Get-CIMInstance -ClassName "MS_SystemInformation" -NameSpace root\WMI).BaseBoardProduct.Trim()
			}
			"*Intel*" {
				$ComputerDetails.Manufacturer = "Intel"
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
			}
			"*ByteSpeed*" {
				if ($(Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim() -like "*NUC*") {
					$ComputerDetails.Manufacturer = "Intel"
					$ComputerDetails.Model = (Get-CIMInstance -ClassName "MS_SystemInformation" -NameSpace root\WMI).BaseBoardProduct.Trim()
				} else {
					$ComputerDetails.Manufacturer = "ByteSpeed"
					$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				}
			}
			Default {
				# =============================================================================
				# CUSTOM / UNLISTED MANUFACTURER -- ADD SUPPORT HERE
				# -----------------------------------------------------------------------------
				# This default branch is reached when the detected Win32_ComputerSystem
				# Manufacturer value does not match any of the wildcards above. It performs a
				# best-effort generic detection (Manufacturer + Model only) so that
				# ComputerModel-based driver package matching can still work.
				#
				# To add full support for a new manufacturer, copy the template below into its
				# own "*<Manufacturer>*" branch above. The wildcard must match the value reported
				# by:  (Get-WmiObject -Class Win32_ComputerSystem).Manufacturer
				# Populate the properties from the correct WMI/CIM source for that OEM. The
				# SystemSKU source differs per vendor -- for example:
				#   Dell     -> (Get-CIMInstance -ClassName MS_SystemInformation -Namespace root\WMI).SystemSku
				#   HP       -> (Get-CIMInstance -ClassName MS_SystemInformation -Namespace root\WMI).BaseBoardProduct
				#   Lenovo   -> first 4 characters of Win32_ComputerSystem.Model (the machine type)
				#   Others   -> Win32_BaseBoard SKU or Product
				#
				# Template (add as a new branch above and adjust the values):
				#   "*Acme*" {
				#       $ComputerDetails.Manufacturer = "Acme"
				#       $ComputerDetails.Model        = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				#       $ComputerDetails.SystemSKU    = (Get-WmiObject -Class "Win32_BaseBoard" | Select-Object -ExpandProperty SKU).Trim()
				#   }
				#
				# NOTES:
				#  - The Manufacturer value set here must match the 'Manufacturer' property of the
				#    corresponding driver packages, otherwise Confirm-DriverPackage filters them out
				#    (it compares $_.Manufacturer -like $ComputerData.Manufacturer).
				#  - Without a SystemSKU, matching falls back to the computer Model only. Adding a
				#    SystemSKU source above enables the more reliable SystemSKU detection method.
				#  - To exercise a new manufacturer with -DebugMode, also add it to the ValidateSet
				#    on the -Manufacturer parameter at the top of this script.
				# =============================================================================
				$ComputerDetails.Manufacturer = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Manufacturer).Trim()
				$ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim()
				# SystemSKU intentionally left unset -- add the correct source for this OEM using the template above.
				Write-CMLogEntry -Value " - Manufacturer '$($ComputerManufacturer)' is not explicitly supported. Using best-effort model detection only (no SystemSKU); matching will rely on the computer Model. See the CUSTOM / UNLISTED MANUFACTURER template in Get-ComputerData to add full support." -Severity 2
			}
		}
		}
		catch [System.Exception] {
			Write-CMLogEntry -Value " - An error occurred while gathering computer details for manufacturer '$($ComputerManufacturer)'. Error message: $($_.Exception.Message)" -Severity 3
			# Best-effort fallback so downstream computer-model matching can still proceed. A missing value
			# here is handled by Test-ComputerDetails, which fails closed if both Model and SystemSKU are empty.
			if ([string]::IsNullOrEmpty($ComputerDetails.Manufacturer)) { $ComputerDetails.Manufacturer = $ComputerManufacturer }
			if ([string]::IsNullOrEmpty($ComputerDetails.Model)) {
				try { $ComputerDetails.Model = (Get-WmiObject -Class "Win32_ComputerSystem" | Select-Object -ExpandProperty Model).Trim() } catch { Write-CMLogEntry -Value " - Unable to determine computer model during fallback. Error message: $($_.Exception.Message)" -Severity 3 }
			}
		}
		
		# Handle overriding computer details if debug mode and additional parameters was specified
		if ($Script:PSCmdlet.ParameterSetName -like "Debug") {
			if (-not([string]::IsNullOrEmpty($Manufacturer))) {
				$ComputerDetails.Manufacturer = $Manufacturer
			}
			if (-not([string]::IsNullOrEmpty($ComputerModel))) {
				$ComputerDetails.Model = $ComputerModel
			}
			if (-not([string]::IsNullOrEmpty($SystemSKU))) {
				$ComputerDetails.SystemSKU = $SystemSKU
			}
		}
		
		# Handle output to log file for computer details
		Write-CMLogEntry -Value " - Computer manufacturer determined as: $($ComputerDetails.Manufacturer)" -Severity 1
		Write-CMLogEntry -Value " - Computer model determined as: $($ComputerDetails.Model)" -Severity 1
		
		# Handle output to log file for computer SystemSKU
		if (-not([string]::IsNullOrEmpty($ComputerDetails.SystemSKU))) {
			Write-CMLogEntry -Value " - Computer SystemSKU determined as: $($ComputerDetails.SystemSKU)" -Severity 1
		}
		else {
			Write-CMLogEntry -Value " - Computer SystemSKU determined as: <null>" -Severity 2
		}
		
		# Handle output to log file for Fallback SKU
		if (-not([string]::IsNullOrEmpty($ComputerDetails.FallBackSKU))) {
			Write-CMLogEntry -Value " - Computer Fallback SystemSKU determined as: $($ComputerDetails.FallBackSKU)" -Severity 1
		}
		
		# Handle return value from function
		return $ComputerDetails
	}
	
	function Get-VirtualMachineHypervisor {
		param(
			[parameter(Mandatory = $false, HelpMessage = "Specify the Win32_ComputerSystem Manufacturer value.")]
			[AllowEmptyString()]
			[string]$Manufacturer = "",

			[parameter(Mandatory = $false, HelpMessage = "Specify the Win32_ComputerSystem Model value.")]
			[AllowEmptyString()]
			[string]$Model = ""
		)
		# Returns the hypervisor name used as the Manufacturer of its driver packages, or $null for a
		# physical device. Values come from Win32_ComputerSystem, which is available in WinPE and the
		# full OS. Hyper-V is only recognised with both values: Surface devices also report Microsoft
		# Corporation, and only the model tells them apart.
		$Manufacturer = $Manufacturer.Trim()
		$Model = $Model.Trim()
		if (($Manufacturer -like "Microsoft*") -and ($Model -eq "Virtual Machine")) { return "Hyper-V" }
		if (($Manufacturer -like "VMware*") -or ($Model -like "VMware*")) { return "VMware" }
		if (($Manufacturer -eq "innotek GmbH") -or ($Model -eq "VirtualBox")) { return "VirtualBox" }
		if (($Manufacturer -like "Parallels*") -or ($Model -like "Parallels*")) { return "Parallels" }
		# QEMU covers Proxmox and other KVM hosts that keep the default SMBIOS values. A host that sets
		# custom SMBIOS values to look like a physical model is matched as that model instead.
		if (($Manufacturer -eq "QEMU") -or ($Model -eq "KVM")) { return "KVM" }
		if (($Manufacturer -eq "Xen") -or ($Model -eq "HVM domU")) { return "Xen" }
		if (($Manufacturer -eq "Nutanix") -and ($Model -eq "AHV")) { return "Nutanix" }
		return $null
	}

	function Get-ComputerSystemType {
		[CmdletBinding()]
		param ()

		$ComputerSystem = Get-WmiObject -Class "Win32_ComputerSystem"
		$ComputerSystemType = $ComputerSystem | Select-Object -ExpandProperty "Model"
		$Hypervisor = Get-VirtualMachineHypervisor -Manufacturer "$($ComputerSystem.Manufacturer)" -Model "$($ComputerSystemType)"

		# The models refused without -AllowVirtualMachine are unchanged from earlier versions, so the
		# default behaviour is too. Hypervisor identification is wider (VMware20,1, QEMU 'Standard PC')
		# but is only acted on when virtual machine support is enabled.
		$BlockedVirtualMachineModel = $ComputerSystemType -in @("Virtual Machine", "VMware Virtual Platform", "VirtualBox", "HVM domU", "KVM", "VMWare7,1")

		if ($null -ne $Hypervisor) {
			Write-CMLogEntry -Value " - Virtual machine detected, hypervisor: $($Hypervisor) (Manufacturer: '$($ComputerSystem.Manufacturer)', Model: '$($ComputerSystemType)')" -Severity 1
		}

		if ($AllowVirtualMachine -and (($null -ne $Hypervisor) -or $BlockedVirtualMachineModel)) {
			$DebugOverride = ($Script:PSCmdlet.ParameterSetName -like "Debug") -and ((-not [string]::IsNullOrEmpty($Manufacturer)) -or (-not [string]::IsNullOrEmpty($ComputerModel)) -or (-not [string]::IsNullOrEmpty($SystemSKU)))
			if ($DebugOverride) {
				Write-CMLogEntry -Value " - AllowVirtualMachine was passed, but DebugMode computer detail overrides were also specified; simulating that physical device instead of matching virtual machine driver packages" -Severity 2
			}
			else {
				# A model on the refused list with no recognised hypervisor can still use a generic package
				if ($null -eq $Hypervisor) {
					$PackageManufacturers = @("Generic")
					Write-CMLogEntry -Value " - Virtual machine model '$($ComputerSystemType)' detected, but the hypervisor could not be identified from manufacturer '$($ComputerSystem.Manufacturer)'; only generic virtual machine driver packages will be considered" -Severity 2
				}
				else {
					$PackageManufacturers = @($Hypervisor, "Generic")
				}
				$Script:VirtualMachine = [PSCustomObject]@{
					Hypervisor = if ($null -ne $Hypervisor) { $Hypervisor } else { "Unknown" }
					Model = "Virtual Machine"
					PackageManufacturers = $PackageManufacturers
				}
				Write-CMLogEntry -Value " - AllowVirtualMachine was passed, virtual machine driver package matching enabled. Package manufacturers considered, in order of preference: $($PackageManufacturers -join ', ')" -Severity 1
				return
			}
		}

		if (-not $BlockedVirtualMachineModel) {
			if (($null -ne $Hypervisor) -and (-not $AllowVirtualMachine)) {
				# Not refused by earlier versions either, so it continues as a physical device would
				Write-CMLogEntry -Value " - Virtual machine is not on the list of refused models and continues with physical device matching, as in earlier versions. Pass -AllowVirtualMachine to match virtual machine driver packages instead" -Severity 2
			}
			elseif ($AllowVirtualMachine) {
				Write-CMLogEntry -Value " - AllowVirtualMachine was passed, but this is not a virtual machine; the switch has no effect" -Severity 1
			}
			Write-CMLogEntry -Value " - Supported computer platform detected, script execution allowed to continue" -Severity 1
		}
		else {
			if ($Script:PSCmdlet.ParameterSetName -like "Debug") {
				Write-CMLogEntry -Value " - Unsupported computer platform detected, virtual machines are not supported but will be allowed in DebugMode" -Severity 2
			}
			else {
				Write-CMLogEntry -Value " - Unsupported computer platform detected, virtual machines are not supported unless -AllowVirtualMachine is passed" -Severity 3

				# Throw terminating error
				$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
			}
		}
	}
	
	function Get-OperatingSystemVersion {
		[CmdletBinding()]
		param ()

		if (($Script:PSCmdlet.ParameterSetName -like "DriverUpdate") -or ($Script:PSCmdlet.ParameterSetName -like "OSUpgrade")) {
			$OperatingSystemVersion = Get-WmiObject -Class "Win32_OperatingSystem" | Select-Object -ExpandProperty "Version"
			if ($OperatingSystemVersion -like "10.0.*") {
				Write-CMLogEntry -Value " - Supported operating system version currently running detected, script execution allowed to continue" -Severity 1
			}
			else {
				Write-CMLogEntry -Value " - Unsupported operating system version detected, this script is only supported on Windows 10 and above" -Severity 3
				
				# Throw terminating error				
				$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
			}
		}
	}
	
	function Test-ComputerDetails {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the computer details object from Get-ComputerDetails function.")]
			[ValidateNotNullOrEmpty()]
			[PSCustomObject]$InputObject
		)
		# Construct custom object for computer details validation
		$Script:ComputerDetection = [PSCustomObject]@{
			"ModelDetected" = $false
			"SystemSKUDetected" = $false
		}
		
		if (($InputObject.Model -ne $null) -and (-not ([System.String]::IsNullOrEmpty($InputObject.Model)))) {
			Write-CMLogEntry -Value " - Computer model detection was successful" -Severity 1
			$ComputerDetection.ModelDetected = $true
		}
		
		if (($InputObject.SystemSKU -ne $null) -and (-not ([System.String]::IsNullOrEmpty($InputObject.SystemSKU)))) {
			Write-CMLogEntry -Value " - Computer SystemSKU detection was successful" -Severity 1
			$ComputerDetection.SystemSKUDetected = $true
		}
		
		if (($ComputerDetection.ModelDetected -eq $false) -and ($ComputerDetection.SystemSKUDetected -eq $false)) {
			Write-CMLogEntry -Value " - Computer model and SystemSKU values are missing, script execution is not allowed since required values to continue could not be gathered" -Severity 3
			
			# Throw terminating error			
			$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
		}
		else {
			Write-CMLogEntry -Value " - Computer details successfully verified" -Severity 1
		}
	}
	
	function Set-ComputerDetectionMethod {
		if ($ComputerDetection.SystemSKUDetected -eq $true) {
			Write-CMLogEntry -Value " - Determined primary computer detection method: SystemSKU" -Severity 1
			return "SystemSKU"
		}
		else {
			Write-CMLogEntry -Value " - Determined fallback computer detection method: ComputerModel" -Severity 1
			return "ComputerModel"
		}
	}
	
	function Confirm-DriverPackage {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the computer details object from Get-ComputerDetails function.")]
			[ValidateNotNullOrEmpty()]
			[PSCustomObject]$ComputerData,
			
			[parameter(Mandatory = $true, HelpMessage = "Specify the OS Image details object from Get-OSImageDetails function.")]
			[ValidateNotNullOrEmpty()]
			[PSCustomObject]$OSImageData,
			
			[parameter(Mandatory = $true, HelpMessage = "Specify the driver package object to be validated.")]
			[ValidateNotNullOrEmpty()]
			[System.Object[]]$DriverPackage,
			
			[parameter(Mandatory = $false, HelpMessage = "Set to True to check for drivers packages that matches earlier versions of Windows than what's detected from admin service call.")]
			[ValidateNotNullOrEmpty()]
			[bool]$OSVersionFallback = $false
		)
		# Sort all driver package objects by package name property
		$DriverPackages = $DriverPackage | Sort-Object -Property PackageName
		$DriverPackagesCount = ($DriverPackages | Measure-Object).Count
		Write-CMLogEntry -Value " - Initial count of driver packages before starting filtering process: $($DriverPackagesCount)" -Severity 1
		
		# Filter out driver packages that does not match with the vendor. Panasonic packages built by the Driver
		# Automation Tool carry 'Panasonic'; 'Panasonic Corporation' is also accepted, as earlier versions of this
		# script required it and packages renamed by hand to suit them should keep working (DriverAutomationTool issue #980)
		$ManufacturerAliases = @()
		if ($ComputerData.Manufacturer -eq "Panasonic") {
			$ManufacturerAliases = @("Panasonic Corporation")
		}
		Write-CMLogEntry -Value " - Filtering driver package results to detected computer manufacturer: $((@($ComputerData.Manufacturer) + $ManufacturerAliases) -join ' or ')" -Severity 1
		$DriverPackages = $DriverPackages | Where-Object {
			($_.Manufacturer -like $ComputerData.Manufacturer) -or ($_.Manufacturer -in $ManufacturerAliases)
		}
		$DriverPackagesCount = ($DriverPackages | Measure-Object).Count
		Write-CMLogEntry -Value " - Count of driver packages after filter processing: $($DriverPackagesCount)" -Severity 1
		
		# Filter out driver packages that does not contain any value in the package description
		Write-CMLogEntry -Value " - Filtering driver package results to only include packages that have details added to the description field" -Severity 1
		$DriverPackages = $DriverPackages | Where-Object {
			$_.Description -ne ([string]::Empty)
		}
		$DriverPackagesCount = ($DriverPackages | Measure-Object).Count
		Write-CMLogEntry -Value " - Count of driver packages after filter processing: $($DriverPackagesCount)" -Severity 1
		
		foreach ($DriverPackageItem in $DriverPackages) {
			# Construct custom object to hold values for current driver package properties used for matching with current computer details
			$DriverPackageDetails = [PSCustomObject]@{
				PackageName = $DriverPackageItem.Name
				PackageID = $DriverPackageItem.PackageID
				PackageVersion = $DriverPackageItem.Version
				DateCreated = ConvertTo-PackageSourceDate -Value $DriverPackageItem.SourceDate
				Manufacturer = $DriverPackageItem.Manufacturer
				Model = $null
				SystemSKU = $DriverPackageItem.Description.Split(":").Replace("(", "").Replace(")", "")[1]
				OSName = $null
				OSVersion = $null
				Architecture = $null
			}
			
			# Microsoft uses a colon inside some SystemSKU values (Surface_Laptop_4_1950:1951), where the split above ends the
			# list. For Microsoft everything after the first colon is the list, up to a later '(Label:...)' group if there is one
			if (($DriverPackageItem.Manufacturer -eq "Microsoft") -and ($DriverPackageItem.Description -match ":")) {
				$DriverPackageDetails.SystemSKU = ($DriverPackageItem.Description.Split(":", 2)[1] -replace "(?s)\s*\([^():]*:.*$", "").Replace("(", "").Replace(")", "")
			}
			
			# Add driver package model details depending on manufacturer to custom driver package details object
			# - HP computer models require the manufacturer name to be a part of the model name, other manufacturers do not
			try {
				switch ($DriverPackageItem.Manufacturer) {
					"Hewlett-Packard" {
						$DriverPackageDetails.Model = $DriverPackageItem.Name.Replace("Hewlett-Packard", "HP").Replace(" - ", ":").Split(":").Trim()[1]
					}
					"HP" {
						$DriverPackageDetails.Model = $DriverPackageItem.Name.Replace(" - ", ":").Split(":").Trim()[1]
					}
					default {
						$DriverPackageDetails.Model = $DriverPackageItem.Name.Replace($DriverPackageItem.Manufacturer, "").Replace(" - ", ":").Split(":").Trim()[1]
					}
				}
			}
			catch [System.Exception] {
				Write-CMLogEntry -Value "Failed. Error: $($_.Exception.Message)" -Severity 3
			}
			
			# Add driver package OS architecture details to custom driver package details object
			if ($DriverPackageItem.Name -match "^.*(?<Architecture>(x86|x64|Arm64)).*") {
				$DriverPackageDetails.Architecture = $Matches.Architecture
			}
			
			# Add driver package OS name details to custom driver package details object
			if ($DriverPackageItem.Name -match "^.*Windows.*(?<OSName>(10|11)).*") {
				$DriverPackageDetails.OSName = -join @("Windows ", $Matches.OSName)
			}
			
			# Add driver package OS version details to custom driver package details object
			if ($DriverPackageItem.Name -match "^.*Windows.*(?<OSVersion>(\d){4}).*|^.*Windows.*(?<OSVersion>(\d){2}(\D){1}(\d){1}).*") {
				$DriverPackageDetails.OSVersion = $Matches.OSVersion
			}
			
			# Set counters for logging output of how many matching checks was successfull
			$DetectionCounter = 0
			if ($DriverPackageDetails.OSVersion -ne $null) {
				$DetectionMethodsCount = 4
			}
			else {
				$DetectionMethodsCount = 3
			}
			Write-CMLogEntry -Value "[DriverPackage:$($DriverPackageDetails.PackageID)]: Processing driver package with $($DetectionMethodsCount) detection methods: $($DriverPackageDetails.PackageName)" -Severity 1
			
			# Reset per package: a package skipped below for missing SystemSKU values must not inherit the previous package's match result
			$ComputerDetectionMethodResult = $null
			switch ($ComputerDetectionMethod) {
				"SystemSKU" {
					if ([string]::IsNullOrEmpty($DriverPackageDetails.SystemSKU)) {
						Write-CMLogEntry -Value "[DriverPackage:$($DriverPackageDetails.PackageID)]: Driver package was skipped due to missing SystemSKU values in description field" -Severity 2
					}
					elseif ($DriverPackageDetails.SystemSKU -match "no baseboard IDs published") {
						# Built by the Driver Automation Tool for a model whose OEM catalog published no baseboard IDs: the description says so instead of listing any (issue #979), so match on computer model
						Write-CMLogEntry -Value "[DriverPackage:$($DriverPackageDetails.PackageID)]: Driver package description lists no SystemSKU values (none were published for this model), matching on computer model instead" -Severity 1
						$ComputerDetectionMethodResult = Confirm-ComputerModel -DriverPackageInput $DriverPackageDetails.Model -ComputerData $ComputerData
					}
					else {
						# Attempt to match against SystemSKU
						$ComputerDetectionMethodResult = Confirm-SystemSKU -DriverPackageInput $DriverPackageDetails.SystemSKU -ComputerData $ComputerData -ErrorAction Stop
						
						# Fall back to using computer model as the detection method instead of SystemSKU
						if ($ComputerDetectionMethodResult.Detected -eq $false) {
							$ComputerDetectionMethodResult = Confirm-ComputerModel -DriverPackageInput $DriverPackageDetails.Model -ComputerData $ComputerData
						}
					}
				}
				"ComputerModel" {
					# Attempt to match against computer model
					$ComputerDetectionMethodResult = Confirm-ComputerModel -DriverPackageInput $DriverPackageDetails.Model -ComputerData $ComputerData
				}
			}
			
			if ($ComputerDetectionMethodResult.Detected -eq $true) {
				# Increase detection counter since computer detection was successful
				$DetectionCounter++
				
				# Attempt to match against OS name
				$OSNameDetectionResult = Confirm-OSName -DriverPackageInput $DriverPackageDetails.OSName -OSImageData $OSImageData
				if ($OSNameDetectionResult -eq $true) {
					# Increase detection counter since OS name detection was successful
					$DetectionCounter++
					
					$OSArchitectureDetectionResult = Confirm-Architecture -DriverPackageInput $DriverPackageDetails.Architecture -OSImageData $OSImageData
					if ($OSArchitectureDetectionResult -eq $true) {
						# Increase detection counter since OS architecture detection was successful
						$DetectionCounter++
						
						if ($DriverPackageDetails.OSVersion -ne $null) {
							# Handle if OS version should check for fallback versions or match with data from OSImageData variable
							if ($OSVersionFallback -eq $true) {
								$OSVersionDetectionResult = Confirm-OSVersion -DriverPackageInput $DriverPackageDetails.OSVersion -OSImageData $OSImageData -OSVersionFallback $true
							}
							else {
								$OSVersionDetectionResult = Confirm-OSVersion -DriverPackageInput $DriverPackageDetails.OSVersion -OSImageData $OSImageData
							}
							
							if ($OSVersionDetectionResult -eq $true) {
								# Increase detection counter since OS version detection was successful
								$DetectionCounter++
								
								# Match found for all critiera including OS version
								Write-CMLogEntry -Value "[DriverPackage:$($DriverPackageItem.PackageID)]: Driver package was created on: $($DriverPackageDetails.DateCreated)" -Severity 1
								Write-CMLogEntry -Value "[DriverPackage:$($DriverPackageItem.PackageID)]: Match found between driver package and computer for $($DetectionCounter)/$($DetectionMethodsCount) checks, adding to list for post-processing of matched driver packages" -Severity 1
								
								# Update the SystemSKU value for the custom driver package details object to account for multiple values from original driver package data
								if ($ComputerDetectionMethod -like "SystemSKU") {
									$DriverPackageDetails.SystemSKU = $ComputerDetectionMethodResult.SystemSKUValue
								}
								
								# Add custom driver package details object to list of driver packages for post-processing
								$DriverPackageList.Add($DriverPackageDetails) | Out-Null
							}
							else {
								Write-CMLogEntry -Value "[DriverPackage:$($DriverPackageItem.PackageID)]: Skipping driver package since only $($DetectionCounter)/$($DetectionMethodsCount) checks was matched" -Severity 2
							}
						}
						else {
							# Match found for all critiera except for OS version, assuming here that the vendor does not provide OS version specific driver packages
							Write-CMLogEntry -Value "[DriverPackage:$($DriverPackageItem.PackageID)]: Driver package was created on: $($DriverPackageDetails.DateCreated)" -Severity 1
							Write-CMLogEntry -Value "[DriverPackage:$($DriverPackageItem.PackageID)]: Match found between driver package and computer, adding to list for post-processing of matched driver packages" -Severity 1
							
							# Update the SystemSKU value for the custom driver package details object to account for multiple values from original driver package data
							if ($ComputerDetectionMethod -like "SystemSKU") {
								$DriverPackageDetails.SystemSKU = $ComputerDetectionMethodResult.SystemSKUValue
							}
							
							# Add custom driver package details object to list of driver packages for post-processing
							$DriverPackageList.Add($DriverPackageDetails) | Out-Null
						}
					}
				}
			}
		}
	}
	
	function Confirm-FallbackDriverPackage {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the computer details object from Get-ComputerDetails function.")]
			[ValidateNotNullOrEmpty()]
			[PSCustomObject]$ComputerData,
			
			[parameter(Mandatory = $true, HelpMessage = "Specify the OS Image details object from Get-OSImageDetails function.")]
			[ValidateNotNullOrEmpty()]
			[PSCustomObject]$OSImageData
		)
		if ($Script:DriverPackageList.Count -eq 0) {
			Write-CMLogEntry -Value " - Previous validation process could not find a match for a specific driver package, starting fallback driver package matching process" -Severity 1
			
			try {
				# Attempt to retrieve fallback driver packages from ConfigMgr WebService
				$FallbackDriverPackages = Get-AdminServiceItem -Resource "/SMS_Package?`$filter=contains(Name,'Driver Fallback Package')$($Script:PackageSiteCodeFilter)" | Where-Object {
					$_.Name -notmatch "Pilot" -and $_.Name -notmatch "Retired"
				}
				
				if ($FallbackDriverPackages -ne $null) {
					Write-CMLogEntry -Value " - Retrieved a total of '$(($FallbackDriverPackages | Measure-Object).Count)' fallback driver packages from AdminService matching 'Driver Fallback Package' within the name" -Severity 1
					
					# Sort all fallback driver package objects by package name property
					$FallbackDriverPackages = $FallbackDriverPackages | Sort-Object -Property PackageName
					
					# Filter out driver packages that does not match with the vendor
					Write-CMLogEntry -Value " - Filtering fallback driver package results to detected computer manufacturer: $($ComputerData.Manufacturer)" -Severity 1
					$FallbackDriverPackages = $FallbackDriverPackages | Where-Object {
						$_.Manufacturer -like $ComputerData.Manufacturer
					}
					
					foreach ($DriverPackageItem in $FallbackDriverPackages) {
						# Construct custom object to hold values for current driver package properties used for matching with current computer details
						$DriverPackageDetails = [PSCustomObject]@{
							PackageName = $DriverPackageItem.Name
							PackageID = $DriverPackageItem.PackageID
							DateCreated = ConvertTo-PackageSourceDate -Value $DriverPackageItem.SourceDate
							Manufacturer = $DriverPackageItem.Manufacturer
							OSName = $null
							Architecture = $null
						}
						
						# Add driver package OS architecture details to custom driver package details object
						if ($DriverPackageItem.Name -match "^.*(?<Architecture>(x86|x64)).*") {
							$DriverPackageDetails.Architecture = $Matches.Architecture
						}
						
						# Add driver package OS name details to custom driver package details object
						if ($DriverPackageItem.Name -match "^.*Windows.*(?<OSName>(10|11)).*") {
							$DriverPackageDetails.OSName = -join @("Windows ", $Matches.OSName)
						}
						
						# Set counters for logging output of how many matching checks was successfull
						$DetectionCounter = 0
						$DetectionMethodsCount = 2
						
						Write-CMLogEntry -Value "[DriverPackageFallback:$($DriverPackageItem.PackageID)]: Processing fallback driver package with $($DetectionMethodsCount) detection methods: $($DriverPackageItem.PackageName)" -Severity 1

						# Attempt to match against OS name
						$OSNameDetectionResult = Confirm-OSName -DriverPackageInput $DriverPackageDetails.OSName -OSImageData $OSImageData
						if ($OSNameDetectionResult -eq $true) {
							# Increase detection counter since OS name detection was successful
							$DetectionCounter++
							
							$OSArchitectureDetectionResult = Confirm-Architecture -DriverPackageInput $DriverPackageDetails.Architecture -OSImageData $OSImageData
							if ($OSArchitectureDetectionResult -eq $true) {
								# Increase detection counter since OS architecture detection was successful
								$DetectionCounter++
								
								# Match found for all critiera including OS version
								Write-CMLogEntry -Value "[DriverPackageFallback:$($DriverPackageItem.PackageID)]: Fallback driver package was created on: $($DriverPackageDetails.DateCreated)" -Severity 1
								Write-CMLogEntry -Value "[DriverPackageFallback:$($DriverPackageItem.PackageID)]: Match found for fallback driver package with $($DetectionCounter)/$($DetectionMethodsCount) checks, adding to list for post-processing of matched fallback driver packages" -Severity 1
								
								# Add custom driver package details object to list of fallback driver packages for post-processing
								$DriverPackageList.Add($DriverPackageDetails) | Out-Null
							}
						}
					}
				}
				else {
					if ($Script:AllowNoDriverPackageEnabled) {
						Write-CMLogEntry -Value " - Retrieved a total of '0' fallback driver packages from AdminService matching operational mode: $($OperationalMode)" -Severity 2
					}
					else {
						Write-CMLogEntry -Value " - Retrieved a total of '0' fallback driver packages from AdminService matching operational mode: $($OperationalMode)" -Severity 3

						# Throw terminating error
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
				}
			}
			catch [System.Exception] {
				Write-CMLogEntry -Value " - An error occurred while attempting to retrieve a list of available fallback driver packages from AdminService endpoint. Error message: $($_.Exception.Message)" -Severity 3
				
				# Throw terminating error				
				$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
			}
		}
		else {
			Write-CMLogEntry -Value " - Fallback driver package process will not continue since a matching driver package was already found" -Severity 1
			$Script:SkipFallbackDriverPackageValidation = $true
		}
	}
	
	function Confirm-OSVersion {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the OS version value from the driver package object.")]
			[ValidateNotNullOrEmpty()]
			[string]$DriverPackageInput,
			
			[parameter(Mandatory = $true, HelpMessage = "Specify the computer data object.")]
			[ValidateNotNullOrEmpty()]
			[PSCustomObject]$OSImageData,
			
			[parameter(Mandatory = $false, HelpMessage = "Set to True to check for drivers packages that matches earlier versions of Windows than what's detected from web service call.")]
			[ValidateNotNullOrEmpty()]
			[bool]$OSVersionFallback = $false
		)
		if ($OSVersionFallback -eq $true) {
			# Attempt to convert 2XHX build version into digit, 2XH1 into 2X05 and 2XH2 into 2X10 for simplified version comparison
			$DriverPackageInputConversion = $DriverPackageInput.Replace("H1", "05").Replace("H2", 10)
			$OSImageDataVersionConversion = $OSImageData.Version.Replace("H1", "05").Replace("H2", 10)

			if ([int]$DriverPackageInputConversion -lt [int]$OSImageDataVersionConversion) {
				# OS version match found where driver package input was less than input from OSImageData version
				Write-CMLogEntry -Value " - Matched operating system version: $($DriverPackageInput)" -Severity 1
				return $true
			}
			else {
				# OS version match was not found
				return $false
			}
		}
		else {
			if ($DriverPackageInput -eq $OSImageData.Version) {
				# OS version match found
				Write-CMLogEntry -Value " - Matched operating system version: $($OSImageData.Version)" -Severity 1
				return $true
			}
			else {
				# OS version match was not found
				return $false
			}
		}
	}
	
	function Confirm-Architecture {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the Architecture value from the driver package object.")]
			[ValidateNotNullOrEmpty()]
			[string]$DriverPackageInput,
			
			[parameter(Mandatory = $true, HelpMessage = "Specify the computer data object.")]
			[ValidateNotNullOrEmpty()]
			[PSCustomObject]$OSImageData
		)
		if ($DriverPackageInput -eq $OSImageData.Architecture) {
			# OS architecture match found
			Write-CMLogEntry -Value " - Matched operating system architecture: $($OSImageData.Architecture)" -Severity 1
			return $true
		}
		else {
			# OS architecture match was not found
			Write-CMLogEntry -Value " - Could not match operating system architecture: $($OSImageData.Architecture)" -Severity 2
			return $false
		}
	}
	
	function Confirm-OSName {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the OS name value from the driver package object.")]
			[ValidateNotNullOrEmpty()]
			[string]$DriverPackageInput,
			
			[parameter(Mandatory = $true, HelpMessage = "Specify the computer data object.")]
			[ValidateNotNullOrEmpty()]
			[PSCustomObject]$OSImageData
		)
		if ($DriverPackageInput -eq $OSImageData.Name) {
			# OS name match found
			Write-CMLogEntry -Value " - Matched operating system name: $($OSImageData.Name)" -Severity 1
			return $true
		}
		else {
			# OS name match was not found
			Write-CMLogEntry -Value " - Could not matched operating system name: $($OSImageData.Name)" -Severity 2
			return $false
		}
	}
	
	function Confirm-ComputerModel {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the computer model value from the driver package object.")]
			[ValidateNotNullOrEmpty()]
			[string]$DriverPackageInput,
			
			[parameter(Mandatory = $true, HelpMessage = "Specify the computer data object.")]
			[ValidateNotNullOrEmpty()]
			[PSCustomObject]$ComputerData
		)
		# Construct custom object for return value
		# SystemSKUValue is included so that packages matched via the computer model fallback
		# carry the same SystemSKU identity as packages matched directly by SystemSKU. This keeps
		# the post-processing list consistent and prevents same-device packages from being treated
		# as having 'different SystemSKU values' in Confirm-DriverPackageList.
		$ModelDetectionResult = [PSCustomObject]@{
			Detected = $null
			SystemSKUValue = $null
		}
		
		if ($DriverPackageInput -eq $ComputerData.Model) {
			# Computer model match found
			Write-CMLogEntry -Value " - Matched computer model: $($ComputerData.Model)" -Severity 1
			
			# Set properties for custom object for return value
			$ModelDetectionResult.Detected = $true
			$ModelDetectionResult.SystemSKUValue = $ComputerData.SystemSKU
			
			return $ModelDetectionResult
		}
		else {
			# Computer model match was not found
			# Set properties for custom object for return value
			$ModelDetectionResult.Detected = $false
			$ModelDetectionResult.SystemSKUValue = ""
			
			return $ModelDetectionResult
		}
	}
	
	function Confirm-SystemSKU {
		param(
			[parameter(Mandatory = $true, HelpMessage = "Specify the SystemSKU value from the driver package object.")]
			[ValidateNotNullOrEmpty()]
			[string]$DriverPackageInput,
			
			[parameter(Mandatory = $true, HelpMessage = "Specify the computer data object.")]
			[ValidateNotNullOrEmpty()]
			[PSCustomObject]$ComputerData
		)
		
		# Handle multiple SystemSKU's from driver package input and determine the proper delimiter
		if ($DriverPackageInput -match ",") {
			$SystemSKUDelimiter = ","
		}
		if ($DriverPackageInput -match ";") {
			$SystemSKUDelimiter = ";"
		}
		
		# Remove any space characters from driver package input data, replace them with a comma instead and ensure there's no duplicate entries
		$DriverPackageInputArray = $DriverPackageInput.Replace(" ", ",").Split($SystemSKUDelimiter) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique
		
		# Construct custom object for return value
		$SystemSKUDetectionResult = [PSCustomObject]@{
			Detected = $null
			SystemSKUValue = $null
		}

		# Panasonic: the catalog lists a model ID such as FZ55-3, and the board reports that ID followed by a
		# variant letter (MS_SystemInformation.BaseBoardProduct FZ55-3H; Panasonic publishes the pairs, and every
		# board is its ID plus 'H'). Panasonic's own detection rules and the Driver Automation Tool's Intune scripts
		# both test whether the board contains the ID, whereas the checks below test whether the package input
		# contains the board, so they never matched. A board matches an ID it equals, or that ID followed by
		# letters only, so FZ55-1 cannot claim an FZ55-10 board and a bare FZ55 cannot claim every generation
		# (DriverAutomationTool issue #980). The input is tokenised here because the split below leaves a
		# leading comma on a single ID.
		if (($ComputerData.Manufacturer -eq "Panasonic") -and (-not [string]::IsNullOrEmpty($ComputerData.SystemSKU))) {
			$PanasonicModelIDs = $DriverPackageInput -split "[,;\s]+" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
			foreach ($PanasonicModelID in $PanasonicModelIDs) {
				if ($ComputerData.SystemSKU -match ("^" + [regex]::Escape($PanasonicModelID) + "[A-Za-z]*$")) {
					Write-CMLogEntry -Value " - Matched SystemSKU: $($ComputerData.SystemSKU) (Panasonic model ID: $($PanasonicModelID))" -Severity 1

					# The device value is returned, as the single SystemSKU match does, so every package matched
					# for this device carries the same value into Confirm-DriverPackageList
					$SystemSKUDetectionResult.SystemSKUValue = $ComputerData.SystemSKU
					$SystemSKUDetectionResult.Detected = $true

					return $SystemSKUDetectionResult
				}
			}
		}

		# Attempt to determine if the driver package input matches with the computer data input and account for multiple SystemSKU's by separating them with the detected delimiter
		if (-not ([string]::IsNullOrEmpty($SystemSKUDelimiter))) {
			# Construct table for keeping track of matched SystemSKU items
			$SystemSKUTable = @{
			}
			
			# Attempt to match for each SystemSKU item based on computer data input
			foreach ($SystemSKUItem in $DriverPackageInputArray) {
				if ((-not([string]::IsNullOrEmpty($ComputerData.SystemSKU))) -and ($ComputerData.SystemSKU -eq $SystemSKUItem)) {
					# Add key value pair with match success
					$SystemSKUTable.Add($SystemSKUItem, $true)
					
					# Set custom object property with SystemSKU value that was matched on the detection result object
					$SystemSKUDetectionResult.SystemSKUValue = $SystemSKUItem
				}
				else {
					# Add key value pair with match failure
					$SystemSKUTable.Add($SystemSKUItem, $false)
				}
			}
			
			# Check if table contains a matched SystemSKU
			if ($SystemSKUTable.Values -contains $true) {
				# SystemSKU match found based upon multiple items detected in computer data input
				Write-CMLogEntry -Value " - Matched SystemSKU: $($ComputerData.SystemSKU)" -Severity 1
				
				# Set custom object property that SystemSKU value that was matched on the detection result object
				$SystemSKUDetectionResult.Detected = $true
				
				return $SystemSKUDetectionResult
			}
			else {
				# SystemSKU match was not found based upon multiple items detected in computer data input
				# Set properties for custom object for return value
				$SystemSKUDetectionResult.SystemSKUValue = ""
				$SystemSKUDetectionResult.Detected = $false
				
				return $SystemSKUDetectionResult
			}
		}
		elseif ((-not ([string]::IsNullOrEmpty($ComputerData.SystemSKU))) -and ($DriverPackageInput -match [regex]::Escape($ComputerData.SystemSKU.Replace("(", "").Replace(")", "")))) {
			# Escaped, as the plus sign in Surface_Pro_7+_1960 is part of the value and not a pattern. Parentheses are removed
			# because Confirm-DriverPackage has removed them from the package input
			# SystemSKU match found based upon single item detected in computer data input
			Write-CMLogEntry -Value " - Matched SystemSKU: $($ComputerData.SystemSKU)" -Severity 1
			
			# Set properties for custom object for return value
			$SystemSKUDetectionResult.SystemSKUValue = $ComputerData.SystemSKU
			$SystemSKUDetectionResult.Detected = $true
			
			return $SystemSKUDetectionResult
		}
		elseif ((-not ([string]::IsNullOrEmpty($ComputerData.FallbackSKU))) -and ($DriverPackageInput -match $ComputerData.FallbackSKU)) {
			# SystemSKU match found using FallbackSKU value using detection method OEMString, this should only be valid for Dell
			Write-CMLogEntry -Value " - Matched SystemSKU: $($ComputerData.FallbackSKU)" -Severity 1
			
			# Set properties for custom object for return value
			$SystemSKUDetectionResult.SystemSKUValue = $ComputerData.FallbackSKU
			$SystemSKUDetectionResult.Detected = $true
			
			return $SystemSKUDetectionResult
		}
		else {
			# None of the above methods worked to match SystemSKU from driver package input with computer data input
			# Set properties for custom object for return value
			$SystemSKUDetectionResult.SystemSKUValue = ""
			$SystemSKUDetectionResult.Detected = $false
			
			return $SystemSKUDetectionResult
		}
	}
	
	function Invoke-DriverPackageMatching {
		param(
			[parameter(Mandatory = $false, HelpMessage = "Set to True to check for drivers packages that matches earlier versions of Windows than what's detected from admin service call.")]
			[bool]$OSVersionFallback = $false
		)
		# Only happens with AllowNoDriverPackage, as Get-DriverPackages otherwise stops the run. The second
		# call for OSVersionFallback lands here too, and Confirm-DriverPackage does not accept an empty list
		if ($null -eq $DriverPackages) {
			Write-CMLogEntry -Value " - No driver packages were retrieved, skipping driver package matching" -Severity 2
			return
		}

		# A physical device is matched once, exactly as before
		if ($null -eq $Script:VirtualMachine) {
			Confirm-DriverPackage -ComputerData $ComputerData -OSImageData $OSImageDetails -DriverPackage $DriverPackages -OSVersionFallback $OSVersionFallback
			return
		}

		# A virtual machine tries each package manufacturer in order of preference (hypervisor, then
		# Generic) and stops at the first that matches. Called once for the target OS version and again
		# for OSVersionFallback, so both are tried at the target version before either at an earlier one.
		foreach ($PackageManufacturer in $Script:VirtualMachine.PackageManufacturers) {
			$PackageScope = if ($PackageManufacturer -eq "Generic") { "generic" } else { "$($PackageManufacturer) specific" }
			Write-CMLogEntry -Value "[VirtualMachine]: Matching $($PackageScope) virtual machine driver packages (Manufacturer: '$($PackageManufacturer)', Model: '$($Script:VirtualMachine.Model)')" -Severity 1
			$ComputerData.Manufacturer = $PackageManufacturer
			Confirm-DriverPackage -ComputerData $ComputerData -OSImageData $OSImageDetails -DriverPackage $DriverPackages -OSVersionFallback $OSVersionFallback
			if ($DriverPackageList.Count -ge 1) {
				Write-CMLogEntry -Value "[VirtualMachine]: Matched $($DriverPackageList.Count) $($PackageScope) virtual machine driver package(s)" -Severity 1
				return
			}
			Write-CMLogEntry -Value "[VirtualMachine]: No $($PackageScope) virtual machine driver package matched" -Severity 2
		}

		$ExampleManufacturer = $Script:VirtualMachine.PackageManufacturers[0]
		Write-CMLogEntry -Value "[VirtualMachine]: No virtual machine driver package matched. Create a package with Manufacturer '$($ExampleManufacturer)' and a name such as 'Drivers - $($ExampleManufacturer) $($Script:VirtualMachine.Model) - $($OSImageDetails.Name) $($OSImageDetails.Architecture)', or use Manufacturer 'Generic' for any hypervisor. Physical OEM packages are never used for a virtual machine" -Severity 2
	}

	function Confirm-VirtualMachineDriverPackage {
		[CmdletBinding()]
		param ()

		# Last check before download: whatever path selected the package, a virtual machine only ever
		# installs a package for its hypervisor or a generic virtual machine package
		$SelectedPackage = @($DriverPackageList)[0]
		if (($null -eq $SelectedPackage) -and $Script:AllowNoDriverPackageEnabled) {
			Write-CMLogEntry -Value " - No virtual machine driver package was selected and AllowNoDriverPackage is enabled, so there is nothing to confirm" -Severity 2
			return
		}
		if (($null -eq $SelectedPackage) -or ($SelectedPackage.Manufacturer -notin $Script:VirtualMachine.PackageManufacturers)) {
			Write-CMLogEntry -Value " - Selected driver package '$($SelectedPackage.PackageName)' has manufacturer '$($SelectedPackage.Manufacturer)', which is not a virtual machine package manufacturer ($($Script:VirtualMachine.PackageManufacturers -join ', ')); script execution will be terminated" -Severity 3

			# Throw terminating error
			$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
		}
		Write-CMLogEntry -Value " - Virtual machine driver package confirmed: '$($SelectedPackage.PackageName)' (Manufacturer: '$($SelectedPackage.Manufacturer)', hypervisor: $($Script:VirtualMachine.Hypervisor))" -Severity 1
	}

	function Confirm-DriverPackageList {
		[CmdletBinding()]
		param ()

		switch ($DriverPackageList.Count) {
			0 {
				Write-CMLogEntry -Value " - Amount of driver packages detected by validation process: $($DriverPackageList.Count)" -Severity 2
				
				if ($Script:PSBoundParameters["OSVersionFallback"]) {
					Write-CMLogEntry -Value " - Validation process detected empty list of matched driver packages, however OSVersionFallback switch was passed on the command line" -Severity 2
					Write-CMLogEntry -Value " - Starting re-matching process of driver packages for older Windows versions" -Severity 1
					
					# Attempt to match all drivers packages again but this time where OSVersion from driver packages is lower than what's detected from web service call
					Write-CMLogEntry -Value "[DriverPackageFallback]: Starting driver package OS version fallback matching phase" -Severity 1
					Invoke-DriverPackageMatching -OSVersionFallback $true
					
					if ($DriverPackageList.Count -ge 1) {
						# Sort driver packages descending based on OSVersion, DateCreated properties and select the most recently created one
						$Script:DriverPackageList = $DriverPackageList | Sort-Object -Property OSVersion, DateCreated -Descending | Select-Object -First 1
						
						Write-CMLogEntry -Value " - Selected driver package '$($DriverPackageList[0].PackageID)' with name: $($DriverPackageList[0].PackageName)" -Severity 1
						Write-CMLogEntry -Value " - Successfully completed validation after fallback process and detected a single driver package, script execution is allowed to continue" -Severity 1
						Write-CMLogEntry -Value "[DriverPackageFallback]: Completed driver package OS version fallback matching phase" -Severity 1
					}
					else {
						if ($Script:UseDriverFallbackEnabled) {
							Write-CMLogEntry -Value " - Validation process detected an empty list of matched driver packages, however the UseDriverFallback parameter was specified" -Severity 1
						}
						elseif ($Script:AllowNoDriverPackageEnabled) {
							Write-CMLogEntry -Value " - Validation after fallback process detected an empty list of matched driver packages, however AllowNoDriverPackage is enabled, the run continues without drivers" -Severity 2
						}
						else {
							Write-CMLogEntry -Value " - Validation after fallback process failed with empty list of matched driver packages, script execution will be terminated" -Severity 3
							
							# Throw terminating error							
							$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
						}
					}
				}
				else {
					if ($Script:UseDriverFallbackEnabled) {
						Write-CMLogEntry -Value " - Validation process detected an empty list of matched driver packages, however the UseDriverFallback parameter was specified" -Severity 1
					}
					elseif ($Script:AllowNoDriverPackageEnabled) {
						Write-CMLogEntry -Value " - Validation process detected an empty list of matched driver packages, however AllowNoDriverPackage is enabled, the run continues without drivers" -Severity 2
					}
					else {
						Write-CMLogEntry -Value " - Validation failed with empty list of matched driver packages, script execution will be terminated" -Severity 3
						
						# Throw terminating error						
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
				}
			}
			1 {
				Write-CMLogEntry -Value " - Amount of driver packages detected by validation process: $($DriverPackageList.Count)" -Severity 1
				Write-CMLogEntry -Value " - Successfully completed validation with a single driver package, script execution is allowed to continue" -Severity 1
			}
			default {
				Write-CMLogEntry -Value " - Amount of driver packages detected by validation process: $($DriverPackageList.Count)" -Severity 1
				
				if ($ComputerDetectionMethod -like "SystemSKU") {
					if (($DriverPackageList | Where-Object { $_.SystemSKU -notlike $DriverPackageList[0].SystemSKU }) -eq $null) {
						Write-CMLogEntry -Value " - NOTICE: Computer detection method is currently '$($ComputerDetectionMethod)', and multiple packages have been matched with the same SystemSKU value" -Severity 1
						Write-CMLogEntry -Value " - NOTICE: This is a supported scenario where the vendor use the same driver package for multiple models" -Severity 1
						Write-CMLogEntry -Value " - NOTICE: Validation process will automatically choose the most recently created driver package, even if it means that the computer model names may not match" -Severity 1
						
						# Sort driver packages descending based on DateCreated property and select the most recently created one
						$Script:DriverPackageList = $DriverPackageList | Sort-Object -Property DateCreated -Descending | Select-Object -First 1
						
						Write-CMLogEntry -Value " - Selected driver package '$($DriverPackageList[0].PackageID)' with name: $($DriverPackageList[0].PackageName)" -Severity 1
						Write-CMLogEntry -Value " - Successfully completed validation with multiple detected driver packages, script execution is allowed to continue" -Severity 1
					}
					else {
						# Multiple packages matched with different SystemSKU values - fallback to latest package
						Write-CMLogEntry -Value " - WARNING: Computer detection method is currently '$($ComputerDetectionMethod)', and multiple packages have been matched but with different SystemSKU values" -Severity 2
						Write-CMLogEntry -Value " - WARNING: This is an unexpected scenario - falling back to using the most recently created driver package" -Severity 2
						
						# Sort driver packages descending based on DateCreated property and select the most recently created one
						$Script:DriverPackageList = $DriverPackageList | Sort-Object -Property DateCreated -Descending | Select-Object -First 1
						
						Write-CMLogEntry -Value " - Selected driver package '$($DriverPackageList[0].PackageID)' with name: $($DriverPackageList[0].PackageName)" -Severity 1
						Write-CMLogEntry -Value " - Successfully completed validation with multiple detected driver packages using fallback to latest match, script execution is allowed to continue" -Severity 1
					}
				}
				else {
					Write-CMLogEntry -Value " - NOTICE: Computer detection method is currently '$($ComputerDetectionMethod)', and multiple packages have been matched with the same Model value" -Severity 1
					Write-CMLogEntry -Value " - NOTICE: Validation process will automatically choose the most recently created driver package by the DateCreated property" -Severity 1
					
					# Sort driver packages descending based on DateCreated property and select the most recently created one
					$Script:DriverPackageList = $DriverPackageList | Sort-Object -Property DateCreated -Descending | Select-Object -First 1
					Write-CMLogEntry -Value " - Selected driver package '$($DriverPackageList[0].PackageID)' with name: $($DriverPackageList[0].PackageName)" -Severity 1
				}
			}
		}
	}
	
	function Confirm-FallbackDriverPackageList {
		[CmdletBinding()]
		param ()

		if ($Script:SkipFallbackDriverPackageValidation -eq $false) {
			switch ($DriverPackageList.Count) {
				0 {
					if ($Script:AllowNoDriverPackageEnabled) {
						Write-CMLogEntry -Value " - Amount of fallback driver packages detected by validation process: $($DriverPackageList.Count)" -Severity 2
						Write-CMLogEntry -Value " - Validation detected an empty list of matched fallback driver packages, however AllowNoDriverPackage is enabled, the run continues without drivers" -Severity 2
					}
					else {
						Write-CMLogEntry -Value " - Amount of fallback driver packages detected by validation process: $($DriverPackageList.Count)" -Severity 3
						Write-CMLogEntry -Value " - Validation failed with empty list of matched fallback driver packages, script execution will be terminated" -Severity 3

						# Throw terminating error
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
				}
				1 {
					Write-CMLogEntry -Value " - Amount of fallback driver packages detected by validation process: $($DriverPackageList.Count)" -Severity 1
					Write-CMLogEntry -Value " - Successfully completed validation with a single driver package, script execution is allowed to continue" -Severity 1
				}
				default {
					Write-CMLogEntry -Value " - Amount of fallback driver packages detected by validation process: $($DriverPackageList.Count)" -Severity 1
					Write-CMLogEntry -Value " - NOTICE: Multiple fallback driver packages have been matched, validation process will automatically choose the most recently created fallback driver package by the DateCreated property" -Severity 1
					
					# Sort driver packages descending based on DateCreated property and select the most recently created one
					$Script:DriverPackageList = $DriverPackageList | Sort-Object -Property DateCreated -Descending | Select-Object -First 1
					Write-CMLogEntry -Value " - Selected fallback driver package '$($DriverPackageList[0].PackageID)' with name: $($DriverPackageList[0].PackageName)" -Severity 1
				}
			}
		}
		else {
			Write-CMLogEntry -Value " - Fallback driver package validation process is being skipped since 'SkipFallbackDriverPackageValidation' variable was set to True" -Severity 1
		}
	}
	
	function Invoke-DownloadDriverPackageContent {
		[CmdletBinding()]
		param ()

		Write-CMLogEntry -Value " - Attempting to download content files for matched driver package: $($DriverPackageList[0].PackageName)" -Severity 1
		
		# Depending on current deployment type, attempt to download driver package content
		switch ($Script:PSCmdlet.ParameterSetName) {
			"PreCache" {
				if ($Script:PSBoundParameters["PreCachePath"]) {
					if (-not (Test-Path -Path $Script:PreCachePath)) {
						Write-CMLogEntry -Value " - Attempting to create PreCachePath directory, as it doesn't exist: $($Script:PreCachePath)" -Severity 1
						
						try {
							New-Item -Path $PreCachePath -ItemType Directory -Force -ErrorAction Stop | Out-Null
						}
						catch [System.Exception] {
							Write-CMLogEntry -Value " - Failed to create PreCachePath directory '$($Script:PreCachePath)'. Error message: $($_.Exception.Message)" -Severity 3
							
							# Throw terminating error							
							$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
						}
					}
					
					if (Test-Path -Path $Script:PreCachePath) {
						$DownloadInvocation = Invoke-CMDownloadContent -PackageID $DriverPackageList[0].PackageID -DestinationLocationType "Custom" -DestinationVariableName "OSDDriverPackage" -CustomLocationPath "$($Script:PreCachePath)"
					}
				}
				else {
					$DownloadInvocation = Invoke-CMDownloadContent -PackageID $DriverPackageList[0].PackageID -DestinationLocationType "CCMCache" -DestinationVariableName "OSDDriverPackage"
				}
			}
			default {
				$DownloadInvocation = Invoke-CMDownloadContent -PackageID $DriverPackageList[0].PackageID -DestinationLocationType "Custom" -DestinationVariableName "OSDDriverPackage" -CustomLocationPath "%_SMSTSMDataPath%\DriverPackage"
			}
		}
		
		# If download process was successful, meaning exit code from above function was 0, return the download location path
		if ($DownloadInvocation -eq 0) {
			$DriverPackageContentLocation = $TSEnvironment.Value("OSDDriverPackage01")
			Write-CMLogEntry -Value " - Driver package content files was successfully downloaded to: $($DriverPackageContentLocation)" -Severity 1
			
			# Handle return value for successful download of driver package content files
			return $DriverPackageContentLocation
		}
		elseif ($Script:AllowNoDriverPackageEnabled) {
			# Returns no content location, which is how the main flow knows to skip the install phase
			Write-CMLogEntry -Value " - Driver package content could not be downloaded, however AllowNoDriverPackage is enabled, the run continues without drivers" -Severity 2
			return
		}
		else {
			Write-CMLogEntry -Value " - Driver package content download process returned an unhandled exit code: $($DownloadInvocation)" -Severity 3
			
			# Throw terminating error			
			$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
		}
	}
	
	function Install-DriverPackageContent {
		param (
			[parameter(Mandatory = $true, HelpMessage = "Specify the full local path to the downloaded driver package content.")]
			[ValidateNotNullOrEmpty()]
			[string]$ContentLocation
		)
		# Detect if downloaded driver package content is a compressed archive that needs to be extracted before drivers are installed
		$DriverPackageCompressedFile = Get-ChildItem -Path $ContentLocation -Filter "DriverPackage.*"
		if ($DriverPackageCompressedFile -ne $null) {
			Write-CMLogEntry -Value " - Downloaded driver package content contains a compressed archive with driver content" -Severity 1
			
			# Detect if compressed format is Windows native zip or 7-Zip exe
			switch -wildcard ($DriverPackageCompressedFile.Name) {
				"*.zip" {
					try {
						# Expand compressed driver package archive file
						Write-CMLogEntry -Value " - Attempting to decompress driver package content file: $($DriverPackageCompressedFile.Name)" -Severity 1
						Write-CMLogEntry -Value " - Decompression destination: $($ContentLocation)" -Severity 1
						Expand-ArchiveSafely -Path $DriverPackageCompressedFile.FullName -DestinationPath $ContentLocation
						Write-CMLogEntry -Value " - Successfully decompressed driver package content file" -Severity 1
					}
					catch [System.Exception] {
						Write-CMLogEntry -Value " - Failed to decompress driver package content file. Error message: $($_.Exception.Message)" -Severity 3
						
						# Throw terminating error						
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
					
					try {
						# Remove compressed driver package archive file
						if (Test-Path -Path $DriverPackageCompressedFile.FullName) {
							Remove-Item -Path $DriverPackageCompressedFile.FullName -Force -ErrorAction Stop
						}
					}
					catch [System.Exception] {
						Write-CMLogEntry -Value " - Failed to remove compressed driver package content file after decompression. Error message: $($_.Exception.Message)" -Severity 3
						
						# Throw terminating error						
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
				}
				"*.exe" {
					Write-CMLogEntry -Value " - Attempting to decompress 7-Zip driver package content file: $($DriverPackageCompressedFile.Name)" -Severity 1
					Write-CMLogEntry -Value " - Decompression destination: $($ContentLocation)" -Severity 1
					$ReturnCode = Invoke-Executable -FilePath $DriverPackageCompressedFile.FullName -Arguments "-o`"$($ContentLocation)`" -y"
					
					# Validate 7-Zip driver extraction
					if ($ReturnCode -eq 0) {
						Write-CMLogEntry -Value " - Successfully decompressed 7-Zip driver package content file" -Severity 1
					}
					else {
						Write-CMLogEntry -Value " - An error occurred while decompressing 7-Zip driver package content file. Return code from self-extracing executable: $($ReturnCode)" -Severity 3
						
						# Throw terminating error						
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
				}
				"*.wim" {
					try {
						# Create mount location for driver package WIM file
						$DriverPackageMountLocation = Join-Path -Path $ContentLocation -ChildPath "Mount"
						if (-not (Test-Path -Path $DriverPackageMountLocation)) {
							Write-CMLogEntry -Value " - Creating mount location directory: $($DriverPackageMountLocation)" -Severity 1
							New-Item -Path $DriverPackageMountLocation -ItemType "Directory" -Force | Out-Null
						}
					}
					catch [System.Exception] {
						Write-CMLogEntry -Value " - Failed to create mount location for WIM file. Error message: $($_.Exception.Message)" -Severity 3
						
						# Throw terminating error						
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
					
					try {
						# Expand compressed driver package WIM file
						Write-CMLogEntry -Value " - Attempting to mount driver package content WIM file: $($DriverPackageCompressedFile.Name)" -Severity 1
						Write-CMLogEntry -Value " - Mount location: $($DriverPackageMountLocation)" -Severity 1
						# Read-only: the content is only copied out, and a read-write mount fails on some devices with
						# "You do not have permissions to mount and modify this image" (upstream PR #339)
						Mount-WindowsImage -ImagePath $DriverPackageCompressedFile.FullName -Path $DriverPackageMountLocation -Index 1 -ReadOnly -ErrorAction Stop
						Write-CMLogEntry -Value " - Successfully mounted driver package content WIM file" -Severity 1
						Write-CMLogEntry -Value " - Copying items from mount directory" -Severity 1
						Get-ChildItem -Path $DriverPackageMountLocation | Copy-Item -destination $ContentLocation -Recurse -container
					}
					catch [System.Exception] {
						Write-CMLogEntry -Value " - Failed to mount driver package content WIM file. Error message: $($_.Exception.Message)" -Severity 3
						
						# Throw terminating error						
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
				}
			}
		}
		
		switch ($Script:DeploymentMode) {
			"BareMetal" {
				# Apply drivers recursively from downloaded driver package location
				Write-CMLogEntry -Value " - Attempting to apply drivers using dism.exe located in: $($ContentLocation)" -Severity 1
				
				# Determine driver injection method from parameter input
				switch ($DriverInstallMode) {
					"Single" {
						try {
							Write-CMLogEntry -Value " - DriverInstallMode is currently set to: $($DriverInstallMode)" -Severity 1
							
							# Get driver full path and install each driver seperately
							$DriverINFs = Get-ChildItem -Path $ContentLocation -Recurse -Filter "*.inf" -ErrorAction Stop | Select-Object -Property FullName, Name
							if ($DriverINFs -ne $null) {
								foreach ($DriverINF in $DriverINFs) {
									# Install specific driver
									Write-CMLogEntry -Value " - Attempting to install driver: $($DriverINF.FullName)" -Severity 1
									$ApplyDriverInvocation = Invoke-Executable -FilePath "dism.exe" -Arguments "/Image:$($TSEnvironment.Value('OSDTargetSystemDrive'))\ /Add-Driver /Driver:`"$($DriverINF.FullName)`""
									
									# Validate driver injection
									if ($ApplyDriverInvocation -eq 0) {
										Write-CMLogEntry -Value " - Successfully installed driver using dism.exe" -Severity 1
									}
									else {
										Write-CMLogEntry -Value " - An error occurred while installing driver. Continuing with warning code: $($ApplyDriverInvocation). See DISM.log for more details" -Severity 2
									}
								}
							}
							else {
								Write-CMLogEntry -Value " - An error occurred while enumerating driver paths, downloaded driver package does not contain any INF files" -Severity 3
								
								# Throw terminating error								
								$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
							}
						}
						catch [System.Exception] {
							Write-CMLogEntry -Value " - An error occurred while installing drivers. See DISM.log for more details" -Severity 2
							
							# Throw terminating error							
							$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
						}
					}
					"Recurse" {
						Write-CMLogEntry -Value " - DriverInstallMode is currently set to: $($DriverInstallMode)" -Severity 1
						
						# Apply drivers recursively
						$ApplyDriverInvocation = Invoke-Executable -FilePath "dism.exe" -Arguments "/Image:$($TSEnvironment.Value('OSDTargetSystemDrive'))\ /Add-Driver /Driver:$($ContentLocation) /Recurse"
						
						# Validate driver injection
						if ($ApplyDriverInvocation -eq 0) {
							Write-CMLogEntry -Value " - Successfully installed drivers recursively in driver package content location using dism.exe" -Severity 1
						}
						else {
							Write-CMLogEntry -Value " - An error occurred while installing drivers. Continuing with warning code: $($ApplyDriverInvocation). See DISM.log for more details" -Severity 2
						}
					}
				}
			}
			"OSUpgrade" {
				# For OSUpgrade, don't attempt to install drivers as this is handled by setup.exe when used together with OSDUpgradeStagedContent
				Write-CMLogEntry -Value " - Driver package content downloaded successfully and located in: $($ContentLocation)" -Severity 1
				
				# Set OSDUpgradeStagedContent task sequence variable
				Write-CMLogEntry -Value " - Attempting to set OSDUpgradeStagedContent task sequence variable with value: $($ContentLocation)" -Severity 1
				$TSEnvironment.Value("OSDUpgradeStagedContent") = "$($ContentLocation)"
				Write-CMLogEntry -Value " - Successfully completed driver package staging process" -Severity 1
			}
			"DriverUpdate" {
				# Apply drivers recursively from downloaded driver package location
				Write-CMLogEntry -Value " - Driver package content downloaded successfully, attempting to apply drivers using pnputil.exe located in: $($ContentLocation)" -Severity 1
				$ApplyDriverInvocation = Invoke-Executable -FilePath "powershell.exe" -Arguments "pnputil /add-driver $(Join-Path -Path $ContentLocation -ChildPath '*.inf') /subdirs /install | Out-File -FilePath (Join-Path -Path $($LogsDirectory) -ChildPath 'Install-Drivers.txt') -Force"
				Write-CMLogEntry -Value " - Successfully installed drivers" -Severity 1
			}
			"PreCache" {
				# Driver package content downloaded successfully, log output and exit script
				Write-CMLogEntry -Value " - Driver package content successfully downloaded and pre-cached to: $($ContentLocation)" -Severity 1
			}
		}
		
		# Cleanup potential compressed driver package content
		if ($DriverPackageCompressedFile -ne $null) {
			switch -wildcard ($DriverPackageCompressedFile.Name) {
				"*.wim" {
					try {
						# Attempt to dismount compressed driver package content WIM file
						Write-CMLogEntry -Value " - Attempting to dismount driver package content WIM file: $($DriverPackageCompressedFile.Name)" -Severity 1
						Write-CMLogEntry -Value " - Mount location: $($DriverPackageMountLocation)" -Severity 1
						Dismount-WindowsImage -Path $DriverPackageMountLocation -Discard -ErrorAction Stop
						Write-CMLogEntry -Value " - Successfully dismounted driver package content WIM file" -Severity 1
					}
					catch [System.Exception] {
						Write-CMLogEntry -Value " - Failed to dismount driver package content WIM file. Error message: $($_.Exception.Message)" -Severity 3
						
						# Throw terminating error						
						$PSCmdlet.ThrowTerminatingError((New-TerminatingErrorRecord))
					}
				}
			}
		}
	}
	
	Write-CMLogEntry -Value "[ApplyDriverPackage]: Apply Driver Package process initiated" -Severity 1
	Write-CMLogEntry -Value " - Script version: 4.3.12" -Severity 1
	if ($PSCmdLet.ParameterSetName -like "Debug") {
		Write-CMLogEntry -Value " - Apply driver package process initiated in debug mode" -Severity 1
	}
	Write-CMLogEntry -Value " - Apply driver package deployment type: $($PSCmdLet.ParameterSetName)" -Severity 1
	Write-CMLogEntry -Value " - Apply driver package operational mode: $($OperationalMode)" -Severity 1
	Write-CMLogEntry -Value " - Endpoint: '$($Endpoint)' | Filter: '$($Filter)' | DriverInstallMode: '$($DriverInstallMode)'" -Severity 1
	Write-CMLogEntry -Value " - Target OS: '$($TargetOSName)' | Version: '$($TargetOSVersion)' | Architecture: '$($TargetOSArchitecture)'" -Severity 1
	Write-CMLogEntry -Value " - UseDriverFallback: $($UseDriverFallback.IsPresent) | OSVersionFallback: $($OSVersionFallback.IsPresent) | AllowVirtualMachine: $($AllowVirtualMachine.IsPresent) | AllowNoDriverPackage: $($AllowNoDriverPackage.IsPresent)" -Severity 1

	# Set script error preference variable
	$ErrorActionPreference = "Stop"

	# Construct array list for matched drivers packages
	$DriverPackageList = New-Object -TypeName "System.Collections.ArrayList"

	# Set initial values that control whether some functions should be executed or not
	$SkipFallbackDriverPackageValidation = $false

	# Set by Get-ComputerSystemType when -AllowVirtualMachine is passed on a virtual machine
	$Script:VirtualMachine = $null
	$Script:UseDriverFallbackEnabled = $UseDriverFallback.IsPresent

	try {
		Write-CMLogEntry -Value "[PrerequisiteChecker]: Starting environment prerequisite checker" -Severity 1

		# Determine the deployment type mode for driver package installation
		Get-DeploymentType

		# Stop now if OSVersionFallback was passed without a target version to fall back from
		Test-OSVersionFallbackTarget

		# Determine the site code that driver packages must have been created at, if any
		Get-PackageSiteCode

		# Determine if the run may finish without drivers when no driver package is available
		Get-AllowNoDriverPackage

		# Determine if running on supported computer system type
		Get-ComputerSystemType

		# Driver fallback packages are keyed to physical OEMs; for a virtual machine the generic virtual
		# machine package takes that role, so a run with no match fails rather than installing one
		if (($null -ne $Script:VirtualMachine) -and $Script:UseDriverFallbackEnabled) {
			Write-CMLogEntry -Value " - UseDriverFallback is ignored for virtual machines; a generic virtual machine driver package (Manufacturer 'Generic') is used when no package for the hypervisor matches" -Severity 2
			$Script:UseDriverFallbackEnabled = $false
		}

		# Determine if running on supported operating system version
		Get-OperatingSystemVersion
		
		# Determine computer manufacturer, model, SystemSKU and FallbackSKU
		$ComputerData = Get-ComputerData
		
		# Validate required computer details have successfully been gathered from WMI
		Test-ComputerDetails -InputObject $ComputerData

		# Make what the device reported available to later steps, such as a custom error dialog, including when no
		# driver package matches (ModernDriverManagement issue #347)
		if ($PSCmdLet.ParameterSetName -notlike "Debug") {
			Set-TSVariableList -Variables ([ordered]@{
				MDMDetectedManufacturer = $ComputerData.Manufacturer
				MDMDetectedModel = $ComputerData.Model
				MDMDetectedSystemSKU = $ComputerData.SystemSKU
			})
		}

		# Determine the computer detection method to be used for matching against driver packages
		$ComputerDetectionMethod = Set-ComputerDetectionMethod

		Write-CMLogEntry -Value "[PrerequisiteChecker]: Completed environment prerequisite checker" -Severity 1
		
		if ($Script:PSCmdLet.ParameterSetName -notlike "XMLPackage") {
			Write-CMLogEntry -Value "[AdminService]: Starting AdminService endpoint phase" -Severity 1
			
			# Detect AdminService endpoint type
			Get-AdminServiceEndpointType
			
			# Determine if required values to connect to AdminService are provided
			Test-AdminServiceData
			
			# Determine the AdminService endpoint URL based on endpoint type
			Set-AdminServiceEndpointURL
			
			# Construct PSCredential object for AdminService authentication, this is required for both endpoint types
			Get-AuthCredential
			
			# Attempt to retrieve an authentication token for external AdminService endpoint connectivity
			# This will only execute when the endpoint type has been detected as External, which means that authentication is needed against the Cloud Management Gateway
			if ($Script:AdminServiceEndpointType -like "External") {
				Get-AuthToken
			}
			
			Write-CMLogEntry -Value "[AdminService]: Completed AdminService endpoint phase" -Severity 1
		}
		
		Write-CMLogEntry -Value "[DriverPackage]: Starting driver package retrieval using method: $($Script:PackageSource)" -Severity 1
		
		# Retrieve available driver packages from web service
		$DriverPackages = Get-DriverPackages
		
		# Determine the OS image version and architecture values based upon parameter input
		$OSImageDetails = Get-OSImageDetails
		
		Write-CMLogEntry -Value "[DriverPackage]: Starting driver package matching phase" -Severity 1
		
		# Match detected driver packages from web service call with computer details and OS image details gathered previously
		Invoke-DriverPackageMatching
		
		Write-CMLogEntry -Value "[DriverPackage]: Completed driver package matching phase" -Severity 1
		Write-CMLogEntry -Value "[DriverPackageValidation]: Starting driver package validation phase" -Severity 1
		
		# Validate that at least one driver package was matched against computer data
		# Check if multiple driver packages were detected and ensure the most recent one by sorting after the DateCreated property from original AdminService call
		Confirm-DriverPackageList
		
		Write-CMLogEntry -Value "[DriverPackageValidation]: Completed driver package validation phase" -Severity 1
		
		# Handle UseDriverFallback parameter if it was passed on the command line and attempt to detect if there's any available fallback packages
		# This function will only run in the case that the parameter UseDriverFallback was specified and if the $DriverPackageList is empty at the point of execution
		if ($Script:UseDriverFallbackEnabled) {
			Write-CMLogEntry -Value "[DriverPackageFallback]: Starting fallback driver package detection phase" -Severity 1
			
			# Match detected fallback driver packages from web service call with computer details and OS image details
			Confirm-FallbackDriverPackage -ComputerData $ComputerData -OSImageData $OSImageDetails
			
			Write-CMLogEntry -Value "[DriverPackageFallback]: Completed fallback driver package detection phase" -Severity 1
			Write-CMLogEntry -Value "[DriverPackageFallbackValidation]: Starting fallback driver package validation phase" -Severity 1
			
			# Validate that at least one fallback driver package was matched against computer data
			Confirm-FallbackDriverPackageList
			
			Write-CMLogEntry -Value "[DriverPackageFallbackValidation]: Completed fallback driver package validation phase" -Severity 1
		}

		# A virtual machine only ever installs a package for its hypervisor or a generic one
		if ($null -ne $Script:VirtualMachine) {
			Confirm-VirtualMachineDriverPackage
		}

		# At this point, the code below here is not allowed to be executed in debug mode, as it requires access to the Microsoft.SMS.TSEnvironment COM object
		if ($PSCmdLet.ParameterSetName -notlike "Debug") {
			# Without AllowNoDriverPackage every empty list path has already stopped the run. Testing it here too
			# means an empty list that gets here some other way still fails at the download, as it always has
			if ((@($DriverPackageList).Count -eq 0) -and $Script:AllowNoDriverPackageEnabled) {
				Write-CMLogEntry -Value " - No driver package is available for this device and AllowNoDriverPackage is enabled, skipping the download and install phases. No drivers were installed" -Severity 2
				Write-CMLogEntry -Value " - Setting task sequence variable MDMDriverPackageSkipped to: True" -Severity 1
				$TSEnvironment.Value("MDMDriverPackageSkipped") = "True"
			}
			else {
				# Name the selected package for later steps, and show the device and package in the progress window
				# (ModernDriverManagement issue #347). Neither stops the run if the list is somehow empty here
				$SelectedDriverPackage = @($DriverPackageList)[0]
				if ($null -ne $SelectedDriverPackage) {
					Set-TSVariableList -Variables ([ordered]@{
						MDMDriverPackageID = $SelectedDriverPackage.PackageID
						MDMDriverPackageName = $SelectedDriverPackage.PackageName
						MDMDriverPackageVersion = $SelectedDriverPackage.PackageVersion
					})
				}
				Show-TSProgressMessage -Message (Get-DriverPackageProgressMessage -Phase "Download" -ComputerData $ComputerData -DriverPackage $SelectedDriverPackage) -Step 0 -MaxStep 2

				Write-CMLogEntry -Value "[DriverPackageDownload]: Starting driver package download phase" -Severity 1

				# Attempt to download the matched driver package content files from distribution point
				$DriverPackageContentLocation = Invoke-DownloadDriverPackageContent

				Write-CMLogEntry -Value "[DriverPackageDownload]: Completed driver package download phase" -Severity 1

				if ([string]::IsNullOrEmpty($DriverPackageContentLocation) -and $Script:AllowNoDriverPackageEnabled) {
					Write-CMLogEntry -Value " - Driver package content is not available and AllowNoDriverPackage is enabled, skipping the install phase. No drivers were installed" -Severity 2
					Write-CMLogEntry -Value " - Setting task sequence variable MDMDriverPackageSkipped to: True" -Severity 1
					$TSEnvironment.Value("MDMDriverPackageSkipped") = "True"
				}
				else {
					# Shown again for the install, as the download may have replaced the message with its own progress
					Show-TSProgressMessage -Message (Get-DriverPackageProgressMessage -Phase "Install" -ComputerData $ComputerData -DriverPackage $SelectedDriverPackage) -Step 1 -MaxStep 2

					Write-CMLogEntry -Value "[DriverPackageInstall]: Starting driver package install phase" -Severity 1

					# Depending on deployment type, take action accordingly when applying the driver package files
					Install-DriverPackageContent -ContentLocation $DriverPackageContentLocation

					Write-CMLogEntry -Value "[DriverPackageInstall]: Completed driver package install phase" -Severity 1
				}
			}
		}
		else {
			# Debug mode has no task sequence, so it logs the progress window message a real run would show
			$DebugProgressMessage = Get-DriverPackageProgressMessage -Phase "Download" -ComputerData $ComputerData -DriverPackage (@($DriverPackageList)[0])
			if (-not [string]::IsNullOrEmpty($DebugProgressMessage)) {
				Write-CMLogEntry -Value " - Progress window message a task sequence run would show: $($DebugProgressMessage)" -Severity 1
			}
			Write-CMLogEntry -Value " - Script has successfully completed debug mode" -Severity 1
		}
	}
	catch [System.Exception] {
		# Additional error details
		Write-CMLogEntry -Value "$($Error[0].Exception.Message)" -Severity 3

		# Main try-catch block warning message
		Write-CMLogEntry -Value "[ApplyDriverPackage]: Apply Driver Package process failed, please refer to previous error or warning messages" -Severity 3
		
		# Main try-catch block was triggered, this should cause the script to fail with exit code 1
		exit 1
	}
}
End {
	if ($PSCmdLet.ParameterSetName -notlike "Debug") {
		# Reset OSDDownloadContent.exe dependant variables for further use of the task sequence step
		Invoke-CMResetDownloadContentVariables
	}
	
	# Write final output to log file
	Write-CMLogEntry -Value "[ApplyDriverPackage]: Completed Apply Driver Package process" -Severity 1
}