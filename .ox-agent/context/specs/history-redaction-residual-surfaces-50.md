# WI-0028 spec — history redaction residual surfaces (#50)

Builds on `fix/redacted-history-secrets` (PR #47). Surface map:
`context/references/redaction-surfaces.md`. All changes are inside
`core/collection/collection.oxl` redaction path + tests; history-only —
`encode`/`save_file` keep secrets intact.

## 1. Scope

**In scope** — six residual surfaces from issue #50, disposition per §3:

- S1 URL fragments (`#access_token=…`, `#code=…`)
- S2 secret-name heuristic gaps (`code`, `sig`/`signature`, `otp`,
  `pin`, `csrf`, `auth`, `creds`)
- S3 mixed literal+template userinfo / pair values (`$U:s3cret@`,
  `api_key=$K:suffix`)
- S4 structured bodies (`graphql.variables`, `grpc.message`,
  JSON-shaped `body.content`)
- S5 substring over-match noise — **documented, no code change**
- S6 `subst_iter` 8-pass cap — **bounded raise + cycle note**

**Out of scope**

- Free-form prose bodies (documented verbatim limit, stands).
- Send-time substitution semantics — redaction must mirror them, not
  change them.
- `secret_cred_vars` dependency walk shape (already transitive).
- Any change to non-redacted encode/marshal paths.

## 2. Contracts

### 2.1 Fragments (S1)

`redact_url_sv` currently returns `out + substr(u, end, len(u))` — the
fragment tail is copied verbatim. New behavior: when the URL has a `#`
fragment, split at the first `#`; run the existing query-pair walk
treatment on the fragment when it parses as pair text (`pairtext_ok`),
else apply `redact_value_sv` to the whole fragment. `#` itself and any
`#`-containing suffix structure are preserved. Applies uniformly to
`url:`, nested-URL values, `HistEnt.url`, OAuth endpoint URLs — all
flow through `redact_url_sv` already.

### 2.2 Name heuristic (S2)

Extend `secret_var_name` with a **segment-matched** term list (same
boundary rules as `pass`/`key`: punctuation-delimited, alpha↔digit
flips, camelCase humps): `code`, `otp`, `pin`, `csrf`, `auth`, `creds`,
`signature`, `sig`. Segment-match — never substring — because `auth`
substring would hit `author`/`oauth2`-adjacent names and `code` would
hit `decode`/`opcode`. `password`-family and existing substring terms
are unchanged. Percent-decoding path (`secret_var_name_dec`) inherits
automatically.

### 2.3 Mixed literal+template (S3)

Two rules, both "literal presence loses the keep":

- **Userinfo**: `strip_url_userinfo` keeps userinfo only when every
  `:`-separated segment is a pure `$`-template (one or more `$`-refs,
  nothing else). Any literal character in any segment → whole userinfo
  masked as today for literal userinfo.
- **Secret-named pair values**: the `has_var_ref` keep rule narrows —
  a secret-named pair keeps its value only when the value consists
  solely of `$`-refs (and whitespace). `token=$TOK` stays;
  `api_key=$K:suffix`, `token=abc$TOK` mask to `***`.

### 2.4 Structured bodies (S4)

New `redact_json_value(v)` helper: parse a string as JSON; on success
walk objects/arrays recursively — any object member whose key
classifies via `secret_var_name` (after scope_resolve on the key, same
as headers) has its value replaced with `"***"`; nested structures
recurse; scalars/arrays of scalars pass through. Re-emit compact JSON.
On parse failure return input unchanged.

Apply at three sites in `encode_mode` redact branch (implemented order:
**JSON first**, via `redact_json_value` — well-formed JSON can satisfy
the `urlish` classifier, so text-first ordering would let the free-value
path treat JSON syntax as pair text and mangle it):
- `graphql.variables` — JSON-walk before emit.
- `grpc.message` — JSON-walk before emit (protojson text form also
  benefits; non-JSON messages pass through unchanged).
- `body.content` — JSON-walk when the content parses as a JSON object
  or array; on parse failure `redact_json_value` falls through to the
  free-value classifier unchanged.
- `websocket.message` — same JSON-first walk (shipped in #47).

`$`-template strings inside JSON string values: a value that is purely
`$`-refs is kept (same rule as §2.3); literal secrets mask.

### 2.5 Over-match (S5)

No code change. Document in the redaction doc-comment that substring
terms intentionally over-match (`tokenizer`, `sessionize`-class names
mask — safe direction). Acceptance: doc-comment updated.

### 2.6 Substitution depth (S6) — superseded

`subst_iter` no longer exists. Shipped design: `subst_once` applies
exactly one `env.substitute` pass over `scope_prepared` (ordered
expansion matching `scoped_env` capture) — send-time semantics are
single-pass, so the wire-mirroring fix is to keep parity, not raise a
cap. Deep chains resolve one level per site exactly as the wire does;
an ordered backward alias resolves through the prepared layer.

## 3. Acceptance criteria

- A1: `url: "https://h/cb#access_token=xyz&state=1"` in history →
  `access_token` masked, `state` kept, fragment `#` preserved.
- A2: `?code=abc` literal → masked; `?author=j` and `?opcode=1`
  literal → kept (segment-match, no substring bleed); `?zip_code=1`
  → masked (accepted over-match).
- A3: `https://$U:s3cret@h/` → userinfo masked; `https://$U:$P@h/` →
  kept; `?api_key=$K:suffix` → masked; `?token=$TOK` → kept.
- A4: `graphql.variables: {"password": "***","q":"x"}` → password masked;
  nested `{"input":{"client_secret":"s"}}` masked; `grpc.message`
  JSON same; non-JSON `body.content` unchanged behavior.
- A5: single-pass substitution parity — a forward ref resolves one
  level (the wire's semantics); an ordered backward alias resolves
  through `scope_prepared`. Escaped `$$` literals stay literal.
- A6: All existing redaction tests still pass; `encode`/`save_file`
  output byte-identical for the same inputs (secrets intact).
- A7: New tests cover each A-item in `core/collection/*_test.oxl`.

## 4. Test plan

Extend `core/collection` redaction tests: fragment pairs, segment-term
positives/negatives, mixed-template userinfo/pairs, JSON-walk on all
four surfaces + nested + non-JSON fallback, single-pass substitution
parity (forward ref one level, ordered backward alias, `$$` literals).
Run `oxl test ./core/collection` plus repo gate.
