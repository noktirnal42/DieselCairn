# Orchestrator review of specs 01, 02, 06 (byte layouts / PGN / SPN) — 2026-12-07

Method: read against the reviewer's knowledge of SAE J1939 (J1939-21/-71/-73/-81). The standards text was NOT available (paywalled, web search returning HTTP 402), so each item carries a confidence level. Fix HIGH items; check MEDIUM items against a licensed or public DBC/J1939DA before relying on them. Nothing in the specs was edited by this review.

## Spec 01 — module discovery

| # | Where | Problem | Correct | Conf. |
|---|---|---|---|---|
| 1 | §2.3 heading | Address Claimed PGN `0xEE00` given as 61184 | 0xEE00 = **60928**. (61184 = 0xEF00, Proprietary A.) | HIGH |
| 2 | §2.5 heading | ECU Identification `0xFDC5` given as 65221 | 0xFDC5 = **64965**. (65221 = 0xFEC5.) | HIGH |
| 3 | §2.1, line 37 | "PDU Format 0xFE (Request) and 0xEF (Transport)" | Request is PF **0xEA**. Transport protocol is PF 0xEB (TP.DT) and 0xEC (TP.CM). 0xEF is Proprietary A. Rule: PF < 240 is PDU1 (PS = destination address); PF >= 240 is PDU2 (PS = group extension). | HIGH |
| 4 | §2.2 example | "request Address Claimed globally ... CAN ID: 18 EA 00 F9" | Byte 3 is the destination. 18 EA **00** F9 targets address 0 (the engine), not global. A global request is **18 EA FF F9**. This also contradicts the text above it. | HIGH |
| 5 | §5.1, §5.2 vectors | Address Claimed shown as CAN ID `18 EE 00 00` / `18 EE 03 03` | Address Claimed is normally broadcast to DA 0xFF: `18 EE FF 00` and `18 EE FF 03`. | MEDIUM (a directed claim is legal but unusual) |
| 6 | §5.1, §5.2 | Manufacturer codes 0x147 "Navistar", 0x0C8 "Allison" | The NAME bit maths in the vectors is correct (verified by recomputation), but the manufacturer-code assignments come from the SAE table, which is not cited. Verify before relying on them for discovery labels. | UNVERIFIED |

Verified OK: NAME field widths and shifts (identity 21b, mfr 11b, ECU instance 3b, function instance 5b, function 8b, vehicle system 7b), request payload layout (3 bytes, byte 2 masked 0x03), SOFT `0xFEDA` = 65242, request payload `DA FE 00`, `C5 FD 00` for ECU ID, identity mask 0x1FFFFF.

## Spec 02 — diagnostics (DM, PGNs, lamp bytes)

No errors found. Checked: DM1 65226/0xFECA, DM2 65227/0xFECB, DM3 65228/0xFECC, DM4 freeze frame 65229/0xFECD, DM5 65230/0xFECE, DM6 65231/0xFECF, DM8 65232, DM9 65233, DM10 65234, DM11 65235/0xFED3, DM12 65236/0xFED4; lamp byte bit order (MIL 8-7, RSL 6-5, AWL 4-3, Protect 2-1); no DPF lamp in DM1 and DPF lamp in PGN 64892 SPN 3697; EEC1 F004, EEC2 F003, ETC1 F002, ERC1 F000, ET1 FEEE (65262), EFL/P1 FEEF, CCVS1 FEF1, LFE1 FEF2, AMB FEF5, IC1 FEF6, VEP1 FEF7, TRF1 FEF8; SPN 84, 100, 110, 124, 127, 177, 190. Not re-derived: the DTC 4-byte record bit packing (§3.3), which should be confirmed by the repository tests.

## Spec 06 — emissions, §3.4 and §4.1 SPN/PGN table

| # | Row | Problem | Conf. |
|---|---|---|---|
| 1 | Engine Load, SPN 92 | Listed under PGN **61444** (EEC1). SPN 92 (percent load at current speed) is in **EEC2, PGN 61443**. | HIGH |
| 2 | EGR Temperature SPN **3216** | SPN 3216 is an aftertreatment NOx value, not EGR temperature. EGR temperature is SPN **412**. The "PGN 65262 / PID 173/174" columns are also inconsistent (173 is exhaust gas temperature, 174 is fuel temperature). | HIGH on 3216; MEDIUM on 412 |
| 3 | MAF SPN 132 | Listed in PGN 65270 (IC1). SPN 132 and SPN 2659 (EGR mass flow, used correctly in §3.3) sit together in the engine gas flow message, **PGN 61450**. | MEDIUM |
| 4 | EBP SPN 1209, PGN 65270 | Not in IC1 as far as the reviewer knows. Needs confirmation. | MEDIUM |
| 5 | DOC/DPF temps SPN 4765/4766/3242/3246 listed in PGN 64892; DPF delta-P 3251 in 64891 | PGN 64892 is DPF Control 1 (regen status/lamp), not a temperature message. Aftertreatment exhaust-gas temperatures and DPF delta-P are in separate PGNs (the 64948 and 64946 range). The row-by-row PGN column should be treated as unverified. | MEDIUM |
| 6 | Coolant level SPN 111 / PGN 65263; BARO 108 / 65269; IMT 105 / 65270; ECT 110 / 65262 | Correct. | OK |

Recommendation for the table: add a "verified against" column and set the PGN cell to UNVERIFIED where the source is only a Navistar/EST document, which gives SPNs but not J1939 PGN assignments. Do not feed this table into decode logic until rows 1-5 are checked against a DBC or J1939DA.

## Suggested checks

1. Add a unit test that every PGN in the specs' tables satisfies `hex == decimal` (items 1 and 2 would have been caught).
2. Add a test that a "global request" test vector has DA 0xFF.
3. Cross-check SPN-to-PGN rows against a public J1939 DBC (for example the python-can-j1939 or opendbc projects listed in docs/OPEN_DIAGNOSTIC_ECOSYSTEM.md) before any SPN row is marked VERIFIED.

## Web verification results (2026-12-07, standard web search)

Sources: Garmin J1939 PGN/SPN list (https://www8.garmin.com/manuals/webhelp/gpsmap7400-7600/EN-GB/GUID-306ABD0D-9E94-498A-B4FA-50991FD78276.html), Woodward easYgen 3000XT J1939 protocol manual (https://support.woodward.com/file.php/8090PAZXYXHXGT8089993AB4A0F/easYgen-3000XT-Series-1939-Protocol.pdf), isobus.net PGN pages, NHTSA-hosted Navistar/Detroit service bulletins. Secondary sources, not SAE text.

| Item | Result |
|---|---|
| SPN 92 in PGN 61443 (EEC2), not 61444 | **Confirmed** by Garmin and Woodward lists. Spec 06 row is wrong. |
| SPN 3251 DPF differential pressure | **PGN 64946** per the Woodward manual. Spec 06 says 64891: wrong. |
| SPN 412 = EGR temperature | **Confirmed** name (EGR temperature fault codes). PGN not confirmed. SPN 3216 is not EGR temperature. |
| SPN 3216 = aftertreatment 1 intake NOx | Tentative (garbled table). Either way it is not an EGR temperature. |
| SPN 132 PGN (61450) | **Not confirmed.** No source found. Leave PGN UNVERIFIED. |
| SPN 1209 | Nothing found. Leave UNVERIFIED. |
| SPN 3242 / 3246 PGN (64948) | **Not confirmed.** 3246 = DPF outlet temperature; 3242 described as DOC inlet in Detroit bulletins. PGN stays UNVERIFIED; 64892 (DPF Control 1) is still doubtful for temperatures. |

## Fixes applied 2026-12-07 (by the orchestrator)
- Spec 01: PGN decimals (60928, 64965), PDU1/PDU2 sentence, global request ID `18 EA FF F9`, broadcast Address Claimed IDs in §5.1/§5.2, manufacturer codes flagged UNVERIFIED.
- Spec 06: SPN 92 -> PGN 61443; SPN 3251 -> PGN 64946; EGR temperature SPN 3216 -> 412 (also in the DM1 read list); PGN cells for SPN 132, 1209, 3242, 3246, 4765, 4766, 412 and the EGR valve row set to UNVERIFIED.
- Still open: confirm the UNVERIFIED PGNs against a DBC or J1939DA; spec 06 has not been rewritten by the main session yet, so it may overwrite these edits.
