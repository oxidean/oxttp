# Option C — Provider-based core, phased delivery (recommended direction)

Middle path: evolve `vsug_*` into a small provider-based suggestion
core — but incrementally, not as a big-bang refactor.

1. **Phase 1 — extract the core**: generalize the existing state
   (`vsug_on/sel/pos`) and `vsug_dispatch`/`render_vsug` into a
   field-agnostic suggestion session: `{field_ref, anchor_pos,
   provider_id, sel}`. Keep `$`-var as provider #1 — behavior must be
   byte-identical to today (regression-pinned by existing tests).
2. **Phase 2 — URL-segment provider** in the URL bar: prefix tree built
   once at collection open/refresh from `a.coll` request URLs; host
   case-insensitive; suppressed in query/fragment/curl; `MaxVisible`
   8; fuzzy filter (semantics pinned in specify). Second provider in
   the same field forces the anchor-precedence rule early.
3. **Phase 3 — header-name provider** in the KV name cell via the
   `kv_editing` path.
4. **File-path completion** lands as a provider whose candidate source
   is a capped dir listing (<=512), delivered early enough that WI-0026
   multipart `file` fields can consume it — per the discover-context
   cross-WI note.

## Tradeoffs

- **For**: corpus's shared key grammar falls out of one dispatch path
  without requiring all four surfaces at once; `$`-var behavior is
  preserved under test while the abstraction proves itself; file-path
  primitive lands shared so WI-0026 isn't blocked; each phase is
  independently shippable and reviewable.
- **Against**: still requires the field-agnostic anchor plumbing that
  Option A needs (KV cells and inspector fields are not `a.url`); a
  half-generalized core mid-refactor is a transient messy state if
  phases stall; provider interface must be right early or later
  surfaces force rework.

## Open questions

- Provider interface shape: does `accept(sel)` mutate field text
  directly, or return an edit the field applies? KV cells and the URL
  bar have different commit paths.
- Where the core lives: extend `cfg.oxl` vsug family vs new
  `suggest.oxl` — discover-context leans shared spot; specify decides.
- Whether header-name suggestions also appear in non-header KV tables
  (query/form) — corpus §4.6 says "header-name suggestions" specifically;
  scope to Headers only unless upstream shows otherwise.
