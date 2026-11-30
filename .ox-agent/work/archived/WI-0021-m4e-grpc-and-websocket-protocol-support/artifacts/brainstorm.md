# WI-0021 brainstorm — M4e gRPC and WebSocket protocol support

Scope: corpus §7.3 (gRPC) + §7.4 (WebSocket) end-to-end — collection
schema is already decoded strictly (`core/collection`), so the work is
transport + protobuf stack + streaming/event model + TUI/CLI surface.
Upstream pin: Posting 3.0.0-beta.1 @32c4566 (verified re-clone). oxl
0.26.0 surfaces inspected; see `context/references/oxl-grpc-websocket-surfaces.md`.
WI-0020 (GraphQL/SSE) is a sibling; the SSE Messages-tab event model
lands there — M4e must *reuse*, not re-invent, whatever
`model.MessageEvent` streaming shape WI-0020 establishes. Dependency
noted, not blocking: the two share only the event-log container.

## Q1 — protobuf/descriptor stack: how much do we build?

Posting upstream leans on `google.golang.org/protobuf` (wire format,
protojson, dynamicpb, descriptor registry) **and** `bufbuild/protocompile`
(a full .proto source compiler). oxl std has nothing — `std/net/grpc`'s
header says applications own all of it. Nothing upstream is coming.

- **A. Wire+descriptor+protojson+reflection; degrade .proto *source*.**
  Build `core/proto`: protobuf wire encode/decode, FileDescriptorSet
  parsing (`.protoset/.binpb/.pb`), a descriptor registry with message/
  field lookup, protojson marshal/unmarshal against dynamic descriptors
  (incl. `EmitDefaultValues` for replies), and the reflection client
  (v1 + v1alpha fallback — reflection messages are a fixed schema we can
  hand-wire). `.proto` *source files* degrade with an honest error
  pointing at `protoc --descriptor_set_out` (or the corpus row moves to
  explicit deviation). Everything else in §7.3 is reachable.
- **B. A plus a hand-written .proto compiler.** protocompile upstream is
  ~30k lines of Go: lexer, parser, linker, option validation, extension
  resolution. Even a subset is the largest single artifact in the repo —
  a work item of its own, and it would gate all of M4e behind it.
- **C. Reflection only, drop local proto files entirely.** Smaller, but
  descriptor-set parsing is needed *anyway* to decode reflection
  responses (they arrive as serialized FileDescriptorProtos), so C saves
  almost nothing over A and loses the proto-tab corpus rows.

**Recommendation: A.** The marginal cost of descriptor-set support over
reflection is near zero (same machinery), and `.proto` source compilation
is the only truly disproportionate piece. Record the `.proto`-source
deviation loudly in the spec + parity matrix with the protoc workaround;
shape `core/proto` so a future compiler drops in behind the same
`ProtoSet.Abs` loading path without touching clients.

## Q2 — transport: adopt `std/net/grpc`/`std/net/websocket` or mirror?

- **A. Adopt std packages.** Zero framing code. But `grpc.begin` hardcodes
  `:authority` = host:port (Posting's `authority` field unservable),
  forces `user-agent: oxl-grpc/1` (reserved in metadata), is IPv4-only,
  and rejects unix targets. `websocket.dial` takes **no headers at all** —
  no auth, no cookies, no User-Agent, no proxy — half of corpus §7.4's
  handshake sentence is unrepresentable. Dead end for fidelity.
- **B. Mirror both inside `core/` over the owned transport**, exactly the
  ADR-0003/ADR-0030 pattern: grpc framing (~830 lines of readable std
  reference) on `std/net/http2` `new_conn_timeout` over our own dial —
  non-suspending vtable discipline preserved, `:authority` overridable,
  user-agent metadata pass-through, `-bin` metadata base64 like grpc-go.
  websocket handshake+framing (~1000 lines reference) over the owned
  TCP/TLS dial with full header/cookie/proxy control.
- **C. Hybrid** — std websocket (whose gaps are smaller) + mirrored grpc.
  Saves little: the ws handshake *is* the part that must change, and the
  frame codec is the bulk of what remains; two patterns to keep honest.

**Recommendation: B**, mirror both. The std sources become reference
implementations we port almost mechanically, caps and validation
included. Corpus deviations that remain regardless: unix-socket gRPC
targets (no AF_UNIX anywhere in std/net — `oxl-blocked`, file upstream
issue), IPv6 targets, and the 60 KiB/call H2 outbound cap (no flow-
control pump in std/http2 — file upstream; mirrors inherit it because
the pump is transport-level, not adapter-level).

## Q3 — async/streaming architecture (the ADR-0032 debt)

ADR-0032 punted: "streaming kinds (SSE/WS, M4) will force the real async
design then." Then is now. Posting's model: a reader goroutine per
connection, a bounded send queue (32 for ws), `OnUpdate` snapshots on a
ticker, `escape` cancels via context, stream state machine
(`TakesMessages`, close-discards-queue). oxl has `spawn` + channels +
shared atomics (examples/features.oxl) — real workers exist.

- **A. Worker-per-connection with channel queues, mirroring upstream.**
  `spawn` a reader/sender worker owning the socket; the UI thread holds
  a handle: send-queue channel, snapshot channel, close signal. The
  render loop drains snapshots non-blockingly on tick. `escape` → close
  signal; unsent queued messages dropped (corpus). `stream`/`alt+j`
  opens or ends the send side. This is upstream's architecture with Go
  channels renamed and it preserves every corpus observable: connect-
  then-send-draft, edit+resend incl. empty, per-write timeout only.
  Risk: oxl thread-safety discipline — socket fd ownership must be
  single-threaded (it is: only the worker touches the conn; `Conn`
  values are `own`-ed), and snapshots cross threads as immutable copies.
- **B. Poll the socket from the render loop with deadline reads.** No
  threads, but the render loop is now coupled to network cadence, ping
  auto-responses depend on repaint rate, and headless tests can't drive
  it. Upstream rejected this shape implicitly by goroutine-per-conn.
- **C. Block the whole UI per message.** Dead on arrival — §7.4 is
  interactive by definition.

**Recommendation: A.** This also sets the pattern WI-0020's SSE follows
(or harmonizes with, whichever lands second — flag in spec).

## Q4 — how much of gRPC streaming in M4e?

Corpus: unary + server-streaming open calls send first message then
listen; client/bidi stream arrays (one msg per element); `send-request`
streams into an open call; alt+j opens/ends. The std mirror supports all
four shapes natively (`begin`/`send_message`/`receive_message`).

- **A. All four method shapes + interactive streaming in one pass.**
  The machinery is uniform — parseMessages handles object vs array;
  the worker doesn't care about cardinality. Partial implementations
  still need the full pipeline (schema → protojson → frames).
- **B. Unary first, streaming follow-up.** Splits testing but leaves
  the corpus's flagship interactive feature for another WI; the stream
  state machine is the *reason* Q3 exists — deferring it strands Q3.

**Recommendation: A** — the cardinality logic is small once the pipeline
exists; sequencing risk lives in Q1's proto stack, not here.

## Q5 — headless `run` / CLI impact

- `posting run` (WI-0019's surface) executes collection requests
  headlessly. gRPC/WS kinds must execute there too: gRPC unary/streaming
  runs to completion (no interactivity — upstream sends the request
  message and reads to end-of-stream); WS connects, sends the draft if
  non-empty, reads until close/timeout. Transcript serialization: ws
  upstream marshals events as JSON with base64 bodies
  (`BodyContentType: application/json`) — portable transcript, copy it.
- The xh-side CLI (`oxttp`) has no gRPC/WS corpus rows — zero impact.
- grpcurl export (corpus §7.7): palette row exists in the TUI degraded
  "oxl-blocked (#223)" — that degrade lifts in this WI; export flags
  `-plaintext/-insecure/-unix/-authority/-cacert -cert -key/-H/-d/
  -max-time/-import-path -proto -protoset` per corpus. Scope decision
  needed: include export here (small, string-building) or defer.

**Recommendation:** include run-mode execution + grpcurl export — both
are pure assembly once the client exists. `-unix` export stays (upstream
exports it even though *we* can't dial unix — the export is grpcurl
text, and grpcurl can).

## Q6 — security/resource caps

Posting's own caps, all portable verbatim: ws 1 MiB/message (encoded
input bounded pre-decode), 10k messages / 64 MiB log cap; grpc
`maxResponse` = maxBodyBytes; 4 MiB inbound message frames (std);
metadata ≤64 fields/8 KiB. Open additions for us: cap reflection
response size (a hostile server can stream unbounded descriptors —
bound total descriptor bytes, e.g. 32 MiB), cap descriptor-set file
size, and bound the Messages-tab event log exactly as upstream. TLS
verification on `grpcs`/`wss` always on, `verify_ssl` honoured per
existing options; plaintext only when the scheme/loopback table says so
— never silent.

## Open questions for the spec to answer

1. Exact `core/` package layout: proposal `core/proto` (wire, descriptor,
   protojson, reflection), `core/grpc` (target parse, client, stream),
   `core/websocket` (handshake, framing, conn worker). Both ride
   `core/http`'s dial/tls wrap helpers — check what needs exporting.
2. Snapshot/event type shared with WI-0020: `core/session` event log?
   (Decision needed but low-risk either way — keep in `core/model`.)
3. Do we file the oxl AF_UNIX + H2-flow-control upstream issues as part
   of this WI's ship criteria? (Recommend yes — cheap, honest.)
4. `.proto`-source degrade UX: hard error at load/send time vs
   collection-load warning. Upstream errors at send; mirror that.
5. `authority` + TLS: std tls.Config.server_name covers SNI; `:authority`
   override is ours in the mirror — confirm no interaction with the
   existing cert-verification path (verify uses server_name).
