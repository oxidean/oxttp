# Autocomplete surfaces (WI-0027 discovery)

Corpus pins: `docs/corpus/corpus-posting.md` §4.4 (URL bar), §4.6
(KV tables), §4.8 (text inputs), §4.5 sidebar note.

## Corpus contract

- **URL bar (§4.4)**: typing `$` triggers variable suggestions —
  ALREADY IMPLEMENTED (`vsug_*` in cfg.oxl: env names from every
  layer + session, prefix match, up/down/enter/escape).
- **URL segment autocomplete** (`url_completion.go`): collection-URL
  prefix tree by path segment, host case-insensitive, SUPPRESSED in
  query/fragment and inside curl commands; `MaxVisible` 8; fuzzy
  filter. NOT implemented.
- **Header-name suggestions while typing** (§4.6 KV tables): common
  header names suggested in the name column. NOT implemented.
- **File-path completion** (§4.8): inside file-path fields, ≤512 dir
  entries. NOT implemented — fields exist: gRPC proto `files`/
  `import_paths` KV lists, multipart `file` parts (WI-0026),
  save-response path, environment file paths.
- **Suggestion-list key grammar** (§4.8): `up/down` move, `enter`
  accept, `escape` dismiss — shared across all suggestion surfaces.

## oxttp seams

- Existing suggestion machinery to generalize: `vsug_on/vsug_sel/
  vsug_pos` (types.oxl:459-461), `vsug_names`/`vsug_maybe_open`/
  `vsug_dispatch`/`vsug_accept` (cfg.oxl:1732+, app.oxl:1214),
  `render_vsug` (render.oxl:226). It is URL-bar + `$`-anchor +
  env-names only — segment completion needs a different anchor
  (path-segment boundary, not `$`) and a different source (collection
  tree URLs, not env layers).
- Collection URL source: `a.coll` tree nodes carry request URLs —
  build the prefix tree at open/refresh, or scan lazily per keystroke
  (collections are small; corpus pins a prefix TREE so build once).
- Suppression rules are spec-critical: no suggestions inside
  query (`?`)/fragment (`#`) or while the bar holds a curl command
  (`enter` imports curl today — app.oxl begin_send path).
- KV name-column suggestions: hook the KV cell-edit commit path
  (`kv_editing`, cell text change) — suggestion list anchored to the
  name cell only, not value cells.
- File-path completion: `os` dir listing exists (check `os.read_dir`
  surface in std); cap 512 entries per corpus; anchor on `/`-or-`\`
  boundaries in the field text.
- Cross-WI dependency: WI-0026's multipart `file`/`filename` fields
  and `f5` re-stat are the first consumers of file-path completion —
  land the completion primitive in a shared spot (cfg.oxl vsug
  family or a new suggest.oxl) so WI-0026 can call it.

## Risks / decisions for specify

- One suggestion engine vs per-surface implementations: corpus pins
  identical key grammar everywhere — a single anchored-list widget
  (anchor kind: `$`-var / url-segment / header-name / file-path)
  avoids four divergent UIs. ADR candidate.
- Fuzzy filter semantics unpinned beyond "fuzzy filter" — decide
  subsequence-match vs substring; corpus cites upstream
  url_completion.go behavior.
- Performance: prefix tree rebuild on collection open/refresh vs
  per-keystroke scan — corpus pins tree; collection sizes are small
  either way.
- Env-var suggestions beyond URL bar: corpus §4.4 scopes `$`-suggest
  to the URL bar; whether KV value cells / body editor also get `$`
  suggestions is unpinned — check upstream scope in specify.
