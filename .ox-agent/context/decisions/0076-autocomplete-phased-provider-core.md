# ADR-0076 — Autocomplete: phased provider-based suggestion core

- Status: accepted
- Date: 2026-11-30
- Work item: WI-0027 (post-v0.1 widget wave, oxttp#30)

## Context

Corpus §4.4/§4.6/§4.8 pins autocompletion for four surfaces — URL-bar
`$`-vars (already shipped via `vsug_*`), URL path-segment completion
from collection URLs, header-name suggestions in KV name cells, and
file-path completion (<=512 dir entries) — all sharing one key grammar
(`up/down/enter/escape`) and one visual list. The shipping `vsug_*`
family is `$`-anchor + env-names + URL-bar only.

Alternatives: (A) one big-bang generalized suggestion engine
refactoring `vsug_*` wholesale; (B) per-surface implementations reusing
only render/key grammar; (C) a provider-based core extracted
incrementally, keeping `$`-var as provider #1 (recommended). A risks a
large regression surface on working behavior; B duplicates the shared
grammar the corpus pins as identical; C preserves the pinned `$`-var
behavior under test while the field-agnostic anchor plumbing — the
main risk on every option — is proven incrementally.

## Decision

Evolve `vsug_*` into a small provider-based suggestion core, phased:

1. **Extract the core**: generalize `vsug_on/sel/pos` +
   `vsug_dispatch`/`render_vsug` into a field-agnostic suggestion
   session `{field_ref, anchor_pos, provider_id, sel}`. `$`-var stays
   provider #1 with byte-identical behavior (regression-pinned by
   existing tests).
2. **URL-segment provider** in the URL bar: prefix tree built once at
   collection open/refresh from `a.coll` request URLs; host
   case-insensitive; suppressed in query/fragment and inside curl
   commands; `MaxVisible` 8; fuzzy filter (semantics pinned in spec).
3. **Header-name provider** in the KV name cell via the `kv_editing`
   path.
4. **File-path completion** lands as a provider over a capped dir
   listing (<=512 entries) early enough that WI-0026 multipart `file`
   fields consume the same primitive — it also serves save-response,
   env files, and gRPC proto/import paths.

## Consequences

- Corpus's shared key grammar falls out of one dispatch path without
  requiring all four surfaces at once; each phase is independently
  shippable.
- The provider interface (`accept(sel)` semantics — direct field
  mutation vs returned edit, since KV cells and the URL bar commit
  differently) and the core's home (`cfg.oxl` vs a new `suggest.oxl`)
  are spec decisions; the interface must be right early or later
  surfaces force rework.
- Header-name scope stays Headers-only unless upstream shows broader
  use; `$`-suggest extension beyond the URL bar is unpinned and out of
  scope unless the spec finds corpus/upstream evidence.
