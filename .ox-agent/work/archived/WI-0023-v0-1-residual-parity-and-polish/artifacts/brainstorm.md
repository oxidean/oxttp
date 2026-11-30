# WI-0023 brainstorm — v0.1 residual parity and polish

Input: `artifacts/discovery.md` (post-#29 code audit). Every candidate
below is scoped against the corpus-faithful bar: implement to upstream
behavior, or keep an explicit tracked degrade (IN-0006 = A).

## Decision A — digest auth in posting send paths

Today `auth.type: digest` decodes but `plan_req` errors
"digest auth needs challenge retry — unsupported in this build"
(core/collection/collection.oxl ~2338). The CLI owns the full
mechanism in `cli/exec.oxl` (digest_challenge, digest_authorization,
ReqPlan.digest_*): send → 401 + `WWW-Authenticate: Digest` →
Authorization → resend.

- **A1 (pick). Shared core digest helper + executor-level retry.**
  Move the digest math (challenge parse, RFC-2617 response build,
  cnonce) into a core package (`core/http/digest.oxl` —
  transport-adjacent, header-aware). `SendPlan` gains
  `digest: own PBasic`; `plan_req` populates it instead of erroring.
  A `send_authed(t, req, digest)` wrapper performs the 401→challenge→
  resend; `exec_send_t` (TUI) and `run_send` (run-mode) call it in
  place of `t.send`. Planning stays pure — no socket in plan_req,
  matching the OAuth preflight split.
  - Bonus: `cli/exec.oxl` can later delegate to the shared helper —
    kept out of scope (CLI behavior already corpus-green; touching it
    risks regression for zero user-visible gain).
- **A2. model.Req digest fields + transport-internal retry.** Puts
  auth policy inside the H1 port; diverges from the CLI's executor-
  level retry and complicates the transport contract. Rejected.
- **A3. Keep the degrade.** Corpus §5.2 accepts digest as a first-
  class auth type; the gap is closable with existing machinery.
  Rejected — this is the WI's headline item.

## Decision B — response body search input

`n`/`N` navigation exists; the `/` query field does not
(tui/app.oxl ~1409 degrade).

- **B1 (pick). Search modal on the existing line_edit machinery.**
  New modal kind (`MSearch`) using `new_line_edit`; `/` opens it when
  a response pane is focused, Enter commits `a.resp_query`, `n`/`N`
  iterate match positions in the rendered response text. Cheap —
  reuses the widget + modal dispatch pattern already used by
  `coll_search`, `vars_filter`, `pal_query`.
- **B2. Full incremental search-as-you-type.** Nicer but a bigger
  interaction surface; corpus doesn't pin it. Defer.

## Decision C — palette "Export as curl" for HTTP kind

`export-grpcurl` precedent exists (MGrpcurl modal + grpcurl_export).
Corpus §7.7 posting curl export is posting-flavored — the xh emitter
in `cli/exec.oxl` doesn't apply (different text contract, and `cli`
isn't importable from `tui`).

- **C1 (pick). Posting curl emitter in the TUI surface.** Small
  emitter producing posting's curl text (`curl -X <method> <url>
  -H …` shape per corpus §7.7) into the existing export modal; only
  for http-kind drafts (grpc/ws kinds keep grpcurl/absent paths).
  Verify emit text against corpus verbatim examples.
- **C2. Port the xh to_curl engine to core.** Wrong contract —
  corpus §7.7 for posting differs from xh's `--curl` output. Rejected.

## Decision D — sidebar open/preview styling (corpus §4.9)

TreeNode lacks an open-tab annotation today.

- **D1 (pick). Annotate TreeNode render.** Sidebar render marks nodes
  whose request is open (bold) or preview (dotted underline/italic
  per corpus §4.9 styling); needs the open-tab set at render time —
  `a.open`/`a.preview` already tracked for the tabs row.
- **D2. Defer.** Small enough to land now; no reason to split.

## Decision E — body content-type selector

`a.body_ct` exists (set on file load) but no key/menu changes it.

- **E1 (pick). Method-menu-style picker on the body tab.** Reuse the
  existing small-menu machinery (method menu precedent) offering the
  corpus content-type set for body kinds; sets `a.body_ct` + matching
  header. Corpus check needed for exact key surface (§4.x).
- **E2. Defer.** Cheap alongside D1 — bundle.

## Decision F — carried review nits (land here, they're tiny)

- `install_stream_resp` uses `resp.status` instead of re-reading
  `sget(a.stream.code)` (tui/stream.oxl ~456).
- `run_ws` post-cancel wait: label the bound explicitly in the error
  path so cancel-timeout ≠ worker-bug (tui/cli.oxl ~1768).
- Response-metadata ordering: keep received order (upstream
  approximates insertion order; sorting is cosmetic churn) —
  document the choice in code comment only if the corpus pins order.

## Decision G — parity matrix update + issue filings

- **G1 (pick). Same PR.** Matrix rows updated to audited truth
  (§1/§2/§6/§8.1-2/§8.4 done; remote split as degraded; §4 partial
  with enumerated residuals), refreshed date. Follow-up issues filed
  for platform-blocked and deferred items in the same wave — issues
  are repo state, not branch content.
- **G2. Separate chore PR.** Unnecessary ceremony; the matrix update
  documents this WI's own truth and belongs with it.

## Bundle shape

One WI, one PR: A(digest) + B(search) + C(curl export) + D(sidebar)
+ E(ct selector) + F(nits) + G(matrix). Digest is the load-bearing
item; B–E are small TUI surfaces on existing machinery; F/G are
hygiene. Estimated risk: moderate on A (new send-path branch),
low elsewhere.

## Explicitly NOT in scope (issue filings only)

Clipboard family (needs upstream oxl clipboard API), use_host_
environment (needs `environ()` in std/os), remote UDS (oxl#236),
image preview/JSON tree/multipart editors/autocompletion (v0.1
deferrals — separate WIs if promoted), ctrl+z suspend (no SIGTSTP
surface), HTTP/3 (ADR-0029 tracked-blocked), PR25/PR27 logged
findings (unrelated to corpus rows — separate fixes batch later).
