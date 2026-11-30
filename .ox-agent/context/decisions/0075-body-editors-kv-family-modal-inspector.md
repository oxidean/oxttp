# ADR-0075 — Request-body editors: KV-family extension + modal part inspector

- Status: accepted
- Date: 2026-11-30
- Work item: WI-0026 (post-v0.1 widget wave, oxttp#30)

## Context

Corpus §4.7/§5.2 pins the editor surface: `form_data` is a KV list
(name/value/enabled → `application/x-www-form-urlencoded`) and
`multipart` is a part list plus inspector (insert/`+ Add part`,
`ctrl+r` enable toggle, `ctrl+x` delete, `alt+up/down` reorder;
inspector fields = type tabs, name, value|path, filename override,
content type, enabled; `f5` re-stats the file path). The model and
wire path are already complete — `PBody`/`model.Part` decode, encode,
and marshal every body kind — so this WI is editor UX only.

Alternatives from brainstorm: (A) extend the existing KV-table family
with a parts table + modal inspector (recommended); (B) one unified
body-editor modal with a kind switcher; (C) phase form_data first and
defer multipart. B deviates from the corpus (no kind-switching
affordance is pinned) and duplicates the existing raw-body surface; C
splits the corpus-named feature and saves little since the part list +
inspector is the bulk of the work.

## Decision

Extend the KV-table family rather than build a parallel editor:

- `form_data` maps 1:1 onto the existing KV machinery (name/value/
  enabled — same shape as headers/query/params).
- `multipart` gets a parts table reusing the same row/selection/move
  machinery (one row per `model.Part`) plus an inspector as a modal —
  the modal framework already carries inspector-style forms, and
  `kv_move`/`rows_move` already provide the corpus `alt+up/down`
  reorder plumbing.
- Editors mutate `a.preq.body` **in place** — `PBody` is serializable
  and `draft_restore` re-derives, so no parallel draft struct (simpler
  than the ADR-0072 lazy-rebuild precedent; there is no JVal problem).
- `body_locked` relaxes **per kind**: `content` keeps the existing
  textarea path; `form_data`/`multipart`/`file` become editable. The
  `file` body kind gets a path affordance with `f5` re-stat (size/
  exists surfaced as a validity hint); missing-file behavior is pinned
  in the spec.
- **No body-kind switching** in v1 — the editor shows the loaded kind;
  kind changes happen via file edit. Corpus-faithful, zero deviation.
- The editor enforces the exactly-one-of `value|file` invariant on
  `model.Part` — switching Text/File tabs clears the other field —
  rather than surfacing decode errors on save.

## Consequences

- Largest reuse of proven widgets; smallest diff; corpus keymap lands
  verbatim against existing binding precedents.
- The only genuinely new UI is the part inspector modal; table +
  inspector must stay in sync (spec pins the write path).
- Kind switching and richer `file`-body affordances stay out of scope
  — a future WI can revisit if corpus notes pin them.
