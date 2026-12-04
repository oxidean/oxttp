# WI-0026 plan — multipart/form request-body editors

Spec: `artifacts/spec.md`. ADRs: 0075 (KV-family + modal inspector
architecture), 0077 (corpus-silent UX pins). Corpus: §4.7
`smart_input.go`/`multipart.go` + §5.2 `body` row. Discovery:
`context/references/multipart-form-editor-surfaces.md`.

Seams verified in code: `KVRow`/`KVTable` + `kv_*` action family
(`tui/app.oxl:1775-1990`, `active_kv` `:1746`), `push_modal`/
`modal_bindings`/`modal_action` (`:346`,`:853`,`:2546`), `rows_move`
(`:2036`), `draft_capture`/`draft_restore` (`:218`,`:249`),
`draft_from_request`/`draft_to_request` (`tui/coll.oxl:684`,`:825`),
`body_locked` (`tui/app.oxl:2248`), modal kinds `MNone..MBodyCT=19`
(`tui/types.oxl:452-471`), multi-field modal edit precedent
`save_field*` (`tui/app.oxl:2478-2520`), `render_kv`/`render_body`
(`tui/render.oxl:423-449`,`:621`), `size_str` (`tui/coll.oxl:2135`),
`imp_read_bounded` chunked-read pattern (`tui/cli.oxl:574`).

**Resolved spec question (`has_*` on empty lists):** decode sets
`has_form_data`/`has_multipart`/`has_file` purely on key *presence*
(`core/collection/collection.oxl:489-505`); `part_rows`/`kv_rows`
return a nil slice for an empty YAML seq without error
(`:278`,`:397`). Encode emits the kind via the same flag
(`:1356-1364`), so `multipart: []` round-trips symmetrically. Pin for
the plan: **editors never flip `has_*` flags** — `draft_to_request`
keeps the loaded flag and writes the (possibly empty) list as-is.

**Toolchain gap found:** `std/os` in pinned oxtl 0.26.0 has **no
stat/size API** (`~/.oxl/versions/v0.26.0/oxl-toolchain/std/os/os.oxl`
— `exists`/`isdir`/`open`/`readfile_` only). `f5` re-stat needs a
chunked-read byte counter (imp_read_bounded pattern, fixed 64 KiB
buffer, count without storing) — P1 lands the helper so P4/P5 only
consume it.

## P1 — state, seeding, capture/restore, stat helper (types.oxl, coll.oxl, app.oxl, cli.oxl or coll.oxl)

- `tui/types.oxl`: `let MPartInsp = 20`. `RDraft` += `form_kv:
  KVTable`, `body_parts: []model.Part`, `body_parts_sel: int`,
  `body_file: LineEdit`, `file_stat: str`, inspector fields
  `pi_part: int`, `pi_field: int`, `pi_tab_file: bool`,
  `pi_name/pi_value/pi_path/pi_filename/pi_ctype: LineEdit`,
  `pi_enabled: bool`, `pi_stat: str`. `App` += the same editor fields
  (inspector state only meaningful while `MPartInsp` is top modal).
- `tui/coll.oxl` `draft_from_request`: for `has_form_data` seed
  `form_kv` from `r.body.form_data` (KVRow{name,value,enabled} +
  trailing sentinel row, same as `path_kv` `:706-713`); for
  `has_multipart` deep-copy `r.body.multipart` into `body_parts`
  (sel 0, clamp); for `has_file` seed `body_file` LineEdit with
  `r.body.file` and run the stat helper once. Keep the existing
  placeholder `body` TextView only as the residual/fallback view —
  render (P2+) picks by kind, so the placeholder strings may be
  dropped for the three kinds per spec §4.
- `tui/app.oxl` `draft_capture`/`draft_restore`: carry the new fields
  (`copy_kv(form_kv)`, deep-copy `body_parts` slice — Part is a value
  struct, `mkslice`+copy loop like `copy_kv_rows:162`; LineEdits copy
  by value; inspector cursor/tab/stat fields scalar).
- Stat helper `file_stat_hint(path: str) -> str` (put in coll.oxl near
  `size_str`): empty path → `""`; `!os.exists(path) || os.isdir(path)`
  → `"missing"`; else count bytes via `os.open` + reused 64 KiB buffer
  read loop (imp_read_bounded shape, `tui/cli.oxl:574`) →
  `"exists, " + size_str(n) + " bytes"`-style string per spec §2.3/§2.4
  (`size_str` already emits `B/KB/MB`). Read errors → `"unreadable"`.
  Display hint only — never mutates the part/body (ADR-0077).
- `body_locked` (`app.oxl:2248`): per-kind — locked only when
  `preq.body != nil && !has_content && !has_form_data && !has_multipart
  && !has_file`. `has_content` path byte-identical.
- Gate: `oxl build ./tui` && `oxl test ./tui` (existing suite green;
  seeding is inert until P2+ binds keys).
- Tests (coll_test.oxl): `draft_from_request` on fixtures with
  form_data/multipart/file bodies populates the new fields; empty
  `multipart: []` keeps `has_multipart` and yields empty `body_parts`;
  capture→restore round-trips parts incl. disabled + is_file parts.

## P2 — `form_data` KV editor (app.oxl, render.oxl, coll.oxl)

- `render.oxl` `cur == "Body"` branch: `a.preq.body.has_form_data` →
  `render_kv(scr, a.form_kv, ...)` instead of `render_body`.
- `app.oxl` `req_pane_bindings` Body branch: when `has_form_data`, emit
  the same KV binding set as Headers/Query (`kv-up/down`, hjkl,
  `ctrl+r` toggle, `ctrl+x` delete, `enter` kv-edit, cell-edit
  undo/redo). Reuse `kv_*` actions by extending the `active_kv` index
  chain (`:1746`) with `w == 6 → a.form_kv` — add `form_kv` arms to
  `kv_move/kv_col/kv_toggle/kv_del/kv_begin_edit/kv_commit/
  kv_editing/kv_type_char` mirroring `query_kv` (toggle+delete apply;
  col fixed 0/1 per KVRow shape — follow `path_kv`/`query_kv`
  precedent for which columns are editable).
- `coll.oxl` `draft_to_request`: replace the `locked` carry for
  `has_form_data` — build `PBody{form_data: <model.KV from form_kv
  rows, skipping fully-empty rows like headers :838-845>,
  has_form_data: <loaded flag>, content_type: <loaded>}`. Keep
  `has_content` branch untouched; `locked` var narrows to
  multipart/file until P3/P5 land (each stage relaxes its own kind).
- Gate: `oxl build ./tui` && `oxl test ./tui`.
- Tests: KV edit round-trip through `draft_to_request` (add row, edit
  value, `enabled:false` row preserved and skipped-on-send semantics
  unchanged — wire render already skips disabled `model.KV`,
  `core/http/wire.oxl:172-186`); `ctrl+x` on last row; sentinel-row
  behavior matches other tables.

## P3 — multipart parts table (types.oxl done in P1; app.oxl, render.oxl, coll.oxl)

- Row projection (spec §2.2/ADR-0077): `name | Text|File | value-or-
  path | filename? | enabled marker` rendered from `a.body_parts` —
  new `render_parts` in render.oxl (or a parts branch beside
  `render_kv`); selection chrome/scroll like KV tables (`ListCur`-style
  `body_parts_sel` + top offset, or reuse `KVTable`-adjacent helpers —
  implementer picks the smallest fit; `rows_move` is response-log
  specific, so parts get `part_move(d)` modeled on `KVTable.move`).
- Bindings in the Body branch when `has_multipart` (corpus §4.7
  verbatim): `insert`/`+ Add part` affordance → append
  `model.Part{enabled:true, is_file:false}` (empty name/value = valid
  Text part, spec §2.3); `ctrl+r` toggle `enabled`; `ctrl+x` delete,
  no confirm (ADR-0077); `alt+up`/`alt+down` → `part_move(-1/+1)`
  boundary no-op; `up/down/k/j` select; `enter` → P4 inspector (until
  P4 lands, `enter` is a no-op or opens a stub — land P3 and P4
  back-to-back if preferred; keep P3 gate green either way);
  `escape` clears selection per table conventions.
- `coll.oxl` `draft_to_request`: `has_multipart` branch — build
  `PBody{multipart: a.body_parts (deep-copied), has_multipart:
  <loaded flag>, content_type: <loaded>}`. Invariant guard: before
  write, verify each part has exactly one of value/file non-… —
  editor guarantees it, but add a defensive pass that drops to the
  decode-error path (log/toast) rather than emit an invalid part;
  simplest is a `part_valid(p)` check + toast, since
  `draft_to_request` has no err return.
- Gate: `oxl build ./tui` && `oxl test ./tui`.
- Tests: add/delete/reorder/toggle round-trip; disabled part persists
  in list; empty `body_parts` still writes `has_multipart` (empty-list
  pin); `-F` curl-import fixture (`curlexp.oxl:242` path) opens into a
  populated parts table — exercise via `draft_from_request` on an
  imported-shape YAML.

## P4 — part inspector modal `MPartInsp` (types.oxl const done; app.oxl, render.oxl, coll.oxl)

- Open: `enter` on parts table → `push_modal(a, MPartInsp)`; seed
  `pi_*` fields from `a.body_parts[a.body_parts_sel]` (copy values into
  the LineEdits — modal edits a scratch copy, commits on close, so
  `escape` semantics stay clean; spec pins write-through on close).
- Fields corpus order (§2.3): type tabs (Text/File) → name →
  value|path → filename → content type → enabled. Field cursor
  `pi_field` 0..5; `tab`/`shift+tab` cycles (ADR-0077); `up/down`
  keep table-row meaning outside modal. Copy the `save_field*`
  machinery (`app.oxl:2478-2520`): `pi_field_char/bs/move` per active
  field; type-tab and enabled are toggled fields not LineEdits.
- Type tab switch (spec §2.3 pin): Text→File sets `is_file=true`,
  moves nothing automatically — pin says **clear the other field**:
  File tab edits `pi_path`, `pi_value` forced ""; Text tab edits
  `pi_value`, `pi_path` forced ""; name/filename/content_type/
  enabled preserved. On commit, write `model.Part` with exactly one
  of value/file set — never both, never neither for the *edited*
  field (empty string still counts as "set" per decoder's
  `ym_has`-style presence? — **verify**: decoder checks key presence
  `hasv == hasf` (`collection.oxl:407`), and editor writes struct
  fields; `value:""`+`file:""` would marshal as absent keys → decode
  would reject on reload. Pin: a File part with empty path is still
  `is_file=true, file:""` — marshal omits empty `file`? Check
  `ypart_list` (`collection.oxl:~1130`) omitempty behavior in P4 and
  keep the part representable; if `file:""` marshals absent the
  reloaded part fails decode — safest is editor-side rule: File tab
  requires non-empty path OR marshal emits `file: ""`… resolve in
  P4 against `ypart_list` source; fallback = treat empty path as
  valid Text-on-save is NOT allowed (invariant), so emit `file: ""`
  explicitly if marshal supports it, else block close with toast).
- `f5` in inspector: File tab + non-empty path → `file_stat_hint`,
  store in `pi_stat`, render in modal status line; Text tab/empty →
  no-op (spec §6).
- Narrow pane (ADR-0077, 50-col pin): `render_modal` branch — when
  body-pane width < 50 cols draw the inspector as a full-width overlay
  (custom paint beside `draw_modal`, which is centered-only
  `render.oxl:772`); ≥50 cols standard centered modal. `enter`/`escape`
  per §2.3.
- Commit on `escape`/`ctrl+x`-style dismiss (`modal-close` precedent):
  write `pi_*` back into `a.body_parts[pi_part]` preserving
  `enabled`/`is_file`; `pop_modal`.
- `modal_bindings`/`modal_action`: `MPartInsp` arms — field nav
  (`up/down` on type row or `tab` cycle per ADR-0077: tab cycles all
  fields), text editing keys routed like `MCurl||MSaveResp||MVarEdit||
  MSearch` arm (`app.oxl:2454-2470`), `f5` → stat, `escape`/`enter`
  commit+close per field state.
- `draft_capture`/`draft_restore`: P1 already carries `pi_*` — verify
  round-trip incl. modal-open state (selection + field cursor MUST
  round-trip, spec §4).
- Gate: `oxl build ./tui` && `oxl test ./tui`.
- Tests: open/close, each field write-through, tab-switch invariant
  (never both value+file, never a part that can't re-decode), `f5`
  stat display on a scratch fixture file (missing vs exists+size),
  narrow/wide render branch smoke if render_test helpers allow.

## P5 — `file` body kind (app.oxl, render.oxl, coll.oxl)

- `render.oxl` Body branch: `has_file` → single-line path editor
  (render `a.body_file.text` + cursor like a one-row LineEdit, plus
  `a.file_stat` hint line; corpus pins no richer affordance).
- Bindings: Body branch when `has_file` → LineEdit key set (left/right/
  home/end, char insert via `req_text_insert`-style routing or a
  dedicated `file-path-*` action set — follow `gql_op` LineEdit
  precedent `app.oxl:1505-1520`); `f5` → refresh `file_stat`;
  `up/down` no-op or scroll (single line).
- `coll.oxl` `draft_to_request`: `has_file` branch — `PBody{file:
  a.body_file.text, has_file: <loaded flag>, content_type: <loaded —
  spec §2.4: body.content_type is the file body's CT field, NOT
  body_ct>}`. `locked` carry removed entirely once all three kinds
  land — keep a final `else` verbatim-carry only for genuinely
  unknown/empty body states.
- Gate: `oxl build ./tui` && `oxl test ./tui`.
- Tests: path edit + `f5` round-trip; `content_type` preserved;
  missing-file hint doesn't block save; saved YAML keeps `file` +
  `content_type` shape (§5.2).

## P6 — closeout

- Full gates: `oxl build ./tui`, `oxl test ./tui`, and the packet's
  `test_command` (`oxl test ./cli && oxl test ./tui && oxl test
  ./core/session`) — diff must stay confined to `tui/` (spec §7.10).
- Corpus-fidelity pass: `git grep` the new bindings against §4.7
  (`insert`, `+ Add part`, `ctrl+r`, `ctrl+x`, `alt+up/down`, `enter`,
  `escape`, `f5`, `tab`/`shift+tab` per ADR-0077); confirm no
  kind-switching affordance snuck in (spec §7.9).
- Acceptance sweep vs spec §7 items 1-10; note in PR that
  `has_*`-on-empty-list semantics were verified symmetric
  (`collection.oxl:489-505` + `:1356-1364`) and that the 50-col
  threshold / no-confirm delete / tab-cycle pins are ADR-0077.
- Update `docs/corpus`-adjacent tracking if the WI convention calls
  for it (parity-matrix row for body editors — check
  `context/specs/parity-matrix.md` convention during implementation).

## Risks

- **No `os.stat`/size API in std/os 0.26.0** — `f5` "size=N bytes"
  needs the P1 chunked-read counter; O(file-size) IO on each `f5` is
  acceptable (wire path already `readfile_`s the whole file on send,
  `core/http/wire.oxl:247-253`) but keep the buffer fixed-size so a
  huge part file can't balloon memory. If reviewers prefer, display
  could degrade to `exists`/`missing` only — spec pin says size, so
  implement the counter.
- **Empty-string `file`/`value` marshal**: decoder enforces
  value|file by *key presence* (`collection.oxl:407` `ym_has`), while
  the editor holds struct fields — a File part with `file:""` may
  marshal the key absent and fail re-decode. P4 must check
  `ypart_list`/`ykv_list` omitempty behavior first and pick
  emit-explicit-empty vs block-close-with-toast. This is the subtlest
  correctness point in the WI.
- **`active_kv` index chain is name/tab-driven** (`app.oxl:1746`) —
  the Body tab isn't a KV tab today; extending the chain (w==6) keeps
  one dispatch path but every `kv_*` fn needs a new arm. Parts table
  is NOT KV-shaped (6 fields) so it gets parallel `part_*` actions —
  two dispatch families in one tab; keep binding tables mutually
  exclusive per `has_*` kind.
- **Inspector is the largest new UI** — `save_field*` is the closest
  precedent but has 4 scalar fields vs 6 typed fields + 2 toggle
  fields; budget real complexity here. Modal render needs both
  centered and <50-col full-width paint paths.
- **draft capture/restore must round-trip inspector state** (spec §4
  pin) — easy to forget `pi_*`/`body_parts_sel` in `draft_restore`;
  P1 adds the fields, P4 must verify the modal-open case specifically.
- **tui test memory ceiling** (noted in WI-0025 plan) — keep new tests
  in `coll_test.oxl`/`keymap_test.oxl` using existing `scratch_coll`/
  `app_in`/`kev`/`knamed` helpers; avoid new fixture trees beyond one
  multipart `.posting.yaml` + one scratch stat-target file.
