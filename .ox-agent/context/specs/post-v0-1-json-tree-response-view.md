# WI-0024 spec — JSON tree response view

## Intent

Implement the corpus §4.14 `response_json.go` widget: a collapsible JSON
tree over response bodies with a JSONPath filter, replacing the
`degrade("JSON tree lands S10 with responses")` stubs. Tracked under
oxttp#30; ADR-0071 fixes the DOM, filter-engine, entry-mode, and cap
decisions.

## Scope

In scope: JSON response bodies on the Body tab (HTTP kinds incl.
graphql; gRPC/ws stream bodies stay on the Messages log path — a JSON
body there is out of scope). Out of scope: request-side JSON editing,
tree views for non-JSON bodies, clipboard export beyond the existing
degraded copy actions (copy keys stay degraded — no oxl clipboard API).

## Contracts

### core/capture — new exported entries (jval.oxl / capture.oxl)

- `parse_json(text: str) -> [own JVal, err]` — wraps private `jparse`;
  complete-document parse, "invalid JSON" errors.
- `eval_jsonpath(root: ref JVal, query: str) -> [[]JPath, err]` — wraps
  `parse_path` + `jq_eval` from `jpath_root(root)`; returns matching
  paths in document order, deduped. Errors surface the parser's
  message. This is the tree filter's engine — no second JSONPath impl.
- `jpath_str(root: ref JVal, p: JPath) -> str` — renders a JPath as
  upstream-style `$.a.b[0]` for the `Y` copy-path action (bracket
  indices, dot names; names needing quotes use `["..."]`).
- Node cap enforced by the caller (tui), not capture.

### tui — widget state (types.oxl / app.oxl / render.oxl / new tree.oxl)

- `RDraft` gains `resp_tree: bool` (body-view mode: false = text
  TextView, true = JSON tree) and `tree: own JTree` (nil when not in
  tree mode or body unparseable).
- `JTree` (new struct in types.oxl or tree.oxl): `root: own JVal`
  (borrowed parse result — actually owned by the tree), `rows: []JNode`
  flattened visible rows, `sel: int`, `top: int`, `expanded: []JPath`
  (expanded container paths), `filter: str`, `filter_hits: []JPath`,
  `filter_bad: bool` (last query failed to parse → toast once).
- `JNode` row: `{path: JPath, depth: int, key: str, kind: int,
  preview: str, has_children: bool, is_last: bool}` — flattened from
  JVal honoring `expanded`; scalars always leaf rows.
- Entry: when a response completes (`install_resp` path) and the
  request kind is HTTP/graphql and the body parses as JSON, set
  `resp_tree = true` and build the tree; parse failure or non-JSON
  keeps text mode. `resp.prettify_json` does not gate the tree (it
  governs text indentation only).
- Toggle: `f2` cycles body view text → tree → (image later, WI-0025);
  in v1 of this WI `f2` toggles text↔tree and toasts when the body
  isn't JSON. Existing `image-toggle` degrade stub is replaced by the
  mode cycle; WI-0025 extends the cycle.
- Keys in tree mode (Body tab focus): corpus-pinned `ctrl+f`/`/` open
  the filter input (reuse MSearch modal machinery — `resp_search`
  LineEdit doubles as the query field; mode flag decides text-search
  vs JSONPath semantics), `escape` clears filter then exits modal,
  `up/k down/j` move selection (auto-scroll), `enter`/`right/l` expand
  node, `left/h` collapse node (or jump to parent), `y`/`c` copy node
  value (degrade toast — no clipboard), `Y` copy JSONPath, `e` expand
  all, `E` collapse all, `home/g end/G` first/last, `pgup/pgdn` page.
  `n`/`N` are unused in tree mode (they belong to text search).
- Render: `render.oxl` Body-tab branch — when `resp_tree` and
  `a.tree != nil`, paint `tree.rows` windowed by `top`/`vis_h` with
  indent guides (`depth * 2` cols), `▸`/`▾` expand markers on
  containers, key names, type-tinted scalars (reuse theme slots —
  string/number/bool/null colors if defined, else default text).
- Filter semantics (ADR-0071 approximation): valid query → matching
  JPaths stored; rows whose path is a match OR an ancestor/descendant
  of a match render highlighted (theme search-hit slot); non-matching
  subtrees collapse unless they contain a match (auto-expand
  ancestors). Invalid query → `filter_bad` toast "invalid JSONPath".
  Empty filter → normal tree.
- Defaults: root expanded; depth ≤ 1 expanded (root's children
  visible, grandchildren collapsed); node cap 100_000 — exceeded →
  fall back to text mode + toast.
- Copy actions stay degraded (`clipboard copy — no clipboard API in
  std`) — consistent with text mode.

### Tests

- capture: `parse_json` round-trips kinds/order/duplicate keys;
  `eval_jsonpath` returns expected paths for `$`, `$.a`, `$..b`,
  `[?(...)]` filters, indices; `jpath_str` formatting cases.
- tui: tree build from JSON body (kinds, depth, expand/collapse
  state), filter parse + highlight set, invalid filter toast,
  non-JSON body stays text, toggle f2, mode survives tab switch
  (RDraft draft/restore carries tree state or rebuilds — spec:
  rebuild on restore since JVal isn't draft-serializable; document).

## Acceptance criteria

- A1: JSON response body renders as a collapsible tree on the Body
  tab without extra config; non-JSON bodies unchanged.
- A2: All corpus-pinned keys behave as specified above; degrade toasts
  only where the platform lacks the API (clipboard).
- A3: `/`-filter accepts the JSONPath subset capture already supports;
  invalid input toasts, never crashes.
- A4: 100k-node cap falls back to text with toast; no O(n²) flatten
  (flatten is single-pass over visible rows).
- A5: `oxl test ./core/capture` and `oxl build ./tui` green; tui test
  leg green on CI (local compile may exceed WSL memory — CI covers).
- A6: parity-matrix §4 row updated: JSON tree residual removed,
  approximation noted.
