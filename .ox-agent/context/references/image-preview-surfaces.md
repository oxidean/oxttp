# Image preview surfaces (WI-0025 discovery)

Corpus pins: `docs/corpus/corpus-posting.md` §4.14 `response_image.go` +
`response_save.go`.

## Corpus contract

- Formats: PNG, JPEG, GIF (first frame), static WebP.
- Sniffing: content-type OR magic bytes.
- Limits: 32 MiB encoded, 16 MP pixels, 16384 px per side.
- `f2` toggles image ↔ text; `s` saves.
- Save (`response_save.go`): default name from URL path else `response`;
  common image extensions appended; writes ORIGINAL bytes `O_EXCL` 0600.

## oxl std/image reality (pinned toolchain 0.26.0)

`std/image` landed in oxl v0.24.0 (oxidean/oxl#214) — available in the
pin. Surface (`language/std/image/image.oxl`):

- `image.decodebytes(b: []byte) -> [Image, err]` — sniffs magic bytes:
  PNG (`\x89PNG\r\n\x1a\n`) and BMP (`BM`) ONLY. JPEG, GIF, WebP return
  `image: unknown format` — "out of scope by design" per source comment.
- `image_max_encoded` = 75,497,472 (~72 MiB) — LOOSER than corpus 32 MiB;
  oxttp must enforce its own cap before decode.
- `image_max_pixels` = 16,777,216 = exactly the corpus 16 MP limit.
- `Image`/`WImage`/`NRGBA`/`Gray` types + `std/image/color`,
  `std/image/draw` for pixel access — terminal rendering still needs a
  cell/pixel mapping decision (half-block ANSI? quantized color?).

## Coverage gap vs corpus

JPEG / GIF / WebP have NO decoder in std/image. Options for spec/ADR:
decode PNG(+BMP bonus) and degrade others with an honest toast, or file
upstream oxl issues for jpeg/gif/webp decoders and degrade until they
land (precedent: oxttp#31 → oxl#243, oxttp#36 → oxl#236). Decide in
specify; do not silently ship PNG-only.

## oxttp seams

- `model.Resp.body: []byte` — raw wire bytes preserved; `install_resp`
  casts `resp.body as str` into `a.resp_body`. oxl `str` holds arbitrary
  bytes (invalid UTF-8 survives — see `test_json_invalid_utf8_replaced`),
  so `(a.resp_body as []byte)` should round-trip image bytes; VERIFY in
  implementation, prefer passing `resp.body` through untouched if a
  parallel bytes field is cleaner.
- Entry point: `install_resp` in `tui/coll.oxl` — alongside the WI-0024
  JSON-tree auto-entry; image detection must not fight tree mode (mutually
  exclusive body views; corpus f2 cycles text↔image, tree is JSON-only).
- `f2` currently = `image-toggle` action toggling `resp_tree`; WI-0025
  extends the cycle text → tree → image → text (ADR-0072 flag collision
  already recorded — body-view mode may need a small enum, not more bools).
- Save path: `MSaveResp` modal + `save-response` action exist — extend
  for image bytes (`O_EXCL` 0600 per corpus; check current impl honors it).
- Content sniff: `content-type` header scan already exists in
  install_resp; magic-byte sniff = first-N-bytes prefix table.

## Risks

- Terminal image rendering medium unpinned by corpus — ANSI truecolor
  half-block is the likely approximation; needs an ADR.
- 32 MiB decode → pixel buffer math must stay under 16 MP and
  16384px/side BEFORE allocating (check `image` pkg dimension getters).
- Animated GIF first-frame-only: no decoder anyway — moot unless upstream
  lands one.
