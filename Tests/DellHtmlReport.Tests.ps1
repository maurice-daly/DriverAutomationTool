<#
    Tests for the HTML report of a Dell support page build (ConvertTo-DATDellReportHtml and
    Export-DATDellDriverSourceHtml): the colors of the source cells, the rows the filter hides, the
    counts, the encoding of every text, and that the page fetches nothing.
    Plain PowerShell, no Pester needed. Runs in Windows PowerShell 5.1 and PowerShell 7:
        powershell -NoProfile -File .\Tests\DellHtmlReport.Tests.ps1
    The rows are taken from the reports of the Latitude 7450 and Precision 7680 (December 2026).
#>
$ErrorActionPreference = 'Stop'
$psm1 = Join-Path $PSScriptRoot '..\Driver Automation Tool\Modules\DriverAutomationToolCore\DriverAutomationToolCore.psm1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $psm1), [ref]$null, [ref]$null)
$needed = 'ConvertTo-DATDellReportHtml', 'Export-DATDellDriverSourceHtml', 'ConvertTo-DATDellReportRow', 'ConvertTo-DATDellReportDate'
foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($needed -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}

$script:failed = 0
$script:Log = [System.Collections.Generic.List[string]]::new()
function Write-DATLogEntry { param($Value, $Severity) $script:Log.Add("$Value") }
function Assert-That([bool]$Condition, [string]$What) {
    if ($Condition) { Write-Host "  ok    $What" } else { Write-Host "  FAIL  $What" -ForegroundColor Red; $script:failed++ }
}
function New-Row([hashtable]$Values) {
    $row = [ordered]@{ Category = 'Test'; Driver = ''; Result = ''; Match_Driver = ''; Match_Newest = '' }
    foreach ($s in 'DCU', 'SupportPage', 'DriverPack') { foreach ($n in 'Id', 'Version', 'ReleaseDate', 'Type') { $row["${s}_$n"] = '' } }
    foreach ($n in 'Included_Id', 'Included_Version', 'Included_ReleaseDate', 'Included_File', 'Note', 'FileKey') { $row[$n] = '' }
    foreach ($k in $Values.Keys) { $row[$k] = $Values[$k] }
    [pscustomobject]$row
}
function New-HwRow($Id, $Source, $Release, $Inf, $Version, $Included = 'Yes') {
    [pscustomobject]@{ HardwareId = $Id; Source = $Source; Release_Id = $Release; Inf = $Inf; Inf_Version = $Version; Inf_Date = '2026-01-01'; Included = $Included }
}
# The states of the driver pack, DCU and support page cells of a driver's row, and the row's class
function Get-RowState([string]$Html, [string]$Driver) {
    $m = [regex]::Match($Html, '<tr class="([^"]*)"><td>[^<]*</td><td>' + [regex]::Escape($Driver) + '(?:(?!</tr>)[\s\S])*</tr>')
    if (-not $m.Success) { return 'no such row' }
    "$(@([regex]::Matches($m.Value, '<td class="cell (\w+)">') | ForEach-Object { $_.Groups[1].Value }) -join ',')|$($m.Groups[1].Value)"
}

$rows = @(
    New-Row @{ Category = 'Driver pack'; Driver = 'Latitude-7450-7GMJT_Win11_1.0_A11.exe'; Result = 'Driver pack in DriverPackCatalog'; DriverPack_Id = '7GMJT'; DriverPack_Version = 'A11'; DriverPack_ReleaseDate = '2026-11-06' }
    New-Row @{ Driver = 'Audio'; Result = 'Same release'; DCU_Id = '3VX01'; DCU_Version = '6.0.10029.2, A17'; SupportPage_Id = '3VX01'; SupportPage_Version = '6.0.10029.2, A17'; DriverPack_Id = '5RPCG'; DriverPack_Version = '21.51.46.157'; Included_Id = '3VX01'; Included_Version = '6.0.10029.2, A17' }
    New-Row @{ Driver = 'Sensor'; Result = 'Same release'; DCU_Id = '830GM'; DCU_Version = '3.10'; SupportPage_Id = '830GM'; SupportPage_Version = '3.10'; DriverPack_Id = '830GM'; DriverPack_Version = '5.8.0.4'; Included_Id = '830GM'; Included_Version = '3.10' }
    New-Row @{ Driver = 'Older revision'; Result = 'Same release'; DCU_Id = 'REVIS'; DCU_Version = '2.0'; SupportPage_Id = 'REVIS'; SupportPage_Version = '2.0'; DriverPack_Id = 'REVIS'; DriverPack_Version = '9.1'; Included_Id = 'REVIS'; Included_Version = '2.0' }
    New-Row @{ Driver = 'Chipset'; Result = 'Only on support page - added'; SupportPage_Id = 'C3XRM'; SupportPage_Version = '10.1'; DriverPack_Id = 'TH1TK'; DriverPack_Version = '10.1.57.6'; Included_Id = 'C3XRM'; Included_Version = '10.1' }
    New-Row @{ Driver = 'NPU'; Result = 'Same release'; DCU_Id = 'XX4GT / YVTY2'; DCU_Version = '32.0.100.4239 / 32.0.100.5540'; DCU_ReleaseDate = '2025-01-02 / 2026-03-04'; SupportPage_Id = 'YVTY2'; SupportPage_Version = '32.0.100.5540'; Included_Id = 'YVTY2'; Included_Version = '32.0.100.5540' }
    New-Row @{ Driver = 'Newer in DCU'; Result = 'DCU newer - DCU kept'; DCU_Id = 'NEWER'; DCU_Version = '2'; SupportPage_Id = 'OLDER'; SupportPage_Version = '1'; Included_Id = 'NEWER'; Included_Version = '2' }
    New-Row @{ Driver = 'From the pack'; Result = 'From the driver pack - hardware the package lacks'; DriverPack_Id = 'T43TD'; DriverPack_Version = '2525'; Included_Id = 'T43TD'; Included_Version = '2525' }
    New-Row @{ Driver = 'Old NVIDIA'; Result = 'Same INF files as a newer release - left out'; SupportPage_Id = 'OLDNV'; SupportPage_Version = '1'; Included_Id = '0WMKR' }
    New-Row @{ Driver = '<script>alert("x")</script> & "co"'; Result = 'Only in DCU - kept'; DCU_Id = 'EVIL1'; DCU_Version = '1<b>'; Included_Id = 'EVIL1'; Included_Version = '1<b>'; Note = "PCI\VEN_8086&DEV_7D60 <img src=x> $([char]0xE5)" }
)
$hw = @(
    New-HwRow 'PCI\VEN_8086&DEV_7D60' 'Package' 'T43TD' 'iigd_dch.inf' '32.0.101.8860'
    New-HwRow 'PCI\VEN_8086&DEV_7D60' 'Driver pack' 'T43TD' 'iigd_dch.inf' '32.0.101.8860'
    New-HwRow 'ACPI\INT33E0' 'Driver pack' 'YH9JW' 'ibtuart.inf' '23.1' 'No'
    New-HwRow 'USB\</script><script>alert(1)' 'Package' 'EVIL1' 'a"b\c.inf' '1'
    New-HwRow 'ACPI\SENSOR' 'Package' '830GM' 's.inf' '5.8.0.4'
    New-HwRow 'ACPI\SENSOR' 'Driver pack' '830GM' 's.inf' '5.8.0.4'
    New-HwRow 'ACPI\REVIS' 'Package' 'REVIS' 'r.inf' '10.0'
    New-HwRow 'ACPI\REVIS' 'Driver pack' 'REVIS' 'r.inf' '9.1'
)
$html = ConvertTo-DATDellReportHtml -Rows $rows -HardwareIdRows $hw -Model 'Latitude <7450>' -WindowsVersion 'Windows 11' -Notes @('A note with <b>', '')

Write-Host 'The colors: driver pack, DCU, support page'
Assert-That ((Get-RowState $html 'Audio') -eq 'warn,good,good|') 'an older release in the driver pack is yellow, the packaged release green in both sources'
Assert-That ((Get-RowState $html 'Sensor') -eq 'warn,good,good|same') 'the driver pack''s copy of the packaged release ID is yellow, as its files come from DCU or the support page'
Assert-That ($html -like '*replaced by 830GM (same release ID) from *; INF 5.8.0.4 in the pack, 5.8.0.4 in the package*') 'and says it is replaced by the same release ID, with the INF versions of both'
Assert-That ((Get-RowState $html 'Older revision') -eq 'warn,good,good|' -and $html -like '*the INF files in the pack are older*') 'and the row counts as different when the pack''s INF files are older (9.1 against 10.0, compared as numbers)'
Assert-That ((Get-RowState $html 'Chipset') -eq 'warn,bad,good|') 'a source without the driver is red'
Assert-That ((Get-RowState $html 'NPU') -eq 'bad,good,good|') 'DCU is green when one of its two releases is packaged'
Assert-That ($html -like '*<b>YVTY2</b> 32.0.100.5540<small>packaged &middot; 2026-03-04 &middot; also XX4GT</small>*') 'and shows that release''s own version and date, and names the other'
Assert-That ((Get-RowState $html 'Newer in DCU') -eq 'bad,good,warn|') 'an older release on the support page is yellow'
Assert-That ((Get-RowState $html 'From the pack') -eq 'good,bad,bad|') 'a driver taken from the driver pack is green there'
Assert-That ((Get-RowState $html 'Old NVIDIA') -eq 'bad,bad,warn|out' -and $html -like '*left out, the package has 0WMKR*') 'a release left out is yellow and names the one the package has'

Write-Host 'The counts and the driver pack'
Assert-That ($html -like '*<b>8</b><small>drivers in the package</small>*') 'the driver pack''s own row and the row left out are not counted'
Assert-That ($html -like '*<b>2</b><small>in the driver pack, but replaced*' -and $html -like '*<b>1</b><small>taken from the driver pack*' -and $html -like '*<b>1</b><small>rows left out*') 'replaced, taken from the pack and left out'
Assert-That ($html -like '*<b>7GMJT A11</b><small>driver pack, 2026-11-06</small>*') 'the driver pack with its version and date'

Write-Host 'Every text is encoded'
Assert-That ($html -like '*&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt; &amp; &quot;co&quot;*' -and $html -notlike '*<script>alert*') 'a driver name with markup is shown as text'
Assert-That ($html -like '*1&lt;b&gt;*' -and $html -like '*&lt;img src=x&gt;*' -and $html -notlike '*<img*' -and $html -like '*Latitude &lt;7450&gt;*' -and $html -like '*A note with &lt;b&gt;*') 'also in a version, a note, the model and the build log''s notes'
$m = [regex]::Match($html, '<script type="application/json" id="hwdata">([\s\S]*?)</script>')
$data = $m.Groups[1].Value | ConvertFrom-Json
Assert-That (@($data.ids) -contains 'USB\</script><script>alert(1)' -and @($data.ids).Count -eq 5) 'a hardware ID cannot end the script element, reads back as it was, and is stored once'
$evil = @($data.groups | Where-Object { $_[1] -eq 'EVIL1' })[0]
Assert-That ($evil[2] -eq 'a"b\c.inf' -and $data.ids[$evil[6][0]] -eq 'USB\</script><script>alert(1)') 'a group has its INF file and its IDs'
Assert-That (@($data.groups | Where-Object { $_[5] -eq 'No' }).Count -eq 1) 'and whether the package covers them'

Write-Host 'The page stands alone'
Assert-That ($html -notmatch '(?i)<link|<script[^>]+src=|<img|@import|url\(|https?://|fetch\(|XMLHttpRequest') 'no style, script, image or data is fetched'
$noHw = ConvertTo-DATDellReportHtml -Rows $rows -Model 'X'
Assert-That ($noHw -like '*this build extracted nothing*' -and $noHw -notlike '*<script*') 'without hardware IDs the page says why, and has no script'
Assert-That ((ConvertTo-DATDellReportHtml -Model 'X') -like '*</html>*') 'an empty report is still a page'

Write-Host 'The file'
$dir = Join-Path ([IO.Path]::GetTempPath()) ("DATHtml-" + [guid]::NewGuid().ToString('N'))
New-Item -Path $dir -ItemType Directory -Force | Out-Null
try {
    $path = Export-DATDellDriverSourceHtml -Rows $rows -HardwareIdRows $hw -Model 'X' -CsvPath (Join-Path $dir 'X_Windows11_20261225-004839.csv')
    Assert-That ($path -eq (Join-Path $dir 'X_Windows11_20261225-004839.html') -and (Test-Path -LiteralPath $path)) 'is next to the CSV, with the same name'
    Assert-That ($null -eq (Export-DATDellDriverSourceHtml -Rows $rows -Model 'X' -CsvPath (Join-Path (Join-Path $dir 'missing') 'X.csv')) -and @($script:Log | Where-Object { $_ -like '*Could not write the HTML report*' }).Count -eq 1) 'a file that cannot be written is logged and does not stop the build'
} finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host 'Only with the toggle on'
$build = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-DATDellLatestDriverPackage' }, $false) | Select-Object -First 1
$calls = @($build.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Export-DATDellDriverSourceHtml' }, $true))
$guarded = @($calls | Where-Object {
        $p = $_.Parent; $found = $false
        while ($p -and $p -ne $build) {
            if ($p -is [System.Management.Automation.Language.IfStatementAst] -and "$($p.Clauses[0].Item1.Extent.Text)" -match "'SupportPage'|^\`$merge -and") { $found = $true }
            $p = $p.Parent
        }
        $found
    })
Assert-That ($calls.Count -eq 2 -and $guarded.Count -eq 2) 'the build writes it after the merge and again with the hardware IDs, both inside the support page blocks'

if ($script:failed -gt 0) { Write-Host "$($script:failed) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
