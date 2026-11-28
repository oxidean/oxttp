# ADR-0058 — streaming kinds run worker-per-connection on spawn+channels

- Status: accepted
- Date: 2026-11-28
- Work item: WI-0021 (M4e gRPC and WebSocket protocol support)

## Context

ADR-0032 deferred the real async design: "streaming kinds (SSE/WS, M4)
will force the real async design then." Upstream Posting runs a reader
goroutine per connection, a bounded send queue (ws: 32), `OnUpdate`
snapshots on a ticker, escape-cancels via context, and drops unsent
queued messages on close (corpus §7.3/§7.4). oxl ships `spawn` +
channels + shared-memory atomics (`std/sync`, examples/features.oxl).

## Decision

1. One spawned worker owns each open connection end-to-end — dial,
   handshake/frames, reads, writes, close handshake. No other thread
   touches the socket fd. `Conn` values move into the worker once and
   never alias.
2. The UI/CLI side holds a handle: a bounded send queue channel (ws 32,
   mirroring upstream), a close signal, and a snapshot channel the
   worker publishes immutable response snapshots into. The render loop
   drains snapshots non-blockingly on tick — the UI never blocks on the
   worker and the worker never blocks on the UI beyond queue bounds.
3. `escape` posts the close signal: ws sends a normal-close frame and
   bounds the close handshake (upstream: 250 ms read deadline); gRPC
   cancels the call (RST_STREAM) — `CANCELLED`/`DEADLINE_EXCEEDED` keep
   arrived messages (corpus). Unsent queued messages are dropped.
4. Timeout discipline per corpus: the request timeout bounds connect +
   each ws write only; once connected there is no read timeout. gRPC
   streams drop the deadline once connected.
5. The same worker+snapshot shape serves SSE in WI-0020 — whichever
   item lands second adopts the other's event/snapshot types rather
   than growing a parallel one. Event types live in `core/model`
   alongside `Response` so CLI run-mode and TUI share them.

## Consequences

- The ADR-0032 in-flight-cancel deviation for plain HTTP is unchanged
  (h1 stays synchronous); streaming kinds get the full interactive
  semantics the corpus pins.
- Headless `posting run` uses the same worker but drains to completion —
  no interactivity, transcripts serialize per corpus (ws events JSON
  with base64 bodies).
- Thread-safety audit burden lands on implementation review: fd
  ownership, immutable snapshots, queue bounds.
