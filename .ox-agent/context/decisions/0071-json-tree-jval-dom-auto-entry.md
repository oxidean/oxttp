# ADR-0071 — JSON tree response view: JVal DOM reuse, auto-detect entry

- Status: accepted
- Date: 2026-11-30
- Work item: WI-0024 (post-v0.1 widget wave, oxttp#30)

## Context

Corpus §4.14 pins the JSON tree's key surface (`ctrl+f`/`/` JSONPath
filter, `escape` clear, `y`/`c` copy value, `Y` copy JSONPath, `e`/`E`
expand/collapse all) but leaves entry mode, node format, default expand
depth, filter semantics, and size caps unpinned. Two JSON DOMs exist in
the repo: `std/encoding/json` `json.Json` (used by cfg/imports) and
`core/capture/jval.oxl` `JVal` (parent/child/sibling links, built for
response captures). The corpus filter language is JSONPath, and
`core/capture` already implements it (`parse_path`/`jq_eval`).

## Decision

1. **DOM**: build the tree over `core/capture`'s `JVal`, not
   `std/encoding/json`. JVal's linked structure maps directly onto
   tree nodes and keeps one JSON engine in the repo; `json.Json` has
   no parent links and would need a parallel path-tracking layer.
2. **Filter**: expose a small public entry in `core/capture` (e.g.
   evaluate a JSONPath query to matching `JPath`s) rather than writing
   a second JSONPath engine. Filter semantics — highlight matches +
   auto-expand ancestors — are an approximation; corpus does not pin
   whether upstream isolates or highlights, so the spec records this
   as an unpinned deviation.
3. **Entry mode**: the Body tab auto-renders the tree when the response
   body parses as JSON (content-type `application/json`/`+json`, or
   parseable JSON body), with a toggle back to the text view. A separate
   response tab was rejected — it deviates from the corpus-pinned tab
   layout (Body/Headers/Cookies/Trace/Messages). Explicit-toggle-only
   was rejected as undiscoverable.
4. **Caps**: tree build is node-capped (~100k nodes); beyond that the
   body falls back to the text view with a toast. Bodies already pass
   the 64 MB transport cap.

## Consequences

- `core/capture` gains one exported JSONPath-eval entry; its engine
  stays the single implementation.
- `tui` gains a tree widget struct + a body-view mode flag on `RDraft`;
  render branches on it. `f2` image-toggle (WI-0025) must compose with
  the same mode flag later — spec orders the modes.
- Unpinned surfaces (expand depth, node glyphs, filter highlight vs
  isolate) are spec decisions flagged as approximations in the parity
  matrix, not silent deviations.
