# At-the-bus field checklist

One goal per phase; stop at any gate that fails. Print this page and
[VEHICLE_SECURITY_ACCESS.md](VEHICLE_SECURITY_ACCESS.md). Record consent in the
app (VIN + module targets + owner authorization) before any security-access
exchange — the client fails closed without it.

Engineering background: [VEHICLE_SECURITY_ACCESS.md](VEHICLE_SECURITY_ACCESS.md) ·
exemption terms: [COMPLIANCE_DMCA_1201.md](COMPLIANCE_DMCA_1201.md).

## Before leaving

- [ ] Laptop charged + charger; this repo built, `swift test` green
- [ ] Offline copies on the laptop: the 2009 RE wiring sets (S08334, S08340),
      Allison 3000/4000 4th-gen service manual, MaxxForce DT diagnostic manual
      (already in the app's Document Library)
- [ ] Adapter(s), OBD-II + J1708 cables, USB cable, spare fuses, zip ties
- [ ] Adapter firmware/serial recorded; each adapter path bench-tested against
      the simulator at least once
- [ ] Private seed/key package present on the laptop (`Private/AllisonSeedKey`)
      — it never leaves that machine and is never synced or published
- [ ] Jump pack / stable 12 V source for key-on engine-off sessions
- [ ] Consent screen ready: owner authorization acknowledged for ECM and TCM

## Phase 0 — arrival capture (no diagnostic traffic yet)

Photograph and transcribe before plugging anything in:

- [ ] VIN plate + emissions label (engine family, ESN if legible)
- [ ] ECM label: part number, serial, hardware/software/calibration IDs
- [ ] TCM label: Allison series/model, serial, TCM part number, cal ID
- [ ] Allison shift selector: generation, mode button layout
- [ ] DLC connector pins; any inline breakouts, splices, or added harnesses
- [ ] Battery/ground points and any non-stock wiring (skoolie conversion
      rework is common — photograph it before trusting bus power)

## Phase 1 — read-only diagnostics

- [ ] Key off → connect adapter → key on (engine off)
- [ ] Confirm each link: J1939 address claiming, J1708 idle traffic; save a
      60-second raw capture of each
- [ ] Identify modules (J1939 NAME / address claimants; J1708 IDs) and compare
      against the consent record
- [ ] Read DTCs (active + previously active) from ECM and TCM, with
      freeze-frame data where supported; save reports
- [ ] Live-data spot check: engine RPM, road speed, transmission range
- [ ] Save everything with timestamps + adapter identity

**Gate:** if read-only work covers what you need, stop here — security access
may never be required. Proceed only if a needed service reports
"security access required."

## Phase 2 — ECM customer password (only if a service demands it)

- [ ] Try the blank/8-space value first; factory state is unset
- [ ] If accepted: record that the password is unset; move on
- [ ] If rejected: **STOP.** No retries, no guessing — failed attempts risk
      lockout. The reset path is the selling district/fleet (see the local
      vehicle profile) or a dealer, with proof of ownership. If a real
      password is ever obtained, enter it via `VehicleCustomerPassword`.

## Phase 3 — TCM security access (only if Phase 1 shows it is required)

- [ ] Confirm module identity matches the consent record (part number,
      serial, calibration)
- [ ] Send a seed request only, one level at a time (levels are listed in the
      private package README); a wrong level returns a typed rejection and
      that is fine — it tells us which level this TCM uses
- [ ] Once the level is confirmed: compute the key locally from the observed
      seed, send it once
- [ ] On rejection: stop, save the capture, reassess offline. Never iterate
      keys against a live module.
- [ ] On success: note level + outcome in the audit log, re-read DTCs to
      confirm the module is healthy and talkative

## Phase 4 — writes/flashes (a separate visit)

Live writes require the full Flash Studio gate set: confirmed module identity,
matching calibration, backup image, stable power, documented recovery path,
post-write readback and DTC rescan. Do not combine first-contact work with
programming work.

## Prohibited at all times

- No emissions defeat, delete, or tampering — diagnosis and repair only
- No OEM tool-token/license forgery (that is vendor tool authorization, not a
  vehicle access control)
- No use on any other vehicle
- No publication or sharing of algorithms, tables, keys, captures, or this
  bus's module identities

## Bring home

- [ ] Raw captures (J1939 + J1708), DTC reports, freeze frames
- [ ] Label photos + transcriptions (ECM, TCM, selector, connectors)
- [ ] Audit-log export from the app
- [ ] Updated open-questions list: TCM security level, ECM password state,
      module IDs/serials/cal IDs for the vehicle profile
