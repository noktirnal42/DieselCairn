# Product TODOs

## Design and usability

- [x] Replace the generic demo gauge/card dashboard with a restrained, information-dense heavy-duty scan-tool layout.
- [x] Replace the playful orange/mint palette with neutral instrument surfaces and semantic status colors.
- [x] Add a custom app icon and matching vector brand mark for DieselCairn.
- [x] Review Mac navigation and fix Vehicle Profile label overflow and bench metric wrapping; recheck both screens on the Mac.
- [x] Review current profile and Flash Studio layouts on the physical iPhone.
- [ ] Check VoiceOver, keyboard navigation, contrast, and Dynamic Type on the physical devices.
- [x] Add a Diagnostics route for simulator-only SPN/FMI fault injection and clearing, with plain-language generic FMI definitions and explicit live-clear boundary.

## Vehicle diagnostics and programming

- [x] Keep the VIN entry local to the profile; preserve RE300 (badge/series) separately from PB305 (school-bus model number). The owner supplied the VIN, but it is intentionally not embedded in public source/docs.
- [x] Record owner-reported fleet operator/number and the visible engine block casting mark separately from unique engine and ECM serial identifiers.
- [ ] Obtain the VIN-specific International build/feature record and matching RE electrical diagram/manual revision; public vPIC decoding is not a build sheet.
- [ ] Record engine ESN, EFRC, ECM SID/part number, software/calibration IDs, transmission model/serial/assembly number, and TCM label/generation from the actual bus or authorized OEM reports. Do not infer these from PB305 or year alone.
- [ ] Verify live RE300 ECM/TCM identity, fault retrieval, and parameter support using an identified adapter on an isolated bench.
- [ ] Document supported OEM flash containers and implement executable flash-program generation only after their format and target rules are verified. See the [vehicle software exemption and its limits](docs/COMPLIANCE_DMCA_1201.md).
- [ ] Implement a programming transport with interruption recovery, stable-power checks, identity binding, and operation logs. See the [vehicle software exemption and its limits](docs/COMPLIANCE_DMCA_1201.md).
- [ ] Complete J1708/J1587 simulator GUI controls and adapter firmware (real-time idle qualification, priority, echo collision, retry and error cases); current software model is not electrical emulation.
- [ ] Find, license-check, download and evaluate reusable J1939/J1708 simulator nodes; otherwise build dedicated physical simulator firmware and GUI controls.
- [ ] Design/validate dual-link adapters and separate physical J1708 + J1939 simulator nodes; obtain connector/build-specific evidence and review circuitry before ordering a vehicle-facing design.
- [ ] Acquire no calibration binary until ECM/TCM labels are read and a target-specific file is identified. Official Navistar/Allison tools are the preferred, safest source, but are not a precondition to circumvention where circumvention is a necessary step for diagnosis, repair, or lawful modification under 37 CFR 201.40(b)(13); confirm the modification is lawful (including emissions legality) before executing.
- [ ] Confirm the installed Allison series, TCM generation/calibration, speed/tire ratios, and OEM approval before evaluating sixth range.
- [x] Research official Navistar/Allison diagnostic product features and public module/patent records; document their limits and relevance to DieselCairn.
- [ ] Verify the three adapter paths (STM32 + CAN controller, Arduino + CAN controller, FT232H + CAN controller) independently and document which functions each supports.

## Core capabilities (reframed from documentation refresh)

- [ ] **Flashing, calibration transfer, configuration backup/restore, module pairing, and lawful supported configuration/performance changes** are core DieselCairn product capabilities — not optional, referral-only, or hypothetical. Implementation status is tracked separately from product direction.
- [ ] Sixth-range (6th gear) enablement for Allison MD3060: guided, verified, reversible workflow using factory mechanism (TCM calibration update via RP1210/USB-NR). Safety gates: immutable backup, payload hash, voltage guard, bench dry-run, post-write verification, one-tap restore.
- [ ] ECM/TCM pairing wizard: inventory both modules, show mismatches, write TCM engine-type/max-torque/retarder config, write ECM transmission-type/gear-count, clear adaptives, verify J1939 handshake, export pairing report.
- [ ] Vehicle Passport: read/archive every reachable module's identity, calibration IDs, programmable parameters, and full images where supported; diff over time; restore.
- [ ] Maintain target-specific identity, authorization/approval, file compatibility, stable-power, backup/recovery, bench-validation, and post-write verification gates on every write. No "never emit unlock" blocker wording — the capability is core; the gates ensure safety.

## Documentation refresh and platform expansion

- [ ] Perform a repository-wide documentation refresh using the latest verified research, official installer static-analysis evidence, public source material, and the project artifact manifest. Update every affected `README`, specification, research report, wiki page, reference index, generated-site source, and printable-PDF generator; correct or remove superseded, outdated, duplicated, or unsupported claims; record research/version dates, source URLs, artifact filenames, and SHA-256 hashes; then rebuild and link-check the site and PDFs.
- [ ] Reframe flashing, calibration transfer, configuration backup/restore, module pairing, and lawful supported performance/configuration modifications as core DieselCairn product capabilities—not optional, referral-only, or merely hypothetical future work. Keep current implementation status distinct from product direction, and retain target-specific identity, authorization/approval, file compatibility, stable-power, backup/recovery, bench-validation, and post-write verification gates without wording that suggests DieselCairn will decline to implement the capability.
- [ ] Expand the product roadmap beyond the International RE300/PB305 baseline with pluggable OEM, vehicle, engine, transmission, and adapter module profiles for other popular school-bus/skoolie-conversion platforms. Define the shared profile schema, discovery/bundling model, compatibility matrix, provenance/versioning rules, and regression fixtures before claiming platform support.
- [ ] In a future acquisition session, download, hash, inventory, safely inspect, and reverse-engineer additional official factory diagnostic, configuration, calibration, pairing, and programming software for the priority skoolie platforms. Do not copy proprietary implementation code or redistribute licensed/calibration data; use the resulting observations to implement independent interfaces and behavior.
- [ ] Maintain a versioned factory-software acquisition manifest for each expansion target with platform/family, OEM, artifact name and role, official URL, acquisition date, version/build identifier, SHA-256, file type/architecture, embedded payload inventory, protected/encrypted components, observed protocols/services/resources, licenses/EULA restrictions, REA evidence IDs, extraction methods, analysis coverage, implementation implications, and unresolved unknowns. Keep the manifest's manifests and proprietary binaries outside Git; publish only hashes, schemas, and lawful findings.
- [ ] Establish the priority expansion sequence and acceptance gates before implementation begins: bus OEM/model/year/engine/transmission families, protocol and connector coverage, adapter compatibility, diagnostic/DTC/live-data parity, service tests, configuration backup, pairing, calibration import/verification, supported flashing/modification, and simulator fixtures. Prioritize by conversion prevalence and public evidence; label candidate platforms as hypotheses until confirmed.

## Simulation and release evidence

- [ ] Complete J1939 simulator coverage: receive-side BAM and receive-side RTS/CTS (`J1939RTSCTSReceiver`) are implemented; add expiry/pacing, transmit BAM, transmit-side RTS/CTS (as an initiator), address claim, DM2, request timeout and broader error injection.
- [ ] Update graphical wiki, GitHub Pages and printable PDF manuals after engineering decisions; verify citations, links and rendered pages.
- [x] Publish the source/docs remote; keep build products, secrets, owner VIN/captures and licensed OEM files out of the public repository.
- [ ] Expand PC/GUI multi-link simulation and firmware emulation where peripheral models are accurate; record model limits.
- [ ] Run current-limited adapter HIL checks and keep vehicle-level work gated on bench evidence.
- [x] Persist the development team in a gitignored signing configuration and verify a signed install on the paired iPhone.
- [x] Verify the installed build on the physical iPhone and record MacBook and iPhone evidence in `docs/DEVICE_QA.md`.
- [ ] Complete remaining file workflow and accessibility checks on both devices.

## Emissions-system diagnosis and repair (MaxxForce DT, 2009 RE300/PB305)
Scope: keep the factory EGR / aftertreatment-related systems working. Emissions delete or defeat work is out of scope.
- [ ] Research: EGR valve, EGR cooler, EGR delta-P and sensor fault tree; known failure causes and TSBs (archive/manuals/engine_maxxforce_dt).
- [ ] Spec: live-data checks (EGR position/command, cooler delta-P, boost, intake/exhaust temps, soot/regen state where the ECM reports it) via J1939/J1587 PIDs/SPNs.
- [ ] Spec: DM1/DM2 fault interpretation and guided troubleshooting per fault code.
- [ ] Spec: parked/stationary regen request workflow if supported by this calibration (check service docs first).
- [ ] Research: repair paths (clean/rebuild EGR cooler and valve, sensor tests, upstream causes such as injectors, turbo, duty cycle).
- [ ] Research: OEM calibration updates and TSBs that address EGR/DPF issues; how they are applied without a paid reflash subscription.
- [ ] Implement in DieselCairn: emissions health page driven by the above.

## Custom tuning: create, validate and flash (reading "abbd" as "and")
- [ ] Spec: calibration container model per module (Allison WTEC III TCM shift/range tables, 6th-range; MaxxForce DT non-emissions parameters such as governor/road-speed/idle/torque-curve limits where the format is understood).
- [ ] Safety framework: mandatory full backup of the stock image, checksum/CRC recompute, range limits per parameter, dry-run diff, rollback image, battery/voltage and bus-state interlocks.
- [ ] Editor UI: parameter tables with units, diff against stock, tune files as versioned packages with hashes.
- [ ] Flash path via the transport/dongle layer (specs 04/05), simulator-first.
- Out of scope: emissions delete/defeat tunes. The editor does not ship parameters or presets for them.
