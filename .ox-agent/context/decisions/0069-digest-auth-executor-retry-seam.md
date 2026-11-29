# ADR-0069 — Digest auth retries at the executor seam, not in plan or transport

- Status: accepted
- Date: 2026-11-29
- Work item: WI-0023 (v0.1 residual parity)

## Context

Posting `auth.type: digest` decodes (corpus §5.2) but `plan_req`
rejects it — the posting surfaces had no path for the RFC-2617
challenge dance: send → 401 + `WWW-Authenticate: Digest` →
`Authorization: Digest …` → resend. The xh CLI already owns that
machinery at executor level (`cli/exec.oxl`: digest_challenge,
digest_authorization, ReqPlan.digest_*), retrying above the
transport rather than inside it.

Three candidate homes for the retry in the plan path:

- Inside `plan_req` — rejected: planning is pure (no socket); the
  OAuth split already established that credential negotiation happens
  at send time (`oauth_preflight`), not at plan time.
- Inside the `http.Transport` port (H1 internal) — rejected: it
  conflates transport mechanics with auth policy, diverges from the
  CLI's executor-level retry, and would force the same semantic into
  every future transport.
- At the executor seam wrapping `t.send(req)` — both posting send
  paths (`tui/coll.oxl exec_send_t`, `tui/cli.oxl run_send`) already
  converge on the injected `Transport` seam; a shared helper retries
  there once.

## Decision

Digest math lives in `core/http/digest.oxl` (transport-adjacent,
header-aware: challenge parse + response build + cnonce). `SendPlan`
gains a `digest` block populated by `plan_req` from `auth.digest`
after the same active-field substitution the oauth block gets. A
`send_authed(transport, req, digest)` helper sends the bare request,
detects a 401 Digest challenge, builds the Authorization header, and
resends exactly once; non-digest or non-401 responses pass through
unchanged. Both posting executors call it in place of `t.send`.

`cli/exec.oxl`'s own digest path stays as-is this work item — the CLI
is corpus-green; folding it onto the shared helper is optional
dedupe follow-up, not required for parity.

## Consequences

- TUI interactive send and headless `run` both gain digest with one
  implementation; the fake-Transport test seam exercises the retry
  without sockets.
- A second 401 after resend surfaces as the response (upstream lets
  the user see it) — no silent loop.
- Digest creds never enter history/session writes beyond what the
  auth block already carries.
