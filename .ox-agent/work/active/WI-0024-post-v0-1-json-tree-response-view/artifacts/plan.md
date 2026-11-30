# WI-0024 plan — JSON tree response view

Spec: `artifacts/spec.md`. ADRs: 0071 (DOM/filter/entry/caps), 0072
(mode flag + key collision). Corpus: §4.14 `response_json.go`.

## P1 — capture exports (core/capture)

- `jval.oxl`: add `parse_json(text) -> [own JVal, err]` wrapping `jparse`.
- `capture.oxl`: add `eval_jsonpath(root: ref JVal, query: str)
  -> [[]JPath, err]` (parse_path + jq_eval from jpath_root; document-order,
  dedup via jpath_deep_eq) and `jpath_str(root: ref JVal, p: JPath) -> str`
  (`$.a.b[0]` form; member names needing quotes emit `["name"]`).
- Tests (`jval_test.oxl`/`capture_test.oxl` style): parse kinds/order/
  dup keys; eval `$`, `$.a`, `$..b`, `[?()]`-free subset the engine
  supports, index steps; jpath_str round-trip cases.
- Gate: `oxl test ./core/capture`.

## P2 — tree model + flatten (tui/tree.oxl, types.oxl)

- `JNode`/`JTree` structs per spec; `tree_build(root: own JVal) -> own JTree`
  with node cap (100k → return nil + flag for caller toast).
- `tree_flatten(t: mut JTree)` — single pass honoring `expanded` ([]JPath):
  root + depth≤1 expanded initially; produces `rows: []JNode`.
- `tree_expand/toggle/collapse_all/parent_path` helpers; `tree_apply_filter`
  — eval query → hits; auto-expand ancestors of hits; mark
  `filter_hits`; invalid query → `filter_bad`.
- Tests (tree_test.oxl): flatten shape/kinds/depth, expand/collapse
  transitions, cap fallback, filter hit set + ancestor expansion,
  jpath_str copy-path output.

## P3 — response integration (tui/app.oxl, coll.oxl, types.oxl)

- `RDraft` += `resp_tree: bool`, `tree: own JTree`; draft save/restore
  drops tree (rebuild lazily — document).
- `install_resp`: after body lands, if kind is HTTP/graphql and
  `capture.parse_json(resp_body)` succeeds → build tree, `resp_tree=true`;
  else text mode. Non-JSON content-type with parseable body: still tree
  (parse wins — corpus doesn't pin CT gate; note in code comment).
- `f2` handler: cycle text→tree→text; tree leg rebuilds from `resp_body`
  if `a.tree == nil`; non-JSON → degrade toast.
- Gate: `oxl build ./tui` (+ targeted tests where feasible locally).

## P4 — keys, filter modal, render (app.oxl, render.oxl, keymap paths)

- Body-tab dispatch: when `resp_tree`, `tv-search` opens MSearch with
  JSONPath semantics (query → `tree_apply_filter` on commit; invalid →
  toast); `escape` clears filter; tree nav keys per spec (arrows/hjkl,
  enter/right expand, left/h collapse-or-parent, home/end/G, pgup/pgdn,
  e/E expand/collapse all, y/c degrade, Y copy JSONPath via
  `capture.jpath_str` → clipboard degrade toast? — Y copies path text;
  clipboard unavailable → toast shows the path? NO: keep degrade
  consistent — toast "clipboard unavailable" like other copy actions).
- `render.oxl`: Body-tab branch paints `tree.rows` windowed; indent
  guides, ▸/▾ markers, key names, scalar previews, hit highlighting via
  theme search slot.
- Tests: dispatch-level tests mirroring send_test patterns (mode flag,
  filter commit, expand/collapse actions, render smoke via existing
  render_test helpers).

## P5 — closeout

- `oxl test ./core/capture` green; `oxl build ./tui` green; tui suite on CI.
- parity-matrix §4: JSON tree residual → done (approximation noted);
  oxttp#30 comment update.
- Full gate: core packages + cli + tui build.

## Risks

- tui test compile ~38 GiB may exceed local WSL — CI covers; keep tests
  in tree_test.oxl + send_test.oxl additions modest.
- JPath `node` annotation is eval-local — `jpath_str`/`jpath_deep_eq`
  must not rely on it persisting; use step-walks.
- Filter auto-expand could explode rows on `$..x` — cap visible expansion
  same node cap.
