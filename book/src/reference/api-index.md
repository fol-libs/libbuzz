# Complete API Index

Every exported constant (`con[exp]`), record type (`typ[exp]`), pure function (`fun[exp]`), and procedure (`pro[exp]`) in `libbuzz v0.2.1`, grouped by module.

---

## Top-Level (`src/lib.fol`)

- **Re-imported modules**: `unicode`, `spec`, `metrics`, `constraint`, `sprites`, `cache`, `layout`, `fontdb`, `shape`, `raster`, `grid`, `cli`
- **Constants**: `VERSION: str = "0.2.1"`
- **Procedures**:
  - `layout_text_buffer(sys[mut, bor]: fontdb::FontSystem, sh[mut, bor]: shape::Shaper, buf[bor]: layout::TextBuffer): vec[layout::LayoutLine]`

---

## `unicode` (`src/unicode/`)

| File | Exported Symbols |
| --- | --- |
| `lib.fol` | **Types**: `Utf8Step` · **Functions**: `to_u8`, `decode_utf8_at`, `decode_utf8`, `encode_utf8`, `encode_cp` · **Procedures**: `push_utf8_cp` |
| `width.fol` | **Functions**: `is_zero_width`, `is_emoji_presentation`, `is_extended_pictographic`, `is_east_asian_wide`, `char_width`, `is_skin_tone`, `is_regional_indicator`, `cluster_width` |
| `grapheme.fol` | **Constants**: `GB_OTHER`, `GB_CR`, `GB_LF`, `GB_CONTROL`, `GB_EXTEND`, `GB_ZWJ`, `GB_RI`, `GB_PREPEND`, `GB_SPACING_MARK`, `GB_L`, `GB_V`, `GB_T`, `GB_LV`, `GB_LVT`, `GB_EXTPICT`, `GB_KITTY` · **Types**: `ClusterSpan` · **Functions**: `gb_class`, `next_cluster`, `segment_clusters` |
| `script.fol` | **Constants**: `SCRIPT_COMMON`, `SCRIPT_LATIN`, `SCRIPT_GREEK`, `SCRIPT_CYRILLIC`, `SCRIPT_ARABIC`, `SCRIPT_HEBREW`, `SCRIPT_DEVANAGARI`, `SCRIPT_THAI`, `SCRIPT_HAN`, `SCRIPT_HIRAGANA`, `SCRIPT_KATAKANA`, `SCRIPT_HANGUL`, `SCRIPT_INHERITED`, `SCRIPT_BENGALI`, `SCRIPT_TAMIL`, `SCRIPT_GEORGIAN`, `SCRIPT_ARMENIAN`, `SCRIPT_ETHIOPIC`, `SCRIPT_KHMER`, `SCRIPT_MYANMAR`, `SCRIPT_TIBETAN`, `SCRIPT_COUNT` · **Functions**: `detect_script`, `is_rtl_script`, `is_cjk_script`, `script_tag`, `script_name` |
| `category.fol` | **Constants**: `CAT_TEXT`, `CAT_NERD_PUA`, `CAT_EMOJI`, `CAT_DINGBAT`, `CAT_MATH_ARROW`, `CAT_GEOMETRIC`, `CAT_SPRITE`, `CAT_CJK` · **Functions**: `is_sprite_cp`, `is_nerd_pua`, `classify_category`, `category_name` |
| `bidi.fol` | **Constants**: `DIR_LTR`, `DIR_RTL`, `BIDI_L`, `BIDI_R`, `BIDI_AL`, `BIDI_EN`, `BIDI_AN`, `BIDI_WS`, `BIDI_ON`, `BIDI_NSM` · **Types**: `BidiRun` · **Functions**: `bidi_class`, `paragraph_dir`, `resolve_runs` |
| `linebreak.fol` | **Constants**: `BREAK_PROHIBITED`, `BREAK_ALLOWED`, `BREAK_MANDATORY`, `LB_BK`, `LB_CR`, `LB_LF`, `LB_SP`, `LB_ZW`, `LB_OP`, `LB_CL`, `LB_EX`, `LB_IS`, `LB_HY`, `LB_BA`, `LB_AL`, `LB_NU`, `LB_ID`, `LB_CM`, `LB_GL`, `LB_WJ` · **Functions**: `lb_class`, `break_opportunities` |

---

## `spec` (`src/spec/`)

| File | Exported Symbols |
| --- | --- |
| `lib.fol` | **Constants**: `WEIGHT_THIN`, `WEIGHT_EXTRALIGHT`, `WEIGHT_LIGHT`, `WEIGHT_REGULAR`, `WEIGHT_MEDIUM`, `WEIGHT_SEMIBOLD`, `WEIGHT_BOLD`, `WEIGHT_EXTRABOLD`, `WEIGHT_BLACK`, `SLANT_NORMAL`, `SLANT_ITALIC`, `SLANT_OBLIQUE` · **Types**: `FontSpec` · **Functions**: `default_spec`, `weight_from_name`, `slant_from_name`, `parse_font_spec` |
| `features.fol` | **Types**: `FeatureTag`, `VarAxis` · **Functions**: `trim`, `parse_int_dec`, `parse_flt_dec`, `tag_to_u32`, `parse_feature`, `parse_features`, `parse_axis`, `parse_axes`, `features_for_ps` |
| `symmap.fol` | **Types**: `CodepointRange`, `SymbolMapEntry`, `NarrowSymbolEntry` · **Functions**: `parse_hex_cp`, `parse_range`, `parse_ranges`, `parse_symbol_map_line`, `parse_narrow_symbol_line`, `ranges_contain`, `lookup_symbol_map`, `lookup_narrow_cells` |

---

## `metrics` (`src/metrics/`)

| File | Exported Symbols |
| --- | --- |
| `cell.fol` | **Types**: `FontMetrics`, `ModifyFont`, `CellMetrics` · **Functions**: `default_modify`, `round_flt`, `pt_to_px`, `compute_cell_metrics` |
| `calibrate.fol` | **Constants**: `CALIB_PRIMARY`, `CALIB_TEXT`, `CALIB_CJK`, `CALIB_NERD_ICON`, `CALIB_SYMBOL`, `CALIB_EMOJI` · **Types**: `FaceCalibration`, `FallbackProbe` · **Functions**: `identity`, `calibrate_face` |

---

## `constraint` (`src/constraint/`)

| File | Exported Symbols |
| --- | --- |
| `rules.fol` | **Constants**: `FIT_NONE`, `FIT_CONTAIN`, `FIT_STRETCH`, `ALIGN_H_NATIVE`, `ALIGN_H_CENTER`, `ALIGN_H_LEFT`, `ALIGN_H_RIGHT`, `ALIGN_V_BASELINE`, `ALIGN_V_OPTICAL`, `ALIGN_V_CENTER` · **Types**: `ConstraintRule` · **Functions**: `rule_for` |
| `solve.fol` | **Types**: `GlyphBox`, `CellBox`, `PlacementPlan` · **Functions**: `solve_placement` |

---

## `sprites` (`src/sprites/`)

| File | Exported Symbols |
| --- | --- |
| `lib.fol` | **Functions**: `sprite_has` · **Procedures**: `sprite_rasterize_u8` |
| `box.fol` | **Procedures**: `rasterize_box` |
| `blocks.fol` | **Procedures**: `rasterize_block` |
| `powerline.fol` | **Procedures**: `rasterize_powerline`, `rasterize_progress` |
| `ext.fol` | **Procedures**: `rasterize_legacy`, `rasterize_octant` |

---

## `cache` (`src/cache/`)

| File | Exported Symbols |
| --- | --- |
| `lib.fol` | **Constants**: `IMG_NONE`, `IMG_MONO8`, `IMG_COLOR_RGBA`, `IMG_LCD_RGB` · **Types**: `GlyphKey`, `RasterImage`, `CachedGlyph`, `GlyphCache` · **Functions**: `key_eq`, `key_hash`, `new_cache` · **Procedures**: `clear`, `lookup`, `insert` |
| `atlas.fol` | **Constants**: `TEX_MONO8`, `TEX_COLOR_RGBA`, `TEX_LCD_RGB` · **Types**: `AtlasUploadOp`, `AtlasRect`, `Shelf`, `AtlasPlane`, `AtlasPacker` · **Functions**: `new_packer` · **Procedures**: `pack_image`, `drain_uploads`, `reset_all` |

---

## `layout` (`src/layout/`)

| File | Exported Symbols |
| --- | --- |
| `model.fol` | **Constants**: `WRAP_NONE`, `WRAP_WORD`, `WRAP_GLYPH`, `ALIGN_LEFT`, `ALIGN_CENTER`, `ALIGN_RIGHT` · **Types**: `Metrics`, `Attrs`, `TextSpan`, `ShapedInputGlyph`, `LayoutGlyph`, `LayoutLine`, `TextBuffer` · **Functions**: `default_attrs`, `new_buffer` · **Procedures**: `set_size`, `set_wrap`, `set_align`, `set_text`, `set_rich_text` |
| `wrap.fol` | **Functions**: `layout_shaped`, `layout_monospace` |
| `cursor.fol` | **Types**: `Cursor`, `Selection`, `Rect` · **Functions**: `hit_test`, `selection_rects` |

---

## `fontdb` (`src/fontdb/`)

| File | Exported Symbols |
| --- | --- |
| `state.fol` | **Constants**: `STYLE_REGULAR`, `STYLE_BOLD`, `STYLE_ITALIC`, `STYLE_BOLD_ITALIC` · **Types**: `FaceId`, `FaceStyle`, `FaceMeta`, `FaceTable`, `ResolverCaches`, `FontSystem` · **Functions**: `new_table`, `new_caches` |
| `lib.fol` | **Procedures**: `set_stem_darkening_lib`, `enable_stem_darkening`, `set_stem_darkening`, `init`, `set_size`, `set_modify`, `add_symbol_map`, `add_narrow_symbol`, `resolve_glyph`, `set_style_fonts`, `clear_maps`, `list_installed_families`, `list_fonts`, `close` |
| `pool.fol` | **Functions**: `find_loaded` · **Procedures**: `take_ft_face`, `put_ft_face`, `take_hb_font`, `put_hb_font`, `open_face`, `measure_face_at`, `recalibrate_all`, `face_has_cp`, `destroy_hb_fonts`, `destroy_hb_faces`, `destroy_hb_blobs`, `destroy_ft_faces` |
| `fc_query.fol` | **Constants**: `FC_SPACING_PROPORTIONAL`, `FC_SPACING_DUAL`, `FC_SPACING_MONO`, `FC_SPACING_CHARCELL` · **Types**: `FontMatch`, `InstalledFont` · **Functions**: `empty_match`, `weight_to_fc`, `fc_to_weight`, `slant_to_fc` · **Procedures**: `match_font_spec`, `match_family_exact`, `match_for_cp_list`, `match_for_cp`, `list_installed_fonts` |
| `probe.fol` | **Procedures**: `apply_ft_pixel_size`, `sync_hb_size`, `measure_primary_metrics`, `compute_slot_calibration` |
| `resolve.fol` | **Constants**: `TIER_NONE`, `TIER_SYMMAP`, `TIER_PRIMARY_STYLED`, `TIER_PRIMARY_BASE`, `TIER_EMOJI`, `TIER_NERD_PUA`, `TIER_MONO_SYM`, `TIER_SCRIPT_CACHE`, `TIER_FC_GENERAL`, `TIER_SPRITE` · **Types**: `ResolvedGlyph` · **Functions**: `tier_name` · **Procedures**: `resolve_cp` |

---

## `shape` (`src/shape/`)

| File | Exported Symbols |
| --- | --- |
| `lib.fol` | **Types**: `ShapedGlyph`, `ShapedRun`, `Shaper` · **Procedures**: `new_shaper`, `set_features`, `set_axes`, `shape_itemized_run`, `shape_codepoints`, `shape_line`, `close` |
| `itemize.fol` | **Types**: `ItemizedRun` · **Functions**: `is_ligature_trigger`, `is_ascii_fast_run` · **Procedures**: `itemize_line` |
| `cluster.fol` | **Types**: `ClusterInfo` · **Functions**: `analyze_clusters` |

---

## `raster` (`src/raster/`)

| File | Exported Symbols |
| --- | --- |
| `lib.fol` | **Constants**: `HINT_NONE`, `HINT_LIGHT`, `HINT_NORMAL`, `HINT_MONO` · **Types**: `RasterConfig` · **Functions**: `default_config` · **Procedures**: `rasterize_glyph`, `rasterize_cell_cp` |
| `fit.fol` | **Constants**: `FT_LOAD_RENDER`, `FT_LOAD_NO_BITMAP`, `FT_LOAD_NO_HINTING`, `FT_LOAD_TARGET_NORMAL`, `FT_LOAD_TARGET_LIGHT`, `FT_LOAD_TARGET_MONO`, `FT_LOAD_TARGET_LCD`, `FT_LOAD_COLOR` · **Types**: `RasterRequest`, `RasterResult`, `ShapedGlyphIn` · **Functions**: `empty_result` · **Procedures**: `rasterize_mono_fitted`, `rasterize_shaped_mono` |
| `resample.fol` | **Functions**: `extract_gray_bitmap`, `bgra_to_rgba`, `downscale_mono`, `downscale_rgba`, `embolden_mono`, `italic_shear_mono` · **Procedures**: `blit_mono_into_cell`, `blit_rgba_into_cell` |
| `color.fol` | **Procedures**: `rasterize_color_emoji` |
| `lcd.fol` | **Procedures**: `rasterize_lcd_subpixel_ex`, `rasterize_lcd_subpixel`, `rasterize_shaped_lcd` |
| `sized.fol` | **Constants**: `HALIGN_LEFT`, `HALIGN_CENTER`, `HALIGN_RIGHT`, `VALIGN_TOP`, `VALIGN_CENTER`, `VALIGN_BOTTOM` · **Types**: `SizedTextSpec` · **Functions**: `default_sized` · **Procedures**: `rasterize_sized_mono`, `rasterize_sized_span_rgba_ex`, `rasterize_sized_span_rgba` |

---

## `grid` (`src/grid/`)

| File | Exported Symbols |
| --- | --- |
| `lib.fol` | **Functions**: `cells_from_text` · **Procedures**: `shape_text_row`, `shape_text_row_cursor` |
| `row.fol` | **Types**: `GridCellIn`, `CellGlyphSlot`, `GridRowOut` · **Procedures**: `shape_row`, `shape_row_ex` |
| `textbuf.fol` | **Procedures**: `layout_text_buffer` |

---

## `cli` (`src/cli/`)

| File | Exported Symbols |
| --- | --- |
| `lib.fol` | **Procedures**: `run` |
| `fmt.fol` | **Types**: `CliOpts` · **Functions**: `fmt_flt`, `fmt_cp`, `shade_char`, `to_u8` · **Procedures**: `println`, `apply_maps` |
| `inspect.fol` | **Procedures**: `cmd_list`, `cmd_metrics`, `cmd_resolve` |
| `render.fol` | **Procedures**: `cmd_shape`, `cmd_render` |
| `png.fol` | **Procedures**: `encode_rgba`, `write_png_file` |
| `selftest.fol` | **Procedures**: `cmd_selftest` |
