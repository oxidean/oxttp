# WI-0025 plan — image preview in response pane

Spec: `artifacts/spec.md`. ADRs: 0073 (format coverage), 0074 (render
medium), 0072 (mode-flag precedent). Corpus: §4.14
`response_image.go` + `response_save.go`. Discovery:
`context/references/image-preview-surfaces.md`.

## P1 — sniff + decode gate (tui/img.oxl, img_test.oxl)

- `ImgFmt` enum + `img_sniff(body: []byte, content_type: str) -> ImgFmt`:
  magic-byte table (PNG/BMP/JPEG/GIF/WebP), content-type `image/*`
  fallback, magic wins.
- `img_decode(body: []byte) -> [own image.Image, int fmt, str notice]`:
  32 MiB pre-check → `image.decodebytes` → post-decode 16384px/16MP
  verify → fmt/notice for degrade paths.
- Tests: sniff table incl. magic-wins and content-type-only; cap
  boundary; degrade notice strings; small PNG fixture decode.
- Gate: `oxl build ./tui` (img.oxl compiles standalone in package).

## P2 — state + install integration (types.oxl, coll.oxl, stream.oxl, app.oxl)

- `RDraft` += `resp_image: bool`, `img: own image.Image`,
  `img_fmt: int`, `img_notice: str`; invariant at most one of
  `resp_tree`/`resp_image`.
- `install_resp`: HTTP-kind gate (same as tree: no grpc/ws/events);
  JSON check first (unchanged), then `img_sniff(resp.body, ct)` →
  decode → set fields. `send_failed`/`stream_pane_reset` clear all.
- `f2` cycle: text→tree→image→text skipping unsupported modes;
  rebuild-on-toggle from stored decode inputs where cheap (decoded
  `img` persists on App across toggles — only resp_body needed for
  re-decode if dropped; keep `img` alive while response installed).
- Save: extend `MSaveResp`/`save-response` — original `Resp.body`
  bytes, sniffed extension, verify O_EXCL 0600 (fix if absent).
- Gate: `oxl build ./tui`.

## P3 — render + keys (render.oxl, app.oxl)

- `render.oxl` Body branch: `resp_image && a.img != nil` →
  half-block paint (fg/bg xterm-256, box-average downscale to
  2*vis_rows × vis_cols, alpha→theme bg); `img_notice` → text pane.
- app.oxl: image-mode bindings — `f2`, `s`, nav keys scroll notice
  pane; ensure tree-mode bindings don't leak (resp_tree false ⇒
  jtree actions inert anyway).
- Tests: render smoke via render_test helpers if feasible; dispatch
  tests for f2 cycle + save action.

## P4 — closeout

- `oxl build ./tui` + `oxl test ./core/capture` green; tui suite CI.
- parity-matrix §4: image preview row → landed, JPEG/GIF/WebP
  upstream-blocked note; oxttp#30 comment.
- Verify `Resp.body` byte fidelity through install (invalid-UTF-8
  fixture test in img_test or send_test).

## Risks

- `std/image` API surface (Image/NRGBA pixel access, dimension
  fields) may differ from assumptions — P1 spike first; if
  `decodebytes` can't expose dims pre-decode, post-decode check +
  upstream 16MP cap is the bound (document).
- Pixel→cell quantization needs theme bg colour — check theme struct
  for an RGB/approx source; xterm-256 cube quantize from RGBA.
- tui test compile memory ceiling — keep img_test.oxl self-contained
  (std/image + std/testing only) and lean on CI for the suite.
