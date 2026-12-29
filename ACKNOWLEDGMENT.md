# Acknowledgments

`libbuzz` is a FOL text, shaping, fallback, and font engine. It relies directly
on upstream C typography libraries (via FOL `pkg_config` C imports) and draws
architectural inspiration from modern rich-text and terminal font engines.

## Upstream Native Libraries

- **FreeType2** (https://freetype.org) — FreeType License (FTL) / GPLv2.
  Provides glyph loading, TrueType bytecode and auto-hinting, stem darkening,
  LCD filtering, color bitmap/COLR support, and rasterization.
- **HarfBuzz** (https://github.com/harfbuzz/harfbuzz) — Old MIT License.
  Provides OpenType shaping (`GSUB`/`GPOS`), ligatures, variable font axes,
  and complex script layout.
- **Fontconfig** (https://gitlab.freedesktop.org/fontconfig/fontconfig) — MIT
  License. Provides system font discovery, pattern matching, and fallback
  sorting.

## Architectural & Protocol Inspiration

- **[`pop-os/cosmic-text`](https://github.com/pop-os/cosmic-text)** (MIT /
  Apache-2.0, System76 & contributors) — inspired the unified `FontSystem`,
  `Shaper`, `TextBuffer`, and `GlyphCache` architecture.
- **[`kovidgoyal/kitty`](https://github.com/kovidgoyal/kitty)** (GPLv3, Kovid
  Goyal & contributors) — specification reference for `FontSpec`,
  `symbol_map`, `narrow_symbols`, and the `OSC 66` sized-text protocol.
- **[`ghostty-org/ghostty`](https://github.com/ghostty-org/ghostty)** (MIT,
  Mitchell Hashimoto & contributors) — inspired terminal cell-grid metric
  calibration, declarative per-range cell fitting constraints, and analytical
  box/block/Powerline/Braille sprite rendering.

## Standards

- **The Unicode Standard** (Unicode Consortium) — pure-FOL implementations of
  UAX #9 (Bidirectional Algorithm), UAX #11 (East Asian Width), UAX #14 (Line
  Breaking), UAX #24 (Script Property), UAX #29 (Extended Grapheme Cluster
  Segmentation), and UTS #51 (Emoji Presentation).
