# WI-0026 spec — multipart/form request-body editors

Corpus pins: `docs/corpus/corpus-posting.md` §4.7 (`smart_input.go`/`multipart.go`)
and §5.2 (`body` row). Decision record: ADR-0075
(`context/decisions/0075-body-editors-kv-family-modal-inspector.md`).
Seams verified in `context/references/multipart-form-editor-surfaces.md`.

This WI is **editor UX only**. `PBody`/`model.Part` decode/encode/marshal and the
planner/wire path for every body kind are already complete and out of scope.

## 1. Scope

**In scope**
- Editable body sections in the request draft for the three non-raw body kinds:
  - `form_data` → KV-table editor (name/value/enabled), same machinery as
    Headers/Query/Params/Path (`KVRow`/`kv_*` family, `a.path_kv` precedent).
  - `multipart` → parts table (one row per `model.Part`) + inspector modal.
  - `file` → minimal path affordance + `f5` re-stat (see §6).
- Relaxation of `body_locked` (`tui/app.oxl:2369`) per body kind; raw `content`
  keeps its existing textarea path untouched.
- `draft_from_request` (`tui/coll.oxl:715-719`) replacement: per-kind editable
  views instead of the "(form_data body — edit in the request file)" placeholder.
- `draft_capture`/`draft_restore` carrying editor state (or re-deriving it).
- Tests under `tui/` covering the new bindings and write-back.

**Out of scope**
- Body-kind switching UI (no kind selector/cycle). The editor shows the kind
  loaded in the file; kind changes happen by editing the file. Corpus pins no
  switching affordance — v1 adds none (ADR-0075).
- Raw `content` body editor changes (textarea, body_ct selector, f3/f4).
- Transport, planner, model schema, or `.posting.yaml` decode/encode changes.
- Richer `file`-body affordances beyond path + stat hint (future WI).

## 2. UI surfaces and keybindings

### 2.1 `form_data` — KV table
Reuses the existing KV-row table verbatim: same columns (name/value/enabled
marker), same selection, same `kv_*` bindings already used for headers/query/
params (insert/add, `ctrl+r` toggle enabled, `ctrl+x` delete, reorder via
`kv_move`/`rows_move` plumbing → `alt+up`/`alt+down`, corpus §4.6/§4.7).
Row edits write through to `a.preq.body.form_data` entries (`model.KV`).

### 2.2 `multipart` — parts table
One row per `model.Part`. Corpus-verbatim bindings on the table:

| Key | Action |
|---|---|
| `insert` or `+ Add part` (same affordance as other tables' add) | Append a new part (defaults: `is_file=false`, `enabled=true`, empty name/value — spec pin) |
| `ctrl+r` | Toggle `enabled` on selected part |
| `ctrl+x` | Delete selected part (confirm precedent: match existing KV delete behavior — no extra confirm, spec pin) |
| `alt+up` / `alt+down` | Reorder part (existing `rows_move`/`kv_move` plumbing) |
| `enter` | Open inspector modal for selected part |
| `escape` | Close inspector / clear selection per existing table conventions |

Row display projection (spec pin — corpus names fields, not columns):
`name | type(Text/File) | value-or-path | [filename if set] | enabled marker`.
Disabled parts persist in the list but are marked not-sent, matching §4.6
"Disabled rows persist but aren't sent" and `model.Part.enabled` semantics.

### 2.3 Part inspector modal
Opens via `enter` on a parts-table row; closes via `escape` or `ctrl+x`-style
dismissal consistent with the modal framework (`push_modal`, `modal_bindings`,
`modal_action`, M-prefixed modal kinds in `types.oxl`). Fields, corpus order:

1. **Type** — Text/File tabs.
2. **name**
3. **value | path** (single field; its meaning follows the type tab)
4. **filename override** (optional; empty = none)
5. **content type** (per-part `content_type`; empty = unset, spec pin that empty
   is written as absent, not `""`)
6. **enabled** — boolean field.

Field navigation/editing uses the existing modal text-input machinery
(up/down between fields, typing edits). Spec pins where corpus is silent:

- Tab switching: `tab` / `shift+tab` cycles Text↔File (or the modal's existing
  segmented-control key if one exists — implementer picks the existing
  precedent; record choice in code comment). Switching tabs **clears the
  other field**: Text→File copies current value into `path` only if `file` is
  empty? — **no**: pin is simpler and safer — switching tabs clears
  `value`/`file` appropriately so the exactly-one-of invariant holds:
  - Text tab → `is_file=false`, `value` editable, `file` field cleared to "".
  - File tab → `is_file=true`, `file` editable, `value` cleared to "".
  - `filename`/`content_type`/`enabled`/`name` are preserved across tab
    switches.
- `f5` — re-stat the current `file` path: run `os.stat`, display
  `exists, size=N bytes` (or `missing`) in the inspector status line; does
  **not** mutate the part. On a Text part, `f5` is a no-op.
- `enter`/`escape` narrow-pane behavior (corpus §4.7): when the body pane is
  narrower than **50 columns** (spec pin — corpus gives no threshold), `enter`
  opens the inspector as a full-width overlay covering the body pane and
  `escape` returns to the table; on wider panes the inspector is a centered
  modal and `enter` inside a field commits that field (existing modal
  convention). On wide panes `enter` on the table still opens the inspector.
- Missing file (spec pin): `f5`/initial stat shows `missing`; the part is NOT
  disabled or removed by the editor. Send proceeds — the transport read error
  surfaces through the existing send-error path. The editor's job is honest
  display, not gating.
- New part added via `+ Add part` starts as a Text part with empty name/value;
  it is a valid `model.Part` (value set, file empty) so save never produces an
  invalid part. Deleting the last part leaves `has_multipart` semantics to
  `draft_to_request` (see §4).

### 2.4 `file` body kind
Corpus §5.2: `file`(path) + `content_type`. Minimal affordance (ADR-0075):
a single-line path input in the body pane plus the same `f5` re-stat hint
(`exists, size=N` / `missing`). Editing writes `a.preq.body.file` and
`a.preq.body.content_type`. No file-picker, no multipart-style parts — the
kind is one file path. Missing file: same pin as §2.3 — display hint only,
send error surfaces at transport.

## 3. Data contracts

- **Write-back model**: editors mutate `a.preq.body` **in place**. `PBody` is
  serializable and `draft_restore` re-derives editor state from it — no
  parallel draft struct (ADR-0075; simpler than the ADR-0072 lazy-rebuild
  precedent because there is no JVal problem).
- **Invariant — exactly one of `value|file`** on every `model.Part` at all
  times. The editor enforces this (tab switch clears the other field; new
  parts default to Text). `draft_to_request` must never emit a part violating
  it; if it somehow would, surface the existing decode/validation error rather
  than silently writing. Decoder already rejects violations at load.
- **`enabled`**: `false` persists in the file but the part/pair is not sent
  (corpus §4.6/§5.2). Editor toggles write `enabled` directly.
- **Empty-string fields**: optional fields (`filename`, per-part
  `content_type`, `file`'s path when unset) serialize as absent, matching
  `omitempty` marshal behavior — editor stores "" and relies on existing
  marshal, but must not introduce new non-empty defaults.
- **`content_type` fields are independent**: part `content_type` ≠ request
  `body.content_type` ≠ `body_ct` raw selector. Do not overload `body_ct`
  (4-slot json/text/xml/html enum is raw-content only).
- **Mutual exclusivity**: `content`/`form_data`/`multipart`/`file` remain
  exactly-one-of at the `PBody` level (decoder enforces >1 = parse error).
  Editors never create a second kind; since there is no kind switching, an
  editor only ever touches the kind that is loaded.

## 4. `body_locked` relaxation and draft plumbing

- `body_locked` (`tui/app.oxl:2369`) becomes **per-kind**:
  - `has_content` → unchanged (existing textarea path).
  - `has_form_data` → unlocked; keystrokes route to the KV table.
  - `has_multipart` → unlocked; keystrokes route to parts table / inspector.
  - `has_file` → unlocked; keystrokes route to path input.
  - No body / unknown → keep current locked/placeholder behavior.
- `draft_from_request` renders the per-kind view; the old
  "(… body — edit in the request file)" placeholder strings are removed for
  the three now-editable kinds (keep or remove for any residual case —
  implementer's call, note in PR).
- `draft_to_request` (`tui/coll.oxl:861-878` area): for editable kinds,
  serialize the mutated `a.preq.body` through the existing PBody marshal —
  i.e., stop treating non-`has_content` bodies as verbatim-locked. For
  `form_data`/`multipart`/`file` the draft IS `a.preq.body`; ensure
  `has_*` flags stay consistent (e.g., empty parts list → `has_multipart`
  handling pinned: spec pin — an empty `multipart`/`form_data` list keeps
  `has_multipart`/`has_form_data` true only if it was loaded that way;
  editors never flip `has_*` flags themselves; `draft_to_request` decides
  emptiness → unset, matching decode semantics that an empty list is still
  a declared kind. **Verify against `collection.oxl` decode tests before
  implementing** — if decode treats `multipart: []` as has_multipart, keep
  symmetric).
- `draft_capture`/`draft_restore`: capture parts-table selection index,
  inspector open state + field cursor, and file-body path-input cursor;
  restore re-derives row contents from `a.preq.body` (serializable — no
  JVal problem). Losing selection on restore is acceptable only if
  capture/restore genuinely round-trips within a session — pin: selection
  and inspector state MUST round-trip.

## 5. Pane / layout pins

- The body section of the request pane shows exactly one body view at a time,
  selected by the loaded kind (no tabs/switcher — §1 out of scope).
- `form_data`/`multipart`/`file` views occupy the same pane region the raw
  `content` textarea occupies today; no new top-level pane.
- Inspector modal and narrow-pane full-width overlay per §2.3 (50-col
  threshold, spec pin).
- Parts/form tables scroll and size like the existing KV tables (same row
  height, same selection chrome).

## 6. Error / edge cases

- Missing file path (file part or file body): `f5`/load shows `missing`;
  no editor-side block; transport error surfaces on send (spec pin).
- `f5` on Text part or file body with empty path: no-op.
- `ctrl+x` on empty table: no-op.
- Reorder at boundaries (`alt+up` on first row): no-op, matching `rows_move`.
- Very long names/paths: truncate with existing table ellipsis convention.
- `-F` curl-import produces multipart bodies (`curlexp.oxl:242`) — imported
  collections must open directly into the parts table with parts populated;
  this is the primary real-world exercise path.

## 7. Acceptance criteria (verify-checkable)

1. `oxl test ./tui` passes; new tests cover: form_data KV edit round-trip,
   multipart add/delete/reorder/toggle, inspector field edits, `f5` stat
   display, value|file invariant on tab switch, draft capture/restore
   round-trip, per-kind `body_locked` relaxation.
2. Loading a `.posting.yaml` with `body.form_data` renders an editable KV
   table (not the placeholder); edits save back as `form_data` KV pairs with
   `enabled:false` rows preserved.
3. Loading `body.multipart` renders one row per part with name/type/
   value-or-path/enabled; `insert`/`+ Add part` appends a valid Text part;
   `ctrl+x` deletes; `alt+up/down` reorders; `ctrl+r` toggles enabled.
4. `enter` on a part opens the inspector; editing name/value/path/filename/
   content_type/enabled and closing writes through to `a.preq.body` and the
   saved file. Switching Text↔File tabs never leaves both `value` and `file`
   set nor both empty.
5. `f5` in the inspector (File tab, non-empty path) displays exists+size or
   `missing`; missing file does not disable/remove the part.
6. `body.file` renders a path input; edits + `f5` behave per §2.4; saved
   file keeps `file` + `content_type` shape.
7. `body.content` behavior is byte-identical to before (textarea,
   `body_ct`, f3/f4, `body_locked` path unchanged).
8. Saving a request with edited form/multipart/file bodies produces YAML
   matching §5.2 schema (exactly-one-of body keys, part value|file
   exactly-one, `omitempty` respected — no `filename: ""` etc.).
9. `git grep` shows no new kind-switching UI affordance; corpus keybindings
   (`insert`, `ctrl+r`, `ctrl+x`, `alt+up/down`, `enter`, `escape`, `f5`)
   match §4.7 verbatim.
10. No changes under `core/`, `cli/` transport/planner, or model decode —
    diff confined to `tui/` (+ tests).
