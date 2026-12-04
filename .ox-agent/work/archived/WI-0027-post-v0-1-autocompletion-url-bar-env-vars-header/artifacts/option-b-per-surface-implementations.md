# Option B — Per-surface suggestion implementations

Keep the existing `vsug_*` engine untouched for `$`-var suggestions in
the URL bar. Add three independent implementations:

1. **URL-segment completion** — a second URL-bar suggestion state
   (`vsug2_*` or parallel fields) sharing the same render position and
   key dispatch, but with its own anchor (path-segment boundary),
   suppression rules (query/fragment/curl command), prefix-tree
   candidates, fuzzy filter, `MaxVisible` 8.
2. **Header-name suggestions** — KV-editor-local state hooked into the
   `kv_editing` cell-edit path; name column only; static/common-name
   table; own up/down/enter/escape handling inside the KV key loop.
3. **File-path completion** — a shared-ish helper (dir listing +
   <=512 cap + anchor scan) callable from each file-path field
   (multipart `file` parts from WI-0026, gRPC `files`/`import_paths`,
   save-response path, env file paths), but each field wires its own
   suggestion UI.

## Tradeoffs

- **For**: smallest diff per surface; no refactor of working code;
  each implementation can match its surface's specifics (KV cell
  geometry, inspector layout) without a generalized abstraction;
  incremental delivery — each surface ships independently.
- **Against**: corpus pins identical key grammar and list behavior
  across surfaces, but four state machines + render paths make
  divergence likely over time; suppression/anchor logic duplicated
  (esp. two URL-bar engines that must not fight over the same keys —
  `$`-anchor vs segment-anchor precedence needs a rule); file-path
  "shared helper" still needs per-field UI wiring, so the
  cross-WI-0026 reuse benefit is partial; worst long-term maintenance
  shape.

## Open questions

- URL-bar precedence: when both `$`-var and segment suggestions could
  apply (e.g. `$VAR/api/...`), which wins? Corpus doesn't pin it —
  specify must decide (likely `$`-anchor takes precedence while its
  list is open, segment suggestions only when no `$` list is live).
- Header-name candidate source: corpus says "common header names" —
  is the table curated static, derived from collection usage, or both?
