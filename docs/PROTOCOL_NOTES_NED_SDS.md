# Protocol notes: Navistar NED / SDS adapter and bus layer

Date: 2026-12-11. These are reference notes for writing DieselCairn's own clean-room
Swift adapter code. They describe *behaviour and wire formats* in our own words.

- **Source:** Navistar Engine Diagnostics (NED, Launch4j fat JAR, built 2025-09-08,
  Java 8 bytecode). I used NED rather than SDS 1.34.27 because SDS ships the same
  `itec.util.adapter` package, but parts of its newer code are name-obfuscated
  (`com.navistar.vei.v.uds.a`…`k`).
- **Method:** static only. I listed classes and read bytecode with `javap -p -c -constants`.
  No vendor code was run, no adapter was connected, and nothing was downloaded. Raw `javap`
  output is kept local in `archive/work/re_inventory/javap/` (git-ignored).
- **Out of scope on purpose:** licensing, registration, authentication, crypto,
  seed/key derivation (`s27SecurityAccess` takes the key function from outside and is
  not followed here), and calibration content.
- **Not copied:** no decompiled source and no vendor data tables. Where the vendor
  behaviour matches a public standard (SAE J1939-21/-73, J1587/J1708, ISO 15765-2,
  ISO 14229, TMC RP1210), the notes say so. DieselCairn should implement from the
  standards, with these notes as a cross-check of what a production tool actually does.

---

## 1. Architecture of the bus layer

| Concept | Vendor class | What it does |
|---|---|---|
| Frame/message | `itec.util.adapter.Packet` (interface), `PacketImpl` | Protocol, id, source address, destination address, priority, timestamp (adapter) plus system time, data bytes. Helpers for 8/16/24/32-bit little-endian and big-endian reads. For J1939 the **id is the PGN**; for J1708 the **id is the PID** (first data byte on the wire). |
| Protocol codec | `Protocol` (interface) with `J1939Protocol`, `J1708Protocol`, `CANProtocol`, `J1939OverCanProtocol`, `ISO9141Protocol`, `Keyword2000Protocol` (+ `NexiqKeyword2000Protocol`, `MovimentoFlavouredKeyword2000Protocol`), `EVProtocol` | Encodes and decodes a `Packet` to and from the adapter's (RP1210/J2534) byte layout, gives the default **service-tool address**, gives the RP1210 connection string, and can wrap a bus with a software transport layer (`packetize`). |
| Bus (pub/sub) | `Bus`, `PacketBus` | In-process broadcast queue ("hydra" queue). Every `clone()` is an independent subscriber that sees every packet received after it was created. `send`, `read(timeout)`, `wait(filter, timeout)`, `stream(timeout)`, `sendAndWait(packet, filter, timeoutMs, tries)`. |
| Filters | `Bus.Filter` (with `and`/`or`), `Bus.DelayAndRetryFilter` | Match predicates for responses, plus an optional "delay and retry" hook (see §2). |
| Adapter drivers | `RP1210A` (JNI to `RP1210A_Adaptor.dll`), `J2534Device0202`/`J2534Device0404` (JNA), `socketcan.SocketCAN` (JNI: `open`/`read`/`write`/`ioctl`/`close`) | One pump thread per adapter moves frames between the hardware and the `PacketBus`. |
| Software transport | `TransportProtocol` (abstract), `j1708.J1708TransportProtocol`, `ISO15765Translator` | Segmentation and reassembly where the adapter does not do it (see §4 and §5). |

**For DieselCairn:** this maps cleanly onto `AdapterDriver` (hardware) → a fan-out frame
bus (an AsyncStream per subscriber) → per-protocol codecs → request/response helpers.
The "every clone sees everything after creation" rule is what makes request/response
race-free. Create the subscription **before** sending the request.

## 2. Request/response matching, timeouts and retries (generic)

`PacketBus.sendAndWait(packet, filter, timeoutMs, tries)`:

1. Make a new subscriber, then send.
2. Read until `timeoutMs` (wall clock) runs out. The first packet where `filter.matches` is
   true is returned.
3. If the filter is a `DelayAndRetryFilter`, each non-matching packet is also passed to
   `delayAndRetry(packet)`, which returns:
   - `-2` (NACK): stop now and return nothing.
   - `-1` (IGNORE): keep waiting.
   - `0` (RETRY): resend now. The current deadline is **not** extended.
   - `>0`: sleep that many ms, re-subscribe, resend. The current deadline is still not extended.
4. When the deadline passes, the next "try" resends with a fresh deadline, up to `tries`
   attempts. A `tries` value of 0 is treated as 1.

Common filters:

- `Filter.id(pgn)`: if the PGN is PDU1 (`< 0xF000`), compare only the PF byte
  (`id & 0xFF00`), so any destination-specific instance matches. Otherwise compare exactly.
- `Filter.dest(addr)`: PDU2 (broadcast) packets always match. PDU1 packets must have
  DA == addr.
- `Filter.source(addr)`: SA == addr.

## 3. J1939

### 3.1 RP1210 framing (J1939Protocol)

These are the standard RP1210 J1939 layouts.

- **Transmit buffer:** `[PGN lo, PGN mid, PGN hi, how/priority, SA, DA, data…]`.
  - Priority sits in the low 3 bits.
  - Bit 7 (0x80) is set when DA = 255 (global). For RP1210 that means "BAM" for
    multi-frame sends; otherwise RTS/CTS is used.
  - Data limit is **1785 bytes** (the J1939-21 TP maximum). Longer data is rejected.
- **Receive buffer:** `[4-byte timestamp, big-endian][PGN, 3 bytes LE][how/priority][SA][DA][data…]`.
  Priority is `byte & 7`. For PDU1 PGNs the decoder masks the PGN with `0xFF00` and keeps
  DA separately.
- **Service-tool source address:** **249 (0xF9)**, the standard off-board diagnostic tool address.
- **Connection strings:** `"J1939:Baud=250"`, `"J1939:Baud=500"`, plus an auto-baud
  option. There is also a separate 29-bit CAN path, `J1939OverCanProtocol`, which builds
  and parses the 29-bit identifier itself (P | PGN | SA).

### 3.2 Multi-packet (TP) handling

- On RP1210 the **adapter firmware** does J1939 transport (BAM and RTS/CTS).
  `J1939Protocol.packetize` returns the bus unchanged, and the app only sees whole
  messages of up to 1785 bytes. Example: DM1 with more than one DTC arrives already
  reassembled.
- The tool can set the adapter's **J1939 inter-packet time** per send. A send can carry a
  `J1939TPOptions` marker with a desired inter-packet delay. If it differs from the
  current value, the driver reconfigures the adapter (RP1210 command 27) before sending.
  The default is 0.
- There is no software J1939-21 TP in NED's adapter package (`TransportProtocol` has only
  a J1708 subclass). The SocketCAN driver has `setTransportProtocol`/`isUseInternalTP`
  switches and leaves TP to the native side.
- **For DieselCairn:** DieselCairn's SLCAN/raw-CAN path has no firmware TP, so it needs its
  own J1939-21 BAM receive (already started in `J1939Transport`) and RTS/CTS for both
  directions. Cap messages at 1785 bytes.

### 3.3 Connect sequence on RP1210 (`RP1210A.connectClient`)

1. `ClientConnect` with the protocol connection string. Receive buffer size can be
   overridden by a system property; the default is the adapter's.
2. Command **16**: echo transmitted messages ON. The tool sees its own frames on the bus.
3. Command **3**: set all filter states to PASS.
4. Command **27**: set the J1939 inter-packet time (4-byte value).
5. Command **19**: protect (claim) the J1939 address: tool address, 8-byte NAME, and a
   claim flag. Failure aborts the connect ("Failed to claim address").
6. Start the pump thread. It also transmits an **Address Claimed** message
   (PGN 0xEE00 to DA 255, 8-byte NAME) and answers address-claim contention for its own SA.

Other RP1210 behaviour seen:

- Reads are non-blocking polls. "RX queue full" is logged and reading continues.
- Repeated send errors grow the wait between sends, then disconnect; a reconnect timer
  tries again.
- An idle pump sleeps about 50 ms.
- Error code 143 ("command not supported") is tolerated for optional commands.

### 3.4 Requests (PGN 59904) and ACK/NACK (PGN 59392)

`J1939EngineImpl.request(bus, pgn, timeout)`:

- **Send:** PGN **0xEA00** (Request), priority 6, SA 249, DA = target ECU (the engine
  is DA 0). Data is the requested PGN as 3 bytes little-endian.
- **Match:** response `id == requested PGN` and SA == target.
- **Delay/retry rule:** if an **Acknowledgement (PGN 0xE800)** arrives whose bytes 5–7
  equal the requested PGN, check control byte 0:
  - **3** ("cannot respond, busy"): wait **50 ms** and resend.
  - Any other ACK/NACK: stop with no result.
- **Tries:** 3.
- Timeouts used by callers range from 250 ms to 4000 ms. For example, software
  identification makes one attempt at 2000 ms, then falls back to a 4000 ms wait.

Other J1939 PGNs used in `J1939EngineImpl` (all public J1939-73/-71):

- DM1 (0xFECA)
- Software Identification (0xFEDA)
- DM7 command non-continuously-monitored test (0xE300) and DM30 results. DM30 requests
  use a 500 ms response wait and 250 ms pacing between queued requests.
- Fault clear (`clearFaults`) waits up to 60000 ms for the ECM. Clearing can take a long
  time on some ECMs.
- Proprietary-B (0xFFxx) PGNs for Navistar-specific status. These are not documented here.

### 3.5 PGN/SPN data model

- `itec.util.adapter.j1939.Pgn` holds acronym, id, name and a collection of `Spn`.
- `Spn` holds id, sub-id, name, description, data page, start byte, start bit, bit
  length, transmission rate, a reverse-endianness flag, and an optional "command"
  field triple (start byte, start bit, bit length) used for command-type SPNs.
- Values are raw bit fields pulled from the packet (`decodeRaw`). Scaling and units live
  in the signal layer (`J1939Signal` and its signal groups).
- The definitions are loaded from XML (`com/navistar/vei/j1939/data/pgns/<pgn>.xml`,
  1,682 files) and, in SDS, from `J1939DA_*.csv`. That content is SAE J1939-DA material
  and **must not be copied**. DieselCairn should build its own SPN tables from the
  owner's licensed J1939-DA or from open sources.

## 4. J1708 / J1587

### 4.1 RP1210 framing (J1708Protocol)

- **Transmit:** `[priority 1–8][MID][PID][data…]`. Priority outside 1–8 is rejected, and
  the length limit is 504 bytes. The Packet's `sourceAddress` is the MID and its `id` is
  the first PID.
- **Receive:** `[4-byte timestamp BE][MID][PID][data…]`.
- **Service-tool MID:** **172 (0xAC)**, the standard off-board diagnostics MID. The engine
  is MID 128.
- **Connection string:** `"J1708"`.

### 4.2 Multi-section messages (PID 192), `J1708TransportProtocol` / `J1708TPResponder`

This is the standard J1587 PID 192 "multisection parameter" scheme, used for anything
longer than one J1708 frame.

- **Outgoing message longer than one frame** (total payload ≤ 239 bytes, ≤ 16 sections):
  - **Section 0:** `PID 192, [count = 14], [original PID], [(lastSection << 4) | 0], [total length], [first 14 bytes]`.
  - **Sections 1…N:** `PID 192, [byte count], [original PID], [(lastSection << 4) | n], [next up to 15 bytes]`.
  - DA is set to 255. MID and priority come from the original packet.
- **Incoming:** reassembly is keyed by **source MID** (one transfer per MID at a time).
  - A new transfer starts only on section 0 (low nibble = 0). Any other start is rejected
    as "Illegal transport message start".
  - Sections are tracked in a received-bitmap.
  - When every section is present, the rebuilt message (original PID and full payload) is
    put back on the bus as an ordinary J1708 packet.
  - No per-transfer timeout was seen in the responder.
- **For DieselCairn:** add a transfer timeout (about 1–2 s). A dropped section would
  otherwise block that MID.

### 4.3 Requests

- Component-specific requests use **PID 128**: data `[requested PID, target MID]`, from
  MID 172 to MID 128, priority 8.
- Example: software ID uses `sendAndWait` with a **500 ms** wait and **3 tries**. The
  response text is cleaned with an SAE-string filter (printable characters, trimmed).
- Stopping tests uses a 1200 ms wait.

### 4.4 J1587 PID data model

`itec.util.adapter.j1708.Pid` and `PidItem` are loaded from `signals_j1587.xml`: per PID an
id, label, description, length, priority, rate and units, with bit-field items (start
byte, start bit, length). The table is SAE J1587 content and must not be copied.
DieselCairn's `J1708Model` should keep its own PID table.

## 5. ISO 15765-2 (ISO-TP) and UDS (ISO 14229)

### 5.1 Transports (`ISO15765Translator`)

There are two factory paths, and both always send **8-byte frames padded with 0x00**:

- **`createJ1939(bus, moduleAddr, toolAddr, timeout)`:** ISO-TP carried in J1939 frames
  with **PGN 0xDA00 | DA** at priority 6, SA = tool (249), DA = module. A response is
  accepted when its PGN is 0xDA00, DA = tool and SA = module. This is the "normal fixed
  addressing over J1939" used by Navistar's UDS modules (UDS on the J1939 bus).
- **`createCAN(bus, requestId, responseId)`:** classic 11-bit CAN IDs, with a 5000 ms
  default timeout.

**Send:**

1. Payload ≤ 7 bytes: **single frame** `[len][data]`.
2. Otherwise, **first frame**: `[0x1L LL]` (12-bit length, max 4095) plus 6 data bytes.
3. Wait for a **flow control** frame (`0x3X`):
   - Status `0` = continue.
   - Status `2` = overflow, which aborts.
   - Block size `0` = unlimited.
   - STmin (byte 2) is clamped to the configured `[minInterPacketDelay, maxInterPacketDelay]` range.
4. **Consecutive frames**: `[0x2N][7 bytes]`, with the sequence number wrapping at 15. Wait
   for a new FC after each block.
5. A minimum gap from the previous transmission (`minInterPacketDelay`) is applied before
   every send.

**Receive:**

1. A single frame completes at once.
2. On a first frame, answer at once with FC `0x30` (continue, BS 0, STmin 0).
3. Collect consecutive frames and check the sequence. A frame out of sequence aborts with
   "out of sequence … expecting …".

**Response matching** (`waitForResponse`):

- A positive response has first byte = request SID + 0x40.
- A negative response is `0x7F, SID, NRC` for the same SID.
- **NRC 0x78** (response pending) is not treated as the answer. Waiting goes on inside the
  same timeout stream.
- **NRC 0x21** (busy, repeat request) makes the translator **resend** the request.
- A request sent to a broadcast address (DA 255) does not wait for a response.

### 5.2 UDS service wrapper (`com.navistar.vei.Iso14229Support`)

- Defaults: tool SA 249, J1939 transport, **1000 ms** response timeout.
- There is also an 11-bit CAN constructor (`create11bit`).
- Services wrapped:
  - `0x10` DiagnosticSessionControl
  - `0x11` ECUReset
  - `0x1A` ReadEcuIdentification (KWP-style)
  - `0x22` ReadDataByIdentifier
  - `0x27` SecurityAccess (the key function is supplied by the caller; not studied)
  - `0x28` CommunicationControl
  - `0x2E` WriteDataByIdentifier
  - `0x31` RoutineControl
  - `0x34` RequestDownload (32-bit address and size form)
  - `0x36` TransferData (with progress)
  - `0x37` RequestTransferExit
  - `0x3E` TesterPresent
  - `0x85` ControlDTCSetting
- **Tester present:** a background task sends `0x3E 0x80` (suppress positive response)
  every **2 s** while a session is held.
- **Flash flow** (`loadMem`): the usual UDS sequence, in order: session → (security) →
  disable DTC setting / communication control → `0x34` per memory chunk → `0x36` blocks
  sized from the `0x34` response → `0x37` → routine/reset. Memory images come in as
  sparse memory chunks.
- The ODX layer (`itec.v.elec.engine.nav.odx.*`, `UDSModule`) maps named ODX services and
  parameters onto these calls. It is vendor ODX content and not described further.

### 5.3 KWP2000

`Keyword2000Protocol` has a P3-min timing parameter (`getP3Min`/`setP3Min`) and RP1210
connect-time initialisation, with NEXIQ- and "Movimento"-flavoured variants for
adapter-specific framing. It is used for older MWM/KWP-on-CAN modules
(`KWP2kCANFlasher`). It's low priority for the 2009 MaxxForce DT / MD3060, which use
J1939 and J1587.

## 6. What DieselCairn should implement, from these notes

1. **Frame bus:** a fan-out subscription bus; subscribe before send; `sendAndWait` with
   a deadline per try, a try count, and a `delayAndRetry` hook returning
   `.nack / .ignore / .retryNow / .retryAfter(ms)`.
2. **J1939:**
   - tool SA 0xF9
   - Request (0xEA00) with ACK-busy (control 3) retry after 50 ms, other NACKs final,
     3 tries
   - PDU1 masking in matchers
   - address claim (0xEE00) with our own NAME, and handling of contention
   - BAM and RTS/CTS in software for SLCAN/raw-CAN adapters (1785-byte cap), and
     pass-through when an RP1210-style adapter does TP itself
3. **J1708/J1587:**
   - tool MID 0xAC
   - priority 1–8
   - PID 128 component requests (500 ms × 3)
   - PID 192 multisection send and receive keyed by MID, with a transfer timeout added
4. **ISO-TP/UDS:**
   - both J1939-PGN-0xDA00 and 11-bit CAN carriers
   - zero-padded 8-byte frames
   - FC handling (CTS/overflow, BS, STmin clamp)
   - NRC 0x78 keeps waiting, NRC 0x21 resends
   - TesterPresent 0x3E 0x80 every 2 s
   - 1000 ms default P2
5. **Leave out:** security-access key derivation, licensing/registration, vendor ODX/PGN
   tables.
