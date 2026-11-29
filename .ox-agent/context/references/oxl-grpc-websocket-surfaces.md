# oxl 0.26.0 `std/net/grpc` + `std/net/websocket` surfaces (WI-0021 discovery)

Read-only inspection of `~/.oxl/versions/v0.26.0/oxl-toolchain/std/net/`
(grpc/grpc.oxl 829 lines, websocket/websocket.oxl 1015 lines,
http2/conn.oxl, net.oxl). Filed 2026-11-28.

## std/net/grpc — what it gives

- `dial(target, timeout_ms)` / `dial_config(target, timeout_ms, tls.Config)`
  → `Client{endpoint, timeout_ms, tls_config}`.
- `client.begin(path, []Metadata) -> own Call` — one streaming RPC; the
  same primitives cover unary/client-stream/server-stream/bidi.
  `client.unary(path, metadata, request) -> UnaryResult` is a convenience
  wrapper.
- `call.send_message([]byte)`, `call.close_send()`,
  `call.receive_message() -> [[]byte, err]` (EOF after OK trailers),
  `call.cancel()`, `call.close()`, `call.get_status()`,
  `call.headers()`, `call.trailers()`.
- Target parsing matches Posting's scheme table in spirit: grpc/http
  plaintext, grpcs/https TLS, scheme-less loopback (localhost, 127.x)
  plaintext, other bare targets TLS. Default ports 443/80.
- Each call dials its **own dedicated H2 transport** — matches Posting's
  per-send new-connection semantics exactly.
- Full status-code constants 0–16; grpc-timeout header emitted from the
  client timeout; `DEADLINE_EXCEEDED`/`CANCELLED` keep arrived messages
  (receive_message returns EOF after OK trailers, status error otherwise).

## std/net/grpc — hard gaps vs corpus §7.3

1. **No protobuf anything.** Header comment: "Applications own protobuf
   descriptors, generated types, and protobuf/protojson serialization.
   Reflection and compression are not provided." Payloads are opaque
   serialized messages. Posting needs: protojson encode/decode against
   descriptors, server reflection (v1+v1alpha), `.proto` source compile
   (protocompile upstream!), `.protoset/.binpb/.pb` descriptor-set parse,
   `google.rpc` status details decode. All of this must live in oxttp
   (or a new upstream dep — none exists).
2. **`:authority` is hardcoded** to `host:port` in `begin()` — Posting's
   `authority` field (sets `:authority` + TLS SNI) cannot be served
   through `std/net/grpc`. `tls.Config.server_name` covers the SNI half
   only.
3. **No unix-socket targets.** `std/net` has no AF_UNIX at all
   (`rt_sock_open(2,1,0)` = AF_INET only). `unix:///path` is impossible
   in v0.26.0 — upstream-blocked, not a matter of effort.
4. **IPv4 only** — `[::1]`, `[::]` loopback plaintext rules and IPv6
   targets unsupported (`parse_target` rejects isip6).
5. **Outbound cap 60,000 bytes per call** (`MAX_OUTBOUND_BYTES`) — the
   H2 surface has no flow-control pump, so large messages/streaming
   volume are capped far below Posting's effective behavior (grpc-go
   has no such cap). `MAX_MESSAGE_SIZE` = 4 MiB inbound per message.
6. Metadata validation: lowercase ASCII names only, ≤64 fields, ≤8 KiB
   total, `grpc-*`/`content-type`/`te`/`user-agent` reserved — Posting
   passes headers verbatim into gRPC metadata; grpc-go is case-folding
   and handles `-bin` binary metadata (base64). std has no `-bin`
   special-casing.
7. `user-agent` cannot be overridden through metadata (reserved); std
   hardcodes `oxl-grpc/1`.
8. `MAX_CONCURRENT_CALLS` = 16 process-wide.
9. No compression — matches corpus ("compression not supported"), no
   deviation.

## std/net/http2 — the lower-level escape hatch

- `new_conn(rw)` / `new_conn_timeout(rw, timeout_fd, timeout_ms)` build
  a client conn over any `io.ReadWriter` — this is how `core/http` already
  rides h2 over the owned dial path (ADR-0030). `dial_h2c`,
  `dial_tls_config`, `dial_tls_over` also exist.
- grpc.oxl itself is only a thin framing/metadata adapter over
  `std/net/http2` — mirroring it inside `core/grpc` over the owned
  transport (rather than adopting `std/net/grpc`) is cheap and fixes
  gaps 2/4/6/7; gaps 1/3/5 remain regardless (5 is transport-level).

## std/net/websocket — what it gives

- `dial(url, Options) -> Conn`; RFC 6455 client-only, TCP/TLS, masked
  writes, fragmentation reassembly, auto-pong, close handshake
  (`close(code, reason)` waits for peer, `abort()` immediate).
- `Options{timeout_ms, max_frame_size, max_message_size, subprotocols,
  tls_cfg}` — subprotocols map to `Sec-WebSocket-Protocol`; TLS verify
  always on, `tls_cfg` customizable. Defaults: 10 s timeout (max 300 s),
  1 MiB max frame, 4 MiB max message, 16 KiB max handshake.
- `write_text/write_binary/write_message`, `read_message() -> Message
  {kind: TEXT=1|BINARY=2|CLOSE=0, data}`, `set_deadline(ms)`.

## std/net/websocket — hard gaps vs corpus §7.4

1. **No custom handshake headers.** `dial` takes no header parameter —
   Posting's handshake honors arbitrary user headers, Basic/Bearer/OAuth
   `Authorization`, cookies from the jar, and its User-Agent. None of
   that is representable. (Query/path come from the URL and are fine.)
2. **No proxy support** — no `Proxy` dialer option at all; corpus §7.4
   says the handshake honours proxy config.
3. No redirect/digest/compression/auto-reconnect — matches corpus
   ("not supported"), no deviation.
4. `Conn` is a value-owned struct built inside `dial`; the handshake
   validator is package-private, so there is no supported way to run a
   custom handshake and then adopt the conn. Mirroring the package
   inside `core/websocket` over the owned transport (same pattern as
   ADR-0003/ADR-0030) is the only path to gaps 1–2.
5. Frame/message caps (1 MiB / 4 MiB) are close to Posting's own
   `maxWebSocketMessageBytes` = 1 MiB and log caps (10k msgs / 64 MiB) —
   compatible.

## Consequence for WI-0021

Both protocols need an **owned adapter mirroring the std implementation**
over the existing `core/http` owned-transport dial path (TCP + TLS wrap),
exactly the established ADR-0003/0030 pattern. The genuinely
upstream-blocked items are: unix-socket gRPC targets (no AF_UNIX in
std/net — file an oxl issue), IPv6 targets, and H2 flow control (60 KB
outbound cap per call until std/http2 grows a pump). Protobuf/protojson/
reflection/descriptor-sets are a large in-repo build with no upstream
dependency available; `.proto` *source compilation* (protocompile) is
the largest single risk and a deviation candidate.
