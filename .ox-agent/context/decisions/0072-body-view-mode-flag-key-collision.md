# ADR-0072 — Response body view-mode flag: one cycle, mode-dependent keys

- Status: accepted
- Date: 2026-11-30
- Work item: WI-0024 (post-v0.1 widget wave, oxttp#30)

## Context

The Body tab's key table already binds `ctrl+f`/`/` to the text-search
modal and `f2` to the image-toggle degrade stub. The JSON tree (WI-0024,
ADR-0071) and image preview (WI-0025) are both alternative *views* of
the same response body. Corpus §4.14 pins the tree's `ctrl+f`/`/` as a
JSONPath filter — the same physical keys mean different things per view.

## Decision

1. **One mode field**: `RDraft.resp_tree: bool` (false = text view,
   true = JSON tree). WI-0025 extends this to a small enum/flag set
   (text/tree/image) rather than adding parallel booleans — the spec for
   WI-0024 names the field `resp_tree` but the *contract* is "body view
   mode", so the image WI replaces the bool with the enum without
   breaking tree state.
2. **f2 cycles views**: text → tree → image → text (image leg lands in
   WI-0025; until then f2 toggles text↔tree and toasts on non-JSON
   bodies). This supersedes the `image-toggle` degrade stub's meaning —
   the stub's toast path remains for kinds where no view applies.
3. **Mode-dependent keys**: in tree mode `ctrl+f`/`/` open the filter
   modal carrying a JSONPath query (same MSearch machinery, mode flag
   decides semantics); in text mode they keep text search. `n`/`N`
   remain text-search-only. This is the only pinned-key collision —
   resolved by mode, not by new keys.
4. **No draft serialization for tree state**: `JVal`/`JPath` are not
   draft-serializable; switching request tabs drops the tree and it
   rebuilds from `resp_body` on return. Expansion/filter state does not
   survive tab switches — accepted cost, documented in spec.

## Consequences

- `widget_bindings` Body-tab table stays static; dispatch branches on
  `resp_tree` inside the shared actions (`tv-search` → tree filter when
  in tree mode).
- WI-0025 spec must extend the mode field to include image and keep
  the same key-collision rule (image mode: `f2` back, `s` save).
