# Metrics & Cell Constraints (`metrics`, `constraint`)

Together, `metrics` (`src/metrics/`) and `constraint` (`src/constraint/`) form `libbuzz`'s visual harmony and zero-clipping engine. Both modules are pure FOL with zero native dependencies.

---

## Cell Metrics & `ModifyFont` (`src/metrics/cell.fol`)

### Sizing Helpers

- `round_flt(v: flt): int` — Symmetric half-away-from-zero rounding to `int`.
- `pt_to_px(pt: flt, dpi: flt): int` — Converts typographic points to integer pixels via `max(1, round_flt(pt * dpi / 72.0))`. For example, `13.0 pt` at `96.0 dpi` yields `17 px`.

### Data Structures

```fol
typ[exp] FontMetrics: rec = {
    px_size: int,
    units_per_em: int,
    ascender: int,
    descender: int,
    line_height: int,
    advance: int,
    cap_height: int,
    x_height: int,
    underline_pos: int,
    underline_thickness: int,
    strikeout_pos: int,
    strikeout_thickness: int,
};

typ[exp] ModifyFont: rec = {
    cell_width_px: int,
    cell_width_pct: int,
    cell_height_px: int,
    cell_height_pct: int,
    baseline_px: int,
    underline_pos_px: int,
    underline_thickness_px: int,
    strikethrough_pos_px: int,
    strikethrough_thickness_px: int,
};

typ[exp] CellMetrics: rec = {
    cell_w: int,
    cell_h: int,
    baseline: int,
    optical_mid_y: int,
    cap_height: int,
    x_height: int,
    underline_y: int,
    underline_h: int,
    strike_y: int,
    strike_h: int,
};
```

### Computing `CellMetrics`

`default_modify()` returns a neutral `ModifyFont` with `cell_width_pct = 100`, `cell_height_pct = 100`, and all pixel deltas set to `0`.

`compute_cell_metrics(fm[bor]: FontMetrics, mod[bor]: ModifyFont): CellMetrics` derives the final terminal grid cell geometry:

1. **Cell width & height**:
   - `cell_w = max(1, (base_w * pct_w + 50) / 100 + mod.cell_width_px)`
   - `cell_h = max(1, (base_h * pct_h + 50) / 100 + mod.cell_height_px)`
2. **Baseline**: Splits extra vertical leading (`(cell_h - base_h) / 2`) evenly top and bottom, adds `fm.ascender + mod.baseline_px`, and clamps to `[1, cell_h - 1]`.
3. **Cap height & x-height**: Uses measured `fm.cap_height` / `fm.x_height` when positive, falling back to `72%` of `ascender` and `72%` of `cap_height`.
4. **Optical midpoint (`optical_mid_y`)**:
   ```text
   optical_mid_y = clamp(baseline - (cap_height + x_height) / 4, 0, cell_h - 1)
   ```
   Icons, dingbats, and math symbols align vertically to this midpoint so they appear optically balanced beside lowercase and uppercase letters.
5. **Underline & strikeout**: Positioned relative to `baseline` with `ModifyFont` offsets and clamped inside `[0, cell_h - thickness]`.

---

## Per-Face Fallback Calibration (`src/metrics/calibrate.fol`)

Rendering every fallback font at the primary font's raw `primary_px` causes mismatched visual weights and erratic per-glyph scaling (e.g., `Symbols Nerd Font Mono` icons measuring `17x18 px` inside a `10x18 px` primary cell). `libbuzz` solves this by calibrating **each loaded fallback face once** against the primary `CellMetrics`.

### Calibration Kinds

```fol
con[exp] CALIB_PRIMARY: int = 0;
con[exp] CALIB_TEXT: int = 1;
con[exp] CALIB_CJK: int = 2;
con[exp] CALIB_NERD_ICON: int = 3;
con[exp] CALIB_SYMBOL: int = 4;
con[exp] CALIB_EMOJI: int = 5;
```

### Records

```fol
typ[exp] FallbackProbe: rec = {
    primary_px: int,
    units_per_em: int,
    ascender: int,
    descender: int,
    line_height: int,
    cap_height: int,
    rep_advance: int,
    rep_width: int,
    is_scalable: bol,
    is_color: bol,
};

typ[exp] FaceCalibration: rec = {
    kind: int,
    calibrated_px: int,
    baseline_shift: int,
    optical_center_y: int,
    scale_ratio: flt,
    adv_ratio: flt,
};
```

### Calibration Formulas (`calibrate_face`)

`identity(primary_px, cm)` returns an unscaled `CALIB_PRIMARY` record (`scale_ratio = 1.0`, `baseline_shift = 0`). For fallback faces, `calibrate_face(kind, cm, probe)` applies category-specific scaling:

| Kind | Target Metric | Clamp Range | Baseline Shift |
| --- | --- | --- | --- |
| `CALIB_TEXT` | Matches `cm.cap_height / fb_cap`, then caps advance to `cell_w` if `rep_advance * scale > cell_w` (clamped `[0.78, 1.15]`) | `[0.70, 1.15]` | If `abs(baseline - scaled_asc) > 2`, shifts by `(baseline - scaled_asc) / 4` |
| `CALIB_CJK` | Fits 2-cell width (`2 * cell_w / em_w`) and `cell_h / line_height` | `[0.50, 1.10]` | `0` |
| `CALIB_NERD_ICON` | Fits representative square icon (`max(rep_advance, rep_width)`) inside `cell_w` and `line_height` inside `cell_h` | `[0.35, 1.00]` | `0` |
| `CALIB_SYMBOL` | Fits representative symbol width (`❄`/`✖`/`→`) inside `cell_w` and `line_height` inside `cell_h` (never upscales above `1.0`) | `[0.35, 1.00]` | `0` |
| `CALIB_EMOJI` | Fits 2-cell width (`2 * cell_w / span`) and `cell_h / span` | `[0.25, 1.00]` | `0` |

Finally, `calibrated_px = round_flt(primary_px * scale)` (floored at `min(primary_px, 4)`), or kept at `primary_px` for non-scalable bitmap faces (`not probe.is_scalable`).

---

## Declarative Cell Constraints (`src/constraint/rules.fol`)

### Fitting and Alignment Constants

```fol
con[exp] FIT_NONE: int = 0;        // Keep native size (safety shrink only if > out + 1px)
con[exp] FIT_CONTAIN: int = 1;     // Preserve aspect ratio, shrink only if > available box
con[exp] FIT_STRETCH: int = 2;     // Stretch to exact cell box (edge-to-edge sprites)

con[exp] ALIGN_H_NATIVE: int = 0;  // Use FreeType bearing_x (clamped inside cell)
con[exp] ALIGN_H_CENTER: int = 1;  // Center horizontally in span
con[exp] ALIGN_H_LEFT: int = 2;    // Align to pad_x
con[exp] ALIGN_H_RIGHT: int = 3;   // Align to out_w - pad_x - target_w

con[exp] ALIGN_V_BASELINE: int = 0; // baseline - bearing_y
con[exp] ALIGN_V_OPTICAL: int = 1;  // optical_mid_y - target_h / 2
con[exp] ALIGN_V_CENTER: int = 2;   // (out_h - target_h) / 2
```

```fol
typ[exp] ConstraintRule: rec = {
    fit: int,
    align_h: int,
    align_v: int,
    pad_x: int,
    pad_y: int,
    max_cells: int,
    allow_overflow: bol,
};
```

### Default Rule Matrix (`rule_for`)

`rule_for(cat: int, is_primary: bol, force_mono: bol, narrow_cells: int): ConstraintRule` maps semantic categories to deterministic rules:

| Category | Fit | Horizontal Align | Vertical Align | `max_cells` | `allow_overflow` |
| --- | --- | --- | --- | --- | --- |
| `CAT_SPRITE` | `FIT_STRETCH` | `ALIGN_H_LEFT` | `ALIGN_V_CENTER` | `1` | `false` |
| `CAT_NERD_PUA` | `FIT_CONTAIN` | `ALIGN_H_CENTER` | `ALIGN_V_OPTICAL` | `narrow_cells` if `>= 2`, else `1` | `true` if `narrow_cells >= 2` |
| `CAT_DINGBAT`, `CAT_MATH_ARROW`, `CAT_GEOMETRIC` | `FIT_CONTAIN` | `ALIGN_H_CENTER` | `ALIGN_V_OPTICAL` | `narrow_cells` if `>= 2`, else `1` | `true` if `narrow_cells >= 2` |
| `CAT_EMOJI` | `FIT_CONTAIN` | `ALIGN_H_CENTER` | `ALIGN_V_CENTER` | `1` if `force_mono`, else `2` | `false` |
| `CAT_CJK` | `FIT_CONTAIN` | `ALIGN_H_CENTER` | `ALIGN_V_BASELINE` | `2` | `false` |
| `CAT_TEXT` (`is_primary = true`) | `FIT_NONE` | `ALIGN_H_NATIVE` | `ALIGN_V_BASELINE` | `1` | `false` |
| `CAT_TEXT` (`is_primary = false`) | `FIT_CONTAIN` | `ALIGN_H_NATIVE` | `ALIGN_V_BASELINE` | `1` | `false` |

---

## Placement Solver (`src/constraint/solve.fol`)

```fol
typ[exp] GlyphBox: rec = {
    w: int,
    h: int,
    bearing_x: int,
    bearing_y: int,
};

typ[exp] CellBox: rec = {
    cell_w: int,
    cell_h: int,
    baseline: int,
    optical_mid_y: int,
    span_cells: int,
};

typ[exp] PlacementPlan: rec = {
    target_w: int,
    target_h: int,
    dst_x: int,
    dst_y: int,
    out_w: int,
    out_h: int,
    needs_scale: bol,
    scale: flt,
};
```

`solve_placement(g[bor]: GlyphBox, c[bor]: CellBox, r[bor]: ConstraintRule): PlacementPlan` guarantees the zero-clipping invariant:

- `0 <= dst_x` and `dst_x + target_w <= out_w`
- `0 <= dst_y` and `dst_y + target_h <= out_h`

where `out_w = cell_w * max(1, span_cells)` and `out_h = cell_h`.

When `FIT_CONTAIN` triggers (or `FIT_NONE` triggers its safety shrink because `g.w > out_w + 1` or `g.h > out_h + 1`), `solve_placement` sets `needs_scale = true` and computes the uniform scale factor `scale = min(avail_w / g.w, avail_h / g.h)`. In `raster::rasterize_mono_fitted`, this signal drives native FreeType vector outline refitting before falling back to bitmap downscaling.
