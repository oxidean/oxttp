# TUI response/request widget surfaces (post-v0.1 widgets)

Source corpus: `docs/corpus/corpus-posting.md` §4.7, §4.8, §4.14, §4.4, §4.6.
Parity row: `.ox-agent/context/specs/parity-matrix.md` §4 Screens/panels (`partial` —
residuals tracked in oxttp#30). Upstream files named by corpus: `ui/response_json.go`,
`ui/response_image.go`, `ui/response_text.go`, `ui/response_table_copy.go`,
`ui/response_messages.go`, `ui/smart_input.go`, `ui/multipart.go`, `ui/kv_editor.go`,
`internal/urlcompletion/url_completion.go` (name per corpus §4.4 `url_completion.go`).

## App architecture (tui/)

- `types.oxl` — all structs/consts. `App` is the shell; per-request `RDraft` owns
  `req_tab`, `resp_tab`, `body_ct` (0 json 1 text 2 xml 3 html), `resp_view: TextView`,
  `resp_body: str`, `resp_rows` (header/cookie/trace tables), `msg_rows`/`msg_detail`
  (stream Messages log). `TextView` (`types.oxl:70`) is the scrollable line buffer with
  `lines`, `top`, `cy`, `vis_h`, `search`, visual-select state, `move/word_fwd/word_back`.
- `app.oxl` — `widget_bindings(a)` (~L490+) returns the focused widget's key table;
  per-tab dispatch in `run_named_action`/`global_action` (~L1600+). Response tabs:
  `resp_tabs()` = Body/Headers/Cookies/Trace (+Messages for streams).
- `render.oxl` — `render_tabstrip` + body paint at ~L663-720; Body tab paints
  `a.resp_view.lines` windowed by `top`/`vis_h`.
- `keymap.oxl`/`widgets.oxl` — Binding/dispatch plumbing; `PItem` palette rows carry
  `degrade` strings toasted instead of running.
- `stream.oxl` — live stream state (`a.stream`, `stream_live`, drain on poll cadence).

## Existing degrade hooks (replace, don't duplicate)

- `app.oxl:1671` — `json-expand`/`json-collapse`/`json-copy-path` →
  `degrade("JSON tree lands S10 with responses")`. Bindings already live in the
  Body-tab table (`e`, `E`, `Y` at app.oxl:796-798).
- `app.oxl:1676` — `image-toggle` (`f2`) → `degrade("image preview unsupported")`.
- `app.oxl:1672` area — KV/body editor surfaces degrade for multipart/form dedicated
  editors (verify exact action names when implementing WI-0026).
- Autocomplete: `$`-suggestions exist for env vars (`cfg.oxl` modal helpers,
  `LineEdit`); URL-segment and header-name suggestion lists are unimplemented.

## Corpus pins per widget

### JSON tree (WI-0024) — corpus §4.14 `response_json.go`
- Keys: `ctrl+f`/`/` JSONPath filter, `escape` clear filter, `y`/`c` copy value,
  `Y` copy JSONPath of node, `e` expand all, `E` collapse all.
- Filter language = JSONPath — `core/capture` already ships a JSONPath engine
  (`capture.oxl` `jq_eval`/`JPQuery`, `jval.oxl` `JVal` DOM) used for `captures:`.
  Reuse it rather than writing a second engine; check its supported subset first.
- JSON DOM options: `std/encoding/json` (`json.Json`, `jparse`/`jget`/`jobj`/`jclone`)
  used by tui cfg; `core/capture/jval.oxl` `JVal` is the capture DOM. Pick one and
  record the decision (ADR) — tree needs parent/child + order + path tracking.
- Entry mode is NOT pinned by corpus — brainstorm must decide (auto for JSON bodies
  vs explicit toggle). `response.prettify_json` config (default true, §3 config
  table) governs body-view indentation, not necessarily tree.

### Image preview (WI-0025) — corpus §4.14 `response_image.go`
- Formats: PNG/JPEG/GIF(first frame)/static WebP; sniff by content-type OR magic
  bytes. Limits: 32 MiB, 16 MP, 16384 px/side. `f2` image↔text toggle; `s` save.
- Rendering medium unpinned — oxl std has no image decode; likely needs a vendored
  or hand-rolled decoder (PNG inflate via `std/compress`? verify) or ASCII/ANSI
  approximation — brainstorm + ADR required. `s` save writes original bytes
  (`O_EXCL` 0600 per `response_save.go` semantics).

### Multipart/form editors (WI-0026) — corpus §4.7 `smart_input.go`/`multipart.go`
- Multipart: part list + inspector; `insert`/`+ Add part`, `ctrl+r` toggle,
  `ctrl+x` delete, `alt+up/down` reorder; inspector fields: type (Text/File tabs),
  name, value/path, filename override, content type, enabled; `f5` re-stats file
  path; `enter`/`escape` narrow-pane full-width inspector.
- Request schema already round-trips `multipart` parts (§5.2: `[{name, value|file,
  filename, content_type, enabled}]`) — this WI is widget UX only, no wire change.
- form_data (`application/x-www-form-urlencoded`) uses the generic KV table (§4.6) —
  check whether corpus expects a dedicated form editor or KV suffices.

### Autocomplete (WI-0027) — corpus §4.4, §4.6, §4.8
- URL bar: `$` → variable suggestions; URL-segment completion from collection URLs —
  prefix tree by path segment, host case-insensitive, suppressed in query/fragment
  and inside curl commands; `MaxVisible` 8, fuzzy filter.
- File-path completion inside file-path fields (≤512 dir entries).
- KV tables: header-name suggestions while typing (§4.6).
- Generic suggestion-list interaction (§4.8): `up/down enter escape`.
- `$`-suggestions already exist for env vars (`cfg.oxl` helpers) — extend, don't fork.

## Cross-cutting constraints

- oxl language limits (from `.ox-agent/context/standards/oxl-toolchain.md` +
  memory): no nil slice compare; multi-return `[T, err]` only; struct literals need
  all fields; `spawn` args can't carry borrows; `select` has `else` arm; chan via
  `mkchan(Type, n)`.
- `tui` package test compile peaks ~38 GiB — local `oxl test ./tui` may OOM on WSL;
  `oxl build ./tui` is the local gate, CI covers the test leg.
- Commit style: type-prefixed subjects, no AI attribution (commit-lint enforced).
- Corpus fidelity standard: `.ox-agent/context/standards/corpus-fidelity.md` —
  behaviors pin verbatim where corpus is explicit; unpinned surfaces get an ADR.
