# WI-0023 plan — v0.1 residual parity and polish

Spec: `artifacts/spec.md`. Decisions: ADR-0069 (executor retry seam),
ADR-0070 (credential scoping on retry). Corpus pins inline per stage.

## Implementation strategy

Digest is the load-bearing item: core helper first, then the plan
field, then the executor swap with fake-Transport tests driving the
401→challenge→resend cycle. The TUI surfaces (search, curl export,
sidebar styling, ct selector) are independent and land after digest.
Nits + matrix close the WI. Every stage ends green; no stage widens
scope to unblock itself.

## Dependency graph

```text
S1 digest core helper ─> S2 plan_req field + send_authed ─> S3 executor swap + tests
S4 response search (independent of S1–S3)
S5 export-curl emitter + palette (independent)
S6 sidebar styling + ct selector (independent, same render files)
S3 ─> S7 nits (touches same tui files — serialize after)
all ─> S8 matrix update + verification
```

## Stages

### S1 — `core/http/digest.oxl` challenge/response math

Files: `core/http/digest.oxl`, `core/http/digest_test.oxl`.

- Port the digest semantics from `cli/exec.oxl:891-960`:
  `digest_challenge(headers) -> str`, `digest_authorization(user,
  pass, cnonce, challenge, method, uri) -> [str, err]`.
- MD5 only; `qop=auth` only; realm/nonce required; opaque passed
  through verbatim; `algorithm`/`qop` mismatches → "unsupported in
  this build" errors identical to the CLI's.
- No socket, no model.Req dependency — pure header/string math.

Gate: `oxl test ./core/http` — challenge-parse + response-build
table green vs cli/exec.oxl expected vectors.

### S2 — `SendPlan.digest` + `send_authed`

Files: `core/collection/collection.oxl`, `core/collection/send.oxl`
(or in-package helper), tests.

- `SendPlan` gains `digest: own PBasic`; `plan_req` populates it
  under `auth.type == "digest"` (post-substitution) and drops the
  "unsupported in this build" rejection at ~2338.
- `send_authed(t: http.Transport, req: own model.Req, d: ref PBasic)
  -> [model.Resp, err]`: `t.send` → on 401 + Digest challenge →
  build Authorization via `core/http/digest.oxl` → clone req, set
  header, resend once. ADR-0070 rules: same-origin check on the
  retry URL, no https→http cred carry, explicit `Cookie` headers
  copied verbatim onto the retry, exactly one resend.
- Digest creds do not enter `req.headers` on the first send (bare
  send first — the challenge is what asks for creds).

Gate: `oxl test ./core/collection` — plan produces digest block;
send_authed unit test with scripted fake Transport covers
challenge→resend, non-digest passthrough, non-401 passthrough,
cross-origin/no-credential retry, Cookie preservation.

### S3 — executor swap (TUI + run)

Files: `tui/coll.oxl` (`exec_send_t`), `tui/cli.oxl` (`run_send`),
tests.

- `exec_send_t`: `sp.digest != nil` → `collection.send_authed`
  instead of `t.send` (http kinds only; stream kinds untouched).
- `run_send`: same swap for the http branch.
- Fake-Transport tests: interactive send with digest on a scripted
  401→200 sequence installs the 200 response; run-mode digest
  request passes; second-401 surfaces as the response.

Gate: `oxl test ./tui` green incl. new digest tests.

### S4 — response body search (§4.14)

Files: `tui/types.oxl` (modal kind), `tui/app.oxl` (binds, state,
match iteration), `tui/render.oxl` (input row), tests.

- New modal `MSearch` on `new_line_edit`; `ctrl+f`/`/` open it when
  response body view focused; Enter commits `a.resp_query`;
  `n`/`N` jump match→match with wrap; `escape` clears query +
  closes.
- Match scan over the installed response text (plain-text body only;
  binary/stream events out of scope).

Gate: headless tui test — open, commit, n/N wrap, escape clear.

### S5 — palette "Export as curl" (§7.7)

Files: `tui/cli.oxl` or `tui/curl.oxl` (emitter), `tui/app.oxl`
(palette row + modal), `tui/render.oxl`, `tui/cfg.oxl`
(`curl_export_extra_args` already decoded — verify), tests.

- `curl_export_text(draft, resolved: bool) -> str`: `curl` +
  extra_args + `-X M` + quoted URL + `-H` lines + body flag
  (`--data-binary @abs` for file bodies; `-F` framing for empty
  multipart — mirror corpus §7.7 shapes).
- Palette `export-curl` visible on http kind; modal shows text
  (clipboard half stays degraded — toast notes it).
- Values/Variables toggle: implement if the modal supports a cheap
  second state; else literal-`$VAR` only + comment degrade.

Gate: emit-text golden tests incl. extra_args insertion + file-body
flag shape; palette row test.

### S6 — sidebar styling (§4.9) + content-type selector (§4.7)

Files: `tui/render.oxl`, `tui/app.oxl`, `tui/types.oxl`, tests.

- Tree render: focused-open request **bold**, other opens dotted,
  preview italic — from existing open/preview tab state.
- Content-type picker: menu (method-menu precedent) with
  JSON/Text/XML/HTML on raw-body editor; sets `a.body_ct` + the
  outgoing Content-Type header.

Gate: render test asserts style marks; ct pick test asserts state +
header.

### S7 — review nits

Files: `tui/stream.oxl`, `tui/cli.oxl`, tests unchanged.

- `install_stream_resp` ws path → `resp.status` (drop the sget
  re-read).
- `run_ws` post-cancel wait error text names the bounded wait
  distinctly from worker-death.
- Comment noting response-metadata received-order choice if the
  corpus doesn't pin sort (check §4.14/§7.1 — no sort requirement).

Gate: `oxl test ./tui` green.

### S8 — matrix update + closeout prep

Files: `.ox-agent/context/specs/parity-matrix.md`.

- Verified-done rows → `done`; remote split degraded (ADR-0066);
  §4 partial with enumerated residuals; §5.2/§7.1 digest note;
  refresh date.

Gate: `ox-agent context index` rerun; full repo gate green.

## Test strategy

- Fake-Transport seam for all digest retries (no sockets) — mirrors
  exec_send_t's existing test injection.
- Headless TUI tests for search/sidebar/ct-selector/palette.
- Emit-text goldens for curl export.
- Repo gate per stage: `oxl test` on touched packages only (memory);
  full sweep at S8.
