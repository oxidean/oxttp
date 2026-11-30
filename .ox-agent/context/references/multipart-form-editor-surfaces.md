# Multipart/form body editor surfaces (WI-0026 discovery)

Corpus pins: `docs/corpus/corpus-posting.md` §4.7 (`ui/smart_input.go`,
`multipart.go`) + §5.2 `body` row (collection.oxl:333 area of corpus).

## Corpus contract (§4.7)

- Raw body: syntax-highlighted textarea, JSON/Text/XML/HTML
  content-type selector, smart bracket/quote pairing, auto-indent,
  `f3` pager / `f4` editor. (Raw `content` bodies already have this —
  WI-0026 is the form/multipart side.)
- Multipart: part list + inspector.
  - `insert` / `+ Add part`, `ctrl+r` toggle enabled, `ctrl+x` delete,
    `alt+up/down` reorder.
  - Inspector fields: type (Text/File tabs), name, value/path,
    filename override, content type, enabled.
  - `f5` re-stats file path; `enter`/`escape` for narrow-pane
    full-width inspector.
- Form data (`form_data` KV list): corpus groups it under the body
  editor surface; wire shape = `application/x-www-form-urlencoded`
  pairs — same KV-row UX as headers/params is the natural fit.

## Model (already complete — no schema work)

`core/collection/collection.oxl`:
- `PBody{content, has_content, form_data: []model.KV, has_form_data,
  multipart: []model.Part, has_multipart, file, has_file,
  content_type}` — decode/encode/marshal all handle every kind
  (decode_src tests cover part validation: value|file exactly-one,
  enabled flag, is_file).
- `model.Part{name, value, file, filename, content_type, enabled,
  is_file}` (model.oxl:20).
- Planner/wire path already sends all kinds — this WI is editor UX
  only, zero transport work.

## oxttp seams (current state)

- `tui/coll.oxl:715-719` — `draft_from_request` renders
  form_data/multipart/file bodies as a placeholder text view
  ("(form_data body — edit in the request file)").
- `tui/coll.oxl:861-878` + `tui/app.oxl:2369` (`body_locked`) —
  `draft_to_request` keeps the loaded `PBody` block verbatim for
  non-`has_content` bodies; keystrokes can't edit the placeholder.
  The write-back seam is `a.preq.body` — editors mutate it (or a
  parallel draft structure) and `locked` must be relaxed per-kind.
- Reusable widgets: `KVRow`/`kv_*` action family already drives
  Headers/Query/Params/Path/Auth tables (app.oxl:593-… bindings,
  `a.path_kv`, header KV) — form_data rows map 1:1 (name/value/
  enabled). Multipart needs a part LIST (rows = parts) + inspector
  modal — modal framework exists (`push_modal`, `modal_bindings`,
  `modal_action`, M-prefixed modal kinds in types.oxl).
- `body_ct` selector is a 4-slot enum (json/text/xml/html) for raw
  content only — form/multipart have their own content_type fields
  per part / fixed form CT; don't overload body_ct.
- Draft/preview: `draft_capture`/`draft_restore` must carry new editor
  state (multipart selection, inspector draft) or re-derive from
  `a.preq.body` on restore — ADR-0072 lazy-rebuild precedent applies
  (JVal wasn't serializable; PBody IS serializable so direct restore
  is simpler).

## Risks / decisions for specify

- Part reorder (`alt+up/down`) needs list-move plumbing — check
  existing `rows_move`/KV reorder precedents.
- File parts: `file` path + `filename` override + `content_type` +
  `f5` re-stat (os.stat for size/exists → enabled/validity hint).
- Exactly-one-of `value|file` invariant must be enforced in the
  editor (decoder rejects violations at load; editor must not write
  invalid states — or must surface the decode error on save).
- form_data vs multipart vs file are mutually exclusive body kinds —
  switching kind in the editor needs a kind selector or separate
  affordance (corpus doesn't pin one explicitly; check upstream
  smart_input.go behavior via corpus notes).
- `-F` curl-import already maps to multipart (curlexp.oxl:242) —
  imported collections will exercise this editor immediately.
