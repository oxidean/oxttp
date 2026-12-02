# ADR-0077 — Body-editor UX pins for corpus-silent details (WI-0026)

- Status: accepted
- Date: 2026-11-30
- Work item: WI-0026 (post-v0-1 widget wave, oxttp#30)
- Supersedes: none — extends ADR-0075 (editor architecture) with the
  spec-level pins the corpus leaves open.

## Context

ADR-0075 fixed the editor architecture (KV-family extension + modal
inspector, in-place mutation, no kind switching). The WI-0026 spec then
had to pin behaviors corpus §4.7/§5.2 names but does not quantify —
thresholds, empty-state semantics, and confirm policy. Recording them
once keeps the spec and any future editor work consistent.

## Decision

Corpus-silent pins, all spec-level (no corpus deviation — the corpus
is silent, so these are oxttp choices):

- **Narrow-pane inspector threshold: 50 columns.** Below 50 cols the
  part inspector renders full-width overlay; at/above it renders as a
  modal. `enter`/`escape` toggle per corpus §4.7.
- **Tab cycling**: `tab`/`shift+tab` cycle inspector fields
  (type tabs → name → value|path → filename → content type →
  enabled); `up/down` move between parts-table rows.
- **Part defaults on `insert`/`+ Add part`**: `is_file=false`,
  `enabled=true`, empty name/value.
- **`ctrl+x` delete: no confirm** — matches existing KV-table delete
  behavior; corpus pins no confirm affordance.
- **Row display projection**: parts table shows name + value-or-path
  summary + enabled marker; the full field set lives in the inspector.
- **Missing file**: `f5` re-stat (and initial stat) shows a `missing`
  display hint only — the part is never auto-disabled; the transport
  error surfaces on send.
- **Text/File tab switch clears the other field** — the
  exactly-one-of `value|file` invariant is enforced editor-side
  (decoder already rejects violations at load).
- **Empty body-kind lists**: an empty `multipart`/`form_data` list
  keeps the add affordance visible; no special empty-state pane.
- **`file` body kind**: path input + `f5` stat only (ADR-0075); no
  content editor.

## Consequences

- Spec pins are durable: a future editor rework or corpus update can
  supersede this ADR rather than re-derive the choices.
- The 50-col threshold and no-confirm delete are the two pins most
  likely to be second-guessed — both are marked spec pins in
  `artifacts/spec.md` for traceability.
