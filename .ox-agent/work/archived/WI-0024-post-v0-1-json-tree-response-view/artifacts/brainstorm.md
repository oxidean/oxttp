# WI-0024 brainstorm — JSON tree response view

Corpus pins (§4.14 `response_json.go`): `ctrl+f`/`/` JSONPath filter, `escape`
clears filter, `y`/`c` copy value, `Y` copy JSONPath of node, `e` expand all,
`E` collapse all. Entry mode, node rendering format, default expand depth, and
large-body behavior are NOT pinned — decisions needed.

## Option A — auto tree for JSON bodies, toggle to text (recommended)

Body tab detects `application/json` (or `+json`) content-type / parseable JSON
and renders the tree by default; a key toggles back to the text view (and
`f2`-style cycle where image preview lands later). Matches "JSON tree" being
a *view* of the same body rather than a separate tab; upstream names it a
response widget sibling to response_text.

- Pros: discoverable, zero extra tabs, corpus lists it under response widgets
  not panel tabs; text view stays one key away.
- Cons: needs a view-mode field on RDraft + render branch; auto-detection edge
  cases (JSON-looking text/plain, broken JSON → fall back to text).

## Option B — explicit toggle key only

Tree never auto-activates; a dedicated key (e.g. `f5` or `t`) swaps the body
pane into tree mode when the body parses as JSON, else toast.

- Pros: smallest change, no detection heuristics, user opts in.
- Cons: undiscoverable; corpus gives no key — we'd be inventing surface anyway.

## Option C — separate "Tree" response tab

Add a fifth resp tab shown only for JSON bodies.

- Pros: clean state isolation (own scroll/filter/expand state).
- Cons: changes `resp_tabs()` shape (gRPC Messages tab already overloads it);
  corpus tab list is Body/Headers/Cookies/Trailers-or-Cookies/Trace/Messages —
  a Tree tab deviates from pinned layout.

## DOM + filter reuse (orthogonal, recommended regardless)

- `core/capture/jval.oxl` `JVal` is a parent/child/sibling JSON DOM built for
  captures — ideal for tree nodes (path tracking, ordered children). tui
  already imports `core/capture` (`capture_values` in coll.oxl).
- Filter: corpus pins JSONPath — `capture.parse_path`/`jq_eval` exist but are
  package-private; spec should add a small exported entry (e.g.
  `capture.jsonpath_matches(root, query) -> []JPath`) rather than a second
  engine. Alternative `std/encoding/json` `json.Json` lacks parent links —
  rejected.

## Open questions for specify

- Default expand depth (upstream unpinned — propose: expand root + first level,
  deeper collapsed; scalar leaves always visible).
- Node line format (undecision: `▸ key: value`, type badges, string quoting).
- Filter semantics: highlight matches vs filter-to-matches (upstream
  `response_json.go` behavior unknown from corpus — propose highlight +
  auto-expand ancestors; spec must pick and note the deviation risk).
- Size caps: reuse 64 MB body cap; tree build on huge JSON needs a node cap
  (propose ~100k nodes → degrade to text with toast).
- Interaction with `resp_view` TextView: tree is a new widget struct (not
  TextView lines) — render branch keyed on a `resp_tree` mode flag.
