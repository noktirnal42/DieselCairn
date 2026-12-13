# Interactive companion only. No vehicle commands or payload handling.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Worksheet,
    [switch]$ValidateOnly,
    [switch]$LaunchNavKal
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$file = Get-Item -LiteralPath $Worksheet
if ($file.Length -gt 65536) { throw 'Worksheet too large.' }
$job = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
$fields = 'format','id','vin','engineSerial','ecmSerial','currentCalibration','requestedCalibration'
if (Compare-Object $fields @($job.PSObject.Properties.Name) -CaseSensitive) { throw 'Unexpected worksheet fields.' }
foreach ($key in $fields) {
    if ($job.$key -isnot [string] -or $job.$key -cnotmatch '\A[ -~]{1,96}\z' -or $job.$key.Trim() -cne $job.$key) {
        throw "Invalid field $key"
    }
}
if ($job.format -cne 'DieselCairn.NavKal.1' -or $job.vin -cnotmatch '^[A-HJ-NPR-Z0-9]{17}$' -or
    $job.currentCalibration -eq $job.requestedCalibration) { throw 'Invalid update worksheet.' }
$id = [guid]::ParseExact($job.id, 'D')
if ($ValidateOnly) { Write-Output 'Worksheet syntax valid. No hardware checks performed.'; return }
if ($LaunchNavKal) {
    if ($env:OS -ne 'Windows_NT') { throw 'NavKal launch requires Windows.' }
    $apps = @(Get-StartApps | Where-Object { $_.Name -eq 'NavKal' })
    if ($apps.Count -ne 1) { throw 'No unique NavKal Start entry. Launch the installed OEM tool manually and omit -LaunchNavKal.' }
    Start-Process -FilePath "$env:WINDIR\explorer.exe" -ArgumentList ("shell:AppsFolder\" + $apps[0].AppID)
}
function Confirm-ObservedIdentity {
    foreach ($key in 'vin','engineSerial','ecmSerial') {
        if ((Read-Host "Enter observed $key") -cne $job.$key) { throw "Mismatch in $key. Stop and review the target." }
    }
}
Write-Host 'Compare the live OEM identification screen before programming.'
Confirm-ObservedIdentity
if ((Read-Host 'Current calibration ID') -cne $job.currentCalibration) { throw 'Current calibration mismatch.' }
if ((Read-Host 'Calibration ID offered by NavKal') -cne $job.requestedCalibration) { throw 'Offered calibration mismatch.' }
Write-Host 'Use the OEM procedure in NavKal. This worksheet cannot determine compatibility, initiate a write or recover a module.'
if ((Read-Host 'After NavKal reports completion, enter COMPLETE. Otherwise stop here') -cne 'COMPLETE') { throw 'No completion recorded.' }
Write-Host 'Use a fresh post-service identification read.'
Confirm-ObservedIdentity
$observed = Read-Host 'Observed post-service calibration ID'
if ($observed -cne $job.requestedCalibration) { throw 'Post-service calibration mismatch. Follow OEM support guidance.' }
if ((Read-Host 'Enter RECORDED if you saved the post-service fault scan separately') -cne 'RECORDED') { throw 'Missing fault scan.' }
$report = [ordered]@{
    format = 'DieselCairn.NavKal.OperatorReport.1'
    id = $id.ToString()
    vin = $job.vin
    engineSerial = $job.engineSerial
    ecmSerial = $job.ecmSerial
    currentCalibration = $job.currentCalibration
    observedCalibration = $observed
    faultScanRecorded = $true
}
$out = Join-Path $file.DirectoryName "DieselCairn-NavKal-Report-$id.json"
$stream = [IO.File]::Open($out, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
try {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($report | ConvertTo-Json))
    $stream.Write($bytes, 0, $bytes.Length)
} finally { $stream.Dispose() }
Write-Output "Operator report saved to $out"
