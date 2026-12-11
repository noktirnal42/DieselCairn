# 06 — Emissions System Diagnosis & Repair Specification

**Vehicle:** 2009 International RE300 / PB305 (school bus conversion)  
**Engine:** MaxxForce DT (7.6 L inline-6, HEUI fuel system, VGT, dual EGR coolers)  
**Emission Standard:** EPA 2007 / EPA 2010 (verify by build date / ESN; 2009 MY spans both)  
**Aftertreatment:** DPF + DOC (no SCR, no DEF) — Downstream Injection (DSI) for active regen  
**Diagnostic Protocol:** J1939 (500 kbps, green 9-pin Deutsch) + J1587/J1708 (black 9-pin, 250 kbps)  
**Primary Software:** ServiceMaxx (legacy free J1708) / Navistar Engine Diagnostics (NED, subscription) / 3rd-party J1939 tools (BlueFire, ScanGauge KR, commercial HD scanners)

---

## 1. Scope & Constraints

| In Scope | Out of Scope |
|----------|--------------|
| Factory EGR system (valve, dual coolers, delta-P, sensors, wiring) | Emissions deletes, defeat devices, tuning, calibration modifications |
| Factory aftertreatment (DPF, DOC, PDOC, DSI/AFI, temp/pressure sensors) | Non-OEM DPF delete pipes, "race" calibrations |
| Live-data PIDs/SPNs for J1939 & J1587 | Proprietary calibration file reverse-engineering (separate track) |
| DM1 / DM2 message interpretation | TCM/ECM pairing, 6th-range unlock (see Spec 03) |
| Parked regen request workflow (if calibration supports) | |
| EGR cooler pressure-test & cleaning procedures (per IK1201086) | |
| DPF/DOC reuse guidelines & cleaning | |
| OEM TSBs / calibration updates (public NHTSA iKNow) | |

**Guiding principle:** Keep the factory emissions system working. All procedures use OEM service information (Navistar EGES/EGED manuals, NHTSA TSBs) and community-validated independent-mechanic workflows. No subscription-only tools are required; free/legacy ServiceMaxx J1708 + any J1939-capable adapter (RP1210B-compliant) suffices for live data and regen commands.

---

## 2. System Architecture Overview

### 2.1 EGR System (Dual-Cooler, Closed-Loop)

```
Exhaust Manifold → Exhaust-Side EGR Cooler → EGR Valve Manifold Assembly
                                              ↓
                                    EGR Control Valve (DC motor + IC position sensor)
                                              ↓
                                    Intake-Side EGR Cooler → EGR Mixer Duct → Intake Throttle (ETV)
```

- **EGR Valve:** Integrated DC motor + position sensor (SPN 27). ECM commands position based on speed/load. Valve reports actual position & temperature.
- **Coolant Flow:** Supply → exhaust-side cooler → intake-side cooler → deaeration port at top of intake cooler → return. Coolant passes *parallel* to exhaust flow.
- **Delta-P across EGR:** Not directly measured; flow inferred from EGR valve position + MAP/MAF correlation (AMS test).
- **Key TSB:** **IK1201086** (EGR Cooler Diagnostics, Rev 2, 2014-09-24) — supersedes manual bench-test procedure. Pressure-test at **55 psi for 10 min; drop > 5 psi = failed cooler**. Never remove gas box (cast iron inlet/outlet); service as assembly.

### 2.2 Aftertreatment System (DPF + DOC, DSI)

```
Turbo Outlet (LP) → Flex Pipe → DOC Inlet → DOC → DPF Inlet → DPF → DPF Outlet → Tailpipe
                              ↓                              ↓
                         DOCIT sensor                     DPFIT sensor
                              ↓                              ↓
                         DOCOT sensor                     DPFOT sensor
                                                      DPFDP sensor (diff pressure across DPF)
```

- **DSI (Downstream Injection) Unit:** Metered fuel from clean side of low-pressure fuel system → AFI (Aftertreatment Fuel Injector, poppet-type, mechanical). AFI only injects when line pressure exceeds cracking pressure.
- **Regen Types:**
  - **Active Regen:** Automatic while driving; ECM raises EGT via ETV closure + post-injection.
  - **Parked Regen (Stationary):** Driver-initiated (parked regen switch) or EST-commanded (OBFCT). Engine ramps to 1200–1800 rpm; ETV ~80% closed; EGR valve 0% (closed).
- **Soot Load (SPN 3719):** FMI 15 = Level 1 (regen needed), FMI 16 = Level 2, FMI 0 = Level 3 (severe). SPN 3936 FMI 0 = severe de-rate.
- **OBFCT (Onboard Filter Cleanliness Test):** KOER aftertreatment test; runs ~15 min; if soot high, extends another 15 min for full regen cycle.

---

## 3. Fault Tree — EGR Valve, Coolers, Delta-P & Sensors

### 3.1 EGR Valve (SPN 27)

| SPN | FMI | Condition | Primary Causes | Diagnostic Steps |
|-----|-----|-----------|----------------|------------------|
| 27 | 0 | EGRP over-temperature | Valve stuck, excessive duty cycle, cooling issue | Check valve temp PID; verify coolant flow; inspect for carbon buildup |
| 27 | 3 | EGRP signal high | Signal circuit open / short to power | Check wiring (ECM E2/E1 harness), connector pins, sensor resistance |
| 27 | 4 | EGRP signal low | Signal circuit short to ground | Same as FMI 3 |
| 27 | 7 | EGRP disagrees with commanded position | Mechanical binding, carbon buildup, actuator failure, position sensor drift | **AMS Test (KOER)** — graph EGR valve position vs. command; compare to Graph 1/2 in aftertreatment manual |
| 27 | 14 | EGR internal circuit failure | Valve internal electronics | Replace valve assembly |
| 2791 | 2 | EGR valve comm fault | J1939/J1587 comm loss to valve | Check CAN bus integrity, valve connector, terminating resistors |
| 2791 | 8 | EGR valve not receiving ECM PWM | PWM driver fault, wiring open | Check ECM PWM output, wiring to valve |

**Live-Data Checks (J1939 SPNs):**
- SPN 27 (EGR Valve Position) — commanded vs. actual (%)
- SPN 2791 (EGR Valve Controller) — communication status
- SPN 412 (EGR Temperature) — if equipped. (Earlier revisions said 3216; SPN 3216 is an aftertreatment NOx value, see docs/specs/REVIEW-2026-12-07-byte-layouts.md.)
- MAF (SPN 132), IMP (SPN 102), EBP (SPN 1209) — correlation during AMS test

**J1587 PIDs (ServiceMaxx legacy):**
- PID 27 (EGR Position), PID 173/174 (EGT), PID 102 (IMP), PID 105 (IMT)

### 3.2 EGR Coolers (Dual, Series)

**Failure Modes:**
1. **Internal leak (exhaust ↔ coolant):** Coolant consumption, white smoke, coolant in oil, low coolant (SPN 111 FMI 1). *Diagnosis: IK1201086 pressure test.*
2. **External leak (coolant):** Puddle under engine, low coolant.
3. **Restriction (soot/carbon):** High EBP, low EGR flow (SPN 2659 FMI 21), poor performance.

**IK1201086 Pressure Test Procedure (In-Chassis):**
1. Chock wheels, disconnect batteries.
2. Drain cooling system (KL5007NAV Coolant Management Tool).
3. Remove passenger inner fender, alternator, alternator bracket.
4. Disconnect coolant supply/return tubes at cooler front; disconnect deaeration line at top.
5. Assemble **KL20030NAV EGR Leak Detection Kit**:
   - Plug 20020-1 into deaeration fitting (or capped 3/8" hose).
   - Install coolant port plug 20020-2 into both coolant ports.
   - Attach pressure regulator + shut-off valve + air hose extension.
6. Pressurize to **55 psi**, close supply valve.
7. Monitor gauge **10 minutes**:
   - **Drop > 5 psi → COOLER FAILED → REPLACE** (kit 1889336C97 high-fin-density + O-rings 1844447C1).
   - **Drop < 5 psi → Cooler OK** → continue with "Coolant Leak to Exhaust/Intake" in diagnostic manual.
8. **Never** heat-gun/hot-tank test; thermal expansion mimics leaks. Never remove gas box.

**Repair Parts (per IK1201086):**
- Kit, EGR Cooler High Fin Density: **1889336C97** (qty 1)
- #214 O-Ring (coolant tubes): **1844447C1** (qty 2)
- Kit, Exhaust Ring Seal: **1889134C91** (qty 1, if leaking at manifold)

**SRT (Standard Repair Times) — RE Bus:** 5.6 hrs (below 245 HP), 6.0 hrs (245+ HP) for replacement; 1.4 hrs for pressure test only.

### 3.3 EGR Delta-P / Flow Inference

No dedicated delta-P sensor across EGR coolers. Flow inferred via:
- **AMS Test (KOER):** Graph EGR valve position, MAF, IMP. Good test = EGR position tracks command, IMP rises 8–13 psi during ramp.
- **SPN 2659 FMI 21 (EGR Low Flow):** Triggered when commanded EGR flow not achieved. Check: EGR valve binding, cooler restriction, ETV/boost issues, MAF calibration.
- **SPN 2659 FMI 20 (EGR High Flow):** Rare; check EGR valve stuck open, ETV stuck closed.

### 3.4 Key EGR-Related Sensors

| Sensor | SPN | J1939 PGN | J1587 PID | Typical Faults |
|--------|-----|-----------|-----------|----------------|
| EGR Valve Position | 27 | 65262 (EEC2) | 27 | FMI 0,3,4,7,14 |
| EGR Temperature | 412 | PGN UNVERIFIED | — | FMI 3,4 |
| Intake Manifold Pressure (IMP) | 102 | 65270 (IC) | 102 | FMI 2,3,4,7 |
| Intake Manifold Temp (IMT) | 105 | 65270 | 105 | FMI 2,3,4 |
| MAF | 132 | UNVERIFIED (not 65270; likely 61450) | 132 | FMI 3,4,11,13,14 |
| Exhaust Back Pressure (EBP) | 1209 | UNVERIFIED | — | FMI 0,1,2,3,4,7 |
| Barometric (BARO) | 108 | 65269 | 108 | FMI 2,3,4 |
| Engine Coolant Temp (ECT) | 110 | 65262 | 110 | FMI 2,3,4,15 |
| Coolant Level | 111 | 65263 | 111 | FMI 1,2 |

---

## 4. Live-Data Checks — J1939 SPNs & J1587 PIDs to Read

### 4.1 Core EGR/AMS Live Data (J1939 — 500 kbps, PGN list)

| Parameter | SPN | PGN | Source | Update Rate | Notes |
|-----------|-----|-----|--------|-------------|-------|
| EGR Valve Position (cmd/act) | 27 | UNVERIFIED (65262 is ET1, not EEC2) | ECM | 50 ms | Compare cmd vs act; >5% error = fault |
| EGR Temperature | 412 | UNVERIFIED | EGR Valve | 100 ms | >150°C sustained = cooling issue |
| Intake Manifold Pressure | 102 | 65270 (IC) | ECM | 50 ms | KOER AMS test: 8–13 psi ramp |
| Intake Manifold Temperature | 105 | 65270 | ECM | 100 ms | |
| MAF | 132 | UNVERIFIED | ECM | 50 ms | Calibrate via KOER MAF Sensor Cal procedure |
| Exhaust Back Pressure | 1209 | UNVERIFIED | TC1TOP sensor | 50 ms | <5 psi at lug-down = good |
| Engine Speed | 190 | 61444 (EEC1) | ECM | 10 ms | |
| Engine Load | 92 | 61443 | ECM | 50 ms | |
| Accelerator Pedal Position 1 | 91 | 61443 (ETC1) | ECM | 10 ms | |
| Fuel Rail Pressure (ICP) | 164 | 65263 (EFP) | ECM | 10 ms | 31,900 psi max at full load |
| BARO | 108 | 65269 | ECM (internal) | 1 s | |
| Coolant Temp | 110 | 65262 | ECM | 1 s | Must be >170°F for regen |
| DPF Soot Load | 3719 | 64891 (DPF) | ACM | 1 s | FMI 15/16/0 = level 1/2/3 |
| DPF Diff Pressure | 3251 | 64946 | ACM | 100 ms | <0.5 psi after full parked regen |
| DOC Inlet Temp (DOCIT) | 4765 | UNVERIFIED | ACM | 1 s | 550–800°F during OBFCT |
| DOC Outlet Temp (DOCOT) | 4766 | UNVERIFIED | ACM | 1 s | >900°F after DOC stabilized |
| DPF Inlet Temp (DPFIT) | 3242 | UNVERIFIED | ACM | 1 s | |
| DPF Outlet Temp (DPFOT) | 3246 | UNVERIFIED | ACM | 1 s | <1292°F during parked regen |
| AFT Fuel Pressure 1 | 3471 | 64900 | DSI | 100 ms | |
| AFT Fuel Pressure 2 | 4077 | 64900 | DSI | 100 ms | |
| AFT Fuel Doser (AFTFD) | 3479/3556 | 64900 | DSI | 100 ms | |
| ETV Position | 51 | 65266 (ETC2) | ETV | 50 ms | ~80% closed during parked regen |
| EBPV Position | 5543 | 65270 | EBPV | 50 ms | |
| VGT Wastegate (TC2WC) | 1189 | 65270 | Turbo | 50 ms | |

### 4.2 J1587 / J1708 PIDs (Legacy ServiceMaxx — 250 kbps)

| PID | Parameter | Notes |
|-----|-----------|-------|
| 27 | EGR Valve Position | Primary EGR feedback |
| 102 | Intake Manifold Pressure | Boost |
| 105 | Intake Manifold Temperature | |
| 108 | Barometric Pressure | |
| 110 | Coolant Temperature | |
| 111 | Coolant Level | |
| 132 | MAF | |
| 164 | Fuel Rail Pressure (ICP) | |
| 173 | Exhaust Gas Temp 1 (EGT1) | Pre-turbo / DOC inlet |
| 174 | Exhaust Gas Temp 2 (EGT2) | Post-turbo / DPF inlet |
| 190 | Engine Speed | |
| 91 | Accelerator Pedal Position | |
| 92 | Engine Load | |
| 168 | Battery Voltage | |

**Tool Note:** Free legacy ServiceMaxx reads J1708 only. It *detects* J1939 modules (ABS, TCM, shift pad) but **cannot read J1939 live data or command J1939 tests** (OBFCT, parked regen). For J1939 live data + KOER tests, use:
- **BlueFire J1939 adapter + tablet app** (live gauges, basic codes)
- **ScanGauge KR** (J1939-specific, reads SPNs, can trigger parked regen on some calibrations)
- **Commercial HD scanner** (NEXIQ USB-Link 2/3 + ServiceMaxx J1939 / NED / 3rd-party like Diesel Laptops, TEXA, JPRO)
- **RP1210B-compliant adapter + custom J1939 client** (DieselCairn target)

---

## 5. DM1 / DM2 Interpretation (J1939 Diagnostics)

### 5.1 DM1 — Active Diagnostic Trouble Codes (PGN 65226)

| Field | Description |
|-------|-------------|
| SPN (19-bit) | Suspect Parameter Number — identifies the component |
| FMI (5-bit) | Failure Mode Indicator — type of failure (see SAE J1939-73) |
| OC (7-bit) | Occurrence Count — how many times this fault has gone active |
| SPN Conversion Method | 0 = legacy (SPN ≤ 524287), 1 = extended |
| Lamp Status (4 bits) | Protect (Red Stop), Amber Warning, MIL, DPF Lamp — which lamps are commanded on |

**Common FMI Codes (SAE J1939-73):**
- 0: Data valid but above normal operational range (most severe)
- 1: Data valid but below normal operational range
- 2: Data erratic, intermittent, or incorrect
- 3: Voltage above normal / shorted high
- 4: Voltage below normal / shorted low
- 5: Current below normal / open circuit
- 6: Current above normal / grounded circuit
- 7: Mechanical system not responding properly
- 8: Abnormal frequency / pulse width / period
- 9: Abnormal update rate
- 10: Abnormal rate of change
- 11: Root cause not known
- 12: Bad intelligent device / component
- 13: Out of calibration
- 14: Special instructions
- 15: Data valid but above normal operating range (least severe)
- 16: Data valid but above normal operating range (moderately severe)
- 17: Data valid but below normal operating range (moderately severe)
- 18: Data valid but below normal operating range (least severe)
- 19: Received network data in error
- 20: Data drifted high
- 21: Data drifted low
- 31: Condition exists (binary)

**Lamp Mapping (MaxxForce DT):**
- **Red Stop Lamp (RSL):** Critical engine protection (oil pressure, coolant temp, overspeed) — **engine shutdown imminent**
- **Amber Warning Lamp (AWL):** Non-critical emissions/performance (most aftertreatment/EGR faults)
- **MIL (Malfunction Indicator Lamp):** HD-OBD relevant faults (SPN 3719, 3251, 4766, etc.)
- **DPF Lamp:** Solid = regen needed; Flashing = urgent regen / de-rate active

### 5.2 DM2 — Previously Active (Historical) DTCs (PGN 65227)

Same SPN/FMI/OC structure. Used for intermittent fault history. Clear with EST "Clear DTCs" (does not clear permanent HD-OBD faults — see below).

### 5.3 HD-OBD Permanent Faults (EPA 2010+)

- Set when active HD-OBD fault confirmed on 2nd drive cycle.
- Up to 4 stored. **Cannot be cleared by EST alone.**
- Clear methods:
  1. Monitor executes & passes on **3 consecutive drive cycles**.
  2. Active codes cleared with EST + monitor executes minimum required passes.
  3. **ECM calibration update** (reflash).

---

## 6. Parked Regen Request Workflow

### 6.1 Prerequisites (All Must Be Met)

| Condition | Required Value | Check Method |
|-----------|----------------|--------------|
| Engine Running | Yes | — |
| DPF Lamp | ON (solid or flashing) | Dash / DM1 lamp status |
| Parked Regen Switch | ON (momentary) | Dash switch / J1939 SPN 3697 |
| DPF Status (SPN 3703) | "Regen Needed" | EST Aftertreatment session |
| Red Stop Lamp | OFF | DM1 / dash |
| Engine Coolant Temp | ≥ 170°F (77°C) | SPN 110 |
| Vehicle Speed | 0 mph (stationary) | SPN 84 / VSS |
| Inhibiting DTCs | NONE active | DM1 — **except SPN 3719 FMI 15/16** |
| Regen Inhibit Switch | OFF | Dash / SPN 3698 |
| PTO Enable / PTO Switch | OFF | Dash / SPN 3699/3700 |
| Parking Brake | APPLIED | SPN 70 (Park Brake Switch) |
| Brake Pedal | NOT depressed | SPN 597 (Brake Switch) |
| Accelerator Pedal | 0% | SPN 91 |
| Clutch Pedal | NOT depressed | SPN 520 (Clutch Switch) |
| Transmission Position | Park or Neutral | SPN 523 (Trans Range) |
| Exhaust Temp Thresholds | Below safe limits | DOCIT <932°F, DOCOT <1202°F, DPFOT <1382°F |

### 6.2 Inhibitor Check (ServiceMaxx / EST)

1. KOEO, engine OFF → Load Aftertreatment session → **Inhibitors tab**.
2. Verify all show **"Not Inhibited"**:
   - AFT Regen Inhibit Status
   - Red Stop Alert Lamp
   - Regen Inhibit Switch
   - PTO Enable Switch
   - PTO Switch
3. Start engine → verify Parked Regen Inhibitors (Table 183):
   - Parking Brake Switch = **On**
   - Brake Pedal Switch = **Off**
   - Accelerator Pedal Position = **0%**
   - Clutch Pedal Switch = **Off**
   - Transmission Position = **Park or Neutral**

### 6.3 Initiating Parked Regen

**Method A — Dash Switch (Driver-Initiated):**
1. Meet all prerequisites above.
2. Press & hold Parked Regen Switch (typically momentary, labeled "REGEN" or "DPF") for 2–3 seconds.
3. DPF lamp should go solid; engine ramps to 1200–1800 rpm.
4. Monitor Aftertreatment session for typical values (Table 184):
   - ETV: 80% ±5% (closed)
   - EGR Position: 0% (closed)
   - DOCIT: 482–572°F (250–300°C)
   - DOCOT: >986°F (530°C) after 5–10 min
   - DPFOT: 1022–1112°F (550–600°C) after 10–15 min
   - DPFDP: Decreasing steadily once temps stable >1022°F

**Method B — EST Commanded (OBFCT / Onboard Filter Cleanliness Test):**
1. KOER, coolant >170°F, all inhibitors clear.
2. EST → Tests → KOER Aftertreatment Tests → **Onboard Filter Cleanliness Test**.
3. Test runs ~15 min. If soot high, extends another 15 min for full regen cycle.
4. Monitor same parameters as Method A.

**Method C — ScanGauge KR / BlueFire / 3rd-Party Scanner:**
- Navigate to "DPF Regen" or "Aftertreatment" menu → "Force Parked Regen" / "Stationary Regen".
- Requires J1939 adapter + calibration that exposes the command (most 2009 MaxxForce DT calibrations do).

### 6.4 Regen Completion / Abort Criteria

| Outcome | Indication | Action |
|---------|------------|--------|
| Success | DPF lamp OFF; DPF Status = "Not Needed"; DPFDP < 0.5 psi | Done |
| Aborted | Engine stumbles, lamp flashes, inhibitor triggered | Check Inhibitors tab; repair root cause |
| Incomplete (timer) | DPFOT <986°F after 10 min, or DPFDP not dropping | Check ETV/EGR/AFI/DOC; see Symptom 1/3 in aftertreatment manual |

---

## 7. Repair & Cleaning Paths

### 7.1 EGR Valve

| Condition | Repair Action |
|-----------|---------------|
| Carbon buildup / binding (SPN 27 FMI 7) | Remove valve; clean carbon from valve bore & pintle with wire brush / solvent; verify free movement; reinstall with new gaskets. |
| Position sensor drift / circuit fault (FMI 3,4,14) | Replace EGR valve assembly (includes motor + sensor). |
| Comms fault (SPN 2791 FMI 2,8) | Check J1939/J1708 wiring to valve; verify terminating resistors (60 Ω each end); replace valve if internal. |

**Removal Notes:** Coolant must be drained (valve has coolant passages). Use new O-rings/gaskets. Torque per service manual.

### 7.2 EGR Coolers (Per IK1201086)

| Condition | Repair Action |
|-----------|---------------|
| Pressure test FAIL (>5 psi drop in 10 min @ 55 psi) | **REPLACE** cooler assembly (1889336C97). Install new coolant O-rings (1844447C1 ×2). If exhaust manifold seal leaks, add exhaust ring seal kit (1889134C91). |
| Pressure test PASS (<5 psi drop) but coolant loss continues | Follow "Coolant Leak to Exhaust/Intake" in diagnostic manual (head gasket, oil cooler, cylinder liner). |
| External coolant leak at connections | Replace affected hose/tube/O-ring. |
| Soot restriction (high EBP, SPN 2659 FMI 21) | If cooler intact, try **chemical cleaning** (off-vehicle soak in EGR cleaner) or replace. Do NOT remove gas box. |

### 7.3 DPF / DOC Cleaning & Reuse (Per Aftertreatment Manual §16)

| Condition | Action |
|-----------|--------|
| **Clean** (gray/black soot in channels, normal) | Reuse — no action needed. |
| **Dirty but Reusable** (heavier soot/ash, channels open) | Reuse — pneumatic/thermal cleaning optional. |
| **Face Plugged** (inlet face completely covered) | **Determine root cause** (excessive soot: bad injectors, low boost, EGR issue, AFI restriction). Repair root cause, then **clean** (pneumatic/thermal) and reuse. |
| **Melted / Deformed Cells** | **REPLACE** — find cause of excessive EGT (over-fueling, DOC failure, DSI leak, restricted AFI). |
| **Surface Cracks** (no black smoke on snap test) | Reuse — normal. |
| **Cracks + Black Smoke (snap test)** | REPLACE. |
| **Ash on Face** | Clean (pneumatic) and reuse — normal accumulation. |
| **Excessive Brick Shift** (past DPFOT sensor, substrate damaged) | **REPLACE** — fix root cause (high back-pressure: restricted DPF, failed EBPV, turbo issue). |
| **Moderate Brick Shift** (contact sensor port, no substrate damage) | Fix root cause; snap test; if no smoke, reuse. |
| **DOC Separation** (substrate/housing gap) | Reuse — manufacturing artifact. |
| **DOC Melted** | REPLACE — find EGT root cause. |
| **Damaged Sensor Port Threads** | Repair with DPF Repair Kit: 12–235–02 (12 mm) or 12–235–03 (14 mm). |

**Cleaning Methods (Independent Shop):**
- **Pneumatic:** Compressed air + DPF cleaning cabinet (reverse flow) — removes loose ash/soot.
- **Thermal (Bake & Blow):** 1100–1200°F oven burn-off + pneumatic — for heavy soot.
- **Aqueous/Ultrasonic:** Specialized DPF cleaning machines (water-based surfactant + ultrasonic) — most thorough, removes ash.
- **Do NOT:** Pressure-wash (damages substrate), chemical solvents not approved for DPF, remove gas box from EGR cooler.

### 7.4 Aftertreatment Fuel Injector (AFI) / DSI

| Symptom | Check / Repair |
|---------|----------------|
| Low DOCOT/DPFOT (Graph 8 — restricted AFI) | Visual inspect AFI: correct gasket (new style vs early), bore unrestricted, tip intact. Replace AFI if failed. |
| AFTFP2 high (SPN 3556 FMI 0/7) | AFI plugged/sticking → clean or replace. Check DSI fuel supply line for kinks/leaks. |
| AFTFP2 low (SPN 3556 FMI 1) | Leak in DSI system (line, AFTFD, AFTFSV, AFI). AFTFD stuck open. |
| DSI De-Aeration needed | Run **DSI System De-Aeration** procedure (KOER Aftertreatment Procedures) ×2 after any AFI/DSI work. |

---

## 8. OEM Calibration Updates / TSBs (Public Sources)

| TSB / Doc ID | Title | Applies To | Key Content | Source |
|--------------|-------|------------|-------------|--------|
| **IK1201086** (Rev 2) | EPA 2010 & 2013 MaxxForce DT/9/10 EGR Cooler Diagnostics | 2010+ (ESN 3.3M+) | In-chassis pressure test @ 55 psi/10 min; supersedes manual bench test | NHTSA iKNow |
| **IK1200378** | Service Engine Calibration — Active Regen & Extended PTO | 2010–2013 | Calibration update for active regen logic, extended PTO regen | NHTSA iKNow |
| **IK1201241** | ECM Calibration for DPF Replacement | 2019 | Required calibration update when DPF replaced (soot load reset logic) | NHTSA iKNow |
| **IK1200822** | ICP System Diagnostic Information | 2014 | ICP diagnostics, FMI 16/18/10 correlation | NHTSA iKNow |
| **IK1200857** | CPA Buzz Test — 3 Failed Injectors | 2013 | Injector electrical test procedure | NHTSA iKNow |
| **IK0700090** | Operation & Maintenance Manual Information | 2017 | Pointer to O&M manual updates | NHTSA iKNow |
| **Navi_910DT_*** (Calibration Bulletins) | Cold Ambient, Cruise, Data Plate, Fan, Engine Brake, EWPS, IST, PTO, Remote Speed, Service Interval, Trip, Vehicle Setup, VSL, Password | MY2007 (2009 MY uses these) | Parameter definitions, default values, adjustment ranges | Navistar public calibration bulletins |

### 8.1 How to Apply Calibration Updates Without Paid Subscription

| Path | Description | Cost | Notes |
|------|-------------|------|-------|
| **Independent Diesel Shop** (Chuck Cassady, MaxxForce Solutions, Silver Fox Diesel, local Allison/Navistar dealer) | Shop holds NED/NavKal subscription; performs reflash as a service. | $200–$400 one-time per vehicle | Most common community path. Provide VIN/ESN/CIN. |
| **ServiceMaxx J1939 (Legacy Free)** | Free download (Navistar public archive). Supports J1939 diagnostics, parameter reads, **limited writes**. Verify if target calibration parameters are writable. | Free | Download from Navistar legacy portal or community mirror. No subscription. |
| **NED (Navistar Engine Diagnostics) — One-Time File** | Some dealers/resellers sell a **single calibration file** per VIN (no recurring subscription). | ~$150–$300 | Ask dealer: "Can I buy just the calibration file for this VIN?" |
| **Community File Share** (skoolie.net, busnut.com, FB groups) | Owners share calibration files (.cdb/.nav/.bin) for same engine family/CIN. **Verify checksum & CIN match before flashing.** | Free | High risk if mismatched; use only with verified CIN match. |
| **DieselCairn RE Path (Type C)** | Reverse-engineer calibration container format (from Allison TCM Reflash installer + captured binaries) → build independent flash tool. | Dev effort | Core DieselCairn deliverable; see Spec 03/04. |

**Critical:** Always verify **CIN (Calibration Identification Number)** and **ESN (Engine Serial Number)** match before any flash. Read current calibration via EST (Sessions → Programming → Calibration Info) and record.

---

## 9. Diagnostic Procedure Quick-Reference

### 9.1 EGR System — Start Here

1. **Read DM1/DM2** — Note all active/previous SPNs for EGR (27, 2791, 2659, 412, 102, 132, 1209).
2. **KOER AMS Test** — Graph EGR Position (SPN 27), MAF (132), IMP (102). Compare to Graph 1 (good) / Graph 2 (bad) in aftertreatment manual.
3. **If AMS Test = Graph 2** → Diagnose failed actuator (EGR valve, ETV, VGT wastegate, EBPV) per Performance Diagnostics in Engine Diagnostic Manual.
4. **If SPN 2659 FMI 21 (Low EGR Flow)** → Pressure-test EGR coolers per IK1201086. If pass, check EGR valve binding, carbon, ETV/boost.
5. **If Coolant Loss + SPN 111 FMI 1** → Pressure-test EGR coolers per IK1201086.

### 9.2 Aftertreatment / Regen — Start Here

1. **Read DM1** — Repair ALL active faults **except SPN 3719 (soot load)** first.
2. **Check Inhibitors** (Aftertreatment session → Inhibitors tab) — Active & Parked.
3. **If Frequent Parked Regens (Symptom 1/3)** → Follow flowchart in Aftertreatment Manual §3.2/3.4:
   - OBFCT ×3 → check SPN 3719 FMI drop (0→16→15→clear)
   - If not clearing → DPF Snap Accel Test → inspect DPF/DOC/PDOC contamination
   - Clean/replace per Reuse Guidelines (§16)
   - Verify EGTs via OBFCT snapshot (Graph 5/6/7)
   - Check AMS actuators (Graph 1/2)
   - 0–60 MPH / Lug Down test for ICP & AMS
   - MAF Sensor Calibration (×2)
4. **If Parked Regen Won't Start** → Verify all Entry Conditions (Table 187) + Inhibitors (Table 183).

---

## 10. Tooling Requirements Summary

| Capability | Minimum Tool | Recommended Tool |
|------------|--------------|------------------|
| Read J1939 DM1/DM2, live SPNs | BlueFire + tablet / ScanGauge KR | NEXIQ USB-Link 2/3 + ServiceMaxx J1939 / NED / JPRO |
| Command KOER Tests (AMS, OBFCT, MAF Cal) | **Requires J1939 EST** (ServiceMaxx J1939 / NED / 3rd-party) | NEXIQ + ServiceMaxx J1939 (subscription) or Diesel Laptops / TEXA |
| Parked Regen Request | ScanGauge KR / BlueFire (some) / Dash switch | Any J1939 EST with Aftertreatment session |
| EGR Cooler Pressure Test | KL20030NAV Leak Detection Kit + KL5007NAV Coolant Tool | Same (OEM special tools) |
| DPF Cleaning | Pneumatic cabinet / Thermal oven / Aqueous machine | Aqueous/ultrasonic (most thorough) |
| Calibration Update | Independent shop service / Legacy ServiceMaxx J1939 (limited) | NED/NavKal via shop; or community file (verify CIN) |

---

## 11. References & Evidence Index

| Doc ID | Location | SHA-256 | Key Sections |
|--------|----------|---------|--------------|
| 0000002581 (Engine Diagnostic Rev 1) | `archive/manuals/engine_maxxforce_dt/diagnostics/` | `3074568fe98f284fb3eb5e0fa501854a68a1403e71dbd1ebd5a35e1529a516ad` | EGR system (§1170+), AMS test, DTC index |
| 0000003081 (Aftertreatment Rev 5) | `archive/manuals/engine_maxxforce_dt/aftertreatment/` | `6924f59808d105aaec37db13fd5aa7e865a386cea0cd0dbacbf33f4678352a25` | Symptoms 1–5, OBFCT, regen inhibitors, DPF/DOC reuse, fault codes (SPN 27, 3242, 3246, 3251, 3471, 3556, 3719, 3936, 4077, 4765, 4766, 5541) |
| IK1201086 (EGR Cooler Diagnostics) | `archive/manuals/engine_maxxforce_dt/tsbs/` | `91476802873dc190b83a9095059e5bb7e9168505149a4f1424649945c672f757` | Pressure test procedure, parts, SRT |
| IK1200516 (DTC List 2010) | `archive/manuals/engine_maxxforce_dt/dtc/` | `41f3ac227b146ac068e1763c07866d57683b3ba02ec7a0240c59cce7a3d72349` | Complete SPN/FMI table for 2010 MaxxForce DT/9/10 |
| NHTSA IK1200378 / IK1201241 / IK1200822 | `archive/manuals/engine_maxxforce_dt/calibration/` / `tsbs/` | (see MANIFEST.json) | Calibration updates, DPF replacement, ICP diagnostics |
| Engine Wiring (0000003221-R2) | `archive/manuals/engine_maxxforce_dt/wiring/` | `92d6d1a154aaeda1a073fdd94b2ab64e8ef5b8a46b49944dda90df7b4fce933a` | ECM pinouts, EGR valve connector, sensor circuits |

---

## 12. Open Questions / Gaps (Track in GAPS.md)

| # | Gap | Type | Status |
|---|-----|------|--------|
| 1 | Exact CIN/ESN for this bus — needed for calibration file matching | B | Need VIN decode / ECM read |
| 2 | Whether 2009 MY (pre-EPA10) calibration supports OBFCT/parked regen via J1939 EST | C | Test with J1939 adapter; some early EPA07 calibrations lack KOER aftertreatment tests |
| 3 | J1587 PID map for EGR valve position sensor (SPN 27) voltage scaling | C | Extract from ServiceMaxx J1708 session capture |
| 4 | DM1 lamp-to-SPN mapping for this specific calibration (which SPNs trigger RSL vs AWL vs MIL) | C | Capture DM1 during known faults |
| 5 | Availability of KL20030NAV / KL5007NAV tools for rental/loan | B | Check local dealers, tool rental, community |
| 6 | DPF cleaning service providers in region (aqueous/ultrasonic) | B | Research local |

---

*End of Spec 06. This document is maintained under `docs/specs/06-emissions-system-diagnosis-repair.md`. All source PDFs archived under `archive/manuals/engine_maxxforce_dt/` with SHA-256 verification in `MANIFEST.json`. Forum research in `archive/forums_research/`.*