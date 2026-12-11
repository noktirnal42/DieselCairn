# Stock / OEM tool reverse-engineering inventory

Date: 2026-12-11. Scope: static, execution-free inspection of the tools archived under
`archive/software/` (git-ignored), building on the earlier notes in
`archive/software/RE_NOTES.md`, `archive/software/SOFTWARE-GAPS.md` and each
`archive/software/*/analysis/README.md`.

Method: installer listings (`7zz l`), PE/.NET/Java headers (`file`, JAR `MANIFEST.MF`),
JAR/package class-name listings, resource file names, and `strings` on configuration
and string-table files. Nothing was run, installed, connected or downloaded. Scratch
extractions live under `archive/work/re_inventory/` (git-ignored, local only).

This document records facts, file and class names, and short observations only. It
contains no decompiled source, no vendor resources, no keys and no licence-bypass
details. Per the owner's direction (2026-12-11), "port" means a **clean-room macOS
reimplementation** of each tool's functions from protocol and behaviour analysis,
with no OEM code or branding in DieselCairn. Vendor binaries are not converted or
rebranded.

## Key cross-cutting findings

1. **One Navistar Java platform underlies nearly every International tool.** NED,
   NavKal, HeRo, MWM Engine Diagnostics, ServiceMaxx J1708 and ServiceMaxx MWM are
   Launch4j-wrapped fat JARs with the same main class, `itec.blue.Blue`. They share
   the packages `itec.v.elec.engine.{control,feature,global,macros,nav}`,
   `com.navistar.vei.{j1939,j1708,odx,gateway,healthreport,…}` and the adapter layer
   `itec.util.adapter`. SDS 1.34.27 is the modern Java 25 build of the same lineage.
   Diamond Logic Builder (`itec.selene.Selene`) and TRW ABS (`com.navistar.trwabs.TrwAbs`)
   reuse the same `itec.util.adapter` and `com.navistar.vei` base.
   *Consequence:* analysing one of them (NED or SDS) covers most of the protocol stack
   of all the others.
2. **The hardware boundary is small and well defined.** The package `itec.util.adapter`
   holds `Adapter`, `Bus`, `Packet`, `Protocol`, `J1708Protocol`, `J1939Protocol`,
   `J1939OverCanProtocol`, `ISO15765Translator`, `ISO9141Protocol`, `Keyword2000Protocol`
   (with `NexiqKeyword2000Protocol` and `MovimentoFlavouredKeyword2000Protocol`
   variants), `RP1210A`/`RP1210ADevice`, `J2534Device0202`/`J2534Device0404`,
   `GenericAdapter` and `EVProtocol`. The native bridge is `RP1210A_Adaptor.dll`, a JNI
   DLL bundled inside the JAR. On macOS this is where DieselCairn's own `AdapterDriver`
   and SLCAN/SocketCAN-style drivers go.
3. **All Navistar tools use one licensing/registration subsystem.** The packages are
   `com.navistar.registration.client` (`Registration`, `RegistrationServerAuthLink`,
   `LicenseCODEC`, `AdvancedLicense`, `ProductKeySeats`, `LocalPersistenceFileSystem`),
   `com.navistar.auth` and `com.navistar.serviceframework`, plus MSAL4J (Azure AD) and
   Nimbus OAuth/OIDC. Message strings describe product-key → Software ID → password
   registration through `registration.nexiq.com`, annual-licence expiry prompts
   ("NavKal License Expiration Notice") and "NavKal Pro" feature gating. A clean-room
   port has no reason to touch any of this. These are the pieces to leave out.
4. **The valuable data is not in the executables.** Engine parameter and signal
   definitions sit in `denim.derby.zip`, an embedded Apache Derby DB (~276 MB unpacked,
   schema v2, built 2021-08-31), and in vendor-server content. Fault metadata is in
   `faults.xml`, and J1939 SPN/PGN data in `com/navistar/vei/j1939/data/pgns` (1,682
   files). Allison flash behaviour is driven by `.FIL` sequence files plus encrypted,
   licence-bound DAT/VMC content. NEXIQ keeps per-OEM data in `VehicleData/*.BIN` and
   `*.EN` (binary records with readable strings).
5. **Correction to the earlier notes:** `allison/Allison_TCM_Reflash_USBNR_v2_20.exe` is
   **byte-identical** (SHA-256 `41c7aa23…`) to `allison/drivers/DPA4_DPA4_PLUS_USB_Driver_v2.20.exe`.
   Its official source file name is `dr121032_usbnr_v2_20…exe`, and its strings read
   "Dearborn Group DR1210 -Silent Installation". So it is the **Dearborn DR1210 32-bit
   RP1210 USB driver installer** that the Allison HUB reflash page links to. It is not a
   TCM reflash application.

## Inventory table

Legend for "Analysability": **A** = managed bytecode (Java/.NET), straightforward to
decompile and read; **B** = managed UI over native core; **C** = native C/C++ or Rust,
needs a disassembler; **D** = installer or bootstrapper only, little logic.

| Tool (archive file) | What / version | Technology (evidence) | Analysability | Protocols / APIs (evidence) | User-visible features (evidence) | Licensing / account / online touchpoints | Data files of interest for DieselCairn |
|---|---|---|---|---|---|---|---|
| **NEXIQ eTechnician** (`nexiq/NEXIQ_eTechnician_2_16_Setup.exe`, extracted in `nexiq/etechnician-extracted/`) | Multi-OEM HD diagnostics, 2.16.9707.27324 | NSIS → `Technician.exe` .NET 4.8 WPF (MvvmLight, SciChart) over native x86 C++ xVDS engine (`xvds.dll`, `XVDSAPI.dll`, `AppExt/*.dll`) and 40 native OEM plugin DLLs in `OEM/CC00xxxx/`; .NET OEM plugins `Plugins/Nexiq.Hds.Plugin.*.dll` | B: the .NET shell is easy; protocol logic lives in native DLLs (C) | RP1210 (`xVDS_GetRP1210ImplList`, `xVDS_RunRP1210Ioctl`, `Nexiq.Rp1210Api.dll`); `Nexiq.Xvds.Protocol` enum covers J1708, J1939, OBDII, J1850, ISO9141, ISO15765, KWP2000, ALDL; `AppExt/J1587AppExt.dll`, `J1939AppExt.dll`, `Parse15765SM.dll`; xVDS server on local TCP 9995 (`xvds.ini [transport]`) | AutoID, VIN, datapoints, faults, snapshots, record/playback, health reports (389 `WI_*` methods), per-OEM screens and help (`InfoText/*.html`) | `ActivationCodeDecoder.dll` (PDB path `…WCECopyProtection…`); TSS licence service calls (`TSS2SetLicenseCount`, `TSS2DeauthorizeLicense`); Countly telemetry (`Countly.dll`); Vehicle History API URLs in `Technician.exe.config`; Mitchell1 SDK; RepairConnect | `VehicleData/*.BIN`/`*.EN` (239 pairs): `International*`, `NavistarMaxxForce`, `NavistarDLB`, `WTECII`/`WTECIII`, `Allison_Gen_3/4`, `Gen5`, `TRW_355`. Plugins of interest: `CC001301 WTEC.dll` (MD3060-era WTEC III), `CC001325 International.dll`, `CC001326 NavistarMaxxForce.dll`, `CC001328 NavistarTrwAbs355.dll`, `CC001331 NavistarDLB.dll`, `CC001333 InternationalEx.dll`, `Maps/*.MAP` |
| **NEXIQ USB-Link 2 driver + Device Tester** (`nexiq/drivers/Nexiq_USBLink2_Driver_2.8.0.12.exe`) | RP1210 driver for USB-Link 2, 2.8.0.12 | NSIS 3.04 → native DLLs (`USBDev2.dll`, `BTDev2.dll`, `WiFiDev2.dll`, `NULN2R32.exe`) + .NET (`Nexiq.USBLink2.Hardware.dll`, `.Controls.dll`), `DeviceTesterSetup.exe`, `CommCheck.exe`, `Binload2.exe` | C (driver), A (.NET helpers) | RP1210 (`NULN2R32.INI`, `UpdateRpIni.exe`, `RemoveRP.exe`); USB, Bluetooth and Wi-Fi transports | Device test, comm check, firmware load (`Binload2.exe`), configuration | Update agent (`DriverUpdateUserAgent.exe`, `Nexiq.USB-Link2.Update.exe`) | `NULN2R32.INI` (RP1210 device/protocol declarations). Useful as a reference for an RP1210-style INI in DieselCairn |
| **Allison DOC (2026)** (`allison/Allison_DOC_Installer_2026.msi`; admin image `allison/vm_extracted/doc_admin.zip`) | Allison DOC 5th/6th Gen, 2026 | MSI → `GxMNativeClient.exe`/`GxMRuntime.exe` (Chromium-based shell: `.pak`, V8 snapshot, SwiftShader), OTX runtime (`NginOTX.dll`, `OtxDiagCom.dll`, `OtxFlash.dll`), ~45 .NET 6+ "ATI local ESP" helper executables (`ati-local-esp-*.exe`, each with a `*Provider.json`), `ATIVCP.exe` | A for the .NET ESP helpers; C for the OTX/runtime | ISO 13209 OTX + ISO 22900-2 D-PDU API (`D-PDU API/…PDUAPI_Loader.dll`, `PDUAPI_ETAS.dll`, RP1210 install dir); UDS (FIL names `…_UDS_…`); J1939/J1587 implied by product scope | Diagnostics, calibration download and flash, inverter flash, FuelSense data, eLearn, VCP | `ISSTokenAuth.dll`, `ati-local-esp-cred-manager`, dongle provisioning (`DongleProvisioning/ProvisionToken.exe`, `ati_esp_dongle_provisioning`), CRL handling (`hmc-extract-crl`), `ati-local-esp-file-crypto-handler`, HUB account + subscription | 45 `.FIL` flash-sequence files (e.g. `A50_FAST_NOCAL_003.FIL`, `CALONLY_UTILITY.FIL`, `APPANDCAL_G4G5SERV_*`, `ERASE_PO_UDS*`): small, structured binary records with entropy ≈5, unencrypted-looking, no calibrations inside. `DAT/` and `VMC/` content packages (handled by the crypto handler) |
| **Allison DOC Classic** (`allison/Allison_DOC_Classic_Installer_2026.2.exe`) | DOC Classic (pre-5th Gen/hybrid), 26.2.0; internal build tree "DOC Classic Build 8.18 / DOC Source_2023.3" (from PDB paths) | WiX Burn bundle → `InstallAllisonDOC.msi` (1.13 GB, one `Media1` cab, 839 files) + Advanced Help Viewer (Inno). App = .NET WinForms shell (`AllisonDocCore.dll`, `DocConn.dll`, `Gen3Tcm`/`Gen4Tcm`/`Gen5Tcm`/`Gen6Tcm.dll`; DevExpress 18.2, WebView2) over **native C++ ATL/COM per-family bus-rules DLLs**: `Wt3TransBusRules.dll` (sources `WTEC.CPP`, `EcuInterface.cpp`, `ActionReq.cpp`, `Reprogram.cpp`, `WTEC_Actions.cpp`, `WTEC_VolRatio.cpp`), `Wt2BusRules.dll`, `Cec2BusRules.dll`, `LctTransBusRules.dll`, `AnalogCecBusRules.dll`; data engines `DataReqEngine.dll`, `DataReadEngine.dll`, `AllisonDataMap.dll` (native) | Mixed: A for the .NET shell and `Gen*Tcm.dll`; C for the WTEC III bus rules and RP1210 layer | `AtlRP1210.dll` wraps RP1210 (`RP1210_ClientConnect` … `RP1210_ReadDetailedVersion`, `RP1210_Ioctl`) with **J1587/J1708** filter calls (`SetJ1587Filter`, `ClearAllJ1587Filters`, `GetJ1708DeviceInfo`) and **J1939** (`GetJ1939DeviceInfo`, `ProtectJ1939Address`); `VCP.uds2767.DLL` / `VCP.RP1210.ToolKit.DLL` (UDS for newer TCMs); WTEC III `ReprogramEcu` method | Diagnostics, data monitor/record (`DataBusViewer`, playback `.ad4` demo recordings), action requests/tests, TCM reprogramming, shift calculator (`AllisoncalcNew/Old.exe`), WTEC II/III tutors (`WT2Tutor.zip`, `WT3Tutor.zip`), `wt3version.exe`, troubleshooting manuals packed as resource DLLs (`TS2470`–`TS8795`, `TechniciansLibraryEN.dll`) | `License.xml.enc`, `Connection.xml.enc`, `ISSCrypto.dll`, `ISSTokenAuth.dll`, `ati_auth_middleware.dll`, smart-card/dongle via `PCSC.dll`/`PCSC.Iso7816.dll`; also ships third-party RP1210 driver installers (`DPA4Plus_RP1210.exe`, `Setup_DPA5.exe`, `DR121032_USBnr.EXE`, `dlawir32`/`norwir32`, `USB_Link2Install.exe`) | **Most relevant Allison tool for the 2009 MD3060 (WTEC III).** Plain-text/structured troubleshooting tables: `GeneralDiagnosticsWTEC3.dat`, `RetarderAWTEC3.dat`/`RetarderBWTEC3.dat`, `ExhaustBrakePreselectWTEC3.dat`, `ShiftPoints.dat`, `ShiftQuality.dat`, `LoadBasedShiftSchedule*.dat`, `RangeandSpeedInhibitIO.dat`, `SolenoidFunctionTest.dat`, `DatabusInformation.dat` (plain list of numeric IDs), `SpeedSignalsIntegrityDataList.d3k.xml`; demo recordings `*.ad4` (useful as replay fixtures if format is decoded); DPA firmware `DPA60018.s19`/`DPA64014.s19` (adapter firmware, not TCM) |
| **Allison supplementary / offline content** (`AllisonSupplementaryFiles.msi`, `_2025K252.zip`, `OfflineTroubleShootingContent.msi`) | Content packs | MSI with cab1–cab7 / cab1–cab2 and `Binary.UnzipBinary` | D (data containers) | n/a | Offline troubleshooting content, supplementary DAT/VMC packages | Content is licence-bound (crypto handler in DOC) | `extracted_supp/DATFile1-6` and `VMCFile1-6` are **all-zero placeholders** in the archive (sampled: 0 non-zero bytes), so that extraction is incomplete and must be redone before any analysis |
| **Dearborn DR1210 / DPA4 USB driver** (`allison/Allison_TCM_Reflash_USBNR_v2_20.exe` == `allison/drivers/DPA4_DPA4_PLUS_USB_Driver_v2.20.exe`) | DG DR1210 32-bit USB RP1210 driver, v2.20 (2010) | Native PE32 self-extracting stub (`STUB32.EXE` + overlay); "Dearborn Group DR1210 -Silent Installation" | C / D | RP1210 driver for DPA4/DPA4+ | Driver install only | None observed | None. Earlier "TCM Reflash" label is wrong (see finding 5) |
| **Drew Tech DLA USB driver** (`other/rp1210-drivers/DrewTech_dlausb32_v4.1.183_setup.exe`) | DLA+ RP1210 driver 4.1.183 | WiX Burn bundle | C / D | RP1210 | Driver install | None observed | None |
| **Noregon Allison Translator 3 driver** (`other/rp1210-drivers/Noregon_Allison_Translator_3_Driver_2.0.165_setup.exe`, also `allison/drivers/dla332_*`) | DLA 3.0 RP1210 driver 2.0.165 | WiX Burn bundle | C / D | RP1210 | Driver install | None observed | None |
| **International SDS** (`navistar/Service_Diagnostics_Solutions_Setup.exe`) | Service Diagnostics Solutions 1.34.27 | NSIS → `sds-1.34.27.jar` (Java 25, `Main-Class itec.blue.Blue`), Zulu JRE 25 x64, Rust helpers `seedkey.exe`, `rp1210-buffer.exe`, `tell-sds.exe`, native `DS_P2205_P_CU.dll` | **A** (43,513 classes) + C for small Rust helpers | J1939 (DM5–DM58 classes, `J1939DA_JUL2023.csv`), J1708/J1587, ISO 15765/UDS, ODX model (`SESSION`, `SECURITY`, `FLASH*`), RP1210 A–E variants (`rp1210-buffer` imports `RP1210_ClientConnect`…`RP1210_Ioctl`), seed/key via external `seedkey.exe` | Current all-in-one International diagnostics and programming | MSAL4J (Azure AD), `com.navistar.auth`, `com.navistar.registration` | `J1939DA_JUL2023.csv`, `J1939DA_Manual_Overrides.csv`, `faults.xml`; EV flash-driver HEX (not applicable) |
| **Navistar Engine Diagnostics (NED)** (`navistar/Navistar_Engine_Diagnostics_Setup.exe`) | Built 2025-09-08 | NSIS → Launch4j `Navistar Engine Diagnostics.exe` (fat JAR, 30,912 entries, built with JDK 1.8.0_45) + bundled JRE 1.8.0_45 | **A** | J1939 (`com.navistar.vei.j1939`, `J1939EngineImpl`, DM30), J1708 (`dlcGet.exe` helper in `engine/nav/j1708/feature`), ISO 15765, ODX (`odxservice`), UDS (`UdsTestPanel`), RP1210A JNI, J2534 04.04/02.02 | Engine diagnostics, health report, DM30 tests, data list | NEXIQ-style registration (`Blue.license_text`: product key + Software ID → password), `com.navistar.registration`, `com.navistar.auth`, MSAL; hosts `service.vei.navistar.com`, `navistarservice.snapon.com`, `evalue(b).internationaldelivers.com` | **`denim.derby.zip`**: engine parameter/signal DB with `ENGINE_ID`, `SIGNALID`, `NVM_ADR*` and other column names; `pgns/` (1,682 files); `messages*.properties` (UI strings, 6 locales) |
| **NavKal** (`navistar/NavKal_Setup.exe`) | ECM programming / calibration, built 2025-09-11 | Same Launch4j + Blue platform (21,976 entries) | **A** | Same as NED plus `flasher`/`flashfeature` packages, `j1708engine`, i766 (`engine/nav/i766/dlcGet.exe`) | ECM reflash, auto-upgrade, campaigns (`CampaignPanel`, `AutoUpgradePanel`) | Annual licence with expiry prompts; "NavKal Pro" gating; calibrations stream from vendor servers after activation (per `SOFTWARE-GAPS.md`) | No calibrations bundled; `denim.derby.zip` as in NED |
| **HeRo** (`navistar/HeRo_Setup.exe`) | "HeRo Health Report Tool", built 2025-09-08 | Same Launch4j + Blue platform (30,859 entries) | **A** | Same stack as NED | Health-report scans with checkpoints (`HealthReportPanel`) | Separate `EULA_HR.htm`; same registration stack | Same as NED |
| **MWM Engine Diagnostics** (`navistar/MWM_Engine_Diagnostics_Setup.exe`) | Built 2024-02-28 | Same platform (20,351 entries) | **A** | Same + `com.navistar.vei.mwm` | MWM/MaxxForce 4.8/7.2 diagnostics | Same registration stack | `denim.derby.zip` |
| **ServiceMaxx J1708** (`navistar/ServiceMaxx_J1708_Setup.exe`) | Legacy J1708 engines, built 2024-02-29 | Same platform (18,239 entries), JRE 1.8.0_45 | **A** | J1708/J1587 + J1939 stack; `navcom-vci.com` references | Pre-2007 Navistar engine diagnostics (NED redirects J1708 engines here) | Same registration stack; `com.internationaldelivers.evalue.service_kb_cust.iknowdataservice` (knowledge-base web service client) | `fault` package |
| **ServiceMaxx MWM** (`navistar/ServiceMaxx_MWM_Setup.exe`) | Built 2019-06-19 | Same platform (15,612 entries) on Java 6.0.27; launched through `launcher.qnlp` | **A** | Same stack | MWM diagnostics (older) | `launcher.qnlp` points to vendor ACL/download/"next QNLP" endpoints for self-update and access control | Embedded Derby `denim.derby/seg0` |
| **Diamond Logic Builder** (`navistar/Diamond_Logic_Builder_Setup.exe`) | Body controller / multiplex programming, built 2026-10-09 | Launch4j fat JAR, `Main-Class itec.selene.Selene` (22,084 entries), Zulu JRE 8u422 i686; native `astc-mpcsim.dll` (Boost 1.55, VC100) | **A** + C (simulator DLL) | J1939 (`J1939Channel*`, DM13), J1708, RP1210A, UDS (`UdsBox`), seed classes | Ladder-logic editing (`apps/ladder`, en/fr/pt), signal lists, instrument-panel layouts (`instrumentpanel/horizon`), simulator | Same registration + `com.navistar.auth` + MSAL; `msi.navistar.com`, `tools.international.com`, OnCommand Connection | Ladder and signal definitions (`*/apps/ladder`, `*/apps/signals`, `itec/selene/signals`). Relevant for body-controller features |
| **TRW ABS** (`navistar/TRW_ABS_Setup.exe`) | TRW E355 ABS tool, build 137 (2024-02-26) | Launch4j JAR `Main-Class com.navistar.trwabs.TrwAbs` (1,940 entries) + JRE 1.8.0_45 | **A** | RP1210A/RP1210C, J1939 TP (`J1939TPOriginator/Responder`), J1708, CMA4 module protocol (`com.navistar.elec.cma4`: `CMA4Packet`, `BootloaderId`, `OperatingProgramId`) | ABS module ID/version, parameter read/write, reprogramming from S-records, vehicle history | `itec.license.LicenseCODEC`; `com.navistar.clio` SOAP client (`GetVinsForChassis`, `UpdateParameters`) against `clio.navistar.com` | `srecords.0-2` (Motorola S-record images), `TRWE355.TXT` (26 MB per-chassis parameter table, which holds fleet chassis numbers and is not to be copied into the repo) |
| **International HABS** (`navistar/International_HABS.exe`) | "International HABS Auto-Installer" 2.1.0.0 | Compiled AutoIt v3 script (`RCDATA/SCRIPT`, `AU3!EA06`) | D | n/a (bootstrapper) | Installs/launches hydraulic ABS tool | Probably fetches the real tool online (not verified) | None |
| **International IPC** (`navistar/International_IPC.exe`) | "International IPC Auto-Installer" 2.1.0.0 | Compiled AutoIt v3 script | D | n/a | Installs/launches instrument-cluster tool | As HABS | None |

## Allison DOC Classic: WTEC III bus-rules deep dive (2026-12-11)

Static disassembly of `Wt3TransBusRules.dll` (32-bit ATL/COM, radare2) plus string and type-library
reading. Nothing was run. Raw listings stay in git-ignored `archive/work/re_inventory/doc_classic/`.
I deliberately skipped seed/key, calibration-write, reprogramming and licence/crypto paths
(`EnterProgMode`, `ReprogramEcu`, erase/write calibration block, `*.xml.enc`).

**COM surface (from the embedded type library).**
- `IEcuInterface` (the app-facing object) has these methods:
  - `Connect`/`Disconnect`
  - `GetGeneralInfo`, `ReadStaticData`, `ObtainActualAddresses`, `ReadIOFunctionLists`
  - `InitializeRequestTable`, `ClearRequestTable`
  - `StartRequestingFaults`/`StopRequestingFaults`, `ClearActiveCodes`/`ClearInactiveCodes`
  - `EnableClutchTest`/`DisableClutchTest`
  - `ResetThrottleCalibration`, `ResetUnadaptedShifts`, `ActivateFastAdaptive`, `ResetAutoDetect`
  - `RequestToolNumber`, `RequestVIN`
  - `SaveSnapshot`/`StartPlayback` (`.ad4` recordings)
  - `SetRangeInd`/`IsRangeIndDisplayable`
  - `GenerateVolRatioFile`, `ReadTransHealthData`/`SupportsTransHealthData`
  - `SetFilters`/`ClearFilters`
  - events `ProgressUpdate`, `TriggerFound`, `ConnectionTerminated`
- The internal `ICommon` (in `Common.cpp`) is the wire layer. In vtable order:
  `CalculateCRC`, `SendReqReadResp`, `SendReqReadRespShort`, `WtecSendCommand`,
  `WtecRead16BitAddress`, `WtecWriteToRequestTable`, `WtecRead24BitAddress`, `WtecReadAddress`.
- The managed `Gen3Tcm.dll` carries the same `Wtec*` error strings, so the .NET layer appears to
  have its own copy of this protocol.

**Wire format: WTEC III is not plain J1587 on the diagnostic path.** All tool↔TCM diagnostic
traffic is a proprietary request/response protocol carried in RP1210 J1708 messages. It is
*not* J1587 PID 192 multisection, and the DLL contains no J1939 PGN builders for WTEC III.
J1939 appears only in `AtlRP1210.dll` (address protect).
- **Request bytes** (as handed to RP1210):
  - The first byte is `0x08`, which RP1210 treats as the J1708 priority.
  - Next comes a header byte:
    - `0x34` for memory and request-table operations
    - `0x35` for action commands
  - Then an opcode byte: **high nibble = operation, low nibble = the tool's number**.
    The tool number is the value `RequestToolNumber` returns; the TCM echoes it so that
    several tools can share the link.
  - Then the arguments.
  - Last, a **CRC-16 trailer, big-endian**. It is computed over everything after the
    priority byte with CRC-16/XMODEM (polynomial 0x1021, initial value 0, no reflection).
    It is *not* the J1708 checksum, which suggests RP1210 raw J1708 mode;
    `AtlRP1210.dll` exposes `SetJ1708ModeToRaw` and `SetJ1708ModeToConverted`.
- Operations I identified:

  | Op (high nibble) | Header | Arguments | Purpose |
  |---|---|---|---|
  | `0x5_` | `0x34` | address (16-bit, big-endian), byte count | Read memory, 16-bit address |
  | `0x8_` | `0x34` | address (24-bit, big-endian), byte count | Read memory, 24-bit address |
  | `0x6_` | `0x34` | start row (16-bit) + N × 5-byte rows | Write the data-logging **request table** (the RAM list the TCM then streams back) |
  | action code | `0x35` | none | Action requests, below |

- **Action codes** (`WTEC_Actions.cpp`, sent through `WtecSendCommand` with header `0x35`):

  | Code | Action |
  |---|---|
  | `0x10` | disable clutch test |
  | `0x20` | enable clutch test |
  | `0x30` | reset throttle calibration |
  | `0x40` | re-initialise fast adaptive |
  | `0x50` | re-initialise adaptive parameters |
  | `0x60` | clear inactive codes |
  | `0x70` | clear active codes |

  Auto-detect reset and reset-unadapted-shifts go through the same path. The TCM's refusal
  reasons are distinct status codes, shown to the user as "neutral not selected and attained"
  and "output speed too high". DieselCairn should keep those preconditions as UI interlocks.
- **Response:**
  - After the 4-byte RP1210 timestamp, the response starts `0x00 0x16`.
  - The next byte's high nibble must match the request opcode's high nibble, and the address
    or tool echo must match. Mismatches are reported as "Address or tool id does not match".
  - About 5 bytes of overhead are removed before the data is returned.
- **Timing:** `SendReqReadResp` makes **up to 3 attempts, each waiting up to 5000 ms**. A
  receive callback signals an event when a matching response arrives. While waiting it pumps
  Windows messages. The `Short` variant uses the same structure.
- **What this means for DieselCairn:**
  - The MD3060's live data, codes and actions all need this protocol, not J1587 PIDs. The TCM
    also broadcasts standard J1587 (MID 130), which only gives the basic parameters.
  - Implementation outline:
    1. Raw J1708 transmit and receive.
    2. CRC-16/XMODEM framing.
    3. The tool-number handshake.
    4. Read by address.
    5. Request-table set-up, then streaming.
    6. The seven action codes above, with their interlocks.
  - Memory addresses come from `ObtainActualAddresses` / `ReadStaticData`, which read
    address tables from the TCM. That still needs tracing; see the gaps below.

**The "shift-point / diagnostics tables" are not shift schedules.** The `*.dat` files in
`Data Lists\Data Lists WTEC\` are **saved data-list presets**: lists of data-item IDs to show
together on one screen. There are two encodings:
- **Binary arrays of 32-bit little-endian integers.** For example, `GeneralDiagnosticsWTEC3.dat`
  is 8 IDs.
- **CR/LF-separated decimal text.** For example, `ShiftPoints.dat` has 15 IDs and
  `DatabusInformation.dat` has 5.

The IDs index the item catalogue `WTec3PossibleDataItem.xml.enc`, embedded in `Gen3Tcm.dll`.
That catalogue is encrypted and not pursued. It maps each ID to a TCM address, size and
scaling. The per-screen preset idea is worth copying (DieselCairn "data list" presets), but the
item definitions have to come from our own captures or documentation.

## Recommended analysis order

1. **NED (or SDS) Java platform, adapter and protocol layers.** Bytecode decompiles
   cleanly, and one pass covers NED, NavKal, HeRo, MWM ED and both ServiceMaxx builds.
   Targets: `itec.util.adapter.*` (bus/protocol abstractions to mirror in
   `DieselCairnCore`), `com.navistar.vei.j1939`/`j1708` (DM handling, J1587 PIDs),
   `com.navistar.vei.odx` and `UdsTestPanel` (UDS service usage), and the `denim` DB schema
   (table and column layout only) to learn which ECM signals exist for the MaxxForce DT.
   Skip `com.navistar.registration`, `com.navistar.auth` and MSAL entirely.
2. **eTechnician `WTEC.dll` (CC001301) + `VehicleData/WTECIII.*`.** This is the only
   archived artefact that targets the MD3060 / WTEC III TCM directly. It is native, so
   the work is disassembly. Start from strings in `WTECIII.EN` (data-item names such as
   `ECUPartNumber`, `ECUSerialNumber`) and work back to the request messages.
3. **Allison DOC Classic WTEC III path.** `Wt3TransBusRules.dll` + `AtlRP1210.dll` (native,
   disassembly) show exactly which J1587/J1939 requests DOC sends to a WTEC III TCM; the
   `*WTEC3.dat` tables and `Gen*Tcm.dll` (.NET) give parameter and troubleshooting structure.
   Leave `License.xml.enc`, ISS crypto/token auth and PCSC dongle code alone.
4. **TRW ABS** (small, self-contained Java) as a worked example of a full read-parameters
   and reprogram flow (CMA4 + J1939 TP) for DieselCairn's flash workflow design.
5. **Diamond Logic Builder**, only if body-controller programming becomes a goal.

Deprioritise: the AutoIt bootstrappers (HABS, IPC), the RP1210 driver installers (only
useful as INI/protocol-ID references), and the Allison DOC 2026 OTX stack (aimed at
newer TCMs and dominated by licensed, encrypted content).

## Open gaps

- DOC Classic: inventoried 2026-12-11 (839 files). WTEC III wire protocol and `.dat` preset format decoded (see the deep-dive section). Still open: how `ObtainActualAddresses`/`ReadStaticData` resolve memory addresses, request-table row layout, the streamed-response format, the `.ad4` recording format, and the fault-code read path.
- `archive/software/allison/extracted_supp/DAT*`/`VMC*` are zero-filled; re-extract.
- `denim.derby` table names were only sampled through column-name strings. A proper
  schema dump needs a Derby client run against a scratch copy.
- Seed/key derivation is deliberately out of scope here. SDS delegates it to
  `seedkey.exe`, and the Blue tools use `security` packages. Any future work in this
  area needs the owner's explicit decision and should follow the legal framing in
  `archive/software/RE_NOTES.md`.
