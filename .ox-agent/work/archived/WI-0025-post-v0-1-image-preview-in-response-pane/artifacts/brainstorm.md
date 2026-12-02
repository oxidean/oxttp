# WI-0025 brainstorm — image preview in response pane

Corpus pins (§4.14 `response_image.go`, `response_save.go`): formats
PNG/JPEG/GIF(first frame)/static WebP; sniff by content-type OR magic
bytes; limits 32 MiB / 16 MP / 16384 px-side; `f2` image↔text; `s` save
writes ORIGINAL bytes `O_EXCL` 0600 with image-extension default names.
Entry interplay with WI-0024 tree mode, decode coverage, render medium,
and save-path details are NOT fully pinned — decisions needed.

Discovery facts (context/references/image-preview-surfaces.md):
std/image @ oxl 0.26.0 decodes PNG+BMP only — JPEG/GIF/WebP are
"unknown format" by design; `image_max_pixels` == corpus 16 MP;
`image_max_encoded` ~72 MiB is looser than corpus 32 MiB (enforce
ours). `Resp.body` is `[]byte`; install_resp's str cast should
round-trip but must be verified.

## Option A — PNG(+BMP) render, other formats degrade (recommended)

Decode via `image.decodebytes`; render decoded pixels to the terminal;
JPEG/GIF/WebP bodies get an honest info pane ("preview unsupported —
save to view") with `s` still writing original bytes.

- Pros: ships real preview for the most common format; zero upstream
  blocking; degrade path is honest per ADR-0006 explicit-degradation;
  `s` save covers every format regardless.
- Cons: corpus lists 4 formats — JPEG/GIF/WebP previews absent until
  upstream decoders land; file oxl issues so the gap is tracked.

## Option B — block on upstream decoders first

File oxl issues for JPEG/GIF/WebP decode, keep WI-0025 parked until at
least JPEG lands, then implement full parity in one pass.

- Pros: true corpus parity, no approximation debt.
- Cons: unbounded wait on upstream; the widget, sniffing, caps, save
  path, and render medium are all independent of decoder coverage —
  parking wastes the whole WI on the smallest slice. oxl issue→merge
  latency has been weeks on prior upstream asks (oxl#236/#243 still
  open).

## Option C — ASCII/ANSI approximation for ALL formats via own decoders

Hand-write or vendor JPEG/GIF/WebP decoders in-repo.

- Pros: no upstream dependency.
- Cons: massive scope (three format decoders + tests) for a response-
  preview widget; violates slicing-order ADR-0008; security surface
  (untrusted image parsing) without upstream review. Rejected.

## Render medium (orthogonal, needs ADR)

Corpus does not pin HOW pixels reach the terminal. Candidates:

- A1: ANSI truecolor half-block (`▀` fg/bg) — best fidelity, needs
  `term` color support check (themes already do ANSI8/truecolor?).
- A2: quantized ANSI-256 / block-shade ASCII — works on any terminal,
  visibly degraded.
- A3: kitty/sixel graphics protocol — likely unsupported by oxl term
  surface; check before considering.

Recommend A1 with A2 fallback flag if term caps are unknown — decide
in specify after checking `core/term` capabilities.

## Body-view mode model (orthogonal, needs ADR revisit)

ADR-0072 added `resp_tree: bool` for text↔tree. Corpus f2 cycle is
text↔image; with tree landed the honest model is a 3-state mode
(text/tree/image). Options: keep bools (`resp_tree` + `resp_image` —
mutually exclusive by construction) or a `body_view: int` enum.
Bool-pair is less churn; enum is clearer. Decide in specify; spec must
pin precedence when a body is BOTH valid JSON and a valid image
(impossible in practice — magic bytes vs `{`/`[` — but document it).

## Save semantics

`MSaveResp` modal exists for text bodies. Image save needs: original
bytes (not decoded pixels), extension from sniffed format
(.png/.jpg/.gif/.webp), `O_EXCL` 0600, default name from URL path.
Check whether current save impl already does O_EXCL/0600 — if not,
this WI may need to fix it for all bodies (scope note for spec).

## Open questions for specify

- Exact degrade UX for unsupported formats (toast vs inline pane text).
- Whether BMP (std bonus, not in corpus) renders or is treated as
  unknown — recommend render it (superset, harmless) but note deviation.
- Animated GIF: first-frame only per corpus — moot without decoder;
  record expectation for when upstream lands.
- Dimension/MP guards: verify image pkg exposes width/height before
  full decode or decode-then-check (memory bound matters at 32 MiB).
