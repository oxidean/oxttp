# WI-0021 spec — M4e gRPC and WebSocket protocol support

Corpus: `docs/corpus/corpus-posting.md` §7.3, §7.4, plus §5.2 (schema —
already decoded), §4.14/§4.15 (response panel), §7.7 (grpcurl export),
§1.4 (`run`). Upstream pin verified: posting @32c4566. Decisions:
ADR-0054 (mirror over owned transport), ADR-0055 (.proto-source
degradation), ADR-0056 (stream workers). Reads with
`context/references/oxl-grpc-websocket-surfaces.md`.

## 1. Scope

In scope: gRPC (all four streaming shapes, reflection, descriptor sets,
protojson, interactive streams, headless run, grpcurl export) and
WebSocket (handshake with full headers/auth/cookies/proxy, interactive
send/disconnect, headless run), for both TUI and `run` CLI mode.
Out of scope: xh CLI (no corpus rows), `.proto` source compilation
(ADR-0055), unix sockets / IPv6 / H2 flow-control (oxl-blocked),
gRPC-Web/Connect, compression, per-request client certs for gRPC
(corpus itself excludes all of these except where noted), Postman/
grpcurl import.

## 2. Package layout

```
core/proto/     wire.oxl        protobuf wire encode/decode (varint, zigzag,
                                fixed32/64, length-delimited; groups rejected)
                descriptor.oxl  FileDescriptorSet parse → registry: messages,
                                fields, enums, oneofs, maps, nested, Any
                protojson.oxl   marshal/unmarshal vs descriptors;
                                EmitDefaultValues for replies; well-known
                                types (Timestamp, Duration, wrappers, Any,
                                Struct, empty)
                reflect.oxl     reflection client: v1 then v1alpha; hand-wired
                                fixed schemas; list-services + file-containing-
                                symbol; transitive dependency collection
core/grpc/      target.oxl      ParseGRPCTarget port (verbatim semantics)
                client.oxl      prepare/send/describe, metadata mapping,
                                invoke exchange loop, responseOf/messagesBody/
                                statusBody, trace stages
                stream.oxl      Stream send-side state machine (TakesMessages,
                                queue, close-discards)
                h2conn.oxl      grpc framing on std/net/http2 over core/http
                                owned dial (mirror of std/net/grpc, ADR-0054)
core/websocket/ handshake.oxl   HTTP/1.1 Upgrade over owned dial: custom
                                headers, cookies, auth, proxy CONNECT, sub-
                                protocols, validation per RFC 6455
                frame.oxl       frame codec port from std (masking, frag-
                                mentation reassembly, ping/pong, close)
                conn.oxl        Conn + worker-facing API
core/model/     (extend)        MessageEvent, stream snapshots, WebSocketStatus,
                                GRPCStatus — shared with WI-0020 SSE shape
```

`tui/`: proto tab (gRPC), draft message editor behavior, Messages tab
wiring to live snapshots, `stream` (alt+j) + `escape` semantics, palette
rows un-degraded, grpcurl export. `cli`: none. `run` mode in the TUI
binary's headless path (WI-0019 surface) gains kind execution.

## 3. gRPC functional requirements (corpus §7.3 verbatim behaviors)

G1. Target parse (port `ParseGRPCTarget` exactly): `grpc://`/`http://` =
    plaintext; `grpcs://`/`https://` = TLS; scheme-less loopback/unspecified
    (`localhost`, `127.0.0.1` — `[::1]`, `0.0.0.0`, `[::]` oxl-blocked,
    see D2) = plaintext; other scheme-less = TLS; default ports 443 (TLS) /
    80 (plain); `unix:`/`unix:///` = oxl-blocked error naming the deviation
    (not silent fallback); path/query/fragment in address = error as
    upstream; unsupported scheme error text mirrors upstream.
G2. Schema resolution: Proto tab empty → server reflection (v1, fall back
    v1alpha on UNIMPLEMENTED; `ErrNoReflection` text when neither);
    `proto.files` non-empty → descriptor sets parsed locally; `.proto`
    source files → hard error at send time naming the file + the
    `protoc --descriptor_set_out` workaround (ADR-0055). Import paths
    default to collection dir; every file must sit under one import path
    (upstream validation). Reflection re-fetched every send; proto-file
    schema cached within a send only.
G3. Method names: "pkg.Service/Method" canonical; leading slash and
    grpcurl-style "pkg.Service.Method" accepted (upstream `findMethodName`).
    Half-typed names still save (schema is load-time only).
G4. Message input: protojson object (unary/server-streaming) or array
    with one message per element (client-streaming/bidi); blank = one
    empty message. Variables substitute per `substitute_body_variables`;
    late substitution applies to interactive stream sends.
G5. Wire: unary/server-stream open calls send first message then listen;
    client/bidi send each array element as its own message. `send-request`
    streams into an open call; `stream`/`alt+j` opens/ends the send side;
    `escape` cancels (RST_STREAM); no timeout once connected — request
    timeout covers connect + unary only; `grpc-timeout` header not sent
    for interactive streams (ADR-0054.5).
G6. Per-send new connection; nothing outlives a call.
G7. Metadata: enabled request headers → outgoing metadata, lowercased;
    `-bin` keys base64; `user-agent` passed through; auth headers per
    existing auth model (Basic/Bearer; OAuth2 interactive per §7.6 —
    token used for original origin). `:authority`/`authority` field sets
    `:authority` pseudo-header and TLS SNI/cert-name check; blank = host.
G8. Responses: status by name (`OK`…`UNAUTHENTICATED`, `CODE(n)` outside
    0–16); only OK = success class; Headers tab = response metadata;
    Trailers tab carries `grpc-status`/`grpc-message`; body = replies as
    indented JSON incl. default-valued fields (object for non-server-
    streaming, array joined for server-streaming); failure with zero
    messages = `{"code","message","details"}` with `google.rpc` details
    decoded when the type is known (`grpc-status-details-bin` trailer
    parsed as serialized `google.rpc.Status`), unknown types left as
    typeURL+base64; `DEADLINE_EXCEEDED`/`CANCELLED` keep arrived messages.
G9. Describe/method-listing: proto files list without a server;
    reflection lists non-`grpc.reflection.*` services; 3s describe dial
    budget cap. (Drives the TUI method picker/completion where upstream
    does — if upstream has no completion, this is run-mode/describe only.
    Corpus: "proto path completion" is explicitly not supported.)
G10. grpcurl export (§7.7): `-plaintext`/`-insecure`, `-authority`,
    `-cacert -cert -key` when TLS client certs configured, `-H` per
    enabled header, `-d` message, `-max-time`, `-import-path`/`-proto`/
    `-protoset` absolute; unresolved-var addresses kept verbatim;
    scheme-less → TLS assumptions; arrays = concatenated JSON objects.
    `-unix` export still emitted (text is valid for grpcurl even though
    oxttp cannot dial it — degrade note in the export dialog title when
    the target is unix).

## 4. WebSocket functional requirements (corpus §7.4 verbatim behaviors)

W1. `ws://`/`wss://` only; host required; fragment = error (upstream
    texts). Query/path/subprotocols (`Sec-WebSocket-Protocol` header)
    honoured in the handshake.
W2. Handshake sends: enabled header rows verbatim, cookies from the jar
    when `attach_cookies`, `Authorization` for Basic/Bearer (OAuth2 per
    §7.6 — requires `wss://` except loopback), default User-Agent when
    absent. Proxy per `proxy_url`/env (ADR-0046/0047 semantics) — CONNECT
    for `wss://`; `ws://` through proxy per upstream transport reuse.
    TLS settings shared with HTTP (`verify_ssl`, certs where landed in
    M4a).
W3. `send-request` = connect then send the draft as one message; while
    connected, each send transmits the current draft — including empty
    messages; `binary` = base64 decode → binary frame; text must be valid
    UTF-8; messages capped at 1 MiB (encoded input bounded pre-decode).
W4. `stream`/`alt+j` or Disconnect palette command = disconnect:
    normal-close frame, bounded close handshake (250ms), unsent queued
    messages dropped; `escape` stops (same close path).
W5. Auto-pong to pings; fragmented messages reassembled; invalid UTF-8
    in a text message → protocol close 1007 + error event.
W6. Timeout bounds connect + each write only; no read timeout once
    connected. Never redirects, never reconnects.
W7. Status line = close code/reason (`1000`/`1001` success class, else
    error); abnormal closure without close frame = 1006. Connected/
    disconnected/interrupted lifecycle rows appear in the Messages log
    as info/error events with upstream titles ("WebSocket connected",
    "WebSocket disconnected: <code>[ · reason]", "WebSocket
    interrupted: <err>").
W8. Failed handshake (non-101) produces a normal HTTP-flavored response
    with the status/headers/body + `streamError`, per upstream.
W9. Transcript: events serialize to JSON with base64 bodies,
    `BodyContentType: application/json` — headless/export path.

## 5. Streaming/event model (ADR-0056)

S1. One spawned worker per connection; sole fd owner. UI holds handle:
    bounded send queue (ws 32), close signal, snapshot channel.
S2. Snapshots are immutable copies: events list, body-so-far, headers,
    elapsed, trace. Render loop drains non-blockingly on tick; upstream
    batches dirty updates on a ticker — mirror with a ~100ms cadence.
S3. Message log caps verbatim: 10,000 events or 64 MiB total per
    response — hitting the cap ends the log with the upstream error
    ("WebSocket log limit reached…" / stream truncated `CANCELLED` +
    "response truncated at 64.00 MB" for gRPC, corpus §4.15).
S4. Messages tab: sent/received/info/error rows with timestamps, `f`
    follow-latest toggle, `enter` inspect, `escape` back, binary shown
    base64, frame type text/binary (§4.14). gRPC rows: sent/received
    protojson; status row at end.
S5. `core/model` gains the shared event/snapshot types; WI-0020 SSE
    adopts them (harmonization note logged for whichever lands second).

## 6. Security and resource caps

C1. TLS verification always on for `grpcs`/`wss` unless `verify_ssl:
    false`; plaintext only per the scheme/loopback table — never silent
    downgrade.
C2. Inbound frames/messages: gRPC message ≤ 4 MiB (+5 byte prefix);
    ws frame ≤ 1 MiB, message ≤ 4 MiB (mirror caps) with oxttp-level
    1 MiB/message cap for sends (upstream). Handshake ≤ 16 KiB.
C3. Metadata ≤ 64 fields / 8 KiB outbound; response metadata bounded the
    same as std.
C4. Reflection responses bounded at 32 MiB total descriptor bytes per
    fetch; descriptor-set files ≤ 64 MiB; decompression bombs N/A (no
    compression support).
C5. H2 outbound ≤ ~60 KiB/call (inherited transport cap, deviation D3 —
    surfaced as an explicit send error naming the cap, not silent
    truncation).
C6. Send queue bounded (32); log caps per S3; concurrent streams capped
    (16, std parity) — TUI serializes per-tab anyway.
C7. Proto file paths confined to collection root + import paths
    (upstream rule); unix/absolute path escapes rejected.

## 7. Collection schema / serialization impact

None — `core/collection` already strictly decodes `grpc`/`websocket`
blocks (§5.2). Implementation must verify round-trip marshal writes only
non-defaults for the new kinds (test-covered) and enforce the upstream
validation: gRPC requests reject `method`/`body`/`params`/`path_params`
and `follow_redirects`/`attach_cookies`/`proxy_url` options (error at
send/plan time, upstream behavior).

## 8. TUI impact

T1. Method selector / kind badges already exist; gRPC kind shows Proto
    tab (files + import paths editors), Method field, message body
    editor replacing Body tab; WS kind shows draft message editor +
    binary toggle. (Verify against upstream ui layout — deviation notes
    where widgets don't exist yet.)
T2. `send-request`/`stream`/`escape` semantics per G5/W3/W4; palette
    rows "gRPC stream open/end" and "Disconnect WebSocket" un-degraded;
    "Export as grpcurl" replaces curl export for gRPC kind.
T3. Response panel: gRPC status name colored by class; Trailers tab
    appears for gRPC; Messages tab live-updates during open streams.
T4. Busy/spinner state during connect; open-stream indicator (upstream
    shows stream state in the UI — verify exact chrome; document where
    approximated).
T5. Degraded rows removed: keymap stream action, palette stream rows —
    replaced with real dispatch. unix-target degrade text added.

## 9. CLI / run impact

R1. xh-mode `oxttp`: no impact (no corpus rows).
R2. `posting run` headless: gRPC executes to completion (send request
    message(s), read to end-of-stream or status); WS connects, sends
    draft if non-empty, reads until close or timeout. Exit codes,
    output formatting follow WI-0019's established run conventions;
    transcripts per W9/G8 body rules. Non-zero exit when status class
    is error, consistent with HTTP behavior in run mode.

## 10. Deviations (explicit, recorded in parity matrix)

D1. `.proto` source compilation unsupported — hard send-time error with
    protoc workaround (ADR-0055). Descriptor sets + reflection faithful.
D2. `unix:`/`unix:///` gRPC targets unsupported — no AF_UNIX in oxl
    std/net; error names the limitation. `[::1]`/`[::]`/IPv6 targets
    unsupported (IPv4-only stack). oxl upstream issue to be filed.
D3. H2 outbound cap ~60 KiB/call (no flow-control pump in std/http2) —
    large messages/streaming volume error out explicitly. oxl upstream
    issue to be filed.
D4. `user-agent` override IS supported (we lifted the std restriction)
    — actually *more* faithful than std-adoption would be; no deviation.
D5. grpc-binary `-bin` metadata: supported via base64 mirroring grpc-go.
    (Not a deviation — listed to pin behavior.)
D6. Compression, gRPC-Web/Connect, proxies-for-gRPC, per-request client
    certs, connection reuse: unsupported — matches corpus exclusions.
    (WS-through-proxy IS corpus-required and IS in scope per W2 —
    gRPC-through-proxy is corpus-excluded.)

## 11. Acceptance criteria

A1. Golden/unit: `ParseGRPCTarget` table-driven port passes upstream's
    test vectors (transcribed from grpc_test.go target cases).
A2. protojson round-trip: descriptor-driven marshal/unmarshal of a
    kitchen-sink test message (scalars, repeated, maps, oneof, nested,
    enums, well-known types) matches protoc-generated expectations
    (committed fixture generated by upstream protoc, per ADR-0021
    committed-fixtures rule).
A3. Reflection: against a committed-recorded fixture or local test
    server harness (verify feasibility — differential harness per
    ADR-0007), v1 and v1alpha fallback both resolve schemas.
A4. End-to-end gRPC unary + server-streaming + client-streaming + bidi
    against a locally spawned test server (python/grpcurl or captured
    H2 fixture — implementation chooses; fixtures committed).
A5. WS echo end-to-end: connect, send text+binary(base64), receive echo,
    close 1000; invalid UTF-8 → 1007 path; handshake headers/cookies
    observable at the test server; non-101 handshake → HTTP-flavored
    response.
A6. TUI headless tests: kind switching, stream open/send/end key flow,
    escape-cancel keeps arrived messages, Messages tab rows/caps.
A7. Run-mode: gRPC + WS collections execute headless; transcripts
    serialize; exit codes correct.
A8. grpcurl export golden tests per §7.7 flag matrix.
A9. Caps: 1 MiB ws message reject pre-decode; 4 MiB grpc inbound;
    10k/64 MiB log cap behavior; 60 KiB outbound explicit error.
A10. All existing tests still pass: `oxl test ./cli && oxl test ./tui
    && oxl test ./core/session` plus new package tests.
A11. Parity matrix §7.3/§7.4 rows updated; deviations D1–D3 carry oxl
    issue references once filed.

## 12. Test strategy

- Unit-first per package: wire codec fuzz-ish round trips, descriptor
  parse of committed FileDescriptorSet fixtures, protojson golden
  vectors, target-parse tables, frame codec edge cases (fragmentation,
  ping interleave, close codes).
- Integration: local echo/test servers. Feasibility check needed in
  planning: can oxttp tests spawn a python grpc/ws server, or do we use
  committed H2-recorded fixtures replayed through a socketpair-style
  harness (ADR-0021 golden harness precedent)? Prefer real-server
  integration where the harness exists, golden fixtures otherwise.
- Differential (ADR-0007): where observable behavior is text-shaped
  (grpcurl export, statusBody JSON), compare against upstream outputs
  captured from the pinned posting binary.
- Headless TUI tests drive the worker with scripted fake conns.

## 13. Dependency order (feeds plan)

1. `core/proto` wire+descriptor+protojson (no deps)
2. `core/grpc/h2conn` + target parse (deps: core/http dial export check)
3. reflection client (deps: 1+2)
4. grpc client send/describe + stream machine (deps: 3)
5. `core/websocket` handshake+frame+conn (independent of 1–4 —
   parallelizable)
6. worker/snapshot types in core/model + spawn integration (deps: 4,5)
7. TUI wiring (deps: 6)
8. run-mode execution + grpcurl export (deps: 4,5)
9. caps/degrade polish, parity matrix, oxl upstream issues
