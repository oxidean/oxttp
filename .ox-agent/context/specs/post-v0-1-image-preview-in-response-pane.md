# WI-0025 spec — image preview in response pane

## Intent

Implement the corpus §4.14 `response_image.go` widget: image response
bodies render as a terminal preview with `f2` view cycling and `s`
saving the original bytes. Tracked under oxttp#30; ADR-0073 fixes
format coverage (decode what `std/image` has, degrade the rest) and
ADR-0074 fixes the render medium (ANSI half-block, xterm-256).

## Scope

In scope: image bodies on the Body tab for HTTP kinds (incl. graphql);
request-side image upload stays out. Out of scope: JPEG/GIF/WebP decode
(upstream oxl#244/#245/#246), graphics protocols (kitty/sixel),
animated-GIF frame handling beyond first-frame-when-decoder-lands.

## Contracts

### Format model (new tui/img.oxl)

- `ImgFmt` enum: `IFmtNone`, `IFmtPng`, `IFmtBmp`, `IFmtJpeg`,
  `IFmtGif`, `IFmtWebp` — covers decode-supported AND degrade-known
  formats so the notice pane can name the format.
- `img_sniff(body: []byte, content_type: str) -> ImgFmt` — magic-byte
  table first (`\x89PNG`, `BM`, `\xFF\xD8\xFF`, `GIF87a`/`GIF89a`,
  `RIFF....WEBP`); content-type `image/*` is the fallback classifier
  when magic is absent. Magic bytes win over a lying content-type.
- Decode gate, in order: encoded size ≤ 32 MiB (33,554,432 — corpus
  cap, enforced BEFORE `image.decodebytes`; std's own limit is ~72
  MiB); `image.decodebytes` succeeds; decoded width/height each ≤
  16384 and w*h ≤ 16 MP (upstream `image_max_pixels` already equals
  16 MP — verify, don't duplicate). Any failure → degrade path, never
  a crash.
- Decode-supported set = whatever `std/image` decodes (PNG, BMP
today). Known-but-unsupported (JPEG/GIF/WebP) and unknown-binary
bodies that sniffed positive via content-type render the notice pane;
non-image bodies never enter image mode.

### tui state (types.oxl / app.oxl / coll.oxl / render.oxl / img.oxl)

- `RDraft` gains `resp_image: bool` and `img: own image.Image` (nil
  when not in image mode or undecodable) plus `img_fmt: int` and
  `img_notice: str` (empty unless degrade pane). Invariant: at most
  one of `resp_tree`/`resp_image` is true — enforced at every write
  site; a body cannot be both JSON and image (magic `{`/`[` vs image
  signatures), and content-type lies resolve by sniff order.
- Entry: `install_resp` — after the JSON-tree check, if the body
  sniffs as an image (HTTP kinds only, same gate as tree: no
  grpc/ws/event-log bodies), set `resp_image = true`, decode, and
  store `img`/`img_fmt`/`img_notice`. `send_failed` and
  `stream_pane_reset` clear all three fields alongside `resp_tree`.
- `f2` (`image-toggle` action) cycles text → tree (JSON bodies) →
  image (image bodies) → text, skipping modes the body doesn't
  support; pressing f2 on a body with no alternate view toasts the
  degrade message. Tree→image and image→tree transitions only occur
  via text (no body is both, so direct transitions never fire — the
  cycle order is still pinned for determinism).
- Keys in image mode: `f2` toggles back per the cycle; `s` saves
  (below); navigation keys (`up/down/pgup/pgdn/home/end`) scroll the
  notice pane when present and are inert on the fitted image; all
  other body keys retain text-mode behavior or degrade as today.
- Render: `render.oxl` Body-tab branch — when `resp_image` and
  `a.img != nil`, paint decoded pixels as half-block cells (`▀`,
  ADR-0074): each cell = two vertical pixels, fg = top, bg = bottom,
  both quantized to the xterm-256 cube (`38;5`/`48;5` SGR — no
  truecolor assumption). Box-average downscale to at most
  `2 * vis_rows` × `vis_cols` samples; alpha composites onto the
  theme background before quantize. When `img_notice` is set, render
  it as a text pane (format name + "preview unsupported — `s` saves
  the original bytes").
- New file `tui/img.oxl`: sniff table, decode gate, pixel→cell
  quantization, downscale. `tui/img_test.oxl`: unit tests.

### Save path (coll.oxl / existing MSaveResp)

- `s` in image mode writes the ORIGINAL wire bytes (`Resp.body`),
  never decoded pixels — works for degrade formats too.
- Default filename: URL path basename else `response`, extension
  from sniffed format (`.png`/`.bmp`/`.jpg`/`.gif`/`.webp`); corpus
  `response_save.go` extension list honored.
- Verify `MSaveResp` writes `O_EXCL` mode 0600 for ALL bodies; if the
  current impl lacks it, fix it here (applies to text saves too —
  note in commit, not a deviation).
- `Resp.body` is `[]byte`; `a.resp_body` is `str`. Decode and save
  must use the byte-faithful path — prefer `resp.body` passed through
  at install time over `resp_body as []byte` round-trip; verify
  losslessness in tests (invalid-UTF-8 fixture).

## Tests

- img.oxl: sniff table (magic + content-type fallback + magic-wins),
  32 MiB cap boundary, decode-gate ordering, quantize/downscale
  math on a small fixture.
- tui: PNG body auto-enters image mode and renders cells; JPEG body
  shows notice pane; non-image body unaffected; f2 cycle order;
  `s` writes original bytes with right extension; send_failed/reset
  clear image state; draft save/restore rebuilds or drops image state
  (document choice — pixels aren't draft-serializable, rebuild on
  restore like the tree).

## Acceptance criteria

- A1: PNG/BMP response bodies render a half-block preview on the Body
  tab without config; `f2` cycles views per the pinned order.
- A2: JPEG/GIF/WebP bodies show the honest notice pane; `s` still
  saves original bytes for every format.
- A3: Corpus caps enforced oxttp-side (32 MiB pre-decode; 16 MP /
  16384 px post-decode); oversized bodies degrade, never crash.
- A4: Save path writes original bytes `O_EXCL` 0600 with sniffed
  extension; verified for image AND text bodies.
- A5: `oxl build ./tui` green locally; `oxl test` legs green on CI
  (local tui test compile may exceed WSL memory — CI covers, per
  established pattern).
- A6: parity-matrix §4 row updated — image preview landed with
  JPEG/GIF/WebP noted as upstream-blocked (oxl#244-246); oxttp#30
  comment updated.
