# WI-0023 discovery — v0.1 residual parity

## Position in program

WI-0008's staged plan (M0–M5) is fully executed: M4e gRPC/WebSocket
(WI-0021, PR #29) and M4f OAuth2 (WI-0022, PR #27) landed 2026-11-28/29.
The umbrella WI-0001 (oxttp v0.1) remains `implementing`; its spec's
surface contracts are met when every corpus row is either implemented
or an explicit tracked degradation (IN-0006 = A).

A code-level audit of `main` (post-#29) against
`docs/corpus/corpus-posting.md` and the living parity matrix found the
matrix's `next`/`post` markers stale in most rows — implementation is
further along than the matrix reports.

## Audit verdicts (matrix rows)

- Posting §1 flags/locate/version — DONE (all 13 flags, subcommands,
  launch env vars; `POSTING_INSTANCE` intentionally inert)
- Posting §1 import/run — DONE (import engines incl. Postman env,
  Bruno, OpenAPI; headless run w/ env layering, captures, `--json`)
- Posting §1/§8.3 remote — DEGRADED per ADR-0066 (grammar + `skill` +
  `list` only; UDS blocked on oxidean/oxl#236)
- Posting §2 config 40 keys — DONE (40 leaf fields, env layering,
  honest degrades: `watch_*`, `use_host_environment`, `remote_control`)
- Posting §4 screens/panels — PARTIAL (deep impl; enumerated widget
  gaps below)
- Posting §6 environments/captures — DONE (environments.json
  load/recall/save under lock; JSONPath capture engine)
- Posting §8.1/8.2/8.4 themes/import/tools — DONE (37 builtin themes,
  pickers, f3/f4 externals)
- xh corpus — all rows `done` or `oxl-blocked` (h3 #219/ADR-0029,
  tls1/1.1 reject)

## Genuine implementable gaps (in scope)

1. **Digest auth in posting send paths** — `auth.type:digest` decodes
   but `plan_req` rejects with "needs challenge retry"
   (core/collection/collection.oxl). CLI already owns the full
   challenge→retry machinery (cli/exec.oxl: digest_challenge,
   digest_authorization, ReqPlan digest_* fields). Port into the
   shared plan/send path so TUI interactive + headless run both work.
2. **Response body search input** — `n`/`N` exist but no `/`-query
   field (tui/app.oxl ~1409, current degrade).
3. **Palette "Export as curl"** — degrade today; the curl-emit engine
   exists for the CLI path — wire it for HTTP-kind requests in TUI.
4. **Sidebar open/preview styling** — corpus §4.9 bold/dotted/italic
   marking of open+preview requests absent (TreeNode has no tab
   annotation).
5. **Body content-type selector binding** — `a.body_ct` state exists,
   set only on file load; no key/menu to change it.
6. **Review nits carried from WI-0021** — `install_stream_resp` reads
   `sget(a.stream.code)` instead of `resp.status` (tui/stream.oxl);
   `run_ws` post-cancel recv hardcoded 5s + conflated error text
   (tui/cli.oxl); response-metadata ordering decision (received order
   vs sort).
7. **Parity matrix truth update** — mark verified-done rows, split
   remote row, enumerate §4 residuals, refresh date.

## Platform-blocked gaps (issues, not this WI)

- Clipboard family (copy-url, copies, palette export) — no oxl
  clipboard API; file upstream issue + keep degrade.
- `use_host_environment` — no `environ()` enumeration in std/os;
  upstream issue + degrade stays.
- Remote UDS protocol — blocked on oxidean/oxl#236 (filed by WI-0021).
- Image preview / JSON tree / multipart+form editors / autocompletion —
  v0.1 deferral candidates; file as follow-up issues for scoping.
- `ctrl+z` suspend — no SIGTSTP surface in std.
- HTTP/3 — tracked-blocked (oxl#219 closed w/o consumable pkg, ADR-0029).

## Prior logged findings (file as issues)

- PR25: warn-line numbering in salvage path + stale comment.
- PR27: silent auth-block drop on unrecognized type; dead `send_token`;
  untested deflate branch of `decode_body_cap`; no e2e decompressed-cap
  test; unbounded synchronous browser opener; literal client_secret in
  history; scope dedup deviation.
- WI-0021 review: PollRW sentinel substring match + CONTINUATION-split
  edge (upstream-issue candidates, plan.md); run-mode grpc/ws coverage
  lacks transport seam; ws CONNECT-proxy tests need tunnel fixture.
