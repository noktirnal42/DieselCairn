# Windows x64 VM install log

VM `Windows x64 RP1210` (UTM 5.0.9, Windows 11 Pro 10.0.26300.9457, offline, no hardware attached). Companion to [WINDOWS_X64_VM_PLAN.md](WINDOWS_X64_VM_PLAN.md), which holds the restore points and the list of what remains.

Vendor installers are not in this repository (`archive/` is git-ignored) and none were added or fetched for this document. Hashes below are for identification only. Every file was hash-checked in the guest against `archive/software/*/SHA256SUMS` before running. The raw session log is `archive/vm_exchange/VM_SESSION_LOG.md` (local only).

## Install summary

| Batch | Date | Software | Method / result | Restore point |
|---|---|---|---|---|
| 0 | 2026-12-07 | Windows 11 Pro x64, UTM guest tools 0.1.271 | Offline install; guest tools run from the hash-checked ISO | `clean-os`, `guest-tools` |
| 1 | 2026-12-07 | NEXIQ USB-Link 2 driver 2.8.0.12 | NSIS `/S` as SYSTEM; `wuln2120.inf` in driver store, `NULN2R32` in `RP121032.ini`; VC++ runtimes included; no problem devices | `usblink2-driver` |
| 2 | 2026-12-07 | Drew Tech DLA USB 4.1.183; Noregon Allison Translator 3 driver 2.0.165; Dearborn DR1210 pack (from `Allison_TCM_Reflash_USBNR_v2_20.exe`, which is the DPA4 USB driver installer, not a reflash app) | WiX `/quiet /norestart` exit 0 for the first two; Dearborn run interactively. `RP121032.ini`: NULN2R32, DLAUSB32, DLA332, DR121032. Adapter Validation Tool opens | `rp1210-drivers` |
| 3 | 2026-12-07 | Allison DOC Classic 26.2.0 and DOC Advanced Help 1.5 | Classic bootstrapper run interactively (~30 min under emulation). Standalone `Allison_DOC_Installer_2026.msi` fails 1603/1606 and is not installed. Launch shows a Subscription dialog (needs the owner's Allison HUB account) | `allison-doc` |
| 4 | 2026-12-07 | Navistar/International: SDS, NavKal, ServiceMaxx J1708 and MWM, Navistar and MWM Engine Diagnostics, Diamond Logic Builder, HeRo, TRW ABS, International HABS and IPC 2.12 | `/S /D=<path>` exit 0 for nine; HABS and IPC are AutoIt/WinZip installers clicked through interactively. Payloads under `C:\ProgramData\Navistar\`; no new drivers | `navistar-tools` |
| 5 | 2026-12-08 | Allison Supplementary Files 1.0.2.0 and Allison DOC Offline Troubleshooting Content 2.0.0.0 (ETAS GmbH) | `msiexec /qn /norestart`, both exit 0, after a retry (first attempt never ran because the VM had locked itself) | `allison-content` |
| 6 | 2026-12-08 | NEXIQ eTechnician 2.16 | NSIS `/S` as SYSTEM, exit 0, to `C:\Program Files (x86)\NEXIQ\eTechnician\`; refreshed bundled USB-Link 2 tools; no new driver-store entries; launch not tested | `etechnician` |

## Install details and hashes

- **Batch 1** installer `Nexiq_USBLink2_Driver_2.8.0.12.exe` SHA-256 begins `949b8cff`; Authenticode valid. Driver: `oem14.inf` = `wuln2120.inf` (Jungo, 12.0.0.0, WHCP signed); `wuln2120.sys` in `System32\drivers`; `NULN2R32.dll` in System32 and SysWOW64.
- **Batch 2** `Allison_TCM_Reflash_USBNR_v2_20.exe` SHA-256 begins `41c7aa23` and is identical to `DPA4_DPA4_PLUS_USB_Driver_v2.20.exe`. Installed to `C:\Program Files (x86)\Dearborn Group\DR1210`. Windows Firewall raised a prompt for NEXIQ USB-Link2 Explorer; it was cancelled and inbound Block rules were created.
- **Batch 3** DOC Classic installs to `C:\Program Files (x86)\Allison Transmission Classic\Allison DOC For PC - Service Tool\`. No new drivers; `RP121032.ini` unchanged.
- **Batch 4** Authenticode: HABS, IPC, ServiceMaxx J1708 and SDS valid; Diamond Logic Builder, ServiceMaxx MWM and TRW ABS unsigned; HeRo, MWM Engine Diagnostics, NavKal and Navistar Engine Diagnostics unknown (no CRL access offline). The hash match is the integrity anchor. Launchers point at Navistar's online service endpoint and need an account and network, neither present. SDS payload is `sds.prod.sds-1.34.27.zip`.
- **Batch 5** `AllisonSupplementaryFiles.msi` SHA-256 `c92a056340ec05478a3ba25fd75c723086b3ddc7e50e15611f55a3077fd88db6` (installs to `C:\Program Files (x86)\Allison DOC Advanced Help 1.5\`). `OfflineTroubleShootingContent.msi` SHA-256 `2de6ce75675fa5f03dc663bde546eb19bc05992fff581159364cf4b4e7382a08` (merged into the existing Allison Transmission Classic trees). About 20.9 GB free on C: afterwards.
- **Batch 6** `NEXIQ_eTechnician_2_16_Setup.exe` SHA-256 `7f9dc93fdfde49e4d209bf91e5f869dd950c0d634eeef79797a16163bd2ab82a`; Authenticode valid. Transfer ISO `xfer6-etechnician.iso` SHA-256 begins `3f8570e0`.

## Process notes

- `utmctl exec` runs as SYSTEM in session 0, so GUI installers were run in the owner's session through one-time scheduled tasks, all unregistered after use.
- The VM locks itself on idle. Two installs (batch 5 and the batch 6 smoke test) were affected; an interactive install needs the owner signed in.
- No accounts, subscriptions or activations were entered anywhere. Nothing was written to any device.

## Not installed

The full 5th/6th-gen Allison DOC app (`Allison_DOC_Installer_2026.msi`) needs its own bootstrapper installer, which is not archived, so this is the only archived-tool gap. See §0b of the plan for next steps.
