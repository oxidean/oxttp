# ADR-0078 — Suggestion-core contract and home (WI-0027 spec pins)

- Status: accepted
- Date: 2026-11-30
- Work item: WI-0027 (post-v0-1 widget wave, oxttp#30)
- Extends: ADR-0076 (phased provider core) with the interface and
  placement decisions the spec stage resolved.

## Context

ADR-0076 fixed the phased provider architecture but deferred two
spec-level questions: the provider interface shape (`accept()`
semantics, since KV cells and the URL bar commit differently) and the
core's home (extend `cfg.oxl` `vsug_*` vs a new module). The WI-0027
spec resolved both plus the remaining corpus-silent semantics.

## Decision

- **Provider contract**: providers are pure descriptors —
  `anchor_ok(field, pos)` and `candidates(field, pos)` — and
  `accept(sel)` returns a `Suggestion` value. A per-field adapter
  applies the suggestion through that field's normal commit path.
  Providers never mutate `App` directly; this keeps one engine honest
  across fields with different commit semantics (URL bar text vs KV
  cell vs inspector field).
- **Core home**: new `tui/suggest.oxl` owns the field-agnostic
  session `{field_ref, anchor, provider_id, sel, visible}` (state
  fields on `types.oxl`); one dispatch gate and one render preserve
  the corpus §4.8 key grammar. `cfg.oxl`'s `vsug_*` family is absorbed
  as provider #1 (env-var) with byte-identical behavior.
- **Anchor precedence**: `$`-anchor wins over the segment anchor
  within a token; `$`-suggest stays URL-bar-only.
- **Fuzzy filter**: case-insensitive subsequence — spec pin; upstream
  `url_completion.go` is not vendored/reachable, revisit if upstream
  source becomes available.
- **Header-name candidates**: static common-header table plus names
  already used in the collection's Headers table; Headers name cell
  only (corpus §4.6).
- **File-path provider**: `/`-or-`\` anchor, <=512 dir entries;
  shared primitive consumed by WI-0026 multipart file fields,
  save-response, env files, and gRPC files/import_paths.

## Consequences

- The descriptor+adapter split is the load-bearing decision: it is
  what lets one engine serve fields with different commit paths
  without provider-side `App` mutation.
- `suggest.oxl` is a new module rather than a `cfg.oxl` extension —
  the vsug family is URL-bar-specific today; a dedicated module keeps
  the generalization honest.
- Subsequence fuzzy matching is a documented approximation of
  upstream; if posting's actual filter differs, this ADR is the
  supersede point.
