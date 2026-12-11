# Outreach drafts. Status 2026-12-07: owner reports sending emails from Apple Mail (owner confirmed all five of the prepared set: #1 NEXIQ, #2 Noregon, #3 DG Technologies, #5 CSS Electronics, #9 Cojali). Others remain unsent drafts. Replies are in the owner's mailbox; the assistant cannot read it.

## Tracking

| # | Vendor | Sent? | Reply |
|---|---|---|---|
| 1 | NEXIQ | sent 2026-12-07 (owner) | none yet |
| 2 | Noregon | sent 2026-12-07 (owner) | none yet |
| 3 | DG Technologies | sent 2026-12-07 (owner) | none yet |
| 5 | CSS Electronics | sent 2026-12-07 (owner) | **replied 2026-12-07** (Martin Falch): see terms below |
| 9 | Cojali | sent 2026-12-07 (owner) | none yet |


### CSS Electronics reply (2026-12-07), terms to follow
1. Small MF4 excerpts of the J1939 Data Pack logs may be included in the repository as test vectors, provided we **credit CSS Electronics and link to the data pack page**: https://www.csselectronics.com/pages/j1939-data-pack-heavy-duty
2. **Do not commit the DBC files.** Point users to that page to download them.
3. No discount below 50 units (5%). They offer a one-time 20% device discount in exchange for input to a case study on their website (about 10 minutes of questions by email). Discount code is in the owner's email; the owner decides whether to take it. A case study would publicly name the project, so it is the owner's call.
4. **Done 2026-12-07:** pack downloaded (git-ignored `archive/datasets/csse-j1939-pack/`), a 30 s excerpt added as a test fixture with attribution, discount declined for now.
5. These terms are from an email, not a written licence; keep the email with the repo records.

Draft outreach emails for test hardware or compatibility information for DieselCairn. Only the emails marked sent in the tracking table have been sent (by the owner); the rest are unsent drafts. Research behind these is in `HARDWARE_SAMPLE_PROGRAMS.md`.

Notes for the owner before sending:
- Replace `[YOUR NAME]` and `[YOUR EMAIL]`. Add your own project URL where marked, if you want to share one.
- Contact addresses below come from vendor pages I fetched, except where marked "contact address unverified".
- No vendor page I read advertises a loaner or developer programme, so every ask is a long shot. Each draft says it is fine to decline.
- Keep claims modest: do not promise reviews, marketing or endorsements.
- Do not add your address, VIN, or fleet details.

---

## 1. NEXIQ (IDSC)

- Recipient: customer.service@nexiq.com (Customer Care) or the contact form at https://www.nexiq.com/CommonRoot/Contact_GEX.aspx (fetched; form asks for Name, Company, Phone, Email, Message). OEM Sales line listed: 800-639-6774. Verified from the contact page.
- Subject: Question about RP1210 documentation or an evaluation unit for an open-source diagnostic app

Hello,

I am developing DieselCairn, an open-source diagnostic app for owner-operators. My reference vehicle is a 2009 International RE300 school bus with an Allison transmission, so I need J1939 and J1708/J1587 access through an RP1210 adapter.

I should be upfront that I do not own any diagnostic hardware yet, and I am working from public specifications and test data so far. I would like to make sure the app works correctly with NEXIQ USB-Link adapters, since they are widely used.

Would any of the following be possible?
- RP1210 driver or compatibility documentation I could use for development.
- A loaner, evaluation or discounted unit, if NEXIQ has such an arrangement.

It is completely fine if this is not something NEXIQ can do. If there is a standard price or a refurbished option you would recommend instead, I would be glad to hear about it. I cannot promise anything beyond testing the adapter carefully and reporting compatibility results honestly.

Thank you for your time.

[YOUR NAME]
[YOUR EMAIL]

---

## 2. Noregon

- Recipient: support@noregon.com (shown on the Noregon homepage I fetched); phone 855-889-5776. A dedicated contact-us page URL I tried returned 404, so it is unverified.
- Subject: Open-source diagnostic project: question about DLA+ compatibility information

Hello,

I am working on DieselCairn, an open-source, owner-operated diagnostic app, being developed against a 2009 International RE300 school bus with an Allison transmission and a MaxxForce engine. It needs to talk to J1939 and J1708/J1587 through an RP1210 adapter.

I do not currently have any diagnostic hardware, so I am limited to public documentation and test data. I am interested in making DieselCairn compatible with Noregon DLA+ adapters.

Could you let me know whether any of these are possible?
- Compatibility or RP1210 driver documentation for the DLA+ 2.0 or 3.0.
- A loaner, evaluation or discounted adapter for compatibility testing.

I understand if Noregon does not offer this, and I will not take a "no" as anything but a reasonable answer. If you can only point me to the right department or the standard purchase option, that would also help.

Thank you,

[YOUR NAME]
[YOUR EMAIL]

---

## 3. Dearborn Group (DG Technologies)

- Recipient: sales@dgtech.com (sales) or techsupp@dgtech.com (support), phone 1 (248) 888-2000. Verified from the DPA 5 end-of-life page (https://www.dgtech.com/dpa-5-end-of-life-announcement/).
- Subject: Open-source diagnostic app: DPA XL compatibility information and evaluation options

Hello,

I am developing DieselCairn, an open-source diagnostic app for owner-operators. My test vehicle is a 2009 International RE300 school bus with an Allison transmission, which needs J1939 and J1708/J1587 over RP1210.

I do not have any diagnostic hardware yet. I saw that the DPA XL lists Allison DOC and Navistar tools and supports RP1210 A/B/C, and I would like to make sure DieselCairn behaves correctly with it.

Would any of these be possible?
- RP1210 driver notes or developer documentation for the DPA XL.
- An evaluation, loaner or discounted DPA XL for compatibility testing.

If that is not something DG can offer, I understand, and I would still appreciate a pointer to any documentation that is public. I am not able to promise reviews or marketing, only careful testing and an honest compatibility report.

Thank you,

[YOUR NAME]
[YOUR EMAIL]

---

## 4. Kvaser

- Recipient: the sponsorship form at https://kvaser.com/about-us/university-sponsorships/ (fetched; fields: name, email, university, optional supervising professor, country, optional project website, project description, desired Kvaser interface, software needed). Kvaser email addresses are obfuscated on the contact page, so email address unverified. Contact form at https://kvaser.com/contact-us/ (fetched).
- Eligibility note: the sponsorship is aimed at students and university teams, and the page says the 2026/27 quota is full. An independent open-source developer may not qualify, so frame this as a question, not an application. Do not claim a university affiliation you do not have.
- Subject: Question: discounted or loaner CAN interface for an open-source J1939 project

Hello,

I am developing DieselCairn, an open-source diagnostic app for owner-operators, built around a 2009 International RE300 school bus with an Allison transmission. I need a CAN interface for J1939 (250 and 500 kbps) testing.

I am an individual developer, not part of a university, and I do not have any CAN hardware yet. I saw that Kvaser sponsors student and university CAN projects. I realise my project may not fit those programmes.

Is there any option for an individual open-source developer, such as a discounted or refurbished interface, a loaner, or documentation for macOS use through third-party drivers? If not, that is perfectly fine, and I would appreciate a recommendation for the most suitable entry-level interface.

Thank you for your time.

[YOUR NAME]
[YOUR EMAIL]

---

## 5. CSS Electronics

- Recipient: contact@csselectronics.com (phone +45 91 25 25 63, hours Monday to Friday 8-15 Danish time). Verified from https://www.csselectronics.com/pages/contact-us.
- Subject: Open-source J1939 project: sample data licence and any educational or open-source options

Hello,

I am developing DieselCairn, an open-source diagnostic app for owner-operators, using a 2009 International RE300 school bus as the reference vehicle. I do not own any CAN hardware yet.

Two questions:
1. Your J1939 Data Pack (MF4 logs and demo DBC) looks very useful as test material. May I use it as test vectors in an open-source project, and may I include small excerpts in the repository? If not, I will only use it locally.
2. Do you have any educational, open-source or discounted option for a CANmod or CANedge unit for compatibility testing? If not, that is completely fine.

I cannot offer anything beyond careful testing and honest credit to the source of the data.

Thank you,

[YOUR NAME]
[YOUR EMAIL]

---

## 6. Copperhill Technologies

- Recipient: contact form at https://copperhilltech.com/contact-us/ (fetched; form with Email Address and Details fields); phone 413-213-2500. No email address was shown on the page.
- Subject: J1708 UART breakout and J1939 simulator: availability and any developer discount

Hello,

I am developing DieselCairn, an open-source diagnostic app for owner-operators. The reference vehicle is a 2009 International RE300 school bus with an Allison transmission, which uses J1939 and J1708/J1587.

I do not have any hardware yet. I am interested in your SAE J1708-to-UART breakout board (listed as pre-order, expected 21 December 2026) and possibly the J1939 ECU simulator board. Could you tell me whether the breakout board's schematic or reference code will be published, and whether you offer any discount for open-source or hobby development? A sample or loan would be generous, but I understand if that is not something you do.

Thank you,

[YOUR NAME]
[YOUR EMAIL]

---

## 7. Colorado State University (heavy-vehicle data owner)

- Recipient: contact address unverified. **Before sending, confirm the data page and the right contact on the lab's own site**: the data pages returned HTTP 403 to my fetches, so the statement below that you found the data on their page is unconfirmed. A search result named a professor from the Daily lab as the data owner, but I could not fetch the data pages (HTTP 403) and I did not verify an address. Confirm the correct contact on the lab's page before sending.
- Subject: Permission to use heavy-vehicle candump logs as test data in an open-source project

Hello,

I am developing DieselCairn, an open-source diagnostic app for owner-operators (reference vehicle: a 2009 International school bus with J1939 and J1708). I found the heavy-vehicle CAN data on your lab's page, including a crash-event package that mentions J1708 messages. I have no J1708 captures of my own and no diagnostic hardware yet.

Could you tell me the terms of use for these logs, and whether I may use them as test data in an open-source project (for example, linking to them, or including small excerpts in the repository)? I will only use them locally if you would rather not have them redistributed. I would credit the source as you prefer.

Thank you,

[YOUR NAME]
[YOUR EMAIL]

---

## 8. Opus IVS (Drew Technologies)

- Recipient: contact form at https://opusivs.com/about/contact-us/ (linked from the CarDAQ-Plus 3 page I fetched; the form itself was not fetched). No email address was listed.
- Subject: DrewLinQ / CarDAQ J1939 and J1708 capability question for an open-source project

Hello,

I am developing DieselCairn, an open-source diagnostic app for owner-operators (reference vehicle: a 2009 International RE300 school bus with an Allison transmission). I do not have any hardware yet.

Does the DrewLinQ support J1939, J1708/J1587 and RP1210 together, and is there developer documentation for it? If there is an evaluation or discounted option for open-source compatibility testing, I would be interested, but it is fine if there is not.

Thank you,

[YOUR NAME]
[YOUR EMAIL]

---

## 9. Cojali USA (Jaltest)

- Recipient: customersupport@jaltest.com (phone +1 800 975 1865). Verified from https://www.jaltest.com.
- Subject: Jaltest Data-Link RP1210: compatibility information for an open-source diagnostic app

Hello,

I am developing DieselCairn, an open-source diagnostic app for owner-operators, with a 2009 International RE300 school bus (Allison transmission) as the reference vehicle. I do not have diagnostic hardware yet.

The Data-Link page says it supports RP1210 and J2534 with J1708 and J1939. Is there RP1210 driver documentation I could read, and is the Data-Link confirmed to work with Allison DOC and Navistar tools? I would also be grateful to hear about any evaluation or discounted option, but I understand if there is none.

Thank you,

[YOUR NAME]
[YOUR EMAIL]

---

## 10. International Software Support (Navistar)

- Recipient: softwaresupport@international.com, phone 800-365-0088 option 3. Source: the Navistar tools FAQ page I fetched (https://msi.navistar.com/public/documents/0001350592.xml) gave this address for adapter compatibility questions. Whether it takes questions from an individual owner is unverified.
- Subject: Which RP1210 adapters are supported for Navistar diagnostic software?

Hello,

I am an owner working on an open-source diagnostic app for a 2009 International RE300 school bus. I do not have a diagnostic adapter yet and would like to buy one that is officially supported by Navistar's diagnostic software (such as Diamond Logic Builder and ServiceMaxx).

Is there a current list of supported RP1210 adapters? Any guidance would be appreciated.

Thank you,

[YOUR NAME]
[YOUR EMAIL]

---

## Not drafted

- Allison Transmission: DOC is a Windows subscription tool and Allison sells its own translator adapters; I found no programme to ask about. Ask through Allison's DOC page only if you want an adapter recommendation.
- PEAK-System: the PCAN-USB page says offers are only for industry and trade, with no educational or open-source programme. The adapter is cheap enough to buy, and MacCAN supports it on macOS.
- Macchina, comma.ai, Adafruit, SparkFun, Seeed: retail only, no programme found.
- Skoolie, makerspace or library lenders: no programme found; the only practical step is a post on a forum, which needs your approval and your own wording.
