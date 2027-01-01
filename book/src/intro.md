# Introduction

`libbuzz` (`v0.2.2`) is a high-precision text, shaping, font fallback, rasterization, and terminal typography engine written in **FOL**. It pairs real upstream **FreeType2**, **HarfBuzz**, and **Fontconfig** (bound directly through FOL `pkg_config` C imports with zero C wrapper shims) with a cleanly layered pure-FOL typography core.

## Dual Mission: Terminal Grid & Rich Text

Desktop Linux text pipelines typically split into two incompatible worlds:

1. **Rich text layout engines** excel at multi-line word wrapping, script-aware fallback, bidirectional text, and unified glyph caching, but ignore monospace terminal cell constraints, discard TrueType hinting, and blur pixel-aligned terminal fonts.
2. **Ad-hoc terminal font code** preserves crisp FreeType hinting, but often suffers from auto-discovered fallback fonts shadowing Nerd-patched primary fonts, oversized dingbats clipping at cell boundaries, per-glyph optical size drift, and HarfBuzz shaping limited to primary-font runs.

`libbuzz` serves both worlds from one cohesive library:

- **Terminal Grid Mode (`grid`)** — A high-speed single-pass terminal row shaper with an O(1) zero-HarfBuzz ASCII fast-path, ligature span slicing (up to 8 cells) with cursor-aware ligature splitting, per-face calibrated fallback, zero-clipping cell constraints, opt-in `narrow_symbols` overflow, Kitty `OSC 66` sized text, and pixel-exact analytical sprites.
- **Rich Text Layout Mode (`layout` + `grid::layout_text_buffer`)** — A multi-line `TextBuffer` supporting mixed-attribute `TextSpan` runs, UAX #14 word and glyph wrapping, left/center/right alignment, pixel-to-byte cursor `hit_test`, and multi-line `selection_rects` for overlays, modals, HUDs, and GUI applications.
- **Renderer-Agnostic Caching (`cache`)** — A unified `GlyphCache` with O(1) hash-bucket lookup and LRU eviction paired with a three-plane `AtlasPacker` (`TEX_MONO8`, `TEX_COLOR_RGBA`, `TEX_LCD_RGB`) emitting drainable `AtlasUploadOp` batches suitable for OpenGL, Vulkan, WebGPU, Wayland SHM, or DRM/KMS renderers.

## Pure-FOL Core vs. Zero-C-Shim Native Layer

`libbuzz` strictly separates platform-independent typography algorithms from native C library orchestration:

| Layer | Modules | Dependencies | Purpose |
| --- | --- | --- | --- |
| **Pure-FOL Core** | `unicode`, `spec`, `metrics`, `constraint`, `sprites`, `cache`, `layout` | `std` only | Headless, deterministic algorithms testable with zero C libraries or installed fonts |
| **Native FFI Layer** | `fontdb`, `shape`, `raster`, `grid`, `cli` | `std`, `ft`, `fc`, `hb` | Direct FreeType2, Fontconfig, and HarfBuzz bindings via `build.fol` `pkg_config` imports |

Every native C routine is imported directly in `build.fol` with typed linear handles (`FtLibrary`, `FtFace`, `FcConfig`, `FcPattern`, `HbBlob`, `HbFace`, `HbFont`, `HbBuffer`) — no handwritten `.c` shim files, no manual memory leaks, and full compile-time checking under FOL's `memo` ownership model.

## Key Capabilities at a Glance

- **Complete Unicode foundation (`unicode`)**: Validating UTF-8/UTF-32 codecs, UAX #11 East Asian & UTS #51 emoji width, UAX #29 Extended Grapheme Cluster state machine (including ZWJ, regional indicator flags, Hangul Jamo, and Kitty `U+10EEEE` placeholders), UAX #24 script detection (21 scripts), semantic glyph categorization, UAX #9 BiDi level resolution & L2 visual reordering, and UAX #14 line breaking.
- **Kitty-compatible font specifications (`spec`)**: Plain family or `key=value` `FontSpec` parser, PostScript-scoped OpenType features (`+liga,-calt,Goku:+ss01`), variable font axes (`wght=550,wdth=100`), `symbol_map`, and `narrow_symbols`.
- **Per-face metric calibration (`metrics`, `constraint`)**: Every fallback face is calibrated once against the primary font's `CellMetrics` (`CALIB_TEXT`, `CALIB_CJK`, `CALIB_NERD_ICON`, `CALIB_SYMBOL`, `CALIB_EMOJI`) so symbols, icons, and CJK harmonize as a single system, reinforced by a declarative zero-clipping `solve_placement` solver.
- **Deterministic 8-tier fallback (`fontdb`)**: `symbol_map` -> primary styled -> primary base -> color emoji -> auto Nerd PUA -> monospace symbol -> script-keyed cache -> general Fontconfig, plus a negative missing-codepoint cache and automatic FreeType stem darkening across `cff`, `type1`, `t1cid`, and `autofitter`.
- **Full multi-font shaping & rasterization (`shape`, `raster`, `sprites`)**: BiDi-aware run itemization shaping both primary and fallback faces through HarfBuzz; native FreeType vector refit, area-weighted fractional box downscaling, synthetic bold/italic, CBDT/SBIX/COLR BGRA color emoji, 5-tap LCD subpixel RGB/BGR rendering, `OSC 66` scaled text, and analytical sprites for Box Drawing, Block Elements, Braille, Powerline, FiraCode progress/spinners, Legacy Computing sextants, and Octants.
- **Built-in diagnostic CLI (`cli`)**: Inspect installed fonts, cell metrics, fallback resolution tiers, HarfBuzz runs, ASCII/PNG cell renderings, and run the live native self-test suite directly from the terminal.
