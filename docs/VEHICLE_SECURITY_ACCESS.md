# Vehicle-side security access (UDS 0x27)

Engineering record for the security-access path used to diagnose and repair this
vehicle. Scope is one lawfully acquired 2009 International RE300 / PB305
(MaxxForce DT, Allison 3000PTS). The exemption review in
[COMPLIANCE_DMCA_1201.md](COMPLIANCE_DMCA_1201.md) governs: access controls on
the vehicle's own programs may be circumvented for diagnosis, repair, or lawful
modification of this vehicle. OEM service-tool licensing (tool tokens,
subscriptions) and emissions controls are out of scope and are not implemented.

> **Not legal advice.** Read the compliance review before any bypass, and record
> consent in the app before the first frame of any security-access exchange.
> Field procedure: [AT_THE_BUS_CHECKLIST.md](AT_THE_BUS_CHECKLIST.md).

## What is implemented

### Public (this repository)

- **ISO-TP transport** — `Sources/DieselCairnCore/ISOTPTransport.swift`.
  ISO 15765-2 segmentation/reassembly, flow-control handling (block size,
  STmin), sequence validation, and an `ISOTPExchangeChannel` adapter the
  security-access client drives.
- **UDS 0x27 client** — `Sources/DieselCairnCore/UDS27SecurityAccess.swift`.
  - Request seed (`27 <odd level>`), send key (`27 <even level>`); 2-byte,
    big-endian keys on this vehicle's paths.
  - A zero seed means the module reports it is already unlocked; no key is sent.
  - Negative-response handling: NRC `0x78` (response pending — keep waiting),
    NRC `0x21` (busy — repeat the request), and `0x35`/`0x36`/`0x37` mapped to
    typed errors (invalid key, attempts exceeded, required time delay).
  - Attempt cap with a typed error. The client never retries past the cap and
    never brute-forces.
  - Consent gate bound to VIN + module target + observed module identity. It
    fails closed before any frame is sent if consent is missing or stale.
  - Audit-log entry for every attempt, with outcome.
- **Owner-supplied customer password** — `VehicleCustomerPassword`. The
  MaxxForce ECM path carries an 8-byte, space-padded fleet/customer password
  (factory state: blank/eight spaces). The app embeds no default and no
  fallback; the owner supplies the value when one is set.
- **Consent v2** — `FlashConsentRecord` adds three security-access
  acknowledgments: no tool-token forgery, private algorithm handling, owner
  authorization of this vehicle.

### Private (gitignored `Private/AllisonSeedKey/`)

The Allison 3000PTS seed/key transforms live in a standalone, gitignored Swift
package. This repository never commits, publishes, or distributes the
algorithm, lookup tables, or derived key material. The package:

- implements the two levels the recovered diagnostic software uses on this
  bus's transmission paths — level 1 (ATI programming path, `27 01`/`27 02`)
  and level 3 (UDS programming path, `27 03`/`27 04`);
- is validated against the vendor's own 65,535-entry seed→key table with zero
  mismatches (level 3 is a closed-form curve, checked against the same
  software's known vectors);
- conforms to `UDSSeedKeyProvider`, so it plugs into the public client unchanged.

See `Private/AllisonSeedKey/README.md` on machines where the package exists;
it does not exist in clones of this repository.

## What is deliberately not implemented

- **OEM tool-token forgery.** The `"NX"` + tool-ID token in the recovered
  Navistar plugin authorizes the vendor's service tool/subscription, not a
  vehicle function. Forging it circumvents tool licensing — the part the
  37 CFR 201.40(b)(13) "separate subscription service" exclusion targets — and
  is therefore out of scope.
- **ECM customer-password reset or bypass.** If a fleet password is set and
  unknown, the path is a dealer/authorized-service reset with proof of
  ownership. The client does not guess, brute-force, or reset passwords, and
  the application embeds no OEM default password.
- **Emissions defeat or tampering of any kind.** Security access exists here
  for diagnosis and repair of emissions-relevant systems, never to defeat them.
- **Live writes.** Flash/programming stays behind the full Flash Studio gate
  set (confirmed identity, matching calibration, backup, stable power,
  documented recovery, post-write readback).

## Operational rules

1. Consent is recorded before the first frame of any security-access exchange;
   the client refuses to start otherwise.
2. The provider must support the requested security level; an unsupported
   level fails before the module is contacted.
3. Key responses are checked against the requested level; a mismatch aborts.
4. Every attempt is audit-logged with timestamp, module identity, and outcome.
5. Read-only diagnostics come first. Security access is used only when a
   service actually requires it.

## Open questions (resolve at the vehicle)

- **Which security level the 2009 Gen4 3000PTS TCM actually requests.** The
  recovered Gen4 programming path showed no `0x27` call, so the requirement is
  unverified for this model year. Send a seed request only; never send a key
  before the level is confirmed.
- **Whether the ECM customer password is blank or set.** If set and unknown:
  stop and pursue a dealer/district reset with proof of ownership.
