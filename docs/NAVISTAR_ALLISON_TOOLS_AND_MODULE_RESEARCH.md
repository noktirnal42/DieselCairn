# Navistar, International, and Allison diagnostic tools and module research

Research checked: 18 November 2026. Updated: 6 December 2026 with current Allison DOC/Classic release identity, offline and supplementary-resource evidence, the TCM Reflash procedure, ScanGauge D/3/HD differences, and NEXIQ USB-Link 3 interface facts. Public product documentation and package metadata are useful for feature planning, but they do not identify the modules or calibration installed in this PB305. No calibration file, CIN, or licensed payload was obtained for this update.

## Official service software and what it does

| Product | Documented role | DieselCairn relevance and limit |
|---|---|---|
| **Navistar Engine Diagnostics (NED)** | Current Navistar public software portal lists downloads, user guides, change logs, and licenses. Its user guide describes connection/engine detection; DTC view, clear, refresh, all-module display, and freeze-frame request; vehicle status; pressure, position, temperature, voltage and switch views; monitoring, snapshots, save/playback and graphs; HD-OBD monitors; service-bay and actuator tests; calibrations, service interval resets, programmable parameters and engine feature settings. | The feature model for an engine diagnostic app. Navistar service manuals still govern test conditions and applicability. This is an official tool, not evidence DieselCairn supports these services on this bus. |
| **ServiceMaxx J1708 / ServiceMaxx** | Navistar's service-tool portal still lists ServiceMaxx J1708 separately. A Navistar programming bulletin maps 2007–2009 MaxxForce DT/9/10 to an ECM-only configuration and lists ServiceMaxx 1708 support for diagnostics and parameter changes in that application family. | Important legacy path for the bus's model year and the Save Request step described in IK2600282. Verify actual ECM identity, interface, software version and vehicle applicability before using any procedure. |
| **NavKal** | Listed in Navistar's software portal; the programming bulletin lists it for relevant MaxxForce engines. It is part of the current calibration/programming ecosystem, with access and target rules controlled by Navistar. | Record calibration identity and compatibility evidence. Do not copy NavKal files or recreate its programming from undocumented traffic. |
| **Diamond Logic Builder (DLB)** | Navistar publishes basic diagnostic/programming and advanced logic guides. NHTSA-hosted Navistar bulletins show its module list, fault tab, feature/configuration workflows and programming status. | Relevant to body/chassis multiplex and module faults. Keep DLB functions distinct from engine ECM and Allison TCM workflows. A DLB BCM change is not an engine or transmission calibration. |
| **Allison DOC** | Allison describes DOC as its only Allison Authorized Windows diagnostic/service/reprogramming application. Current product types are Premium, Premium (H 40/50 EP and eGen Flex), Fleets, Premium + Flash, and Classic. Premium + Flash adds flashing of Allison 5th/6th Gen TCMs; Classic is full-functionality diagnostic software for 1000/2000 and 3000/4000, and off-highway, covering 4th Gen, WTEC3, WTEC2, CEC3, CEC2, CEC, and 1000/2000 Pre-4th Gen controls. Allison states DOC is RP1210C compliant and is sold by ETAS. The local archive has an incomplete `Allison_DOC_Installer_2026.msi` whose summary metadata reports `Allison DOC Client Installer 6.0.0 (x64)`; the separate partial Classic bootstrapper's manifest identifies `Allison DOC Classic` version `26.2.0`. | The reference for 3000PTS diagnostics and lawful TCM service. Premium + Flash is restricted to Authorized Allison Channel Partners and OEM engineers, not general fleets. A 2009 bus may be pre-5th Gen; identify control generation from the TCM label/serial and transmission serial before choosing DOC or Classic. |
| **Allison TCM Reflash (PCCS)** | `TCM Reflash V7.0` (`GN7801EN_202109`, September 2021) is a PC load-station application that runs standalone or from DOC. It downloads calibrations from PCCSWeb/CDS for TC10 5th Gen, 1000/2000 and 3000/4000 (6th Gen and earlier), off-highway CEC2/CEC3/CEC5, and H 40/50 EP. It identifies targets by TCM serial, TCM assembly number, VIN, transmission serial, or CIN; calibration requests expire after 10 days; it checks vocational mismatch and records a load report. 6th Gen requires Allison certificates online or a USB dongle offline; bench work uses the J-47276 harness and J-42455-A load box/power supply. | A separate authorized calibration-delivery and load-station workflow, not a generic raw-flash source. Preserve request/approval, exact identifiers, before/after calibration IDs and the load report. Never call this a calibration blob or infer support for this bus from the tool's model coverage. |

For diagnostics, a useful app workflow is: connect and identify all responding modules; show active, pending, and previously active status where supported; request freeze-frame data; preserve a dated report; show raw SPN/FMI and the source module; provide generic code definitions with confidence/provenance; open the exact service procedure; then refresh after repair. Clearing should be a deliberate, logged action after preserving the report and following the code-specific service plan. An active condition may set again, and clearing is not a repair.

## 6 December 2026 update

**Evidence status.** In this section, **verified** means stated in an official Allison, ScanGauge, or NEXIQ document or page; **static observation** means read from a local file or installer manifest without executing it; **vendor claim** means a vendor statement not independently bench-tested; **inference** means a conclusion drawn from those facts; **unknown** means not established. The reviewed material is documentation and metadata only. No proprietary code or licensed payload is reproduced here.

### Allison DOC 2026 and DOC Classic 2026.2

- **Verified:** Allison's official service-tools page describes DOC as the only Allison Authorized tool for diagnosing, troubleshooting, servicing, and reprogramming Allison propulsion systems. It lists Premium, Premium (H 40/50 EP and eGen Flex), Fleets, Premium + Flash, and Classic. Premium + Flash provides all Premium functionality plus the ability to flash Allison 5th and 6th Gen TCMs. Classic is full-functionality diagnostic software for 1000/2000 and 3000/4000, and off-highway, covering 4th Gen, WTEC3, WTEC2, CEC3, CEC2, CEC, and 1000/2000 Pre-4th Gen controls. DOC and DOC Classic are sold by ETAS. [Allison Electronic Diagnostics + Service Tools](https://www.allisontransmission.com/aftermarket-and-channel/parts-and-service/service-tools--information/electronic-diagnostics--service-tools)
- **Verified:** DOC is Windows-based and RP1210C compliant; a compatible RP1210C VCI/translator is required. [Allison Electronic Diagnostics + Service Tools](https://www.allisontransmission.com/aftermarket-and-channel/parts-and-service/service-tools--information/electronic-diagnostics--service-tools)
- **Static observation:** The 25 September 2026 installer help is marked `V9.0`, updated 25 September 2026, and carries `Allison Transmission: Business Use Only`. It is an installer/network-whitelist support document, not a vehicle applicability statement.
- **Static observation:** The local Classic bootstrapper `archive/software/allison/_partial_old/Allison_DOC_Classic_Installer_2026.2.exe` (partial download; 141,344,768 bytes at review on 6 December 2026) contains a WiX Burn manifest naming `Allison DOC® Classic`, `DisplayVersion 26.2.0`, publisher `Allison Transmission`, and bundle file `AllisonDOCInstaller2026.2.0.exe`. This verifies the package's self-identification, not a completed install, licensing, or coverage of this transmission.
- **Static observation:** The local `archive/software/allison/Allison_DOC_Installer_2026.msi` was still downloading/incomplete at review on 6 December 2026 (the downloader held the file open; 7-Zip reported a data error in `media1.cab`; no stable whole-file SHA-256). Its readable MSI summary metadata reports `Allison DOC Client Installer 6.0.0 (x64)`, author `ETAS GmbH`, created 20 April 2026. Treat `6.0.0` as the installer's self-reported version, not proof of a completed install or vehicle coverage. "Allison DOC 2026" remains the project/acquisition release designation for this current 5th/6th-generation installer.
- **Inference:** For a 2009 3000PTS, the DOC-vs-Classic decision must follow the actual TCM generation. Do not choose Classic merely because the bus is old, or DOC merely because it is current.

### Offline and supplementary resources

- **Verified:** DOC offline mode is selective. The user saves a vehicle for offline use and selects which tests/tools will be available; only those selected tools and tests are accessible offline, with an `Offline Mode` indicator. [DOC User Manual v3](https://hub.allisontransmission.com/docs/librariesprovider2/allison-doc-training-resources/v3_allison-doc-user-manual.docx?sfvrsn=169c771e_1)
- **Verified:** The current DOC is online-first. Offline data packages are downloaded before a job and expire after 30 days; Premium Flash, Premium, and Fleet subscriptions each list 30-day offline access. Recordings are saved in the cloud and can be reached from the recording computer's datalogger or from vehicle history when the TCM serial is known. [Allison DOC FAQs](https://www.allisondoc.com/en/faqs/)
- **Verified:** For 6th Gen offline programming, Allison certificates are required. They can be obtained online through the initial login/PCS or offline through a USB dongle; the dongle has PIN, certificate-status, provisioning, and remaining-sign management. [TCM Reflash User Guide](https://hub.allisontransmission.com/docs/librariesprovider2/allison-tcm-reflash/trf70_user_guide.pdf?sfvrsn=cb33c31d_0)
- **Static observation:** `AllisonSupplementaryFiles_2025K252.zip` is a complete local ZIP (SHA-256 below) containing `AllisonSupplementaryFiles_2025.msi`. The MSI's CAB payload lists `DATFile1`–`DATFile6` and `VMCFile1`–`VMCFile6`. The reviewed Allison documents do not define these payloads. Do not describe them as calibrations, coverage, or a source for this bus without further authorized evidence. The ZIP was not executed and its payloads were not interpreted.
- **Inference:** Supplementary/offline files support a service workflow; they are not a public calibration library and do not remove the need for Allison authorization, target identity, or a compatible calibration request.

### TCM Reflash V7.0

- **Verified:** `TCM Reflash (PCCS) V7.0`, document `GN7801EN_202109`, dated September 2021, is a PC-based system for authorized users to download and install calibrations for TC10 5th Gen, 1000/2000 and 3000/4000 (including 6th Gen and earlier), off-highway CEC2/CEC3/CEC5, and H 40/50 EP. It runs standalone or can be launched from DOC. [TCM Reflash User Guide](https://hub.allisontransmission.com/docs/librariesprovider2/allison-tcm-reflash/trf70_user_guide.pdf?sfvrsn=cb33c31d_0)
- **Verified:** It uses host systems `PCCSWeb` and the 5th/6th Gen `CDS`, plus a PC load station. Calibration requests can be identified by TCM serial, TCM assembly number, VIN, transmission serial, or (4th Gen) CIN. A calibration request expires 10 days after entry; expired items can be re-downloaded. [§2.5, §2.5.3]
- **Verified:** Before loading, the application displays a Vehicle Calibration Verification screen, asks the user to confirm the vehicle vocational model, reads the current TCM configuration, and checks for an incorrect calibration level. It records a Load Report and a local calibration/load log; distributor/dealer users must enter RO number, VIN, transmission serial, and comments. A typical read/write may take up to 15 minutes. [§3.3]
- **Verified:** `Fast Write` and `Fast Read` are off by default. If a load disconnects partway, Allison directs the user to check cables/devices and uncheck Fast Read/Fast Write. H 40/50 EP users should leave them off. [§2.7, §4.3]
- **Verified:** For maximum 5th/6th Gen capability, Allison recommends RP1210C or higher translators. Wireless/Bluetooth connections are not allowed for TCM Reflash. [§2.7]
- **Verified:** 6th Gen certificates are required; online use obtains them through PCS, offline use requires a USB dongle. Bench setup for 4th/5th/6th Gen uses the `J-47276` harness with the `J-42455-A` load box/power supply; the J1962 option needs `J-47949`/`J-47949-A`. [§2.7.5.1, §7.1]
- **Static observation:** The scanned `Allison_TCM_Reflash_Load_Station_Checklist.pdf` is a 2005-era load-station checklist listing the J-42455-A load box/power supply, J-42456/J-42454/J-43794-A/J-47276 harnesses, DPA4 USB or Softing CANCard2/CAN-AC2 translators, and various Deutsch/OBDII/GMLAN adapters. Treat it as a historical static observation of a bench kit, not as the current minimum requirement or as evidence that this bus needs every listed item.
- **Static observation:** The recalibration request form asks for VIN, transmission serial and model, original CIN (required for 5th/6th Gen), TCM/ECU serial, desired change, and requester/contact details. It does not itself grant a calibration change. [Recalibration Request Form](https://hub.allisontransmission.com/docs/librariesprovider2/allison-tcm-reflash/recalibration-e-mail-request.docx?sfvrsn=c673151d_2)
- **Unknown:** The reviewed material does not establish which TCM generation, calibration, CIN, or assembly number is installed on this PB305, and does not authorize a vocational/range change.

### ScanGauge D, ScanGauge 3/III, and ScanGauge HD

- **Vendor claim (ScanGauge D):** Works with J1939 and J1708; most 1987 and newer large diesel over-the-road vehicles; includes a J1939 9-pin cable and J1708 6-pin adapter; reads and clears DTCs. [ScanGauge D](https://www.scangauge.com/products/scangauge-d/)
- **Vendor claim (ScanGauge 3/III):** Works with 1996 and newer OBD-II cars, trucks, and hybrids; compatible with OBD-II protocols including WWH-OBD; includes a 6-foot OBD-II cable; reads and clears trouble codes. The same page tells Class 6–8/9-pin J1939 users to see ScanGauge HD. [ScanGauge 3](https://www.scangauge.com/product/scangauge-3/)
- **Vendor claim (ScanGauge HD):** Heavy-duty product for 1987+ vehicles with J1939 9-pin or J1708 6-pin ports, including 2017+ green Type II 9-pin; explicitly not for 1996+ cars/light trucks. [ScanGauge HD](https://www.scangauge.com/products/scangauge-hd/)
- **Inference:** ScanGauge III is not a substitute for a heavy-duty J1939/J1708 tool and is not evidence of Allison 3000PTS coverage. ScanGauge D/HD are gauge/trip/code-reader products, not Allison service, calibration, or flash tools.

### NEXIQ USB-Link 3

- **Verified (product page):** Wired `NQ121054` and wireless `NQ121052`; Windows 10/11, iOS, and Android; USB 2.0. Vehicle protocols listed: CAN FD / J1939 FD / ISO15765 FD at 250k/500k/1M with auto baud; single-wire CAN; ISO 11898-3 fault-tolerant CAN; DoIP; J1708; J1850 VPW; J1850 PWM; ISO 9141/KWP2000; ALDL 9600/8192; ATEC 160. API: RP1210 a/b/c/d; J2534 (2004 draft) and J2534-1 partial implementation (commercial-vehicle-focused). [NEXIQ USB-Link 3 wired](https://www.nexiq.com/Shopping/Product_GEX.aspx?ProductNumber=NQ121054)
- **Verified (installation manual):** The manual's specification table lists `TMC RP1210A, RP1210B, and RP1210C compliant`, CAN FD/J1939 FD/ISO15765 FD, SWCAN, FTCAN, DoIP, J1708, J1850 VPW, ISO PWM, ISO 9141/KWP2000, ALDL, and ATEC. The product page adds RP1210D and J2534 claims not present in the manual table. Treat the product page as the broader current vendor claim and the manual as the older/static baseline. [NEXIQ USB-Link 3 Installation Manual](https://download.nexiq.com/Nexiq/Support/USB-Link3_Installation_Manual.pdf)
- **Verified:** Allison's DOC FAQ lists the NEXIQ USB-Link 3 and USB-Link 2 among supported translators, alongside DG Technologies DPA XL/DPA 5 and Noregon adapters. [Allison DOC FAQs](https://www.allisondoc.com/en/faqs/)
- **Vendor claim:** The product page lists OEM approvals including International Motors and Allison Transmission.
- **Inference:** USB-Link 3 satisfies the hardware/protocol layer for DOC's RP1210C requirement and for TCM Reflash, but adapter approval does not grant software entitlement, calibration approval, or permission to flash a vehicle. J2534 support alone does not establish Allison flashing support.

### Lawful flashing, calibration, and configuration pairing

Flashing, calibration, and configuration pairing remain a core DieselCairn capability only as an authorization-gated workflow. The reviewed evidence supports this gate sequence:

1. **Exact target identity.** Record VIN, TCM part/assembly number, TCM serial, transmission model/serial, current calibration ID/CIN, control generation, and vocational configuration from the connected module and the labels. Do not infer identity from "3000PTS," model year, or a seller listing.
2. **File compatibility.** Use a calibration delivered for that exact target by the authorized Allison channel. Match control generation, TCM assembly, transmission serial/VIN, and vocational model. A 10-day request window and a vocational-mismatch check are controls, not suggestions.
3. **OEM approval.** Obtain written authorization/entitlement for the intended calibration, range, feature, or vocational change. If a secured OEM gateway is present, obtain the OEM unlock/authentication. Premium + Flash and TCM Reflash access are restricted; do not route around them.
4. **Stable power.** Use a vehicle battery maintainer/power supply or the specified bench load box/power supply. Keep ignition on and avoid low-voltage or interrupted writes; Allison describes read/write times up to 15 minutes.
5. **Backup and recovery.** Preserve the pre-write health report, calibration information, TCM/transmission identity, and load/request records. Confirm the authorized recovery path before writing. Do not assume DOC or TCM Reflash provides a full binary backup of the current calibration; the reviewed documents describe calibration requests and load reports, not a public image-extraction function.
6. **Bench validation.** For bench work, use the generation-correct harness and load box (`J-47276` plus `J-42455-A` for 4th/5th/6th Gen; `J-47949`/`J-47949-A` for the J1962/GMLAN path) and validate communications, target identity, and power before any write.
7. **Post-write verification.** Re-read calibration/TCM information where the tool supports it, review the Load Report and logs, check for DTCs, confirm the expected vocational/feature configuration, and road-test only under safe and lawful conditions. Record the result against the VIN and TCM serial.

**No calibration blob was obtained.** The local archive contains documentation, installer metadata, a supplementary-files package, and a dyno calibration list. The dyno list is a set of example stock/dyno assembly numbers, not an authorization or a calibration image for this bus. The EULA limits use to an Allison Authorized Entity and prohibits reverse engineering, modification, and distribution; nothing in this document grants those rights.

### Local evidence and hashes

All listed copies were acquired on 6 December 2026. Hashes are of the local files. Two installers discussed above, `Allison_DOC_Installer_2026.msi` and `Allison_DOC_Classic_Installer_2026.2.exe`, were partial downloads with no stable whole-file hash, so they are not included in this table; their version identifiers come only from the readable package metadata quoted above.

| Local file | Source URL | Acquired | SHA-256 |
|---|---|---|---|
| `Allison_DOC_User_Manual_v3.docx` | https://hub.allisontransmission.com/docs/librariesprovider2/allison-doc-training-resources/v3_allison-doc-user-manual.docx?sfvrsn=169c771e_1 | 2026-12-06 | `7b43eca0366699ff80fb5166e4ef21bd42213cbf9d6164d0b6b4cf2495937f53` |
| `Allison_DOC_Installer_Help_2026-09-25.pdf` | https://hub.allisontransmission.com/docs/librariesprovider2/allison-doc-training-resources/v9_20260925_allison-doc-installer-help.pdf?sfvrsn=17b46a1e_1 | 2026-12-06 | `de337e97f560f1b1ded95a1c537c89eedaf9f4c0ab0c57aa0be4fbbebc540e4d` |
| `Allison_DOC_FAQs.pdf` | https://hub.allisontransmission.com/docs/librariesprovider2/allison-doc-training-resources/ati_doc_faqs.pdf?sfvrsn=5d268d1d_1 | 2026-12-06 | `742e4a313a8342eeba81bb318da87c99b5f34cbf9b81e40e4295b118b675ff56` |
| `Allison_DOC_R155-R156_OEM_Requirements_2026-08-03.pdf` | https://hub.allisontransmission.com/docs/librariesprovider2/allison-doc-training-resources/20260803_allison-doc-r155-r156-oem-requirements-table.pdf?sfvrsn=9b536c1e_1 | 2026-12-06 | `bc23056b97e78ae4835d5ad9f3155edd0097fbc3adc4533a799774547d91955e` |
| `Allison_TCM_Reflash_User_Guide_TRF70.pdf` | https://hub.allisontransmission.com/docs/librariesprovider2/allison-tcm-reflash/trf70_user_guide.pdf?sfvrsn=cb33c31d_0 | 2026-12-06 | `665bfa954b3b0c2a3dae0895eb3876a8eee1f930516377844ea7b8364fe09437` |
| `Allison_TCM_Reflash_Load_Station_Checklist.pdf` | https://hub.allisontransmission.com/docs/librariesprovider2/allison-tcm-reflash/tcm_reflash_load_station_tool_check_list.pdf?sfvrsn=7573151d_0 | 2026-12-06 | `8e33f51ba9ba845d01ecf59060223a0326591a18f0e25382094f9cda7b795340` |
| `Allison_TCM_Reflash_EULA.pdf` | https://hub.allisontransmission.com/docs/librariesprovider2/allison-tcm-reflash/allison-transmission-tcm-reflash-end-user-license-agreementb3ce8b59281567eeb272ff1200a566aa.pdf?sfvrsn=7cdbec1d_2 | 2026-12-06 | `ef993abe18a819c02b1442377523fe8bde0cc395efc728a07d8f4dec051fd2d4` |
| `Allison_TCM_Reflash_Recalibration_Request_Form.docx` | https://hub.allisontransmission.com/docs/librariesprovider2/allison-tcm-reflash/recalibration-e-mail-request.docx?sfvrsn=c673151d_2 | 2026-12-06 | `40a5cd4612e18e9e982741f39536e0de51e561a5b693943b6f1a5fa1153469c7` |
| `Allison_Dyno_Calibrations_2026-07-08.txt` | https://hub.allisontransmission.com/docs/librariesprovider2/allison-doc-downloads/dynocals_list_2026_0708.txt?sfvrsn=7c2e6d1e_1 | 2026-12-06 | `02353b6447520053771c444c40af51e5036b0cc95dd67d4b6e8882f94952ef87` |
| `AllisonSupplementaryFiles_2025K252.zip` | https://atihubprod1.blob.core.windows.net/allisondoc/AllisonSupplementaryFiles_2025K252.zip | 2026-12-06 | `43ed054893432192af3dcb8e412841d2bbd63de616e2de40118cf2f76daa3a6c` |

## Target-family evidence found

- Navistar IK2600272 is a current, NHTSA-hosted programming information bulletin. Its public compatibility table groups MaxxForce DT/9/10 model years 2007–2009 as **ECM only**, with later years changing to ECM/IDM. It lists historical and current Navistar tools by engine generation. This is useful family-level guidance, not the owner's VIN build sheet or module readout.
- Navistar's 2007 MaxxForce DT/9/10 training material describes the engine as a single-box electronic control system; it says the 2007 ECM combines ECM and IDM functions, has three connections, and is mounted at the left rear of the crankcase. Treat these as engine-family teaching material and confirm against the actual engine and harness.
- Allison Genuine Parts guidance says the transmission serial should be available for parts ordering and directs users to identify the correct TCM. This supports an identity-first workflow; it does not yield a TCM part number from “3000PTS.”
- A 2021 Allison service information letter describes a later 6th-generation control release for 1000/2000/3000/4000 families and new TCM, selector, speed sensor and security features. This is later than the reported 2009 bus and must not be used to infer its TCM generation.

## Module access notes (owner's bus)

- The 2007–2009 MaxxForce ECM factory diagnostic path carries an **8-byte customer/fleet password**, space-padded. The recovered plugin keeps that password as empty session state unless a password is configured, and represents "no password" as eight spaces. This is the vehicle's own credential, not a seed/key challenge: record and use the owner's password if one is set.
- The same plugin also contains an **OEM service-tool license token** derived from the tool's own identifier and encrypted with built-in keys. That token authorizes the vendor's tool/subscription, not a vehicle function. It is out of scope for this project and is not implemented.
- No vehicle seed/key challenge was found in the recovered MaxxForce ECM plugin. Try read-only diagnostic services first; do not assume an ECM security-access step is required.
- The Allison 3000PTS path is separate: the recovered Allison routine implements seed/key levels 1 and 3. Confirm which level this 2009 Gen4 controller actually expects on the bench before sending a key.

## Vendor, supplier, and parts leads

Aftermarket and salvage catalogs publicly associate several engine ECM labels with 2007–2010 MaxxForce DT applications, including SID 904 / 5WS40600-family descriptions and Navistar numbers such as 1883034C91. These are **search leads only**: catalogs can combine model years, engines, serial ranges, supersessions and core variants. They are not sufficient evidence to buy a controller or select a calibration. Require the bus VIN/build record plus the actual ECM label/serial and engine ESN; have the authorized service channel confirm interchange and programming requirements.

Allison 3000-series TCM listings likewise vary by control generation, voltage, feature package, calibration and transmission serial. Allison's own parts guidance asks for the transmission serial. Do not use a seller cross-reference as a pairing or flash instruction. Capture the TCM label and electronic identity, transmission model/serial/assembly number, selector identity and calibration/CIN before sourcing a replacement.

No supplier was established from public evidence as the manufacturer of the specific ECM or TCM installed on this owner's bus. Do not infer Bosch, Cummins, Allison or other vendor authorship from generic product-family resemblance, chip markings on a different unit, or a used-parts listing.

## Patent and design-record search

Searches of public patent records surfaced general powertrain/control disclosures, including:

- [US 6,248,041 B1, Engine control system linked to vehicle controls](https://patents.google.com/patent/US6248041B1/en), assigned in the record to International Truck and Engine / related International entities. It describes an engine/vehicle control architecture; it is not a MaxxForce DT ECM schematic or calibration description.
- [US 11,047,474 B2, Control system and method thereof for multispeed transmission](https://patents.google.com/patent/US11047474B2/en), assigned to Allison Transmission. This is a later multi-speed control disclosure, not evidence that the 2009 3000PTS has a hidden sixth range or that its controller supports a given reconfiguration.
- [US 12,237,971 B2, Systems and methods for initiating over-the-air programming of a TCM](https://patents.google.com/patent/US12237971B2/en), assigned to Allison Transmission and based on a 2018 priority filing. It concerns a later connected-service programming architecture, not the local programming protocol for this bus.
- [CA 1,296,409 C, Electronic governor interface module](https://patents.google.com/patent/CA1296409C/en), assigned to Navistar International Transportation Corp. The record is expired and concerns older governor interfaces, not this ECM.

Patent publications describe claimed inventions and examples. They generally do not publish production ECU/TCM board layouts, firmware, target-specific calibrations, dealer authorization logic, or complete service procedures. The reviewed patent records do not expose a lawful shortcut for module pairing, calibration changes, or sixth-gear enablement. They are useful for terminology and design history only; DieselCairn should implement protocol features from public standards and licensed/authorized interfaces, not copy proprietary controller code or treat patent text as a wiring or flash specification.

## DieselCairn feature implications

1. Give faults a dedicated top-level **Diagnostics / Faults** route, refresh control, module filter, active/history sections, raw SPN/FMI, occurrence count and source address when available.
2. Keep a generic FMI dictionary separate from vehicle-specific SPN definitions. Unknown SPNs must remain explicitly unknown rather than receiving guessed English meanings.
3. Store report/capture before any clear action. Show exactly which modules will receive a clear request and which report is being retained.
4. In simulator mode, allow a user to generate arbitrary valid SPN/FMI DM1 fixtures and clear only the synthetic fixture list. The UI must label those controls SIMULATOR.
5. In vehicle mode, do not enable a clear, actuator, regen, parameter, or flash command unless the link, module identity, supported service and target-specific procedure are implemented and validated. Keep confirmation and audit logs separate by module.
6. Use NED/ServiceMaxx and Allison DOC as feature references; do not claim full parity from matching names in navigation. Unsupported service-bay tests, snapshot playback formats, proprietary parameters, and flash operations remain unimplemented until licensed specifications and verified target data exist.

## Evidence gaps and unknowns

- Vehicle-specific identity is not established: the actual TCM generation, TCM part/assembly/serial, transmission serial, current CIN/calibration ID, vocational configuration, and any secured OEM gateway state for this 2009 PB305 still require a physical label/readout and VIN/build record.
- No VIN/build record or written Allison/OEM authorization for a calibration, vocational, range, or feature change on this vehicle was reviewed. The 2026-08-03 R155/R156 table is an OEM-gateway summary for listed models; it does not list International/Navistar or this bus.
- `Allison DOC 2026` is only partially verified: the incomplete local MSI's summary metadata reports `Allison DOC Client Installer 6.0.0 (x64)`, but the package was not complete and was not installed. `Allison DOC Classic 26.2.0` is verified only from the Burn manifest of a partial bootstrapper, not from a completed installation or a vehicle test.
- The `DATFile`/`VMCFile` payload semantics in the supplementary package are not defined by the reviewed documents and were not interpreted. The package is not evidence of a calibration for this transmission.
- No calibration file, CIN, seed/key, proprietary protocol capture, or licensed payload was obtained. No bench or vehicle write was performed for this update.
- The 2005 load-station checklist is historical and may not reflect current TCM Reflash hardware requirements; the current TCM guide is the controlling procedure.
- ScanGauge and NEXIQ facts are vendor claims and product documentation, not bench tests on this bus. Adapter or gauge compatibility does not establish Allison service authorization.
- No claim is made that any reviewed tool can lawfully enable a sixth range, change horsepower/torque, alter emissions, or pair a replacement TCM on this vehicle without the gates above.

## Sources

- [Navistar Public Information Portal: software downloads and guides](https://msi.navistar.com/public/documents/0001360585.xml)
- [Navistar Engine Diagnostics User Guide (official public portal PDF)](https://msi.navistar.com/public/ned/4328482.pdf)
- [Navistar IK2600272: Vehicle Programming Information Associated With 2-Box Engines](https://static.nhtsa.gov/odi/tsbs/2025/MC-11015062-0001.pdf)
- [Navistar 2007 MaxxForce DT/9/10 engine training material](https://www.navistarlearning.com/dotnet/application/downloadcontent.aspx?content_id=12401)
- [Allison Electronic Diagnostics + Service Tools](https://www.allisontransmission.com/aftermarket-and-channel/parts-and-service/service-tools--information/electronic-diagnostics--service-tools)
- [Allison Service Tools + Information](https://www.allisontransmission.com/aftermarket-and-channel/parts-and-service/service-tools--information)
- [Allison Genuine Parts Guide](https://www.rtsallison.com/sites/default/files/usermanual/RTS%20Parts%20Guide_Generic_digital.pdf)
- [Allison 6th Generation Controls SIL 14-TR-21, hosted by NHTSA](https://static.nhtsa.gov/odi/tsbs/2021/MC-10203293-9999.pdf)
- [J1939 FMI definitions in NHTSA-hosted technical service material](https://static.nhtsa.gov/odi/tsbs/2018/MC-10145133-9999.pdf)
- [Navistar DLB programming bulletin hosted by NHTSA](https://static.nhtsa.gov/odi/tsbs/2022/MC-10213188-0001.pdf)
- [Allison DOC FAQs (ETAS webshop)](https://www.allisondoc.com/en/faqs/)
- [Allison TCM Reflash User Guide V7.0 (TRF70)](https://hub.allisontransmission.com/docs/librariesprovider2/allison-tcm-reflash/trf70_user_guide.pdf?sfvrsn=cb33c31d_0)
- [Allison DOC User Manual v3](https://hub.allisontransmission.com/docs/librariesprovider2/allison-doc-training-resources/v3_allison-doc-user-manual.docx?sfvrsn=169c771e_1)
- [NEXIQ USB-Link 3 wired product page](https://www.nexiq.com/Shopping/Product_GEX.aspx?ProductNumber=NQ121054)
- [NEXIQ USB-Link 3 Installation and Setup Manual](https://download.nexiq.com/Nexiq/Support/USB-Link3_Installation_Manual.pdf)
- [ScanGauge D](https://www.scangauge.com/products/scangauge-d/)
- [ScanGauge 3 (ScanGauge III)](https://www.scangauge.com/product/scangauge-3/)
- [ScanGauge HD](https://www.scangauge.com/products/scangauge-hd/)
