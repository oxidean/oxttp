# WI-0023 spec — v0.1 residual parity and polish

## Intent

Close the implementable residual gaps the post-#29 audit found
(`artifacts/discovery.md`), keeping the corpus-faithful bar:
implemented to upstream behavior or explicit tracked degradation
(IN-0006 = A). Platform-blocked items are filed as issues, not built.

Decisions: `artifacts/brainstorm.md`, ADR-0069.

## S1 — Digest auth in posting send paths (corpus §5.2, §7.1)

`auth.type: digest` with `digest{username,password}` currently fails
in `plan_req`. Implement:

- `core/http/digest.oxl`: `WWW-Authenticate: Digest` challenge parse
  (realm, nonce, qop, algorithm, opaque) + RFC-2617 response build —
  MD5 only, `qop=auth` only; other algorithm/qop values produce the
  same "unsupported in this build" rejection the CLI emits
  (cli/exec.oxl:907-929 is the reference semantics).
- `SendPlan.digest` carries `{username,password}` after the
  active-field substitution oauth already gets; `plan_req` no longer
  rejects digest.
- `send_authed(t, req, digest)` wrapper: send bare → on 401 with a
  Digest challenge → set `Authorization` and resend **once**. Both
  `exec_send_t` (TUI) and `run_send` (run-mode) call it.
- Corpus pins (§7.1): never forward creds cross-origin or on an
  https→http downgrade retry; explicit `Cookie` headers from the
  request are preserved verbatim on the retried send; a second
  challenge response surfaces as the final response (no loop).
- Digest retry with a file body: if the plan's body streams from
  disk, re-stat identity (size+mtime) or abort — corpus §7.1. If our
  plan already materializes the body eagerly, document that the
  check is trivially satisfied.
  **Tracked degradation:** the retried send re-reads the file
  without the identity check — oxl 0.26.0 exposes no `os.stat`
  (size/mtime) to verify with. Filed upstream; restore the check
  when the API exists.

## S2 — Response body search (corpus §4.14)

`ctrl+f` and `/` open a search input over the response body text
view; Enter commits; `n`/`N` jump between matches (wrap-around);
`escape` clears. Match positions computed over the rendered response
text the view already holds. No input exists today (n/N are dead
keys without a query — corpus calls for the field).

## S3 — Palette "Export as curl" (corpus §7.7)

Palette action `export-curl` on HTTP-kind drafts produces the posting
export text and shows it in the export dialog (the MGrpcurl modal
pattern — `curl_export` mirrors `grpcurl_export`).

- Emit shape per §7.7: `curl` + `curl_export_extra_args` (config,
  inserted right after `curl`) + `-X <method>` + `-H` per header +
  body flag. Uploads/file bodies → `--data-binary @abs` (absolute
  path); empty multipart → explicit `-F` framing.
- Values/Variables toggle: the dialog offers resolved-values vs
  `$VAR`-literal export (corpus §7.7) — implement if the dialog
  machinery supports a cheap toggle; otherwise literal-`$VAR`
  export only with a documented degrade.
- Clipboard half stays degraded (no oxl clipboard API — issue filed);
  the dialog text is the deliverable.
- grpc/ws kinds keep their existing export paths (grpcurl); YAML
  export stays degraded.

## S4 — Sidebar open/preview styling (corpus §4.9)

Collection tree render marks: the focused open request in **bold**,
other open requests dotted, the preview tab italic. Driven by the
existing open/preview tab tracking — no new state.

## S5 — Body content-type selector (corpus §4.7)

Raw-body editor gains the JSON/Text/XML/HTML selector via the
existing small-menu machinery (method-menu precedent); the pick sets
`a.body_ct` and updates the outgoing `Content-Type` header on send.

## S6 — Carried review nits

- `install_stream_resp` (ws path): use `resp.status` instead of
  re-reading `sget(a.stream.code)` — removes the shared-cell
  ordering dependency (tui/stream.oxl ~456).
- `run_ws` post-cancel wait: error text names the bounded wait
  ("cancel grace elapsed" vs "worker exited without a response") so
  a wedged worker is distinguishable (tui/cli.oxl ~1768).
- Response-metadata ordering: keep received order — document the
  choice where the headers render if the corpus doesn't pin sort.

## S7 — Parity matrix truth update + issue filings

`.ox-agent/context/specs/parity-matrix.md`: mark verified-done rows
(§1 flags/locate/version, §1 import/run, §2 config 40, §6
environments/captures, §8.1/8.2/8.4); split remote as degraded
(ADR-0066); §4 keeps `partial` with the enumerated residuals; update
digest §5.2/§7.1 note; refresh date.

Issues filed on oxidean/oxttp (and oxidean/oxl where upstream):
clipboard API (upstream), `use_host_environment`/`environ()`
(upstream), remote UDS (cites oxl#236), image preview + JSON tree +
multipart editors + autocompletion (deferral candidates), ctrl+z
suspend, PR25/PR27 logged findings, PollRW sentinel +
CONTINUATION-split (upstream candidates), run-mode grpc/ws transport
seam, ws CONNECT-proxy tunnel fixture.

## Acceptance criteria

A1. `auth.type:digest` sends succeed against a 401-Digest fixture in
    both TUI (fake Transport) and run-mode paths; challenge variants
    (realm/nonce/qop/algo) covered; unsupported algo/qop rejects
    verbatim.
A2. Cross-origin/downgrade retry carries no Authorization; explicit
    Cookie headers present on the retried wire.
A3. `ctrl+f`/`/` opens search, n/N navigate matches incl. wrap,
    escape clears — headless TUI test.
A4. `export-curl` palette action emits corpus §7.7 text incl.
    `curl_export_extra_args`; file body → `--data-binary @abs`.
A5. Sidebar renders bold/dotted/italic marks per open/preview state —
    render test.
A6. Content-type pick sets `a.body_ct` + outgoing header.
A7. Three nits landed; matrix updated; issues filed.
A8. `oxl test` green on all touched packages; `oxl build ./tui`
    clean.

## Out of scope

Clipboard impl, remote UDS, `use_host_environment`, image preview,
JSON tree, multipart/form editors, autocompletion, suspend, h3,
cli/exec.oxl dedupe onto shared digest helper, PR25/PR27 findings
(issue filings only).
