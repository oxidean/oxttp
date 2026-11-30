# ADR-0074 — Image preview render medium: ANSI half-block, xterm-256 quantization

- Status: accepted
- Date: 2026-11-30
- Work item: WI-0025 (post-v0-1 widget wave, oxttp#30)

## Context

Corpus pins that image bodies render as a preview but does not pin the
terminal medium. oxttp's terminal layer (`core/term`) emits SGR
attributes; the theme system quantizes theme colours to the 8 standard
xterm ids — the app does not assume truecolor support. `std/image`
decodes to `Image`/`NRGBA` pixels via `std/image/color`. Alternatives:
truecolor SGR (`48;2`), quantized xterm-256 (`48;5`), ASCII luminance
shading, or graphics protocols (kitty/sixel — no std support, out).

## Decision

Render decoded images as ANSI **half-block** cells (`▀`): each terminal
cell carries two vertical pixels — foreground = top pixel, background =
bottom pixel — quantized to the **xterm-256 colour cube** (`48;5`/`38;5`
SGR). No truecolor assumption, no graphics-protocol dependency, ~2x
vertical resolution for free. Grayscale/low-colour terminals degrade
gracefully (256-cube is near-universal; terminals without it show
approximate colours, never escape garbage).

- Pixel→cell mapping honors the 16384 px-side cap by downscaling to at
  most `2 * vis_rows` vertical samples and `vis_cols` horizontal
  samples (nearest or box-average — spec picks, box-average preferred
  for photos).
- Alpha: composite onto the theme background colour before quantize
  (images with transparency shouldn't show terminal-default holes).
- The renderer emits raw SGR colour sequences through the existing
  screen writer — it does NOT route image colours through the 8-colour
  theme quantizer (that path is for theme slots, not pixel data).

## Consequences

- Preview fidelity is "recognizable thumbnail", not photographic —
  acceptable for a response inspector; `s` save covers fidelity needs.
- No new term capabilities required; works inside the existing
  AnsiScreen model.
- If a future WI adds truecolor detection, the quantize step is the
  single swap point.
