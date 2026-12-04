# WI-0027 spec — post-v0.1 autocompletion (URL bar, env vars, headers, file paths)

Direction: ADR-0076 — phased provider-based suggestion core. Corpus pins:
`docs/corpus/corpus-posting.md` §4.4 (URL bar), §4.6 (KV tables), §4.8
(shared suggestion key grammar). Verified seams:
`.ox-agent/context/references/autocomplete-surfaces.md`.

## Scope

**In:**

- Generalize the `vsug_*` family into a field-agnostic suggestion session
  with a provider registry (Phase 1).
- URL-segment completion provider in the URL bar (Phase 2).
- Header-name completion provider in the Headers KV name cell (Phase 3).
- File-path completion provider over a capped directory listing (Phase 4).

**Out:**

- `$`-var suggestions anywhere except the URL bar (corpus §4.4 scopes `$`
  to the URL bar; no corpus/upstream evidence for KV value cells or the
  body editor — deferred).
- Header-name suggestions in Query/form KV tables (corpus §4.6 says
  "header-name suggestions" specifically — Headers table only).
- Body-editor completion of any kind.
- Multipart `file`/`filename` field wiring — that is WI-0026's job; this
  WI delivers the shared file-path provider it consumes.

## Provider contract (pinned)

A **provider** is a pure descriptor — no direct `App` mutation:

```
provider = {
  id:            string          // "env-var" | "url-segment" | "header-name" | "file-path"
  anchor_ok:     fn(field_text, cursor_pos) -> anchor | null
                // anchor = {start: int, token: string} — the replace span
                // and the current token text the provider filters on
  candidates:    fn(anchor.token) -> []Suggestion
  // Suggestion = {label: string, insert: string, detail?: string}
}
```

**`accept(sel)` semantics — pinned:** the provider never mutates the
field. `enter` on a selected suggestion produces the `Suggestion`;
the **field adapter** applies `insert` over `anchor.start..cursor` via
that field's normal text-edit path (URL bar rewrites `a.url`; a KV name
cell rewrites the cell text through the `kv_editing` commit path; a
file-path field rewrites its value). This is required because KV cells
and the URL bar commit differently — a provider that wrote `a.url`
directly could not serve cells. `escape` dismisses; `up/down` move
`sel`; list clamps to `MaxVisible` (8 for URL-segment; other providers
use their own pinned cap).

## Core home — pinned

New file **`tui/suggest.oxl`** owns the session state, anchor
resolution, provider dispatch, and the shared `up/down/enter/escape`
grammar. Rationale: `cfg.oxl` is already ~2000 lines and the `vsug_*`
family is becoming field-agnostic; WI-0026 needs a stable shared
primitive and a new module gives it one import site. `tui/types.oxl`
replaces `vsug_on/vsug_sel/vsug_pos` with a field-agnostic session
record `{field_ref, anchor, provider_id, sel, visible}`; the dispatch
gate in `tui/app.oxl` (~line 1171/1215) and `render_vsug` in
`tui/render.oxl` (~line 226) are re-pointed at the session, keeping one
render path and one key grammar (corpus §4.8). `vsug_*` names may
survive as thin wrappers during transition but the state model is the
session record, not URL-bar fields.

## Anchor precedence — pinned (URL bar)

Within the token under the cursor, **`$`-anchor wins**: if
`anchor_ok` of the env-var provider matches (a `$` at token start per
the existing `vsug_anchor_ok` semantics, cfg.oxl:1734+), the env-var
provider owns the session; otherwise the url-segment provider is
consulted. The two never co-render. `$`-var behavior must remain
byte-identical to today — regression-pinned by existing tests.

## Per-provider behavior

### env-var (provider #1, existing)

- Source: env names from every layer + session (existing `vsug_names`).
- Prefix match on the token after `$`; `$`-anchor only; URL bar only.
- Unchanged semantics — Phase 1 refactor must not alter observable
  behavior.

### url-segment (provider #2)

- **Source:** prefix tree built once at collection open/refresh from
  `a.coll` request URLs (corpus pins a tree; collections are small).
  Candidates are path segments; the tree is keyed by path segment with
  host case-insensitive.
- **Anchor:** path-segment boundary — cursor at end of a `/`-delimited
  path segment inside the URL's path component.
- **Suppression (pinned):** no session when the URL contains `?` or `#`
  at/after the anchor region (query/fragment), or when the bar holds a
  curl command (the `enter`-imports-curl path, app.oxl begin_send).
- **Filter:** fuzzy — **spec pin: case-insensitive subsequence match**
  (upstream `url_completion.go` is cited by the corpus but its source
  is not vendored/reachable in this repo; subsequence is Posting's
  observed fuzzy-completion behavior and is chosen here as the pin —
  flagged for revisit if upstream source is later obtained).
- **MaxVisible:** 8 (corpus pin).
- Accept inserts the completed segment; host portion case-insensitive
  per corpus.

### header-name (provider #3)

- **Surface:** Headers KV table **name cell only** (`kv_editing` path),
  not value cells, not Query/form tables.
- **Source:** a static table of common header names **plus** names
  already present in the Headers table (deduplicated). No corpus pin on
  the static list contents — implementer picks a reasonable common set
  (Accept, Authorization, Content-Type, User-Agent, etc.).
- **Filter:** prefix match on the name-cell text (consistent with
  env-var provider; corpus does not pin fuzzy here).
- **MaxVisible:** provider default (8) unless corpus/UI evidence says
  otherwise.

### file-path (provider #4)

- **Source:** directory listing via `os` dir-listing surface (verify
  the exact std call during implementation — discovery flagged
  `os.read_dir` as needing verification). **Cap: ≤512 entries**
  (corpus pin); entries beyond the cap are truncated, directories
  listed alongside files.
- **Anchor:** `/`-or-`\` boundary in the field text — the token after
  the last separator is the filter prefix; the directory portion is
  the listing root (relative to cwd / field semantics per surface).
- **Consumers in this WI:** gRPC `files`/`import_paths` KV fields,
  environment file-path fields when such a surface exists. Save-response/save-request output-name fields are excluded everywhere: they validate as plain filenames rather than host paths, so host-path completion would produce values those fields reject. WI-0026
  multipart `file`/`filename` fields consume the same provider — the
  provider must not assume a specific field type.
- **Filter:** prefix match on the basename token.

## Phases (ADR-0076)

1. **Core extraction** — session record + provider registry + dispatch
   + render re-point; env-var as provider #1, behavior byte-identical.
2. **url-segment provider** — tree build at collection open/refresh,
   anchor/suppression/precedence rules, MaxVisible 8.
3. **header-name provider** — Headers name cell via `kv_editing`.
4. **file-path provider** — capped listing, shared primitive, mounted
   on the in-scope fields.

Each phase is independently shippable; phases may land as separate
commits/PRs.

## Acceptance criteria (verify-checkable)

1. `oxl test ./tui` passes; existing `vsug_*` tests pass unmodified in
   behavior (Phase 1 is a pure refactor for the `$`-var path).
2. Typing `$` in the URL bar shows env-var suggestions identical to
   pre-change behavior (up/down/enter/escape per §4.8).
3. Typing a partial path segment in the URL bar path shows segment
   completions sourced from collection URLs; host matching is
   case-insensitive; list caps at 8.
4. No segment suggestions appear once `?` or `#` is entered, or while
   the bar contains a curl command.
5. With both `$` and segment anchors possible, `$` takes precedence.
6. Typing in a Headers KV **name** cell shows header-name suggestions;
   value cells and Query/form name cells show none.
7. File-path fields offer ≤512-entry directory completions on
   `/`/`\` boundaries; WI-0026 can call the provider without changes to
   this core.
8. `oxl test ./cli && oxl test ./tui && oxl test ./core/session` (the
   packet test command) passes.

## Pins summary (deferred questions resolved)

- accept(): provider returns `Suggestion`; field adapter applies it —
  providers never mutate `App`.
- Core home: new `tui/suggest.oxl`.
- Fuzzy: case-insensitive subsequence (spec pin; upstream source
  unreachable).
- `$`-suggest: URL bar only.
- Precedence: `$`-anchor wins over segment anchor within a token.
- Header names: static common table + existing Headers-table names;
  Headers table only.
- File-path cap: ≤512; consumers: WI-0026 multipart, env files, and gRPC
  files/import_paths. Save output-name fields are excluded by validator contract.

## Intentional corpus deviations

- Corpus §4.6 says proto path completion is unsupported upstream; this WI
  deliberately extends the shared file-path provider to gRPC `files` and
  `import_paths` because those fields are host paths in oxttp collections.
- Upstream exposes `$` completion on more value surfaces than the URL bar;
  this WI keeps the pre-existing URL-bar-only env completion surface and
  defers broader value/auth/body completion to a follow-up rather than
  silently claiming full upstream parity.
- Behavior note vs the pre-refactor env popup: `sug_dispatch` only owns
  the four grammar keys as plain presses — ctrl/alt chords now fall
  through to widget/modal bindings while a session is live (ctrl+enter
  can send without accepting a suggestion). Deliberate improvement, not
  a byte-identical guarantee for chorded input.
