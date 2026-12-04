# WI-0027 plan — post-v0.1 autocompletion (provider core)

Spec: `artifacts/spec.md`. ADRs: 0076 (phased provider core), 0078
(provider contract + `tui/suggest.oxl` home). Corpus: §4.4/§4.6/§4.8.
Discovery: `WI-0027-discovery-findings.md`,
`context/references/autocomplete-surfaces.md`.

Verified seams (this pass):

- `tui/cfg.oxl:1732-1865` — `vsug_anchor_ok`/`vsug_names`/`vsug_maybe_open`/
  `vsug_start`/`vsug_dispatch` (URL-bar `$`-anchor, env names, prefix
  match, enter rewrites `a.url.text` + `sync_path_kv`).
- `tui/types.oxl:418-420` — `vsug_on`/`vsug_sel`/`vsug_pos` on `App`.
- `tui/app.oxl:1170-1173` — dispatch gate `a.vsug_on && a.focus == FUrl`;
  `app.oxl:2120-2128` — `widget_text_char` calls `vsug_start` on `$` and
  `vsug_maybe_open` after edits; `app.oxl:1397` + `is_curl_text`
  (`app.oxl:3189`) — the curl-command detection the segment provider
  must suppress on.
- `tui/render.oxl:226-258` `render_vsug`, called at `render.oxl:1166`
  — draws up to 5 rows under the URL bar; generalizes to session-driven
  candidates + field position.
- `tui/cfg_test.oxl:953-975` — `test_vsug_stale_anchor_invalidated`
  regression pin (behavior must stay identical through Phase 1).
- KV editing: `KVTable{rows,cur,col,editing,edit:LineEdit}`
  (types.oxl:44-50); name cell = `col == 0`; edit/commit path
  `begin_edit`/`ensure_edit`/`apply_edit`/`commit_edit`
  (widgets.oxl:413-465); `kv_type_char`/`kv_editing`/`active_kv` in
  app.oxl (~1741-1950, 1884, 2133). Headers table = `w == 0`
  (`a.headers`); Query/form = `query_kv`/`path_kv` must NOT get
  header-name suggestions.
- Collection URLs: `collection.scan(dir)` returns `CollScan` whose
  `CollNode.req` (`own PRequest`, has `.url`, collection.oxl:100) is
  parsed at scan time; `load_collection` (coll.oxl:202-288) already
  holds `sc` before flattening to `TreeNode` (which drops the URL) —
  build the segment tree there, or keep a parallel `[]str` of URLs on
  `App` built in the same pass.
- `std/os`: `os.ls(path) -> own []str` (sorted entry names, no
  is_dir flag, no built-in cap — std/os/os.oxl:197); `os.isdir` per
  entry available for dir markers (≤512 calls OK). A ≤512 cap is
  implementer-side truncation of `os.ls` output. Error surface: check
  `rt_lsdir` empty-on-error behavior in P4 spike.
- File-path field mounts found: `a.proto_files`/`a.proto_paths`
  KVTable **value** cells (w==4/5), `a.sresp_in` (MSaveResp modal,
  app.oxl:1873+), `a.save_file`/`a.save_folder` (MSaveReq modal,
  app.oxl:2488+). No dedicated env-file path text field exists in the
  TUI today (env specs arrive via `-e`/settings) — the provider is
  field-agnostic so a later env-file field mounts without core changes;
  note this in findings rather than inventing a field.
- Test patterns: `cfg_test.oxl` builds `new_app()` + direct fn calls
  (`vsug_start`, `vsug_dispatch`, `knamed(term.KeyEnter)`); `helpers_test.oxl`
  has `new_app`/`kev` helpers; `oxl test ./tui` is the suite gate.

## P1 — suggestion core extraction (tui/suggest.oxl, types.oxl, cfg.oxl, app.oxl, render.oxl, suggest_test.oxl)

- New `tui/suggest.oxl`: session record `{field_ref, anchor_start,
  provider_id, sel, visible/candidates}`; provider descriptor shape
  per ADR-0078 (`anchor_ok`/`candidates` returning `Suggestion{label,
  insert, detail?}`); `suggest_dispatch` owning up/down/enter/escape
  (corpus §4.8 grammar, `MaxVisible` per provider); field-adapter
  hook — `accept` returns a `Suggestion`, the field's normal edit
  path applies `insert` over `anchor_start..cursor` (URL bar rewrites
  `a.url.text`; KV cell rewrites `t.edit` via `apply_edit`).
- `types.oxl`: replace `vsug_on/vsug_sel/vsug_pos` with the
  field-agnostic session fields on `App` (keep `vsug_*` as thin
  wrappers only if cheaper; state model is the session record).
- `cfg.oxl`: absorb env-var logic as provider #1 (`env-var`) — same
  `vsug_names` source, `$`-anchor, prefix match, URL-bar only.
- `app.oxl`: re-point the dispatch gate (~1171) and the
  `widget_text_char` hooks (~2120-2128) at the session; anchor
  precedence hook point: `$`-anchor consulted before segment anchor
  (segment provider lands P2 — P1 wires the precedence slot with
  env-var only).
- `render.oxl`: `render_vsug` reads session candidates + field
  position instead of `vsug_names`/`a.url`-fixed geometry (URL-bar
  position unchanged visually).
- Tests: new `suggest_test.oxl` — session open/close, anchor
  invalidation, sel clamp, dispatch grammar, adapter apply;
  `cfg_test.oxl` vsug tests updated to the session API with identical
  assertions (behavior regression pin).
- Gate: `oxl build ./tui && oxl test ./tui`.

## P2 — url-segment provider (suggest.oxl, coll.oxl, types.oxl, suggest_test.oxl)

- URL source: in `load_collection` (coll.oxl:202), collect request
  URLs from `sc.nodes[i].req.url` (skip err/stub nodes) into a
  prefix tree on `App` (e.g. `a.url_seg_tree`) — keyed by path
  segment, host case-insensitive; rebuilt on every load/refresh
  (collections are small; corpus pins build-once-at-open).
- Provider `url-segment`: anchor = cursor at end of a `/`-delimited
  path segment inside the URL path component; suppression when the
  bar text contains `?` or `#` at/after the anchor region or
  `is_curl_text(a.url.text)`; filter = case-insensitive subsequence
  (spec pin — upstream `url_completion.go` unreachable, revisit
  point); `MaxVisible` 8; accept inserts the completed segment via
  the URL-bar adapter.
- Precedence: `$`-anchor wins within a token — env-var provider owns
  the session when its `anchor_ok` matches, segment provider
  consulted otherwise; never co-render.
- Tests: tree build from fixture URLs (host case-insensitive,
  segment keys); anchor_ok at segment boundary vs query/fragment;
  curl suppression; precedence (`$` beats segment); dispatch accept
  rewrites `a.url.text` correctly; MaxVisible clamp.
- Gate: `oxl build ./tui && oxl test ./tui`.

## P3 — header-name provider (suggest.oxl, app.oxl, suggest_test.oxl)

- Provider `header-name`: `anchor_ok` matches only while editing the
  **name cell** (`col == 0`) of the Headers KV table (`w == 0`,
  `a.headers`); value cells and `query_kv`/`path_kv`/`oauth_kv`/
  grpc Metadata-headers excluded by table+col check.
- Candidates: static common-header table (Accept, Authorization,
  Content-Type, User-Agent, … — implementer picks reasonable set) +
  names already present in `a.headers.rows` (deduped); prefix match
  on the name-cell text; provider-default MaxVisible.
- Wiring: `kv_type_char`/cell-edit path triggers `suggest_maybe_open`
  for the KV field adapter; accept writes through `KVTable.edit` +
  `apply_edit` (the `kv_editing` commit path) — provider never
  touches `App`.
- Tests: anchor gating per table/col; static+existing-name dedup;
  accept applies to `edit.text` and `apply_edit` lands in the row;
  no session in value cell / query table.
- Gate: `oxl build ./tui && oxl test ./tui`.

## P4 — file-path provider (suggest.oxl, app.oxl, types.oxl, suggest_test.oxl)

- Provider `file-path`: anchor = token after last `/` or `\` in field
  text; directory portion = listing root; candidates from
  `os.ls(dir)` truncated to ≤512 entries (corpus cap), prefix match
  on basename token; `os.isdir` per entry only if dir marking is
  wanted (not pinned — names-only is acceptable, note deviation).
  Spike first: confirm `os.ls` error behavior on missing dir
  (expect empty slice — verify, don't assume).
- Mounts (all via field adapter, no provider-side App mutation):
  `a.proto_files`/`a.proto_paths` **value** cells (w==4/5). Save
  output-name fields are deliberately unmounted: their validators
  require plain filenames / collection-relative folders rather than
  host filesystem paths, so the generic cwd provider would complete
  values they reject. Env-file fields: none exist in the TUI today —
  provider stays field-agnostic; WI follow-up mounts when a field lands.
- Dispatch gates: extend the P1 session gate to fire while
  `kv_editing` on proto tables' value col and while MSaveResp/MSaveReq
  modal input is live — up/down/enter/escape must not leak to
  `kv-up`/modal nav while a suggestion session is live.
- Tests: anchor scan on `/` and `\`; ≤512 truncation (fixture dir or
  injected lister seam if `os.ls` can't be faked — consider a
  `path_lister` fn field on the provider for testability); missing
  dir → empty/no session; accept replaces token only.
- Gate: `oxl build ./tui && oxl test ./tui`.

## P5 — closeout

- Full packet gate: `oxl test ./cli && oxl test ./tui &&
  oxl test ./core/session`.
- `parity-matrix.md` §4: mark autocomplete rows landed; note fuzzy =
  subsequence approximation (ADR-0078 supersede point) and
  env-file-field mount deferred (no TUI field exists).
- oxttp#30 comment; hand WI-0026 the provider mount contract
  (multipart `file`/`filename` fields consume `file-path` unchanged).

## Risks

- **Field-agnostic dispatch vs existing key ownership**: KV cell
  editing, modal inputs, and the URL bar each have their own
  up/down/enter bindings — the session gate must run before widget
  bindings on every mounted surface or keys double-fire. P1 proves it
  on FUrl; P3/P4 re-verify per surface.
- **`os.ls` semantics unverified**: sorted names only, no is_dir, no
  documented error value — P4 spike confirms; if errors aren't
  distinguishable from empty dirs, missing-dir completions just show
  nothing (acceptable) but must be tested.
- **Collection URL scan cost**: `load_collection` already parses every
  request file via `collection.scan` — tree build is O(urls) on that
  pass, but confirm scan isn't lazy per-node (CollNode.req is `own`,
  populated at scan — verified at collection.oxl:139/1646+).
- **KV `apply_edit` timing**: suggestions must write to `t.edit`
  (live buffer), not `rows[cur]` directly, or undo/commit semantics
  break — adapter must use the same path `type_char` uses.
- **Render position for non-URL fields**: `render_vsug` is URL-bar
  anchored today; KV cells and modals need a position source on the
  session — keep one render path but generalize the anchor→(x,y)
  lookup per field kind.
- **`$`-precedence edge**: `$` mid-path-segment (e.g. `/api/$VAR/x`)
  — spec pins `$`-anchor wins within the token; ensure segment
  `anchor_ok` yields to env-var whenever both could match.
