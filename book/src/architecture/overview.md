# System Overview & Layering

`libbuzz` is organized into twelve modules grouped into two strict architectural strata: a **pure-FOL core** with zero native dependencies, and a **native FFI & adapter layer** backed directly by FreeType2, Fontconfig, and HarfBuzz.

## Module Dependency Graph

```text
                        ┌──────────────────────────────────────────────┐
                        │                  src/lib.fol                 │
                        │     Top-level facade & VERSION ("0.2.1")     │
                        └──────────────────────┬───────────────────────┘
                                               │
            ┌──────────────────────────────────┴──────────────────────────────────┐
            │                      NATIVE FFI & ADAPTER LAYER                     │
            │                                                                     │
            │   cli ──▶ grid (row shaper + TextBuffer bridge)                     │
            │             ├──▶ shape  (itemize, cluster, HarfBuzz shaping)        │
            │             ├──▶ raster (vector-fit, color, LCD, OSC 66, resample)  │
            │             └──▶ fontdb (FontSystem, FacePool, FcQuery, 8-tier)     │
            │                    │           │            │                       │
            │                 [ft::]      [fc::]       [hb::]   (pkg_config FFI)  │
            └────────────────────┴───────────┴────────────┴───────────────────────┘
                                               │
            ┌──────────────────────────────────┴──────────────────────────────────┐
            │                     PURE-FOL HEADLESS CORE                          │
            │                                                                     │
            │   unicode ◀── spec    metrics    constraint ◀── unicode             │
            │   sprites             cache (GlyphCache + AtlasPacker)              │
            │   layout  ◀── unicode (TextBuffer, UAX #14 wrap, hit_test)          │
            └─────────────────────────────────────────────────────────────────────┘
```

### Pure-FOL Modules (`test/main.fol` Scope)

These seven modules import only `std` and each other. Every data structure is value-oriented and testable without a display server, Fontconfig cache, or system fonts:

| Module | Directory | Responsibility |
| --- | --- | --- |
| `unicode` | `src/unicode/` | UTF-8/32 codecs, UAX #11 width, UAX #29 graphemes, UAX #24 scripts, glyph categories, UAX #9 BiDi, UAX #14 line breaks |
| `spec` | `src/spec/` | `FontSpec` parser, OpenType `FeatureTag` & `VarAxis` parsers, `symbol_map` & `narrow_symbols` tables |
| `metrics` | `src/metrics/` | `pt_to_px`, `FontMetrics`, `ModifyFont`, `CellMetrics`, and `FaceCalibration` math |
| `constraint` | `src/constraint/` | Category-based `ConstraintRule` lookup and zero-clipping `solve_placement` solver |
| `sprites` | `src/sprites/` | Procedural pixel-exact monochrome rasterizers (Box Drawing, Blocks, Braille, Powerline, Progress/Spinners, Legacy Computing, Octants) |
| `cache` | `src/cache/` | O(1) bucketed LRU `GlyphCache` and three-plane shelf `AtlasPacker` with `AtlasUploadOp` queue |
| `layout` | `src/layout/` | `TextBuffer`, UAX #14 `layout_shaped` / `layout_monospace`, `hit_test`, and `selection_rects` |

### Native FFI & Adapter Modules

These five modules bridge the pure-FOL core to `ft`, `fc`, and `hb`:

| Module | Directory | C Imports | Responsibility |
| --- | --- | --- | --- |
| `fontdb` | `src/fontdb/` | `ft`, `fc`, `hb` | `FontSystem` lifecycle, stem darkening, SoA `FacePool`, Fontconfig queries, FreeType probing, 8-tier fallback |
| `shape` | `src/shape/` | `hb` | BiDi-aware `itemize_line`, `analyze_clusters`, `Shaper` (`HbBuffer`), OpenType features & variable axes |
| `raster` | `src/raster/` | `ft` | Native vector-fit monochrome, area-weighted resampling, synthetic bold/italic, BGRA color emoji, 5-tap LCD RGB/BGR, `OSC 66` sized text |
| `grid` | `src/grid/` | *(via submodules)* | Terminal row shaper (`shape_row_ex`, ASCII fast-path, ligature spans) and native `layout_text_buffer` bridge |
| `cli` | `src/cli/` | *(via submodules)* | `libbuzz` CLI (`list`, `metrics`, `resolve`, `shape`, `render`, `selftest`) and pure-FOL RGBA PNG encoder |

## End-to-End Text Pipeline

A line of text moves through `libbuzz` in five predictable stages:

1. **Decode & Classify (`unicode`)** — UTF-8 input is decoded into codepoints (`decode_utf8` / `decode_utf8_at`). Each codepoint is assigned a script (`detect_script`), width (`char_width` / `cluster_width`), semantic category (`classify_category`), and BiDi embedding level (`resolve_runs`).
2. **Resolve & Calibrate (`fontdb`, `metrics`)** — Codepoints resolve through the deterministic 8-tier fallback chain (`resolve_glyph`). On first load (and on any resize or `ModifyFont` change), every face is probed via FreeType2 and calibrated once (`calibrate_face`) to obtain a harmonized `calibrated_px` and `baseline_shift`, immediately synced to both `FtFace` and `HbFont`.
3. **Itemize & Shape (`shape`, `grid`)** — Plain printable ASCII without ligature triggers takes the O(1) fast path in `grid::shape_row_ex` with zero HarfBuzz calls. All other runs are itemized by `(bidi_dir, face_id, script, style, sprite/PUA)` and shaped with HarfBuzz (`shape_itemized_run`), applying PostScript-scoped OpenType features and variable axes.
4. **Rasterize & Constrain (`raster`, `constraint`, `sprites`)** — Analytical sprites bypass FreeType completely via `sprites::sprite_rasterize_u8`. Font glyphs render via FreeType at `calibrated_px`, solve placement via `constraint::solve_placement`, natively refit scalable vector outlines if oversized, fall back to area-weighted downscaling for bitmap strikes, and blit with zero clipped pixels.
5. **Cache & Pack (`cache`)** — Rasterized `RasterImage` values (`IMG_MONO8`, `IMG_COLOR_RGBA`, `IMG_LCD_RGB`) are inserted into `GlyphCache` and shelf-packed into `AtlasPacker`, producing `AtlasUploadOp` records for the host renderer.

## C Handle Lifecycle & Linear Ownership (`build.fol` + `fontdb::pool`)

`libbuzz` compiles under `fol_model = "memo"`, where native C handles declared in `build.fol` are linear resources that cannot be implicitly copied or dropped.

### Handle Roles in `build.fol`

Every C function imported in `build.fol` declares its handle discipline:

- **Producers (`handle_role = "produces"`)**: e.g. `FT_Init_FreeType`, `FT_New_Face`, `FcInitLoadConfigAndFonts`, `FcPatternCreate`, `hb_blob_create_from_file`, `hb_face_create`, `hb_font_create`, `hb_buffer_create`.
- **Borrowers (`handle_role = "borrows"` / `handle_borrows`)**: e.g. `FT_Load_Glyph`, `FT_Set_Pixel_Sizes`, `FcFontMatch`, `hb_shape`, `hb_buffer_get_glyph_infos`.
- **Consumers / Destructors (`handle_role = "consumes"` or `destroy`)**: e.g. `FcCharSetDestroy`, `FcObjectSetDestroy`, `FcFontSetDestroy`; plus explicit cleanup calls in `fontdb::close` and `shape::close` (`hb_font_destroy`, `hb_face_destroy`, `hb_blob_destroy`, `FT_Done_Face`, `FcConfigDestroy`, `FT_Done_FreeType`, `hb_buffer_destroy`).

### SoA `FacePool` & O(1) Take/Put Pattern

Because `FtFace` and `HbFont` are linear handles stored inside vectors (`sys.ft_faces`, `sys.hb_fonts`), `fontdb` separates copyable/borrowable metadata (`FaceTable.metas: vec[FaceMeta]`) from parallel handle vectors (Structure-of-Arrays):

```fol
// Borrow face metadata freely from sys.table.metas[id] while checking out the handle:
var fopt: opt[ft::FtFace] = fontdb::take_ft_face([mut, bor]sys.ft_faces, face_id);
when(fopt) {
    on(f) {
        // Use [bor]f across FreeType FFI calls
        fontdb::apply_ft_pixel_size([bor]f, cal_px, is_scalable);
        // ...
        // Restore handle to its exact index in O(1)
        fontdb::put_ft_face([mut, bor]sys.ft_faces, face_id, [mov]f);
    }
    * { }
};
```

Internally, `take_ft_face` swaps index `id` with the last element and calls `pop()`, and `put_ft_face` pushes the handle back and swaps it into index `id`. The exact same O(1) pattern (`take_hb_font` / `put_hb_font`) governs `sys.hb_fonts`, keeping `face_id` indices permanently stable across both metadata and native handles without copying or leaking pointers.
