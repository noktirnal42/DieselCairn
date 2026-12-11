# Windows x64 VM plan (RP1210 / USB-Link 2 testing)

## Status (updated 2026-12-08)

The Windows 11 Pro x64 VM `Windows x64 RP1210` (UTM, offline, unactivated) now has every archived stock tool installed, through NEXIQ eTechnician 2.16 (batch 6). The one thing still missing is the full 5th/6th-generation Allison DOC app, because its bootstrapper installer is not in the archive. No hardware has been attached, so nothing has been tested against a real adapter or module.

- Full per-batch install log with exit codes, install paths and hashes: [WINDOWS_X64_VM_INSTALL_LOG.md](WINDOWS_X64_VM_INSTALL_LOG.md).
- Restore points: see §0 below.
- What remains: see §0b below.
- Decisions in §2 are settled for the VM path.

## Build notes (2026-12-07)

Windows 11 Pro (build 26300.9457) installed offline in UTM VM `Windows x64 RP1210`. The owner created a local account (not recorded here); no Microsoft account, no product key (unactivated), network isolated, all optional privacy settings off. Offline setup used `oobe\bypassnro`. UTM guest tools 0.1.271 came from UTM's cached ISO (SHA-256 `65b6a69b392ee01dd314c10f3dad9ebbf9c4160be43f5f0dd6bb715944d9095b`); `utmctl exec ... cmd /c ver` answers 10.0.26300.9457. The VM's CD slot is used for transfer ISOs; the original Windows ISO is still in `~/Downloads/windows11-x64/`.

## 0. Restore points

Restore points are APFS clones of the disk, `efi_vars.fd` and `tpmdata` in `~/Library/Containers/com.utmapp.UTM/Data/Documents/Windows x64 RP1210 snapshots/`, taken with the VM powered off. To restore: power off, then copy the three files back over the ones in the `.utm` bundle's `Data/`. UTM's bundled `qemu-img` is a library, not a runnable tool, so qcow2-internal snapshots are not used.

| Restore point | Date | State it captures | Disk SHA-256 | Kept? |
|---|---|---|---|---|
| `clean-os` | 2026-12-07 | Windows 11 only, before guest tools | `03b401d8f31933e2167bf59c368d0c9b86acd12b3b70989f9b58e7dba322af46` | Yes (clean baseline) |
| `guest-tools` | 2026-12-07 | + UTM guest tools 0.1.271 | `7ff66a0abe92550a45396ef74909d9c77984e24eee6e4c08a1131960460687b2` | Pruned (superseded) |
| `usblink2-driver` | 2026-12-07 | + USB-Link 2 driver 2.8.0.12 | `a685e640653288612b362cdcf10177d6aba070475f7cb60ed2af66940b8ff61f` | Pruned |
| `rp1210-drivers` | 2026-12-07 | + Drew Tech, Noregon, Dearborn drivers (batch 2) | `4f768c26e2e0bb3d770b78b05c10deb3230bc087432df36dcd3ec7cf74687cde` | Pruned |
| `allison-doc` | 2026-12-07 | + Allison DOC Classic 26.2.0 (batch 3) | `b66969bdf5035807a18778fd08880b405ff44956840730298e3ffe7ea99f7903` | Pruned |
| `navistar-tools` | 2026-12-07 | + 11 Navistar/International tools (batch 4) | `1603e39936a10e31c4c9af7f3b934ceea91ac4f7bb9b93bb061caba18e7d22f4` | Yes at pruning time |
| `allison-content` | 2026-12-08 | + Allison supplementary files and offline content (batch 5) | `bf3d37c715883ca4029f608bb397e5584200551b8ffee62900d938e7886e9e75` | Taken after pruning |
| `etechnician` | 2026-12-08 | + NEXIQ eTechnician 2.16 (batch 6), the current state | `27642776699ff37855998b0de1e36d0d2410ba2f1298ab5afbbe08ccfc4cd378` | Taken after pruning |

Note: the existence of the kept files on disk was not re-checked when this section was written; verify the snapshots folder before relying on a restore. The disk hashes above come from the session notes.

## 0b. What remains

1. **Full 5th/6th-gen Allison DOC app (not installed).** `Allison_DOC_Installer_2026.msi` is not a standalone installer: it fails with exit 1603 / Error 1606 because a merge-module property resolves to `\`, and passing the property on the command line does not help. The app needs its own bootstrapper, which is not archived. Only the Classic bootstrapper (DOC Classic 26.2.0) was available. We will not fetch or add it from here; if the owner supplies it from their own licensed copy, install it as batch 7 and add a restore point.
2. **Smoke test of eTechnician 2.16.** The install is confirmed by exit code and file layout, but the app was not launched because the VM had locked itself (no interactive session).
3. **Hardware tests (§5).** USB-Link 2 enumeration, RP1210 client load, passive bus capture and the host bridge round trip all need an adapter the owner does not have yet.
4. **Accounts and subscriptions.** DOC Classic shows a Subscription dialog and needs the owner's Allison HUB account; the Navistar service tools need an account and network. None were entered.
5. **Housekeeping.** Confirm which restore points still exist on disk (see §0), and consider pruning `allison-content` once `etechnician` is verified.
6. **Do not flash or write calibrations through the emulated VM** (see §6).

## 1. Why this is needed

The NEXIQ USB-Link 2 driver package (2.8.0.12, archived) ships its kernel driver `wuln2120.sys` for x86 and x86-64 only, and its INF files have no ARM64 section. Windows 11 ARM64 cannot load it, so the existing ARM64 VM cannot drive that adapter. See `archive/GAPS.md` item 5. Other adapters (USB-Link 3, Noregon, Dearborn, DPA) and the Allison USB-NR load station have not been checked and may differ.

## 2. Decisions and inputs needed from the owner

| # | Decision | Notes |
|---|---|---|
| 1 | **Windows x64 installation media and licence.** | **Media: downloading 2026-12-07** from Microsoft's public page https://www.microsoft.com/software-download/windows11 (`Windows11_Client_x64_en-us_26300_9457.iso`, 9,047,330,816 bytes, to `~/Downloads/windows11-x64/`). No login was needed. **Download complete and verified 2026-12-07:** SHA-256 `bd4307df32bc8af33b39ccecb1174aeb345386630f89a2b86c7a4e36b55ea650` matches Microsoft's published value for 'English 64-bit' on the same page. VM 'Windows x64 RP1210' created in UTM with the ISO attached (APFS clone, no extra disk use). **Licence/activation is still the owner's decision.** Earlier note: no Windows x64 ISO existed on this Mac. Downloading Microsoft's ISO (several GB) and choosing how to license or activate it is the owner's call. An unactivated copy runs with restrictions. |
| 2 | **Windows 10 x64 or Windows 11 x64.** | Windows 10 does not need a TPM or Secure Boot and is lighter to emulate, but is past end of support (October 2025); acceptable for an offline instrument VM, not for general use. Windows 11 needs the TPM 2.0 and Secure Boot options (UTM 5.0.9 bundles swtpm) and is heavier. |
| 3 | **VM or a real x64 PC.** | See §6. For anything involving writes to a module, a real x64 PC is the safer choice. |
| 4 | **Which adapter.** | USB-Link 2 vs another RP1210 device decides the driver package. The owner has no adapter yet. |

## 3. Proposed VM configuration (UTM 5.0.9, QEMU)

| Setting | Value | Reason |
|---|---|---|
| Name | `Windows x64 RP1210` | Keep the existing ARM64 `Windows` VM untouched |
| Architecture / system | x86_64, `q35`, CPU `qemu64` or `Skylake-Client` | TCG emulation; no Hypervisor on Apple silicon |
| Memory | 8192 MB (Mac has 18 GB) | |
| CPU cores | 4 | Mac has 11 cores; emulation is CPU-bound |
| Disk | 64 GB qcow2 on the **internal** drive | Internal has about 78 GB free; the external drive has about 10 GB |
| Firmware | UEFI; TPM 2.0 and Secure Boot only if Windows 11 | |
| Display / input | VGA or virtio-gpu, USB tablet | |
| Network | **Off** (Isolated) once installed | Matches the existing VM's offline stance; vendor tools phone home |
| USB | USB 3.0 bus, sharing on, max 3 devices | The adapter is passed through from the Mac |
| Shared folder | Existing `archive/vm_exchange` (read-only where possible) | Keep the exchange explicit |

**Update 2026-12-07:** the owner deleted the old ARM64 `Windows` VM to free disk space, so the x64 VM is now the only Windows VM and the "keep the existing VM untouched" line above no longer applies. Installers from the earlier ARM64 run remain in `archive/software` and `archive/vm_exchange`.

Create it by hand in UTM (File > New > Emulate > Windows) so the options are visible; do not hand-edit `config.plist`.

## 4. Build steps (when inputs exist)

1. Check free internal disk space (at least 80 GB before starting).
2. Create the VM with the settings above and attach the Windows ISO read-only.
3. Install Windows, skipping the account step (offline local account), then install the UTM guest tools and the QEMU guest agent so `utmctl exec` works.
4. Take a snapshot (`clean-os`) before installing any vendor software.
5. Copy installers in from the archive, verifying each file's SHA-256 against `archive/software/*/SHA256SUMS` inside the guest before running it.
6. Install in this order, snapshotting after each: VC++ runtimes, adapter driver (USB-Link 2 package), then Allison DOC / TCM Reflash, then Navistar tools. Record exit codes and file locations in `archive/vm_exchange/VM_SESSION_LOG.md`.
7. Do not activate or sign in to any vendor account from the VM unless the owner supplies and approves that account.

## 5. Verification plan

| Test | Needs hardware? | Pass criteria |
|---|---|---|
| VM boots, guest agent answers `utmctl exec` | No | `ver` returns the Windows version |
| Adapter driver installs without error | No | `pnputil /enum-drivers` lists the NEXIQ driver; no Code 52/48 for the driver package |
| USB-Link 2 appears in Device Manager after passthrough | **Yes** | Device present with no error code |
| RP1210 DLL loads and lists the device | **Yes** | `RP1210` entries in `C:\Windows\RP121032.ini` and `NULN2R32.dll` loads in a test client |
| Passive capture of the bus | **Yes**, plus the bus | Frames received at 250 kbps, no transmit |
| Host bridge round trip | **Yes** | The Spec 05 host/VM bridge returns the same frames the vendor tool shows |

Items needing hardware cannot be completed until the owner has an adapter. The first two can be done without one.

## 6. Risks

- **Timing.** Software emulation adds latency and jitter to USB traffic. Reading and capturing is probably fine; **do not flash or write calibrations through the emulated VM.** Programming tools can abort or corrupt a write on timing faults. Use a real x64 Windows PC with stable power for any write (consistent with the safe-write gates in Spec 04).
- **Speed.** x86_64 under TCG on Apple silicon is much slower than native; installs of large vendor suites may take a long time. Not benchmarked here.
- **USB passthrough.** Not verified for the USB-Link 2 under TCG; confirm with the real adapter before relying on it.
- **Licensing and terms.** Vendor software is run only for the owner's own equipment. Do not bypass activation or licence checks.
- **Evidence.** Keep installers read-only, hash everything, and keep per-step logs so results are reproducible.

## 7. Cheaper alternative worth pricing

A used x64 Windows laptop is a plausible replacement for the VM: native USB timing, vendor drivers just work, and it can be used for flashing later. Whether it is cheaper than the time spent on the emulated VM is the owner's call; no prices were checked for this plan.

## 8. What can be done now without the owner

- Read-only static analysis of the archived installers on the Mac (already in progress in `archive/software/*/analysis`).
- Checking whether the Allison TCM Reflash and Allison DOC installers use x86 or x64 kernel drivers, to see if they have the same ARM64 limitation. Not yet done.
- Preparing the guest-side verification scripts (hash check, `pnputil` listing) so they are ready when the VM exists.
