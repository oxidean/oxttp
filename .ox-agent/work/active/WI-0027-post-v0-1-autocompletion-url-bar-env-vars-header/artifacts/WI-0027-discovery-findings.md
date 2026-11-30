# WI-0027 discovery findings — post-v0.1 autocompletion

Scope: URL-bar segment completion, env-var suggestions, header-name
suggestions, and file-path completion in the TUI (Posting parity).

## Evidence gathered

- Corpus pins (`docs/corpus/corpus-posting.md`):
  - §4.4 URL bar — `$` variable suggestions; URL segment autocomplete
    from collection URLs (`url_completion.go`): prefix tree by path
    segment, host case-insensitive, `MaxVisible` 8, fuzzy filter;
    suppressed in query/fragment and inside curl commands; file-path
    completion inside file-path fields (<=512 dir entries).
  - §4.6 KV tables — header-name suggestions while typing in the name
    column (`ui/kv_editor.go`).
  - §4.8 — shared suggestion-list key grammar `up/down enter escape`.
- Existing implementation seam (verified in source):
  - `tui/types.oxl:459-461` — `vsug_on`/`vsug_sel`/`vsug_pos` fields.
  - `tui/cfg.oxl:1735+` — `vsug_anchor_ok`, `vsug_names` (env names
    from every layer + session, `$`-anchored, prefix match),
    `vsug_maybe_open`, `vsug_dispatch`, `vsug_accept`.
  - `tui/app.oxl:1215` — dispatch gated on `vsug_on && focus == FUrl`;
    `tui/render.oxl:226+` — `render_vsug` draws the list.
  - Today the machinery is `$`-anchor + env-names + URL-bar only.
- Reference entry produced for later packets:
  `context/references/autocomplete-surfaces.md` (indexed via
  `ox-agent context index`).

## Findings / open questions for specify

1. One suggestion engine vs per-surface implementations — corpus pins
   identical key grammar everywhere; a single anchored-list widget
   (anchor kinds: `$`-var / url-segment / header-name / file-path) is
   the likely shape. ADR candidate.
2. URL-segment completion needs a different anchor (path-segment
   boundary) and a different source (collection tree URLs — prefix
   tree built once at open/refresh) than the env-var path.
3. Fuzzy filter semantics unpinned beyond "fuzzy filter" — decide
   subsequence vs substring; cite upstream `url_completion.go`.
4. Suppression rules are spec-critical: no suggestions inside `?`/`#`
   or while the bar holds a curl command.
5. File-path completion consumers span WI-0026 multipart fields,
   save-response path, environment file paths, gRPC proto/import
   paths — land a shared primitive early.
6. Whether `$` env-var suggestions extend beyond the URL bar (KV value
   cells, body editor) is unpinned — verify upstream scope.
7. `os` dir-listing surface in std needs verification for the
   file-path completion primitive (<=512 entries cap per corpus).

## Constraints honored

- Discovery/artifact task only — no product code modified.
- Stayed within packet context paths; durable findings live in
  `context/references/` and this artifact.
