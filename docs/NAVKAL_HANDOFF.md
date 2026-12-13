# MaxxForce DT programming worksheet

DieselCairn exports a job for operator comparison. NavKal runs separately on Windows and controls physical programming. The assistant sends no commands to the vehicle and imports no tuning files. No direct programming API has been validated. A matching operator report cannot establish that a write succeeded.

## Before service

Confirm the installed engine and controller against the applicable OEM procedure. For 2007–2009 MaxxForce engines, [International bulletin IK2600282](https://static.nhtsa.gov/odi/tsbs/2025/MC-11019110-0001.pdf) describes use of both J1708 and J1939 by NavKal. Confirm the supported adapter, software access, calibration eligibility, power requirements and recovery procedure with the manufacturer. Installation in a VM does not establish hardware or programming support.

## Use the worksheet

1. In Vehicle profile, enter the VIN, engine serial, actual ECM serial and current calibration ID from the vehicle. The VIN check only validates length and character set.
2. In Flash Studio choose Engine ECM. Enter the intended OEM calibration ID and export the worksheet. Keep the view open. Changing the profile or target, leaving the view or exporting again can replace the active job.
3. Transfer the worksheet and [Windows companion](../scripts/NavKalWorksheet.ps1) privately to the service computer. Store the files outside Git. In the folder with both files, use PowerShell.

   ```powershell
   .\NavKalWorksheet.ps1 -Worksheet .\DieselCairn-NavKal-Job.json -ValidateOnly
   .\NavKalWorksheet.ps1 -Worksheet .\DieselCairn-NavKal-Job.json -LaunchNavKal
   ```

4. If the Start menu has no unique NavKal entry, open the installed OEM program yourself and omit the launch switch. Compare the observed identity and offered calibration. Stop on any mismatch. Use the manufacturer's service process in NavKal. The worksheet cannot detect an interruption or direct recovery.
5. After service, record a fresh identification read and save the fault scan separately. Return the generated report to **Compare report**. The report contains manual observations. It has no digital signature or independent hardware verification.

Default exports contain identifiers. Git ignores only the default filenames and the private-flash folder. Keep real records outside shared folders, chat prompts, commits and release bundles.

## Test without hardware

Run `DIESELCAIRN_PWSH="$(command -v pwsh)" swift test` on macOS with PowerShell installed. The integration test uses synthetic input, skips Windows launch and checks rejection of identity mismatch, missing scan acknowledgment and duplicate output.
