# Testing & Acknowledgments

## Dual-Layer Verification Strategy

`libbuzz` splits verification into two independent suites orchestrated by `oslo make verify` (`fmt-check` -> `check` -> `test` -> `test-native`):

1. **Headless Pure-FOL Unit Suite (`oslo make test`)** — Compiles `test/main.fol` with zero C imports and zero system font dependencies, making it deterministic in minimal CI containers.
2. **Live Native Integration Suite (`oslo make test-native` / `libbuzz selftest`)** — Runs `src/cli/selftest.fol` against live FreeType2, HarfBuzz, Fontconfig, and installed fonts.

### Headless Pure-FOL Unit Suites (`test/`)

| Suite File | Runner | Assertions | Coverage |
| --- | --- | --- | --- |
| `test/t_unicode.fol` | `run_unicode` | 32 | UTF-8 roundtrip (incl. Plane 15 PUA), ASCII/combining/CJK/emoji widths, `VS15`/`VS16`/flag cluster widths, UAX #29 graphemes (combining, ZWJ, flag, CRLF), scripts & ISO-15924 tags, glyph categories, Arabic BiDi & `force_ltr`, UAX #14 line breaks |
| `test/t_spec.fol` | `run_spec` | 14 | Plain & key-value `FontSpec` parsing, weight/slant, PostScript-scoped `features_for_ps`, `tag_to_u32`, `symbol_map` & `narrow_symbols` lookups |
| `test/t_metrics.fol` | `run_metrics` | 7 | `pt_to_px`, `compute_cell_metrics`, `optical_mid_y`, `calibrate_face` for `CALIB_NERD_ICON`, `CALIB_SYMBOL`, and `CALIB_CJK` |
| `test/t_constraint.fol` | `run_constraint` | 6 | Oversized dingbat shrink & zero-clipping optical centering, primary text unscaled baseline alignment, PUA `narrow_symbols=2` overflow, 2-cell CJK centering |
| `test/t_sprites.fol` | `run_sprites` | 9 | Box horizontal/vertical edge continuity, full block 180/180 coverage, empty & full Braille, Powerline triangle geometry, sextants, and octants |
| `test/t_cache.fol` | `run_cache` | 6 | `GlyphCache` insert & hit, `AtlasPacker` upload queue drain, atlas wrap generation bump, bounded LRU slot reuse & bucket compaction across 64 insertions |
| `test/t_layout.fol` | `run_layout` | 5 | `TextBuffer` word wrapping, `ALIGN_CENTER` x-offset, `hit_test` byte mapping, multi-line `selection_rects` |

Total: **79 pure-FOL assertions** across 7 suites.

### Live Native Integration Suite (`src/cli/selftest.fol`)

| Group | Assertions | Coverage |
| --- | --- | --- |
| `test_primary_and_metrics` | 34 | `Goku` `13pt@96dpi -> 17px`, positive cell/baseline metrics, `list_fonts`, ASCII primary tier, 6 dingbats (`❄ ✭ ✹ ✚ ➜ ✖`) zero-clipping & in-cell fit, and multi-size `8..72 pt` zero-clipping sweep on `❄` |
| `test_fallback_and_symbol_map` | 9 | `IBM Plex Mono` `symbol_map` Tier 1 override, box drawing sprite tier, LCD `IMG_LCD_RGB` (`w*h*3`), `OSC 66` `scale=2` mono & multi-glyph RGBA span ink, dynamic `set_modify`, negative-pitch vertical flip |
| `test_shaping_and_bidi` | 6 | `DejaVu Sans Mono` Latin shaping with `+liga,-calt`, Arabic RTL shaping, and combining mark (`e\u{0301}`) run attachment |
| `test_grid_fast_path_and_cache` | 12 | Zero-HarfBuzz ASCII fast-path, 100% warm cache hit rate, `100x80` warm grid throughput benchmark, mixed ligature + sprite + dingbat row, `narrow_symbols=2` blank overflow, combining mark attachment in `cells_from_text`, and `cursor_col` ligature breaking |
| `test_native_layout_and_png` | 4 | Native HarfBuzz-backed `grid::layout_text_buffer` multi-line wrapping on `DejaVu Sans`, `hit_test`, and pure-FOL `encode_rgba` PNG header validation |

Total: **65 live native assertions** across 5 groups.

---

## Acknowledgments

`libbuzz` builds directly on upstream C typography libraries and draws architectural inspiration from modern rich-text and terminal typography engines:

### Upstream Native Libraries

- **FreeType2** (<https://freetype.org>) — FreeType License (FTL) / GPLv2. Provides glyph loading, TrueType bytecode and auto-hinting, stem darkening, LCD filtering, color bitmap/COLR support, and rasterization.
- **HarfBuzz** (<https://github.com/harfbuzz/harfbuzz>) — Old MIT License. Provides OpenType shaping (`GSUB`/`GPOS`), ligatures, variable font axes, and complex script layout.
- **Fontconfig** (<https://gitlab.freedesktop.org/fontconfig/fontconfig>) — MIT License. Provides system font discovery, pattern matching, and fallback sorting.

### Architectural & Protocol Inspiration

- **[`pop-os/cosmic-text`](https://github.com/pop-os/cosmic-text)** (MIT / Apache-2.0, System76 & contributors) — Inspired the unified `FontSystem`, `Shaper`, `TextBuffer`, and `GlyphCache` architecture.
- **[`kovidgoyal/kitty`](https://github.com/kovidgoyal/kitty)** (GPLv3, Kovid Goyal & contributors) — Specification reference for `FontSpec`, `symbol_map`, `narrow_symbols`, and the `OSC 66` sized-text protocol.
- **[`ghostty-org/ghostty`](https://github.com/ghostty-org/ghostty)** (MIT, Mitchell Hashimoto & contributors) — Inspired terminal cell-grid metric calibration, declarative per-range cell fitting constraints, and analytical box/block/Powerline/Braille sprite rendering.

### Standards

- **The Unicode Standard** (Unicode Consortium) — Pure-FOL implementations of UAX #9 (Bidirectional Algorithm), UAX #11 (East Asian Width), UAX #14 (Line Breaking), UAX #24 (Script Property), UAX #29 (Extended Grapheme Cluster Segmentation), and UTS #51 (Emoji Presentation).

---

## License

`libbuzz` is licensed under the **MIT License**:

```text
MIT License

Copyright (c) 2026 bresilla (trim.bresilla@bresilla.com)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
