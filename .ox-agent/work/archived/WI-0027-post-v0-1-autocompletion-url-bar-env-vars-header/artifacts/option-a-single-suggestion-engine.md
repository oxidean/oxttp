# Option A — Single generalized suggestion engine

Refactor the existing `vsug_*` family (tui/types.oxl:459-461,
tui/cfg.oxl:1734-1860, tui/render.oxl:226) into one suggestion engine
driven by a provider descriptor:

- **Anchor kinds**: `$`-var (existing, URL bar only), url-segment
  (URL bar, path-segment boundary, suppressed in query/fragment/curl),
  header-name (KV name cell only), file-path (file-path fields, `/` or
  `\` boundary, <=512 dir entries).
- **Provider interface**: each surface supplies `anchor_ok`,
  `prefix()`, `candidates(prefix) -> []Suggestion`, `accept(sel)` —
  the engine owns open/close/sel/pos state, `up/down/enter/escape`
  dispatch (corpus §4.8 pins identical grammar everywhere), and
  `render_vsug`.
- **Sources**: env layers (existing `vsug_names`), collection-URL
  prefix tree (built once at collection open/refresh — corpus pins a
  prefix tree, host case-insensitive, `MaxVisible` 8), static header
  name table, `os` dir listing.
- **Field plumbing**: engine must anchor to arbitrary text fields —
  URL bar (`a.url`), KV name cells (`kv_editing` path), multipart /
  inspector fields — which today only the URL bar wires. This is the
  largest structural change: suggestion state moves from
  `a.url`-centric to field-agnostic.

## Tradeoffs

- **For**: corpus pins one key grammar and one visual list for every
  surface; one render/dispatch path guarantees they never diverge;
  suppression rules (query/fragment/curl) live in one place; future
  surfaces (gRPC method field re-list, body `$` suggests if specify
  scopes them) plug in as providers.
- **Against**: refactors code that already works ($-var suggestions
  ship today); the provider abstraction must cover four very different
  sources (live prefix tree vs static table vs filesystem scan vs env
  layers); field-agnostic anchoring touches the KV editor and text
  input paths — highest blast radius of the three options; risk of
  over-abstraction if some providers never share behavior.

## Open questions

- Does `$`-suggest extend beyond the URL bar (KV value cells, body
  editor)? Corpus §4.4 scopes it to the URL bar; upstream scope needs
  checking in specify.
- Fuzzy semantics for url-segment: corpus says "fuzzy filter" only —
  subsequence vs substring must be pinned (upstream
  `url_completion.go` behavior is the cited reference).
