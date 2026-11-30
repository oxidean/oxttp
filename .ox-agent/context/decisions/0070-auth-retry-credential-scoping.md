# ADR-0070 — Credential scoping on auth retries: same-origin only, cookies preserved

- Status: accepted
- Date: 2026-11-29
- Work item: WI-0023 (v0.1 residual parity)

## Context

Corpus §7.1 pins two security behaviors for digest (and by extension
any credential-bearing retry):

- "Digest: answer challenge; never forward creds cross-origin/
  downgrade" — the retried request only carries Authorization when
  the retry target is the same origin and not an https→http
  downgrade.
- "explicit Cookie headers preserved across digest retry" —
  user-set Cookie headers ride the retried send verbatim (they are
  not treated as session state to be recomputed).

Redirects already pin their own scoping in the transport; this ADR
covers the auth-retry hop specifically, where the temptation is to
recompute the whole request (dropping explicit Cookie headers) or to
replay Authorization blindly (leaking creds if the challenge
redirects elsewhere — it shouldn't, but the check is cheap and
upstream requires it).

## Decision

`send_authed` (ADR-0069) applies these rules to the retry hop:

1. The retry targets the **same URL** as the original send — digest
   never follows a Location; a challenge response containing a
   redirect is surfaced as the final response.
2. Authorization is only attached when the retry origin
   (scheme://host:port) equals the original request's. An
   https→http scheme downgrade never carries credentials.
3. `Cookie` headers present on the outgoing request are copied onto
   the retry verbatim; jar-attached cookies are recomputed normally.
4. Exactly one resend. A second 401/challenge surfaces to the user —
   no silent loop.

These rules generalize to any future credential-bearing retry in the
plan path (e.g. NTLM if ever landed).

## Consequences

- The retry is strict-transport safe: credentials cannot leak to a
  different origin or a plaintext downgrade through this path.
- Explicit Cookie headers behave per corpus — they are user intent,
  not recomputable state.
- The helper's signature carries the original URL so the origin
  check needs no response-derived state.
