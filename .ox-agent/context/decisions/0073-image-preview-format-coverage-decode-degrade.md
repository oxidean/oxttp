# ADR-0073 — Image preview format coverage: decode what std/image has, degrade the rest

- Status: accepted
- Date: 2026-11-30
- Work item: WI-0025 (post-v0.1 widget wave, oxttp#30)

## Context

Corpus §4.14 `response_image.go` pins four formats — PNG, JPEG,
GIF (first frame), static WebP — sniffed by content-type or magic
bytes, under 32 MiB / 16 MP / 16384 px-side limits. The pinned toolchain
(oxl 0.26.0) ships `std/image` (oxl v0.24.0+) whose `decodebytes`
handles PNG and BMP only; JPEG, GIF, and WebP return
`image: unknown format` by design. Writing three format decoders
in-repo was rejected in brainstorm (scope, security surface, slicing
order).

## Decision

1. **Decode coverage**: preview renders whatever `std/image`
   decodes — PNG and BMP (BMP is a harmless superset of the corpus
   list; magic-byte `BM` sniff is unambiguous enough). JPEG, GIF, and
   WebP bodies get an honest inline notice ("preview unsupported for
   this format — `s` saves the original bytes") instead of a decode
   attempt or a crash.
2. **Upstream tracking**: decoder requests filed as oxidean/oxl#244
   (JPEG), #245 (GIF first frame), #246 (static WebP). When they land,
   the degrade set shrinks — the sniff table and format enum are
   designed so adding a decoder is a one-line registration, not a
   rework.
3. **Caps enforced oxttp-side**: corpus 32 MiB encoded cap is checked
   BEFORE `image.decodebytes` (std's own limit is ~72 MiB); 16 MP and
   16384 px-side checked on decoded dimensions before pixel upload to
   the renderer. `image_max_pixels` already equals 16 MP upstream.
4. **Save is format-agnostic**: `s` always writes the original wire
   bytes (`Resp.body`), never decoded pixels — works for every format
   including the degraded ones.

## Consequences

- JPEG/GIF/WebP previews are absent until upstream decoders merge —
  a documented deviation recorded in the parity matrix, tracked by
  oxl#244/#245/#246, not silent.
- The format-sniff module owns magic-byte + content-type detection
  independent of decode support, so coverage and rendering stay
  decoupled.
- `s` save must be verified to honor corpus `O_EXCL` 0600 semantics
  for all bodies — spec pins this; a gap there is a fix, not a
  deviation.
