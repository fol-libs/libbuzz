# Rasterization & Procedural Sprites (`raster`, `sprites`)

`libbuzz` combines two complementary pixel-generation pipelines:
- **`raster` (`src/raster/`)** — Native FreeType2 rasterization supporting calibrated vector-fit monochrome glyphs, area-weighted resampling, synthetic bold/italic, CBDT/SBIX/COLR color emoji, 5-tap LCD RGB/BGR subpixel rendering, and Kitty `OSC 66` scaled text.
- **`sprites` (`src/sprites/`)** — Pure-FOL analytical pixel-exact terminal sprites producing crisp 0-gap Box Drawing, Block Elements, uniform Braille, Powerline separators, FiraCode progress/spinners, Legacy Computing sextants, and Octants without invoking FreeType.

---

## Unified Rasterizer Dispatcher (`src/raster/lib.fol`)

### Hinting Modes & `RasterConfig`

```fol
con[exp] HINT_NONE: int = 0;    // FT_LOAD_NO_HINTING
con[exp] HINT_LIGHT: int = 1;   // FT_LOAD_TARGET_LIGHT (default)
con[exp] HINT_NORMAL: int = 2;  // FT_LOAD_TARGET_NORMAL
con[exp] HINT_MONO: int = 3;    // FT_LOAD_TARGET_MONO

typ[exp] RasterConfig: rec = {
    lcd_mode: bol,
    lcd_bgr: bol,
    hint_mode: int,
    stem_darkening: bol,
};
```

`default_config()` returns `{ lcd_mode = false, lcd_bgr = false, hint_mode = HINT_LIGHT, stem_darkening = true }`.

### Request & Result Types (`src/raster/fit.fol`)

```fol
con[exp] FT_LOAD_RENDER: int = 4;
con[exp] FT_LOAD_NO_BITMAP: int = 8;
con[exp] FT_LOAD_NO_HINTING: int = 2;
con[exp] FT_LOAD_TARGET_NORMAL: int = 0;
con[exp] FT_LOAD_TARGET_LIGHT: int = 65536;
con[exp] FT_LOAD_TARGET_MONO: int = 131072;
con[exp] FT_LOAD_TARGET_LCD: int = 196608;
con[exp] FT_LOAD_COLOR: int = 1048576;

typ[exp] RasterRequest: rec = {
    face_id: int,
    glyph_id: int,
    cp: int,
    cell_span: int,
    target_w: int,
    target_h: int,
    baseline: int,
    optical_mid_y: int,
    synthetic_bold: bol,
    synthetic_italic: bol,
    is_sprite: bol,
};

typ[exp] RasterResult: rec = {
    ok: bol,
    image: cache::RasterImage,
    dst_x: int,
    dst_y: int,
    ink_w: int,
    ink_h: int,
    clipped_pixels: int,
    used_vector_refit: bol,
    used_px: int,
};
```

### Dispatch Order (`rasterize_glyph` / `rasterize_cell_cp`)

`rasterize_cell_cp(sys, cfg, face_id, glyph_id, cp, cell_span, synthetic_bold, synthetic_italic, is_sprite)` constructs a `RasterRequest` sized to `cell_w * cell_span` by `cell_h` and delegates to `rasterize_glyph(sys, cfg, req)`, which dispatches in strict order:

1. **Analytical sprites** (`req.is_sprite or sprites::sprite_has(req.cp)`) -> `sprites::sprite_rasterize_u8(req.cp, tw, th)` emitting `cache::IMG_MONO8` with `clipped_pixels = 0`.
2. **Color faces** (`sys.table.metas[req.face_id].is_color`) -> `rasterize_color_emoji(sys, req)` emitting `cache::IMG_COLOR_RGBA`.
3. **LCD subpixel mode** (`cfg.lcd_mode`) -> `rasterize_lcd_subpixel_ex(sys, req, cfg.lcd_bgr, lcd_hflags)` emitting `cache::IMG_LCD_RGB`.
4. **Vector-fit monochrome** -> `rasterize_mono_fitted(sys, req, hflags)` emitting `cache::IMG_MONO8`.

---

## Native FreeType Vector-Fit (`src/raster/fit.fol`)

`rasterize_mono_fitted(sys, req, hint_flags)` renders glyphs with zero clipping:

1. Loads the glyph at the face's pre-calibrated `calibrated_px` (with `FT_LOAD_NO_BITMAP` on scalable non-color faces so embedded strikes do not defeat hinting).
2. Evaluates `constraint::solve_placement` using `constraint::rule_for` and `baseline + calib.baseline_shift`.
3. **Native outline refit**: If `p0.needs_scale` and the face is scalable (`scale < 0.995`), re-renders the vector outline natively at `fit_px = max(4, floor(cal_px * p0.scale))` — performing one `-1 px` retry if hinting rounds the bitmap 1 px over budget — records `used_vector_refit = true`, and restores `cal_px` on the face before returning it to the pool.
4. **Fallback downscale**: For non-scalable bitmap strikes (or if any dimension still exceeds `plan.target_w`/`plan.target_h`), downscales cleanly with `downscale_mono`.
5. **Synthetic styles**: Applies `embolden_mono` and/or `italic_shear_mono` when requested.
6. **Blit**: Copies into the `target_w x target_h` canvas via `blit_mono_into_cell`, tracking any out-of-bounds ink in `clipped_pixels`.

### Multi-Glyph Shaped Composition

```fol
typ[exp] ShapedGlyphIn: rec = {
    face_id: int,
    glyph_id: int,
    x_advance_266: int,
    y_advance_266: int,
    x_offset_266: int,
    y_offset_266: int,
    synthetic_bold: bol,
    synthetic_italic: bol,
};
```

`rasterize_shaped_mono(sys, cfg, glyphs, out_w, out_h): vec[u8]` composites an entire HarfBuzz-shaped sequence (such as ligatures or combining-mark clusters) into a single monochrome `out_w x out_h` buffer using 26.6 fixed-point pen accumulation and per-face `calibrated_px` / `baseline_shift`.

---

## Area-Weighted Resampling & Synthetic Styles (`src/raster/resample.fol`)

All bitmap unpacking handles both positive (top-down) and negative (bottom-up) FreeType pitches:

| Function / Procedure | Signature | Description |
| --- | --- | --- |
| `extract_gray_bitmap` | `fun[exp] extract_gray_bitmap(buf[bor]: vec[u8], w: int, h: int, pitch: int, pixel_mode: int): vec[u8]` | Unpacks 1-bit monochrome (`pixel_mode == 1`) or 8-bit grayscale FreeType bitmaps into tightly packed `w * h` bytes |
| `bgra_to_rgba` | `fun[exp] bgra_to_rgba(buf[bor]: vec[u8], w: int, h: int, pitch: int): vec[u8]` | Swizzles FreeType `BGRA` color bitmaps to `RGBA` |
| `downscale_mono` | `fun[exp] downscale_mono(src[bor]: vec[u8], sw: int, sh: int, dw: int, dh: int): vec[u8]` | Exact area-weighted fractional box filter for 1-channel coverage |
| `downscale_rgba` | `fun[exp] downscale_rgba(src[bor]: vec[u8], sw: int, sh: int, dw: int, dh: int): vec[u8]` | Exact area-weighted fractional box filter for 4-channel RGBA |
| `embolden_mono` | `fun[exp] embolden_mono(src[bor]: vec[u8], w: int, h: int): vec[u8]` | Horizontal synthetic bold (`max(cur, prev * 3 / 4)`) |
| `italic_shear_mono` | `fun[exp] italic_shear_mono(src[bor]: vec[u8], w: int, h: int): vec[u8]` | Vertical-midpoint italic shear (`shift = (h/2 - y) / 5`) |
| `blit_mono_into_cell` | `pro[exp] blit_mono_into_cell(dst[mut, bor]: vec[u8], cw: int, ch: int, src[bor]: vec[u8], sw: int, sh: int, dst_x: int, dst_y: int): int` | Max-blends mono ink into cell canvas and returns count of clipped non-zero pixels |
| `blit_rgba_into_cell` | `pro[exp] blit_rgba_into_cell(dst[mut, bor]: vec[u8], cw: int, ch: int, src[bor]: vec[u8], sw: int, sh: int, dst_x: int, dst_y: int): int` | Blits RGBA pixels into cell canvas and returns count of clipped non-transparent pixels |

---

## Color Emoji (`src/raster/color.fol`)

`rasterize_color_emoji(sys, req)` loads glyphs with `FT_LOAD_COLOR | FT_LOAD_RENDER`, supporting CBDT/CBLC bitmap strikes (Noto Color Emoji), SBIX bitmap strikes (Apple Color Emoji), and FreeType 2.13+ COLRv0/v1 vector color emoji rendered to `FT_PIXEL_MODE_BGRA` (`7`).

- If FreeType returns a non-BGRA pixel mode for a color-flagged face, it gracefully falls back to `rasterize_mono_fitted`.
- Otherwise it converts BGRA -> RGBA (`bgra_to_rgba`), preserves aspect ratio inside `(tw - 2) x (th - 2)` via `downscale_rgba`, centers inside the cell, and returns `cache::IMG_COLOR_RGBA`.

---

## Subpixel LCD Rendering (`src/raster/lcd.fol`)

`libbuzz` enables FreeType's 5-tap LCD filter (`FT_Library_SetLcdFilter(..., 2)`) during `fontdb::init`. When `RasterConfig.lcd_mode` is `true`:

- `rasterize_lcd_subpixel_ex(sys, req, bgr, hint_flags)` (and convenience wrapper `rasterize_lcd_subpixel(sys, req)`) loads the glyph and calls `FT_Render_Glyph(slot, 3)` (`FT_RENDER_MODE_LCD`).
- Compensates for the 5-tap horizontal filter padding (`filter_pad`, up to `2 px`) so placement aligns on true glyph metrics while preserving subpixel fringe coverage.
- Supports both RGB and BGR subpixel panel layouts (`cfg.lcd_bgr`), native vector refit, LCD-aware area-weighted downscaling, synthetic bold/italic, and emits `cache::IMG_LCD_RGB` (`w * h * 3` bytes).
- `rasterize_shaped_lcd(sys, cfg, glyphs, out_w, out_h): vec[u8]` composites shaped runs directly into a 3-channel RGB coverage buffer.

---

## Kitty `OSC 66` Sized Text (`src/raster/sized.fol`)

`sized.fol` implements multi-cell scaled text matching the Kitty `OSC 66` text sizing protocol (`scale` in `1..7`, fractional scaling `frac_num / frac_den`, horizontal & vertical alignment):

```fol
con[exp] HALIGN_LEFT: int = 0;
con[exp] HALIGN_CENTER: int = 1;
con[exp] HALIGN_RIGHT: int = 2;

con[exp] VALIGN_TOP: int = 0;
con[exp] VALIGN_CENTER: int = 1;
con[exp] VALIGN_BOTTOM: int = 2;

typ[exp] SizedTextSpec: rec = {
    scale: int,
    frac_num: int,
    frac_den: int,
    halign: int,
    valign: int,
};
```

| Procedure / Function | Signature | Description |
| --- | --- | --- |
| `default_sized` | `fun[exp] default_sized(scale: int): SizedTextSpec` | Clamps `scale` to `1..7` with `1/1` fraction, left/top alignment |
| `rasterize_sized_mono` | `pro[exp] rasterize_sized_mono(sys[mut, bor]: fontdb::FontSystem, face_id: int, glyph_id: int, cp: int, sp[bor]: SizedTextSpec): RasterResult` | Rasterizes a single scaled glyph into a `(cell_w * scale) x (cell_h * scale)` `IMG_MONO8` canvas |
| `rasterize_sized_span_rgba` | `pro[exp] rasterize_sized_span_rgba(sys[mut, bor]: fontdb::FontSystem, utf8_text: str, style_bits: int, sp[bor]: SizedTextSpec, fg_rgb: int, dim_pct: int, box_w: int, box_h: int): vec[u8]` | Rasterizes a full multi-glyph UTF-8 span (with automatic advance shrink-to-fit up to 3 iterations, fallback resolution, color emoji un-premultiplication, and dim percentage) into straight RGBA8 |
| `rasterize_sized_span_rgba_ex` | `pro[exp] rasterize_sized_span_rgba_ex(..., flags: int, dim_pct: int, box_w: int, box_h: int): vec[u8]` | Same as above plus scaled decorations via `flags` bitmask: bit `8` = underline, bit `32` = strikethrough, bit `131072` = overline |

---

## Analytical Procedural Sprites (`src/sprites/`)

Font-rendered box drawing and Powerline glyphs routinely suffer from hairline seams, misaligned stroke weights, or clipped tips at non-integer zoom levels. `sprites` renders these ranges analytically in pure FOL directly onto the exact `w x h` pixel grid:

| Entry Point | File | Codepoint Range | Description |
| --- | --- | --- | --- |
| `sprite_has(cp)` | `lib.fol` | All ranges below | Fast range check returning `true` if handled analytically |
| `sprite_rasterize_u8(cp, w, h)` | `lib.fol` | All ranges below | Allocates `w * h` zeroed buffer and dispatches to the matching generator |
| `rasterize_box(buf, cp, w, h)` | `box.fol` | `U+2500..U+257F` (`9472..9599`) | Light, heavy, double, and mixed-weight junctions, balanced 2/3/4-dash lines, anti-aliased rounded corners (`U+256D..U+2570`), and anti-aliased diagonals (`U+2571..U+2573`) |
| `rasterize_block(buf, cp, w, h)` | `blocks.fol` | `U+2580..U+259F` (`9600..9631`) | Upper/lower/left/right fractional eighth blocks, shade blocks (alpha `64`/`128`/`192`), and quadrant bitmask blocks |
| *(internal)* `rasterize_braille` | `lib.fol` | `U+2800..U+28FF` (`10240..10495`) | Uniformly spaced 2x4 Braille dot grid (exact symmetry across neighboring cells) |
| `rasterize_powerline(buf, cp, w, h)` | `powerline.fol` | `U+E0B0..U+E0D7` (`57520..57559`) | Anti-aliased filled/outline triangles, semicircles, diagonal wedges, and directional separators |
| `rasterize_progress(buf, cp, w, h)` | `powerline.fol` | `U+EE00..U+EE0B` (`60928..60939`) | FiraCode progress bar caps/tracks (`U+EE00..U+EE05`) and 6-frame rotating ring spinners (`U+EE06..U+EE0B`) |
| `rasterize_octant(buf, cp, w, h)` | `ext.fol` | `U+1CD00..U+1CEAF` (`118016..118447`) | 2x4 sub-cell octant mosaics |
| `rasterize_legacy(buf, cp, w, h)` | `ext.fol` | `U+1FB00..U+1FBEF` (`129792..130031`) | 2x3 sextants (`U+1FB00..U+1FB3B`), eighth vertical/horizontal strips (`U+1FB70..U+1FB7B`), checkerboards (`U+1FB95..U+1FB96`), and mosaic fills |
