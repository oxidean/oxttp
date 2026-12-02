# Corpus parity matrix (living)

Definition: IN-0006 option A. Status values: `done` | `next` |
`post` | `oxl-blocked` (cite issue).

Updated: 2026-11-29 · pin oxl 0.26.0

## xh (`docs/corpus/corpus-xh.md`)

| Section | Status | Notes |
|---|---|---|
| §1 Invocation / bin names / config.json | `done` | config.json default_options wired |
| §2 METHOD/URL positionals | `done` | S5 construct_url → H1 (+ https) |
| §3 REQUEST_ITEM grammar | `done` | WI-0003 |
| §4.1 Body modes json/form/multipart/raw/stdin | `done` | WI-0006 S5 |
| §4.2 Print/pretty/style/meta/verbose | `done` | WI-0016: fmt-opts + indent-4 JSON, sorted heads, h1 titlecase, latin1/UTF-8 annotate, charset decode, tmTheme palettes + bounded lexers, --style ×4 — DevD3/4/5/10/11 |
| §4.3 Download/output | `done` | `-d`/`-o` + `--continue` Range/206/416 |
| §4.4 Sessions | `done` | jar-lite + load/save (ADR-0023) |
| §4.5 Auth basic/bearer/digest | `done` | digest §D3 retry landed |
| §4.5 `https://` / `--https` / `--verify=yes\|pem` | `done` | ADR-0026; PEM path + system roots |
| §4.5 `--verify=no` | `done` | AcceptAll Verifier (IN-0005=B) |
| §4.5 `--cert` / `--cert-key` | `done` | oxl 0.26.0 `tls.Config.client_cert` → WI-0013; cert is TLS 1.3-only — a negotiated 1.2 session sends empty certificate_list |
| §4.5 `--ssl tls1.2` / `--native-tls` | `done` | oxl 0.26.0 `Config.min_ver/max_ver` (V12) → WI-0013 |
| §4.5 `--ssl tls1` / `tls1.1` | `oxl-blocked` | oxl rejects <V12 (deprecated versions); degrade = warn + auto-fallback per corpus §4.5 |
| §4.5 HTTPS + `--proxy` CONNECT | `done` | oxl 0.26.0 `Request.proxy`/`connect_proxy` → WI-0013 |
| §4.6 `--http-version` 1.0/1.1 | `done` | H1 emits 1.0/1.1 |
| §4.6 `--http-version` 2* | `done` | oxl 0.26.0 `http_version` "2"/"2-prior-knowledge" → WI-0013 |
| §4.6 `--http-version` 3* | `oxl-blocked` | [#219](https://github.com/oxidean/oxl/issues/219) closed w/o consumable pkg — ADR-0029 |
| §4.7 offline/curl/generate/check-status | `done` | WI-0016: generate 8 kinds, vendored + bin-name/version/SDE-date subs |
| §5 `--curl` map | `done` | WI-0016: spec-S1 fixed-order emit; 23 upstream to_curl vectors green — DevD1/D2 env prefixes |
| §6 Completions/man | `done` | WI-0016: vendored completions/man via --generate |
| §7 Env vars | `done` | WI-0016: netrc EntryState port + XH_TEST_DIGEST_AUTH_CNONCE — DevD6/7/8 |
| §8 Exit codes / warnings | `done` | 0–6 paths covered in S5 |
| §10 Feature gates | `done`/`oxl-blocked` | Deferrals match ADR-0024 |

## Posting (`docs/corpus/corpus-posting.md`)

| Section | Status | Notes |
|---|---|---|
| §1 CLI flags / locate/version | `done` | WI-0015 S11: all 13 flags + 5 subcommands + launch env vars; `POSTING_INSTANCE` intentionally inert |
| §1 import / run | `done` | WI-0019 M4c: import engines (Posting/Postman+env/Bruno/OpenAPI/curl), headless `run` w/ env layering, captures, `--json` |
| §1/§8.3 remote | `oxl-blocked` | ADR-0066: flag grammar + `skill` + `list` surfaces work; UDS transport degrades — [oxidean/oxl#236](https://github.com/oxidean/oxl/issues/236), tracking [oxttp#36](https://github.com/oxidean/oxttp/issues/36) |
| §2 Config 40 keys | `done` | WI-0015 S11: 40 leaf fields env-layered; honest degrades `watch_*`, `use_host_environment` ([oxidean/oxl#238](https://github.com/oxidean/oxl/issues/238)), `remote_control` |
| §3 Keymap ~114 | `done` | S9: 164 bound actions / 277 rows, layered dispatch; degrades toasted |
| §4 Screens / panels | `partial` | S9/S10 shell+panes+modals deep-implemented; residuals: multipart/form editors — [oxttp#30](https://github.com/oxidean/oxttp/issues/30); ctrl+z suspend — [oxttp#31](https://github.com/oxidean/oxttp/issues/31); JSON tree landed WI-0024 (capture JSONPath subset; 100k-node/4k-hit caps; hit highlight = bold not a theme slot; copy actions degrade — no clipboard API; history-opened JSON bodies re-enter tree mode); image preview landed WI-0025 (PNG/BMP half-block cells; JPEG/GIF/WebP notice pane — upstream oxl#244-246); autocompletion landed WI-0027 (§4.4/§4.6/§4.8 row) |
| §4.7 body content-type selector | `done` | WI-0023: JSON/Text/XML/HTML menu on raw-body editor; sets `a.body_ct` + outgoing Content-Type |
| §4.9 sidebar open/preview styling | `done` | WI-0023: focused-open bold, other opens dotted, preview italic |
| §4.14 response body search | `done` | WI-0023: `ctrl+f`/`/` input, Enter commits, `n`/`N` wrap, escape clears |
| §4.4/§4.6/§4.8 autocompletion | `done` | WI-0027: provider-core `tui/suggest.oxl` — `$` env vars (url bar, unchanged), url-segment prefix tree from collection URLs (host case-insensitive, `?`/`#`/curl suppressed, MaxVisible 8, case-insensitive subsequence ≈ upstream `url_completion.go` — supersede point ADR-0078 if source obtained), header names (Headers KV name cell: static table + in-table names), file-path (`os.ls` ≤512, `/`+`\` anchors) on proto KV cells; save output-name fields intentionally unmounted (validators require plain filenames); env completion outside the URL bar and broader upstream header/value surfaces are deferred scope deviations |
| §5 `.posting.yaml` collections | `done` | S10: yaml subset + decode/encode/scan; TUI browse/open/dup/delete/save |
| §5.2/§7.1 digest auth | `done` | WI-0023: shared RFC-2617 helper + `SendPlan.digest` + `send_authed` 401-retry (once, same-origin, Cookie-verbatim) in TUI + run; MD5/`qop=auth` only, others reject verbatim |
| §6 Environments / captures | `done` | S10 env files+layers+substitution; WI-0015 environments.json load/recall/save under lock; WI-0018 JSONPath captures |
| §7.1 HTTP(+TLS) send | `done` | S10 TUI send via existing H1+TLS path (HTTPS included); WI-0017: `options.proxy_url`→`all:`-scoped proxies + env HTTP(S)_PROXY/NO_PROXY capture under Go httpproxy semantics (CGI guard) in plan_req, both interactive and `run`; DevD — only `http` proxy URLs transport-implemented, `https`/`socks5` proxy schemes error unsupported |
| §7.1 client certs | `done` | WI-0017: `ssl.certificate_path`/`key_file`/`ca_bundle` fold at send time (interactive + run); DevDs — `ssl.password` undecryptable in oxl 0.26.0 (explicit warning), client certs TLS1.3-only (TLS1.2 negotiation warns, empty cert list) |
| §7.2 GraphQL | `done` | M4d: kind lowering + TUI editors; ADR-0054/0055 |
| §7.3 gRPC | `done`/`oxl-blocked` | WI-0021 M4e: owned h2 conn + proto/protojson + reflection + 4 stream shapes, TUI + run + grpcurl export; D1 .proto source → protoc workaround; D2 unix/IPv6 targets rejected — [oxidean/oxl#236](https://github.com/oxidean/oxl/issues/236); D3 ~60 KiB outbound/call — [oxidean/oxl#237](https://github.com/oxidean/oxl/issues/237); D6 compression/gRPC-Web/proxies/reuse = corpus exclusions |
| §7.4 WebSocket | `done` | WI-0021 M4e: handshake+frame+conn + interactive worker, draft send (1 MiB bound pre-decode), proxy per W2, W9 transcript JSON; non-101 → HTTP-flavored resp |
| §7.5 SSE | `done` | M4d: buffered receive + Messages tab; ADR-0054/0055 |
| §7.6 OAuth2 | `done` | WI-0022 M4f: authorization-code flow, PKCE, token store, TUI + run paths |
| §7.7 curl export | `done` | WI-0023: palette `export-curl` on http kinds — `curl_export_extra_args`, `--data-binary @abs` file bodies; clipboard half degraded ([oxidean/oxl#239](https://github.com/oxidean/oxl/issues/239)) |
| §8.1/8.2/8.4 themes / import / tools | `done` | WI-0019 M4c: 37 builtin themes, pickers, f3/f4 externals; import covered under §1 |
| S8 terminal driver | `done` | ADR-0027 AnsiScreen Session |
