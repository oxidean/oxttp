# ADR-0056 — gRPC and WebSocket mirror std over the owned transport

- Status: accepted
- Date: 2026-11-28
- Work item: WI-0021 (M4e gRPC and WebSocket protocol support)

## Context

oxl 0.26.0 ships `std/net/grpc` and `std/net/websocket`, and the parity
matrix routed §7.3/§7.4 to M4 on that basis. Inspection
(`context/references/oxl-grpc-websocket-surfaces.md`) shows neither
package can serve the corpus directly:

- `grpc.begin` hardcodes `:authority` to host:port — Posting's
  `authority` field (corpus §7.3) is unservable; `user-agent` is
  reserved metadata and forced to `oxl-grpc/1`; targets are IPv4-only.
- `websocket.dial` accepts no handshake headers and no proxy — corpus
  §7.4 requires user headers, Basic/Bearer/OAuth, cookies, and proxy in
  the handshake. The handshake validator is package-private, so a custom
  handshake cannot adopt a std `Conn`.

Both std packages are thin, readable adapters (~830/~1015 lines) over
primitives we already use the same way (`std/net/http2`
`new_conn_timeout` over the owned dial — ADR-0030; TCP/TLS wrap —
ADR-0003/0026).

## Decision

1. Mirror, don't adopt: `core/grpc` ports std's framing/validation onto
   `std/net/http2` conns built over `core/http`'s owned dial path;
   `core/websocket` ports std's handshake+frame codec with the handshake
   headers under caller control (auth, cookies, user-agent, arbitrary
   rows) and proxy support per ADR-0044/0046/0047 semantics.
2. The mirror keeps std's caps unless the corpus contradicts them:
   4 MiB inbound grpc messages, 64-field/8 KiB metadata, 1 MiB ws
   frames / 4 MiB ws messages (Posting's own cap is 1 MiB/message —
   the tighter one wins at the oxttp layer).
3. The mirror lifts std's hardcoded `:authority`/`user-agent` limits:
   `:authority` comes from the request's `authority` field when set,
   user-agent metadata passes through, `-bin` metadata is base64-encoded
   per grpc-go convention.
4. Remaining upstream-blocked deviations (recorded in spec + parity
   matrix, never silent): `unix:///path` gRPC targets (no AF_UNIX in
   std/net), IPv6 targets, and the ~60 KiB-per-call H2 outbound cap
   (no flow-control pump in std/net/http2). oxttp files oxl upstream
   issues for AF_UNIX and flow control as part of this WI's ship
   criteria; the H2 cap is inherited, not chosen — the pump is
   transport-level.
5. `grpc-timeout` is sent only while a call is within its connect/
   unary budget; interactive streams drop the timeout once connected
   (corpus: "no timeout once connected").

## Consequences

- Parity matrix §7.3/§7.4 rows can reach `done` except unix/IPv6/large-
  message rows, which stay `oxl-blocked` with the issue numbers.
- std upstream improvements (flow-control pump, AF_UNIX) delete mirror
  limitations without API changes — the mirror surface is ours.
- `core/http` dial helpers may need export widening; that diff is part
  of implementation, not a new pattern.
