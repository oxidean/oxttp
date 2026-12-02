# WI-0026 brainstorm — multipart/form request-body editors

Corpus pins (`docs/corpus/corpus-posting.md` section 4.7 `smart_input.go`/`multipart.go`
+ section 5.2 `body` row): multipart = part list + inspector; `insert`/`+ Add part`,
`ctrl+r` toggle enabled, `ctrl+x` delete, `alt+up/down` reorder; inspector
fields = type (Text/File tabs), name, value/path, filename override, content
type, enabled; `f5` re-stats file path; `enter`/`escape` full-width inspector
on narrow panes. `form_data` is a KV list mapping to `application/x-www-form-urlencoded`.
Body kinds (`content`, `form_data`, `multipart`, `file`) are mutually exclusive.

Discovery facts (`context/references/multipart-form-editor-surfaces.md`):
model + wire path are COMPLETE — `PBody`/`model.Part` decode/encode/marshal all
kinds with exactly-one-of `value|file` validation. This WI is editor UX only.
Current state: `draft_from_request` (tui/coll.oxl:715-719) renders non-content
bodies as a locked placeholder; `body_locked` (tui/app.oxl:2369) +
`draft_to_request` keep the loaded block verbatim. Reusable seams:
KVRow/kv_* table family (Headers/Query/Params/Path), modal framework
(push_modal/modal_bindings/modal_action), `kv_move` (app.oxl:1898) and
`rows_move` (app.oxl:2159) already provide reorder plumbing.

## Option A — extend KV-table family + inspector modal (recommended)

form_data maps 1:1 onto the existing KV machinery (name/value/enabled — same
shape as headers). Multipart gets a parts table reusing the same row/selection/
move machinery (one row per `model.Part`), plus an inspector as a modal
(Text/File tab, name, value|path, filename, content_type, enabled, f5 re-stat).
Editors mutate `a.preq.body` directly; `body_locked` relaxes per-kind.

- Pros: maximal reuse of proven widgets and keybindings; reorder is free
  (`kv_move`/`rows_move` exist); modal framework already carries inspector-style
  forms; smallest diff; keeps corpus keymap verbatim (`insert`, `ctrl+r`,
  `ctrl+x`, `alt+up/down` all have existing binding precedents).
- Cons: multipart rows are richer than KV (value|file duality, filename,
  per-part CT) — the KV table needs either a per-kind column projection or a
  parallel part-row type; two editors (table + modal) must stay in sync.
- Open: does the part list live in the same pane as the raw `content`
  textarea, or a dedicated body section? Spec must pin pane layout.

## Option B — single unified body-editor surface

One modal/screen owns ALL body kinds: raw textarea, form_data KV, multipart
parts, file path — with a kind switcher (segmented control or cycle key)
inside it.

- Pros: one mental model; kind switching is explicit and discoverable; avoids
  "which editor am I in" ambiguity when a request has `content` today and the
  user wants `multipart`.
- Cons: corpus does NOT pin a kind-switching affordance — building one is a
  deviation risk against corpus fidelity; raw-body editing already exists
  elsewhere in the app (textarea + body_ct), so this duplicates that surface
  inside a modal; largest scope.
- Note: `-F` curl-import already produces multipart bodies
  (curlexp.oxl:242) — imported collections exercise whichever editor ships.

## Option C — phased: form_data first, multipart deferred

Ship form_data via the KV table now (trivial 1:1 reuse), park multipart part
list + inspector for a follow-up WI.

- Pros: smallest possible increment; form_data alone unblocks
  `application/x-www-form-urlencoded` editing, the more common case.
- Cons: multipart is the corpus-named feature (the WI title leads with it);
  splitting leaves a half-done body editor and a second planning pass; the
  part-list + inspector is the bulk of the work anyway, so the saving is
  modest. Slicing-order ADR-0008 favors coherent slices over micro-slices.

## Orthogonal decisions for specify/ADR

- **Body-kind switching**: corpus is silent. Candidates: (a) no switching —
  editor shows whatever kind is loaded, kind change only via file edit
  (corpus-faithful, zero deviation); (b) explicit kind menu (deviation,
  needs ADR callout); (c) infer-and-offer on empty body. Recommend (a) for
  v1 unless corpus notes pin otherwise — check upstream `smart_input.go`
  notes in corpus before deciding.
- **Write-back model**: mutate `a.preq.body` in place vs parallel draft
  struct. Discovery notes PBody IS serializable, so direct mutation +
  `draft_restore` re-derive is simplest (ADR-0072 lazy-rebuild precedent, but
  simpler since there is no JVal problem). Recommend in-place mutation.
- **body_locked relaxation**: gate per-kind — `content` keeps the existing
  textarea path; form_data/multipart/file become editable; `file` body kind
  needs its own affordance (path input, maybe f5 stat) or stays read-only
  with a note — corpus pins `file` only as content_type+path in section 5.2,
  editor UX unpinned.
- **Inspector layout**: modal (recommended — framework exists) vs inline
  pane expansion; `enter`/`escape` narrow-pane behavior must be pinned.
- **value|file invariant**: editor must never write a Part with both/neither
  set; switching Text/File tab clears the other field. Decoder rejects
  violations at load — editor-side enforcement is cheaper than surfacing
  decode errors on save.
- **f5 re-stat**: needs os.stat on the file path to surface size/exists as
  an enabled/validity hint in the inspector; behavior on missing file needs
  a pin (disable part? warn?).

## Recommendation

Option A. It reuses the KV/modal/move machinery the codebase already proved,
matches the corpus keymap verbatim, and confines the only genuinely new UI
to the part inspector. Revisit kind-switching and `file`-body affordances in
specify against corpus notes; file an ADR if a deviation is chosen.
