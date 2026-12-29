# Font Database & 8-Tier Fallback (`fontdb`)

The `fontdb` module (`src/fontdb/`) owns the live FreeType2 library handle, Fontconfig configuration handle, dynamic SoA `FacePool`, metric probing, stem darkening, and deterministic 8-tier glyph fallback resolution.

| Source File | Responsibility |
| --- | --- |
| `src/fontdb/state.fol` | `FontSystem`, `FaceTable`, `FaceMeta`, `FaceId`, `FaceStyle`, `ResolverCaches`, `STYLE_*` constants |
| `src/fontdb/lib.fol` | `init`, `close`, `set_size`, `set_modify`, `set_style_fonts`, `set_stem_darkening`, `add_symbol_map`, `add_narrow_symbol`, `clear_maps`, `resolve_glyph`, `list_fonts`, `list_installed_families` |
| `src/fontdb/pool.fol` | Dynamic `open_face`, `recalibrate_all`, `face_has_cp`, `measure_face_at`, O(1) `take_*`/`put_*` handle accessors, destructors |
| `src/fontdb/fc_query.fol` | Fontconfig `match_font_spec`, `match_family_exact`, `match_for_cp_list`, `match_for_cp`, `list_installed_fonts`, CSS <-> FC weight/slant maps |
| `src/fontdb/probe.fol` | FreeType pixel/strike sizing (`apply_ft_pixel_size`), HarfBuzz size sync (`sync_hb_size`), `measure_primary_metrics`, `compute_slot_calibration` |
| `src/fontdb/resolve.fol` | Deterministic 8-tier fallback resolver (`resolve_cp`), `ResolvedGlyph`, `TIER_*` constants & `tier_name` |

---

## `FontSystem` Lifecycle & Stem Darkening (`lib.fol`, `state.fol`)

### Style Bit Constants

```fol
con[exp] STYLE_REGULAR: int = 0;
con[exp] STYLE_BOLD: int = 1;
con[exp] STYLE_ITALIC: int = 2;
con[exp] STYLE_BOLD_ITALIC: int = 3;
```

### Initializing and Closing `FontSystem`

```fol
pro[exp] init(family_spec: str, pt_size: flt, dpi: flt): FontSystem / str
pro[exp] close(sys: FontSystem): non
```

During `fontdb::init`:
1. Calls `FT_Init_FreeType`.
2. Enables FreeType stem darkening (`enable_stem_darkening`) on the `"cff"`, `"type1"`, `"t1cid"`, and `"autofitter"` drivers by setting `no-stem-darkening = 0` and balanced `darkening-parameters = { 500, 350, 1000, 350, 1667, 250, 2333, 0 }`.
3. Configures FreeType's 5-tap default LCD filter (`FT_Library_SetLcdFilter(ft_lib, 2)`).
4. Loads the system Fontconfig configuration (`FcInitLoadConfigAndFonts`).
5. Parses `family_spec` via `spec::parse_font_spec` and matches the primary regular face (`match_font_spec`).
6. Opens the primary face (`open_face`), measures exact `primary_metrics` at `pt_to_px(pt_size, dpi)`, and computes `sys.cell: metrics::CellMetrics`.
7. Automatically probes and loads matching **Bold** (`weight = 700, slant = 0`), **Italic** (`weight = 400, slant = 1`), and **Bold-Italic** (`weight = 700, slant = 1`) faces from the same primary family into `sys.caches.primary_ids[1..3]` (falling back to slot `0` if a variant is absent).

### Dynamic Runtime Updates

| Procedure | Signature | Effect |
| --- | --- | --- |
| `set_size` | `pro[exp] set_size(sys[mut, bor]: FontSystem, pt_size: flt, dpi: flt): non` | Recomputes `primary_px`, re-measures primary `FontMetrics` & `CellMetrics`, calls `recalibrate_all` across every open face, and syncs all `HbFont` scales |
| `set_modify` | `pro[exp] set_modify(sys[mut, bor]: FontSystem, mod[bor]: metrics::ModifyFont): non` | Updates `sys.modify`, recomputes `sys.cell`, and calls `recalibrate_all` |
| `set_style_fonts` | `pro[exp] set_style_fonts(sys[mut, bor]: FontSystem, bold: str, italic: str, bold_italic: str): non` | Overrides styled primary slots (`""` or `"auto"` re-matches the primary family's own variant) |
| `set_stem_darkening` | `pro[exp] set_stem_darkening(sys[mut, bor]: FontSystem, enabled: bol): non` | Toggles stem darkening at runtime on `sys.ft_lib` (`set_stem_darkening_lib` / `enable_stem_darkening` also accept `ft::FtLibrary` directly) |
| `add_symbol_map` | `pro[exp] add_symbol_map(sys[mut, bor]: FontSystem, line: str): bol` | Parses and appends a `SymbolMapEntry`; clears `missing_cps` negative cache |
| `add_narrow_symbol` | `pro[exp] add_narrow_symbol(sys[mut, bor]: FontSystem, line: str): bol` | Parses and appends a `NarrowSymbolEntry` |
| `clear_maps` | `pro[exp] clear_maps(sys[mut, bor]: FontSystem): non` | Clears `sym_map`, `narrow_map`, and `missing_cps` |
| `list_fonts` | `pro[exp] list_fonts(sys[bor]: FontSystem): vec[InstalledFont]` | Lists all installed Fontconfig fonts using `sys.fc_cfg` |
| `list_installed_families` | `pro[exp] list_installed_families(): vec[InstalledFont]` | Standalone font listing (loads and destroys a temporary `FcConfig`) |

---

## Dynamic SoA `FacePool` (`pool.fol`)

Unlike fixed-slot fallback tables, `FontSystem` grows dynamically via parallel Structure-of-Arrays vectors:

- `sys.table.metas: vec[FaceMeta]` — Copyable metadata (`id`, `path`, `face_index`, `family`, `style_name`, `postscript_name`, `weight`, `italic`, `is_primary`, `is_color`, `is_scalable`, `is_monospace`, `calib_kind`, `calib`).
- `sys.ft_faces: vec[ft::FtFace]` — Linear FreeType face handles.
- `sys.hb_blobs: vec[hb::HbBlob]`, `sys.hb_faces: vec[hb::HbFace]`, `sys.hb_fonts: vec[hb::HbFont]` — Linear HarfBuzz handles created from the same font file path and face index.

`open_face(sys, match, is_primary, calib_kind)` deduplicates by `(path, face_index, calib_kind)` (`find_loaded`), selects palette `0` via `FT_Palette_Select` for color faces, computes `FaceCalibration` via `compute_slot_calibration`, and immediately calls `sync_hb_size` so HarfBuzz advances match FreeType's `calibrated_px`.

---

## Metric Probing (`probe.fol`)

- `measure_primary_metrics(face, px, is_scalable)` probes `'M'` (`77`) for advance, `'H'` (`72`) for cap height, `'x'` (`120`) for x-height, plus FreeType `FT_Size_Metrics` (`ascender`, `descender`, `height`, `max_advance`) and underline position/thickness scaled by `px / units_per_EM`.
- `compute_slot_calibration(face, primary_px, cm, calib_kind, is_scalable, is_color)` probes representative codepoints suited to the face's calibration kind before calling `metrics::calibrate_face`:
  - `CALIB_NERD_ICON`: `U+F07B` (`61563`, folder icon) and `U+EA01` (`59905`, codicon)
  - `CALIB_SYMBOL`: `U+2744` (`10052`, `❄`), `U+2716` (`10006`, `✖`), `U+2192` (`8594`, `→`)
  - `CALIB_CJK`: `U+4E2D` (`20013`, `中`)
  - `CALIB_EMOJI`: `primary_px` square span
  - `CALIB_TEXT`: `'H'` (`72`) for cap height and `'M'` (`77`) for advance/width

---

## Fontconfig Queries (`fc_query.fol`)

Exported spacing constants: `FC_SPACING_PROPORTIONAL` (`0`), `FC_SPACING_DUAL` (`90`), `FC_SPACING_MONO` (`100`), `FC_SPACING_CHARCELL` (`110`).

Weight and slant converters (`weight_to_fc`, `fc_to_weight`, `slant_to_fc`) translate CSS weights (`100..900`) and `spec::SLANT_*` values to Fontconfig's internal scales (`0..210` for weight; `0`/`100`/`110` for slant).

`match_for_cp_list` constructs an `FcPattern` with an `FcCharSet` containing the requested codepoint, calls `FcConfigSubstitute` + `FcDefaultSubstitute` + `FcFontSort`, inspects up to 16 candidates, and partitions preferred matches (`prefer_color` or `prefer_mono`) ahead of general candidates so every caller gets verified FreeType coverage (`face_has_cp` != 0).

---

## Deterministic 8-Tier Fallback Resolver (`resolve.fol`)

`fontdb::resolve_glyph(sys, cp, style_bits, prefer_color, force_mono)` (delegating to `resolve_cp`) returns a `ResolvedGlyph`:

```fol
typ[exp] ResolvedGlyph: rec = {
    found: bol,
    face_id: int,
    glyph_id: int,
    tier: int,
    synthetic_bold: bol,
    synthetic_italic: bol,
    is_sprite: bol,
};
```

### Resolution Priority Order

| Priority | Constant | `tier_name` | Behavior |
| --- | --- | --- | --- |
| **0 (Pre-check)** | `TIER_SPRITE` (`9`) | `"sprite"` | Codepoints classified as `CAT_SPRITE` short-circuit directly to procedural sprite rendering (`face_id = -1`, `is_sprite = true`). |
| **Tier 1** | `TIER_SYMMAP` (`1`) | `"symbol_map"` | Explicit user `symbol_map` entry always wins when the mapped family contains `cp`. |
| **Tier 2** | `TIER_PRIMARY_STYLED` (`2`) | `"primary_styled"` | Checked before all automatic fallbacks (unless color emoji is requested) so Nerd-patched primary fonts like `Goku` or `JetBrainsMono NF` are never shadowed. Sets `synthetic_bold`/`synthetic_italic` if the matched face lacks native weight/slant. |
| **Tier 3** | `TIER_PRIMARY_BASE` (`3`) | `"primary_base"` | Primary regular face (slot `0`) with synthetic bold/italic if the styled variant lacked `cp`. |
| **Negative Cache** | `TIER_NONE` (`0`) | `"missing"` | If `cp` is recorded in `sys.caches.missing_cps`, returns immediately with zero Fontconfig calls. |
| **Tier 4** | `TIER_EMOJI` (`4`) | `"color_emoji"` | When `prefer_color` or `CAT_EMOJI` (and not `force_mono`), probes Fontconfig for `"emoji"` with `color=true` once and caches `emoji_face_id` (`CALIB_EMOJI`). |
| **Tier 5** | `TIER_NERD_PUA` (`5`) | `"auto_nerd_pua"` | For `CAT_NERD_PUA`, probes `"Symbols Nerd Font Mono"` then `"Symbols Nerd Font"` once and caches `nerd_face_id` (`CALIB_NERD_ICON`). |
| **Tier 6** | `TIER_MONO_SYM` (`6`) | `"mono_symbol"` | For `CAT_MATH_ARROW`, `CAT_DINGBAT`, or `CAT_GEOMETRIC`, probes `"DejaVu Sans Mono"`, `"Noto Sans Symbols 2"`, and `"FreeMono"` once (`CALIB_SYMBOL`). |
| **Tier 7** | `TIER_SCRIPT_CACHE` (`7`) | `"script_cache"` | Indexed by `script * 4 + style_bits` (`SCRIPT_COUNT * 4` slots), preserving real bold/italic fallback faces per script with zero Fontconfig calls on warm lookups. |
| **Tier 8** | `TIER_FC_GENERAL` (`8`) | `"fc_general"` | Calls `match_for_cp_list` with real `(weight, slant)` matching, verifies coverage via `FT_Get_Char_Index`, populates `script_cache[sc * 4 + style_bits]`, and opens the calibrated face. |

If a color emoji request misses all fallback tiers, `resolve_cp` performs one final check against the primary base face (`TIER_PRIMARY_BASE`) before recording `cp` in `missing_cps` and returning `TIER_NONE`.
