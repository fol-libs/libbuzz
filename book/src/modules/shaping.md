# Multi-Font Shaping (`shape`)

The `shape` module (`src/shape/`) implements BiDi-aware multi-font run itemization, grapheme cluster analysis, and full HarfBuzz shaping across **both primary and fallback faces** with OpenType feature tags and variable font axes.

| Source File | Responsibility |
| --- | --- |
| `src/shape/itemize.fol` | `ItemizedRun`, `itemize_line`, `is_ligature_trigger`, `is_ascii_fast_run` |
| `src/shape/cluster.fol` | `ClusterInfo`, `analyze_clusters` (VS15/VS16/ZWJ presentation & cell widths) |
| `src/shape/lib.fol` | `Shaper`, `ShapedGlyph`, `ShapedRun`, `new_shaper`, `set_features`, `set_axes`, `shape_itemized_run`, `shape_codepoints`, `shape_line`, `close` |

---

## Multi-Font Run Itemization (`itemize.fol`)

Before HarfBuzz can shape a line of text, it must be partitioned into homogeneous runs sharing a single direction, face, script, and style.

```fol
typ[exp] ItemizedRun: rec = {
    start: int,
    end: int,
    face_id: int,
    script: int,
    is_rtl: bol,
    style_bits: int,
    is_sprite: bol,
    is_pua: bol,
    synthetic_bold: bol,
    synthetic_italic: bol,
};
```

### How `itemize_line` Splits Runs

`itemize_line(sys, cps, styles, force_ltr)` executes in two nested passes:

1. **BiDi splitting**: Calls `unicode::resolve_runs(cps, force_ltr)` to obtain visual-order `LTR` and `RTL` spans.
2. **Per-codepoint resolution & coalescing** inside each BiDi span:
   - **Inheriting marks** (`ZWJ` `U+200D`, `VS15` `U+FE0E`, `VS16` `U+FE0F`, skin-tone modifiers `U+1F3FB..U+1F3FF`, and `SCRIPT_INHERITED` combining marks) stay attached to the active base run (unless the active run is a sprite or PUA icon) so accented characters like `e + U+0301` and emoji ZWJ sequences shape as one cluster in the base face.
   - **Lookahead variation selector preference**: Before calling `fontdb::resolve_glyph`, `itemize_line` peeks at `cps[i + 1]` — `VS16` sets `prefer_color = true`, while `VS15` sets `force_mono = true`.
   - **PUA isolation**: `CAT_NERD_PUA` icons are never merged with neighboring runs (`not is_pua and not cur_pua`), guaranteeing each icon receives independent constraint placement.
   - **Script inheritance across `SCRIPT_COMMON`**: Spaces and punctuation (`SCRIPT_COMMON`) coalesce with the surrounding script and face instead of fragmenting HarfBuzz runs.
   - **Run compatibility**: Two non-PUA codepoints coalesce when they share `(is_sprite, face_id, style_bits, synthetic_bold, synthetic_italic)` and compatible scripts.

### ASCII Fast-Path Helpers

- `is_ligature_trigger(cp: int): bol` — Returns `true` for the 24 ASCII programming ligature trigger punctuation bytes: `! # $ % & * + - . / : ; < = > ? @ [ \ ] ^ _ | ~`.
- `is_ascii_fast_run(cps[bor]: vec[int], start: int, end: int): bol` — Returns `true` when `[start, end)` is non-empty and every codepoint is printable ASCII (`32..126`) with no ligature triggers.

---

## Grapheme Cluster Analysis (`cluster.fol`)

```fol
typ[exp] ClusterInfo: rec = {
    start: int,
    end: int,
    cell_width: int,
    prefer_color: bol,
    force_mono: bol,
    is_sprite: bol,
    is_pua: bol,
};
```

`analyze_clusters(cps[bor]: vec[int]): vec[ClusterInfo]` segments `cps` with `unicode::segment_clusters`, computes `unicode::cluster_width(..., true)`, and inspects trailing codepoints in each cluster for `VS16` (`65039`), `VS15` (`65038`), and `ZWJ` (`8205`) to determine `prefer_color` and `force_mono`.

---

## HarfBuzz `Shaper` (`lib.fol`)

### Types

```fol
typ[exp] ShapedGlyph: rec = {
    glyph_id: int,
    face_id: int,
    cluster: int,
    x_advance_266: int,
    y_advance_266: int,
    x_offset_266: int,
    y_offset_266: int,
    px_advance: int,
    px_x_offset: int,
    px_y_offset: int,
    synthetic_bold: bol,
    synthetic_italic: bol,
    is_sprite: bol,
    cp: int,
};

typ[exp] ShapedRun: rec = {
    face_id: int,
    script: int,
    is_rtl: bol,
    style_bits: int,
    is_sprite: bol,
    is_pua: bol,
    start: int,
    end: int,
    glyphs: vec[ShapedGlyph],
};

typ[exp] Shaper: rec = {
    hb_buf: hb::HbBuffer,
    features: vec[spec::FeatureTag],
    axes: vec[spec::VarAxis],
};
```

`ShapedGlyph` exposes both HarfBuzz's native 26.6 fixed-point coordinates (`*_266`) and rounded integer pixel metrics (`px_advance`, `px_x_offset`, `px_y_offset`). `cluster` is rebased from run-relative to line-absolute codepoint indices (`run.start + raw[gi].cluster`).

### Procedures

| Procedure | Signature | Description |
| --- | --- | --- |
| `new_shaper` | `pro[exp] new_shaper(): Shaper` | Allocates a reusable `hb::HbBuffer` |
| `set_features` | `pro[exp] set_features(sh[mut, bor]: Shaper, feats: vec[spec::FeatureTag]): non` | Configures OpenType features (filtered per face PostScript name during shaping) |
| `set_axes` | `pro[exp] set_axes(sh[mut, bor]: Shaper, axes: vec[spec::VarAxis]): non` | Configures variable font axes applied via `hb_font_set_variations` |
| `shape_itemized_run` | `pro[exp] shape_itemized_run(sh[mut, bor]: Shaper, sys[mut, bor]: fontdb::FontSystem, cps[bor]: vec[int], run[bor]: ItemizedRun): ShapedRun` | Shapes one `ItemizedRun`. Sprite runs (`run.is_sprite` or `run.face_id < 0`) bypass HarfBuzz and emit 1-cell advance glyphs directly. Font runs check out `sys.hb_fonts[run.face_id]`, apply variations & PostScript-scoped features, set direction (`HB_DIRECTION_RTL`/`LTR`) and ISO-15924 script via `hb_script_from_string`, call `hb_buffer_guess_segment_properties` + `hb_shape`, and read glyph infos & positions |
| `shape_codepoints` | `pro[exp] shape_codepoints(sh[mut, bor]: Shaper, sys[mut, bor]: fontdb::FontSystem, cps[bor]: vec[int], styles[bor]: vec[int], force_ltr: bol): vec[ShapedRun]` | Itemizes and shapes a codepoint vector with per-codepoint styles |
| `shape_line` | `pro[exp] shape_line(sh[mut, bor]: Shaper, sys[mut, bor]: fontdb::FontSystem, text: str, style_bits: int, force_ltr: bol): vec[ShapedRun]` | Convenience UTF-8 wrapper with uniform `style_bits` |
| `close` | `pro[exp] close(sh: Shaper): non` | Destroys the owned `hb::HbBuffer` |

## Example

```fol
use fontdb: loc = {"fontdb"};
use shape: loc = {"shape"};
use spec: loc = {"spec"};

pro[] shape_sample(): int = {
    var[mut] sys: fontdb::FontSystem = fontdb::init("DejaVu Sans Mono", 13.0, 96.0) || on(_e) {
        return 1;
    };
    var[mut] sh: shape::Shaper = shape::new_shaper();
    shape::set_features([mut, bor]sh, spec::parse_features("+liga,-calt"));
    shape::set_axes([mut, bor]sh, spec::parse_axes("wght=500"));

    var runs: vec[shape::ShapedRun] = shape::shape_line(
        [mut, bor]sh,
        [mut, bor]sys,
        "fn -> a !== b مرحبا",
        fontdb::STYLE_REGULAR,
        false,
    );
    var count: int = .len(runs);

    shape::close([mov]sh);
    fontdb::close([mov]sys);
    return count;
};
```
