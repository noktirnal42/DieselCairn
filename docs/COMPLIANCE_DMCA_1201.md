# DMCA 1201 exemption review — 37 CFR 201.40(b)(13)

## Source reviewed

- **37 CFR 201.40(b)(13)**, "Exemptions to prohibition against circumvention," U.S. Copyright Office / Library of Congress.
- Reviewed on the eCFR (Title 37 current through 12/10/2026). The §201.40 amendment timeline's latest substantive cycle is 10/28/2024 (89 FR 85446); no later change to (b)(13) is reflected as of 11/27/2026, so the text below is the operative version.
- Statutory basis: 17 U.S.C. 1201(a)(1)(C), (D).

> **Not legal advice.** This is an engineering record of the regulation's terms. The exemption is narrow and conditional. Confirm scope, "lawful modification," emissions, and vehicle-safety obligations with counsel before any lock bypass, diagnosis, reprogram, or flash on a vehicle.

## What (b)(13) permits

Circumvention of a technological measure that controls access to a copyrighted work (17 U.S.C. 1201(a)(1)(A)) does not apply — i.e., is permitted for the user — where:

1. **Covered works:** computer programs contained in and controlling the functioning of a **lawfully acquired** motorized land vehicle or marine vessel — personal automobile or boat, commercial vehicle or vessel, or mechanized agricultural vehicle or vessel.
2. **Excluded:** programs accessed through a **separate subscription service**.
3. **Required purpose:** circumvention is a **necessary step** to allow the **diagnosis, repair, or lawful modification** of a vehicle or vessel function.
4. **Prohibited purpose:** the circumvention is **not** accomplished for the purpose of gaining unauthorized access to other copyrighted works.

## Limits and carve-outs (keep these in every spec)

- **"Lawful modification" is the gate.** The exemption does not legalize any modification. Modifications that violate emissions rules (e.g., EPA/Clean Air Act tampering provisions, 42 U.S.C. 7522(a)(3)(B)), DOT/FMCSA vehicle-safety rules, or other applicable law remain unlawful. Engine tuning/flashing that alters emission-control parameters on an on-road vehicle is the highest-risk case.
- **Not a safe harbor.** Expressly: "Eligibility for this exemption is not a safe harbor from, or defense to, liability under other applicable laws, including without limitation regulations promulgated by the Department of Transportation or the Environmental Protection Agency."
- **Noninfringing use only.** The exemption covers users making noninfringing uses. It does not authorize copyright infringement, copying/distribution of OEM calibration software, or trafficking in circumvention tools (17 U.S.C. 1201(a)(2)/(b) remain in force).
- **No authorized-service requirement.** OEM/manufacturer authorization is **not** required for the circumvention act itself when it is a necessary step for diagnosis, repair, or lawful modification. Authorized files/procedures are still the safest source of noninfringing material, but the exemption does not condition circumvention on them.

## Project policy derived from this review

- Lock bypass / module-security circumvention is **not categorically banned**. It is permitted within (b)(13) when it is a necessary step for diagnosis, repair, or lawful modification of this PB305's functions, subject to the exclusions above.
- Diagnosis (DTC read/clear, live data, freeze frame), repair, and lawful calibration/flash work are in-scope workflows to support — not block — provided each operation's lawfulness is confirmed first (especially emissions legality for any engine tune/parameter change).
- Blanket language such as "never bypass module security," "no security bypass," or "do not bypass OEM authorization" is removed and replaced with the conditional, exemption-consistent standard below.
- Engineering safety gates (module/file identity, backup, stable power, recovery, post-write readback and DTC rescan, audit log, fail closed on unknown targets) remain as **safety and quality gates**, not as legal prohibitions on lawful circumvention.
- **Vehicle-side access vs. tool authorization.** The exemption covers circumventing access controls on the vehicle's own programs — for example a module's ISO 14229 `0x27` seed/key or an owner-supplied vehicle password. It does not cover forging an OEM service-tool license, tool token, or subscription credential: those authorize the vendor's software/service rather than a vehicle function, and the "separate subscription service" exclusion applies. The application therefore implements vehicle seed/key access and owner-supplied vehicle passwords, and does not implement OEM tool-token forgery.
- No live write, flash, or tune is implemented in this release; all simulator paths are labeled simulated. Nothing here is a claim that any specific tune or modification is lawful.

## Related exemptions noted (not relied on)

- (b)(14): vehicle/vessel operational data access (diagnostic/telematics data).
- (b)(15): consumer-device diagnosis/maintenance/repair.
- (b)(18): good-faith security research.
- None of these expand (b)(13)'s limits.
