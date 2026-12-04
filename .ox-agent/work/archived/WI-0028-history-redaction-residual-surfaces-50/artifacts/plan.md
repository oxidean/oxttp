# WI-0028 plan — history redaction residual surfaces (#50)

Spec: `artifacts/spec.md`. Surfaces: `context/references/redaction-surfaces.md`.
Single-package change (`core/collection`) — one implementation stage,
no cross-package seams. Branch `fix/redaction-residuals-50` off main
**after PR #47 merges** (machinery lives there).

## Stages

### P1 — heuristic + userinfo rules (spec §2.2, §2.3, §2.6)

`core/collection/collection.oxl`:

1. `secret_var_name` (~L1244): add segment-matched term list
   `code, otp, pin, csrf, auth, creds, signature, sig` reusing the
   existing boundary machinery (punctuation / alpha↔digit / camelHump).
   Factor the segment scan so both `pass`/`key` and the new terms share
   one pass if clean; otherwise a second list checked in the same loop.
2. `strip_url_userinfo` keep-rule: userinfo survives only when every
   `:`-separated segment is pure `$`-refs (chars in `{$,A-Za-z0-9_}`
   template syntax — reuse `has_var_ref`-adjacent check; a segment with
   any other byte disqualifies). Literal presence → mask whole userinfo.
3. Secret-named pair keep-rule in `redact_url_sv` (~L2180): the
   `has_var_ref(value)` keep narrows to "value is solely `$`-refs +
   whitespace" — helper `all_var_refs(s)`; `token=$TOK` keeps,
   `api_key=$K:suffix` / `token=abc$TOK` mask.
4. `subst_iter` cap 8 → 32; comment notes fixpoint exit bounds cycles.
5. Doc-comment on `secret_var_name` recording accepted over-match
   (spec §2.5).

Tests (`collection_test.oxl` or the redaction test file used by #47):
segment-term positives (`?code=`, `X-CSRF-Token` header name, `otp`,
`signature`, `auth` segment) and negatives (`author`, `opcode`,
`decode`, `oauth` token param names stay literal), mixed userinfo both
directions, `api_key=$K:suffix` masked vs `token=$TOK` kept, 10-deep
subst chain resolves.

### P2 — fragment redaction (spec §2.1)

`redact_url_sv` tail: after the query walk, if remainder contains `#`,
split at first `#`; fragment body → `pairtext_ok` ? pair-walk (recurse
into the same pair logic via a `?`-prefixed shim like `redact_value_sv`
does) : `redact_value_sv`. Preserve `#` and any nested `#`.

Tests: `#access_token=x&state=1` masks token keeps state; `#frag` prose
fragment handled; fragment on nested-URL values.

### P3 — structured JSON walk (spec §2.4)

New `redact_json_value(s, svars) -> str`: `json.parse` (core json pkg —
verify exact API name at implementation; protojson.oxl uses it) →
recursive walk masking object members whose key `secret_var_name`s
(after `scope_resolve`); `"$"`-only string values kept; re-emit.
Parse failure → input unchanged.

Wire into `encode_mode` redact branch:
- `graphql.variables` (~L2584): JSON-walk the raw string before
  `yput_str`.
- `grpc.message` (~L2595+): same.
- `body.content` (~L2499): after `redact_value_sv`, if ORIGINAL content
  parses as JSON object/array → JSON-walk result.

Tests: flat + nested secret keys, arrays of objects, `$`-template
values kept, non-JSON content unchanged, invalid JSON passthrough,
graphql.variables + grpc.message end-to-end through `marshal_redacted`.

### P4 — gate + parity

`oxl test ./core/collection` then full repo gate. Update
`docs/corpus`-adjacent docs only if a documented behavior changes —
redaction is oxttp-internal, no corpus pin; note residual limits in
the `secret_var_name` doc-comment (already P1.5).

## Risks

- **JSON re-emit formatting**: compact re-serialization may reorder
  keys / drop whitespace vs original — acceptable for history (not
  wire), but test asserts masked-key presence not byte equality.
- **`auth` segment term**: hits `?auth=` (good) but also `X-Auth`
  header names (good) — `author`/`oauth` unaffected (segment rules).
- **Fragment pair-walk reuse**: fragment isn't preceded by `?` — reuse
  the `"?"+s` shim pattern from `redact_value_sv` kind-2.
- **PR #47 dependency**: if #47 stalls, this WI waits — do not
  reimplement its machinery on main.
