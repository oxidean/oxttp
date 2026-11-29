# WI-0021 plan — M4e gRPC and WebSocket protocol support

Implements `artifacts/spec.md` under ADR-0056/0057/0058. Harness answer
(spec §12 open question): **scripted in-repo fixture servers**, extending
the established `core/http` `Fx` pattern — it already has a minimal
server-side h2 peer (`fixture_test.oxl` h2_start, WI-0013 P3) built on
exported frame/hpack primitives, and a hand-rolled socket loop covers
the WS upgrade + echo. No python/external servers needed; CI stays
network-free per ADR-0021. Author-time differential capture against the
real posting binary (ADR-0007) is optional polish, not a gate.

Stage sizing rule (repo convention): each stage is independently
testable, lands green (`oxl test ./core/<pkg> && oxl test ./tui &&
oxl test ./cli`), and commits separately.

## Stage P1 — `core/proto` wire + descriptors + protojson

Deps: none. Largest single stage; all pure data transformation — no I/O.

- wire.oxl: varint/zigzag/fixed32/fixed64/length-delimited encode+decode;
  unknown-field passthrough; groups rejected with clear error.
- descriptor.oxl: FileDescriptorSet parse (itself protobuf wire —
  bootstraps on wire.oxl), registry with symbol resolution: messages,
  fields (incl. proto3 optional), enums, oneofs, map entries, nested
  types, cross-file imports, `google.protobuf.Any` typeURL resolution.
- protojson.oxl: unmarshal object/array text → wire bytes against a
  message descriptor; marshal wire → JSON with EmitDefaultValues for
  replies; well-known types (Timestamp, Duration, wrappers, Struct,
  Value, Empty, Any with embedded typeURL); proto3 JSON name mapping
  (camelCase + original field names both accepted on input per spec);
  enum names↔numbers; base64 bytes fields.
- Tests: round-trip vectors; committed FileDescriptorSet fixture
  (generated once with protoc at author time, committed per ADR-0021 —
  generation script under `scripts/`); kitchen-sink golden outputs
  diffed against protoc/protojson reference captures.
- Gate: round-trip fuzz-ish table green; fixture parse green; golden
  protojson diff clean. Acceptance A2.

## Stage P2 — `core/grpc` target parse + h2conn mirror

Deps: P1 not required (parallelizable); needs `core/http` dial/tls-wrap
export check — implementation widens visibility minimally if needed.

- target.oxl: verbatim `ParseGRPCTarget` port incl. error texts;
  unix/IPv6 branches produce the D2 deviation errors. Table-driven test
  transcribing upstream grpc_test.go target cases. Acceptance A1.
- h2conn.oxl: grpc framing mirror on `std/net/http2` `new_conn_timeout`
  over the owned dial: begin/send_message/close_send/receive_message/
  cancel/close; `:authority` override; user-agent + `-bin` metadata
  pass-through; grpc-timeout header only pre-connect/unary; std caps
  kept; 60 KiB outbound explicit error (D3).
- Tests: extend the existing h2 fixture peer with grpc scripting —
  verify frame layout, metadata propagation, authority override, status
  capture, RST_STREAM cancel. Acceptance A4 (framing half).

## Stage P3 — reflection client + schema loading

Deps: P1 + P2.

- reflect.oxl: hand-wired reflection request/response schemas; v1 then
  v1alpha fallback on UNIMPLEMENTED; list-services + file-containing-
  symbol; transitive file collection; per-file-not-found tolerance for
  listed services (upstream semantics); 32 MiB descriptor-byte cap (C4);
  3s describe dial budget.
- ProtoSet loading: `Abs` port (collection-root resolution, blank-drop),
  import-name validation ("each file under one import path"), descriptor-
  set detection by extension; `.proto` source → D1 hard error naming
  file + protoc workaround.
- Tests: scripted reflection responses served from the h2 fixture
  (descriptor bytes from the committed fixture set); v1alpha fallback
  path; cap enforcement; ProtoSet path tables. Acceptance A3.

## Stage P4 — grpc client: send/describe/stream machine

Deps: P3.

- client.oxl: prepare (resolve, auth metadata, timeout), dial, schema
  resolution order (proto files before reflection — upstream: bad method
  reported before dialing when schema local), invoke exchange loop for
  all four shapes, responseOf/messagesBody/statusBody incl.
  `grpc-status-details-bin` → google.rpc.Status decode (P1 machinery),
  CODE(n) naming, cancelled/deadline keep-arrived semantics,
  metadataHeaders tabs split, trace stages.
- stream.oxl: Stream send-side state machine — queue, TakesMessages,
  close-discards, refusal for non-client-streaming methods.
- Describe: schema listing for method picker data.
- Tests: four-shape end-to-end against the h2 grpc fixture; statusBody
  golden vectors incl. details decode + unknown-type base64; timeout/
  cancel matrices. Acceptance A4 (full), A8-adjacent goldens.

## Stage P5 — `core/websocket` handshake + frames + conn

Deps: none beyond core/http dial (parallel with P1–P4).

- handshake.oxl: HTTP/1.1 Upgrade over owned dial: user headers verbatim,
  cookie jar when attach_cookies, Basic/Bearer auth headers, default UA,
  CONNECT proxy for wss per ADR-0046/0047, subprotocol negotiation,
  RFC 6455 validation (accept-key SHA1/base64 — check std/crypto
  coverage), 16 KiB handshake cap, non-101 → HTTP-flavored response (W8).
- frame.oxl: port of std codec — masked writes, fragmentation reassembly,
  auto-pong, close handshake, payload caps (1 MiB frame / 4 MiB message
  mirror caps, 1 MiB oxttp send cap W3).
- conn.oxl: Conn wrapper + lifecycle mapping to model events (connected/
  disconnected/interrupted titles verbatim).
- Tests: hand-rolled ws echo fixture (socket loop performing upgrade +
  frame echo, extending the Fx pattern); header/cookie observability at
  the fixture; invalid UTF-8 → 1007; close-code matrix; non-101 path.
  Acceptance A5.

## Stage P6 — worker/snapshot streaming runtime

Deps: P4 + P5.

- core/model: MessageEvent, stream snapshot struct, WebSocketStatus,
  GRPCStatus wiring into Response (share-shape flag for WI-0020 SSE).
- spawn-based worker loop per ADR-0058: queue bounds, close signal,
  immutable snapshots, ticker-batched publishing (~100ms), log caps
  10k/64 MiB with upstream cap messages, timeout discipline (connect +
  per-write only).
- Tests: scripted fake-conns driven headless; cap enforcement; drop-on-
  close; cancel-keeps-arrived. Acceptance A6 (runtime half), A9.

## Stage P7 — TUI wiring

Deps: P6.

- Proto tab + method/message editors for grpc kind; draft + binary
  toggle for ws kind; kind-specific tab visibility per upstream layout
  (verify against pinned posting ui; approximations documented).
- send-request/stream/escape dispatch per G5/W3/W4; palette rows
  un-degraded; stream-state indicator; busy spinner on connect.
- Response panel: status-by-name, trailers tab, live Messages tab (f/
  enter/escape per §4.14), grpcurl export dialog replacing curl export
  for grpc kind.
- Tests: headless TUI key-transcript tests; degrade rows removed;
  unix-target degrade text present. Acceptance A6.

## Stage P8 — run-mode execution + grpcurl export

Deps: P4 + P5 (can parallel P7).

- Headless execution of both kinds in the WI-0019 run surface; ws
  transcript JSON-with-base64; exit codes by status class.
- grpcurl export string assembly per §7.7 matrix incl. -unix emission
  with degrade note.
- Golden tests: export flag matrix, run transcripts. Acceptance A7, A8.

## Stage P9 — caps polish, parity matrix, upstream issues, corpus notes

Deps: P7 + P8.

- Sweep C1–C7 enforcement; validation of grpc-kind request restrictions
  (method/body/params/path_params + follow_redirects/attach_cookies/
  proxy_url rejected) at plan time.
- File oxl upstream issues: AF_UNIX sockets, H2 flow-control pump;
  record numbers in parity matrix + reference doc.
- Update `docs/corpus` deviation notes if any corpus text needs
  annotation (deviations are spec-level, corpus is upstream truth — do
  NOT edit corpus semantics; annotate in parity matrix).
- Final: full test command green; acceptance A9–A11.

## Dependency graph

```
P1 ─┐
    ├─ P3 ─ P4 ─┐
P2 ─┘           ├─ P6 ─ P7 ─┐
P5 ─────────────┘      │    ├─ P9
                P8 ────┴────┘
```

P1+P2 may start together; P5 fully parallel. Critical path:
P1→P3→P4→P6→P7→P9.

## Risks and assumptions

- Risk: protojson well-known-type surface is long-tailed — mitigate by
  golden-diffing against protoc reference captures early (P1 gate).
- Risk: spawn/channel semantics in oxl may differ subtly from Go
  (blocking vs bounded channels) — P6 starts with a spike test of
  channel behavior before the worker design is committed; fall back to
  mutex+queue polling if bounded channels don't exist.
- Risk: h2 fixture server may not yet support trailers/continuation
  needed for grpc-status in trailers — fixture extension is part of P2
  scope; if std/http2 server-side gaps block scripting, fall back to
  committed byte-stream fixtures replayed through the socket loop.
- Assumption: SHA1+base64 available in std/crypto|encoding for the ws
  accept key — verify in P5 first hour; if missing, hand-roll SHA1
  (small, well-specified) rather than blocking.
- Assumption: WI-0020 (SSE) has not landed conflicting event types in
  core/model; check at P6 start and harmonize whichever exists.
- Non-goal creep guard: no .proto compiler, no unix sockets, no IPv6 —
  the deviations are the spec, not openings.

## Verification per stage

`oxl test ./core/proto` etc. per package plus repo gate
`oxl test ./cli && oxl test ./tui && oxl test ./core/session` at every
stage boundary; commit-check clean; no AI attribution; explicit-path
staging.

## Implementation notes (as stages land)

- **P4 landed** (`a81a538`): `core/grpc/client.oxl` (send_grpc,
  describe, methodRef/lookup/parseMessages/outgoingMetadata,
  messagesBody/statusBody/details_json), `stream.oxl` (Stream queue +
  refusal + wake chan; `drained()` + `next()` — next() parks on wake
  while open), `client_test.oxl` (4 shapes e2e via in-test descriptor
  set `ctf_*` wire helpers; reflection-path send via `=NEXT=`).
  `model.Resp` gained `trailers` + `grpc_code`; all Resp literals
  require full-field inits (sed'ed `stream_error: ""}` sites).
- **P6 worker interleave — RESOLVED design**: oxl `spawn` args can't
  carry `ref`/`mut`, `sync` has no try-lock, and there is NO socket
  poll/readable primitive (`rt_sock_read` only). `read_exact_deadline`
  / `read_frame_deadline` consume partial bytes then error on deadline
  expiry → naive deadline-polling corrupts mid-frame. **Fix**: wrap
  `conn.rw` in a stash io.ReadWriter whose `read(b)` is all-or-nothing
  — fills `b` fully from stash+one bounded socket read, else pushes
  consumed bytes back into stash and returns a sentinel
  "no-data" err. Frame-level deadline polling then never loses bytes;
  the worker is ONE task running `select { recv(send_ch),
  recv(end_ch); timeout(tick) => drain pending events + try one frame
  }`. Caveat: a poll-fail between HEADERS and its CONTINUATION frames
  drops the first fragment → protocol error (edge case; document as
  upstream-issue candidate in P9). Non-interactive paths keep
  `ReceiveMessage` blocking (deadline_ms>0), no PollRW needed.
- **Typed chans**: `mkchan(T, n)`/`smkchan(T,n,scope)` carry `own T`;
  `mkchan()`/`mkchan(n)` carry untyped words (recv → int). `try_send`
  never parks. `select` = recv arms + at most one `timeout(ms)` or
  `else`; multi-return fns must be `[T, err]` only; `[]byte == nil`
  does not compile (use `drained()`-style bools or `own` nil checks).
- json_name is FieldDescriptorProto field **10** (8 is oneof_index).
- **P6 concurrency probes (verified by compile)**: params/fields declare
  `chan own T`; `mkchan(T, n)`; `send(ch, new(T{...}))`; `recv` on a
  closed+drained chan returns 0/nil. `spawnBlocking` = one real thread
  per task for blocking externs (fixtures already use it); plain
  `spawn` tasks suspend on chan/select (worker loop). `mkchan()` untyped
  carries word-sized values only; `mkchan(int,1)` fails ("undefined
  int") — ctl chans are untyped `mkchan(n)`. Iface-dispatched methods
  may NOT suspend (vtable rule) → PollRW read/write use only sync
  externs. `mkshared(int)` = shared cell, copyable into spawn args;
  `sget/sset`.
- **P6 TLS design — RESOLVED**: `tls.Conn` is single-`own`, can't split
  read/write across tasks; iface-boxed `mut` aliases work cross-task
  ONLY mutex-serialized, but std http2/ws internals can't be locked
  (send_window/WINDOW_UPDATE/decoder races) → cross-task sharing of a
  protocol conn is unsafe. rcvtimo-polling under TLS corrupts:
  `sock_readn` (std/tls/record.oxl:185) drops partially-filled record
  bytes on inner-read timeout → cipher stream desync. **Fix — loopback
  bridge**: `loopback_pair()` (127.0.0.1 listen+connect+accept via
  rt_sock_*) gives conn1↔conn2; TLS.inner = conn1; two `spawnBlocking`
  pumps shuttle real_sock↔conn2. INBOUND pump is record-atomic: buffers
  ciphertext, parses 5-byte TLS record headers, writes each WHOLE
  record to conn2 in one shot → conn1's kernel buffer only ever holds
  complete records → arming short SO_RCVTIMEO on conn1fd can never
  split a record mid-fill → TLS reads stay lossless. Outbound pump
  shuttles raw bytes. PollRW (fd=conn1fd, inner=tls) then polls safely:
  an inner timeout means "no complete record within budget". Records
  >~17KiB kill the bridge (bogus); TLS max plaintext+overhead=16645.
- **PollRW (core/http)**: `read(b)` = fill b fully from stash + bounded
  inner reads (rcvtimo armed on `fd` per read, budget = poll_ms), else
  stash back + `[0, pollrw_nodata()]` sentinel (text "pollrw: no data",
  detected via substring `pollrw` in wrapped errors — propagates
  through http2 "truncated frame:" wraps). Timeout-vs-real-err
  classification: rcvtimo can't fire early — an inner err after budget
  end OR with timeout-text is retry; else propagate. PollRW also
  implements ws `Wire` (read/write/close/rawfd) — one type, two views.
- **ws conn polling**: `conn.wire = pollwire`; `poll_message()` calls
  read_message_inner but does NOT close on the sentinel. Byte safety
  needs restoring at TWO levels in OUR conn.oxl: `read_exact` on
  failure restores `readbuf = out[0:rb_used] ++ readbuf ++ out[rb_used:]`
  (rb_used = bytes drained from readbuf this call — preserves
  chronological order), and `read_frame` pushes consumed h/ext bytes
  back on payload failure. frag state only mutates on complete frames.
- **grpc poll**: `read_until_event` returns the sentinel WITHOUT
  `call.finished = true` (early branch); `ReceiveMessage` propagates it
  → worker's tick-drain loops ReceiveMessage until sentinel. Edge:
  sentinel inside read_event's CONTINUATION loop → "invalid
  CONTINUATION sequence" (fatal) — needs headers split >poll_ms; rare,
  upstream-issue candidate (std http2 next_event_poll).
- **Worker shape (both kinds)**: ONE suspendable task per conn —
  `select { it := recv(send_ch); c := recv(ctl_ch); timeout(40ms) =>
  drain }`; drain loops ReceiveMessage/poll_message until sentinel.
  Single owner → no races → plaintext AND bridged-TLS identical code.
- **core/model additions**: `StreamItem{data: own []byte, binary}`;
  `StreamHandle{send_ch, ctl_ch, evt_ch, resp_ch, state, code}`;
  STREAM_MAX_EVENTS=10000, STREAM_MAX_BYTES=67108864,
  STREAM_QUEUE_SIZE=32, STREAM_CTL_END=1/CANCEL=2. Resp += ws_code/
  ws_reason.
- **Upstream texts pinned @32c4566**: ws limit err =
  "WebSocket log limit reached (10,000 messages or 64 MiB)"
  (websocket.go:275 — record returns err → exchange ENDS). grpc log
  cap = info event "Log limit reached; further messages are not
  recorded" (grpc_stream.go:173 — recording stops, call CONTINUES);
  grpc 64MiB body cap → CANCELLED + "response truncated at 64.00 MB"
  (grpc.go:702 — received += len(pretty) + 2*count('\n') + 4 per
  server-streaming msg; client-stream msgs count plain len). Lifecycle:
  ws "WebSocket connected" / "WebSocket disconnected: <code>[ ·
  reason]" / "WebSocket interrupted: <err>"; grpc "Call started" /
  "Sending finished" / "Call ended: CODENAME[ · msg]" (error kind when
  code!=0). ws socketEvent: FrameType text/binary, ContentType
  text/plain → application/json when json.Valid → octet-stream binary.
  Per-write timeout = request budget; ws close bounded 250ms.
- **send-request semantics**: ws ctl END = bounded normal close
  (1000); grpc ctl END = CloseSend + "Sending finished"; grpc ctl
  CANCEL = Cancel (CANCELLED keeps arrived). ws ctl CANCEL = abort.
- **Ordering for resp**: worker owns call+registry → builds final Resp
  via response_of internally, `send(resp_ch, new(resp))` once, then
  exits; evt_ch receives live StreamEvents as they happen.
