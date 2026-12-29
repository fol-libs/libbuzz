# Quickstart

This walkthrough covers inspecting typography immediately with the `libbuzz` CLI and embedding `libbuzz` in FOL code for both terminal grid rendering and rich multi-line text layout.

## 1. Verify Your Environment

Build and run both the headless unit tests and the live native self-test suite:

```sh
oslo make verify
```

Or run the binary directly after `oslo make build`:

```sh
.fol/install/bin/libbuzz selftest
```

## 2. Inspect Typography from the CLI

`libbuzz` ships a full diagnostic CLI so you can inspect metrics, fallback tiers, HarfBuzz runs, and rasterized bitmaps without launching a GUI or Wayland compositor:

```sh
# Enumerate installed Fontconfig families, styles, weights, spacing, and file paths
libbuzz list

# Inspect primary cell geometry, baseline, optical midpoint, underline, and strikeout
libbuzz metrics --font "DejaVu Sans Mono" --size 13 --dpi 96

# Trace per-codepoint category, script, 8-tier fallback resolution, and FaceCalibration
libbuzz resolve --font "DejaVu Sans Mono" --size 13 "a❄─مرحبا"

# Inspect BiDi-aware itemization and HarfBuzz glyph IDs, clusters, and advances
libbuzz shape --font "DejaVu Sans Mono" --size 13 --features +liga,-calt "fn -> a !== b"

# Render cells as ASCII art (for <= 4 codepoints) and export a pixel-exact RGBA PNG
libbuzz render --font "DejaVu Sans Mono" --size 13 --png /tmp/specimen.png "a❄─"
```

## 3. Terminal Grid Pipeline in FOL

A typical terminal emulator initializes `fontdb::FontSystem`, `shape::Shaper`, `cache::GlyphCache`, and `raster::RasterConfig` once, then shapes dirty rows with `grid::shape_text_row` (or `grid::shape_row_ex` for pre-built cell arrays) and drains `AtlasUploadOp` batches to upload into GPU textures:

```fol
use fontdb: loc = {"fontdb"};
use shape: loc = {"shape"};
use cache: loc = {"cache"};
use raster: loc = {"raster"};
use grid: loc = {"grid"};
use spec: loc = {"spec"};

pro[] render_terminal_row(): int = {
    var[mut] sys: fontdb::FontSystem = fontdb::init("DejaVu Sans Mono", 13.0, 96.0) || on(err) {
        return 1;
    };

    // Optional Kitty-style symbol overrides
    var _sm: bol = fontdb::add_symbol_map([mut, bor]sys, "U+2744 = DejaVu Sans");
    var _ns: bol = fontdb::add_narrow_symbol([mut, bor]sys, "U+2744 = 2");

    var[mut] sh: shape::Shaper = shape::new_shaper();
    shape::set_features([mut, bor]sh, spec::parse_features("+liga,-calt"));

    // 2048 cached glyphs, 1024x1024 atlas planes
    var[mut] gcache: cache::GlyphCache = cache::new_cache(2048, 1024);
    var rcfg: raster::RasterConfig = raster::default_config();

    // Shape a row with ligatures enabled and cursor at column 2 (splits ligatures at cursor)
    var row: grid::GridRowOut = grid::shape_text_row_cursor(
        [mut, bor]sys,
        [mut, bor]sh,
        [mut, bor]gcache,
        [bor]rcfg,
        "fn -> a !== b ─❄",
        0,
        true,
        2,
    );

    // Drain newly packed bitmaps to upload to GPU textures (R8 mono, RGBA8 color, RGB3 LCD)
    var uploads: vec[cache::AtlasUploadOp] = cache::drain_uploads([mut, bor]gcache.packer);

    // Inspect row.slots[i] -> { col, span, atlas_x, atlas_y, w, h, is_color, is_sprite, ... }
    // Upload each op in `uploads` via your renderer's texture sub-image API.

    shape::close([mov]sh);
    fontdb::close([mov]sys);
    return 0;
};
```

Notice the deterministic resource teardown: `shape::close([mov]sh)` destroys the `HbBuffer`, and `fontdb::close([mov]sys)` destroys all pooled `HbFont`, `HbFace`, `HbBlob`, and `FtFace` handles before tearing down `FcConfig` and `FtLibrary`.

## 4. Rich Multi-Line Text Layout in FOL

For UI overlays, modals, tooltips, and editors, construct a `layout::TextBuffer`, run `layout_text_buffer` (re-exported at the top level of `src/lib.fol` and defined in `grid::layout_text_buffer`), and query pointer coordinates or selection rectangles with `layout::hit_test` and `layout::selection_rects`:

```fol
use fontdb: loc = {"fontdb"};
use shape: loc = {"shape"};
use layout: loc = {"layout"};
use grid: loc = {"grid"};

pro[] layout_overlay_paragraph(): int = {
    var[mut] sys: fontdb::FontSystem = fontdb::init("DejaVu Sans", 14.0, 96.0) || on(err) {
        return 1;
    };
    var[mut] sh: shape::Shaper = shape::new_shaper();

    var lh: flt = .int_to_flt(sys.cell.cell_h);
    var[mut] buf: layout::TextBuffer = layout::new_buffer(14.0, lh);
    layout::set_size([mut, bor]buf, 240.0, 200.0);
    layout::set_wrap([mut, bor]buf, layout::WRAP_WORD);
    layout::set_align([mut, bor]buf, layout::ALIGN_LEFT);

    var attrs: layout::Attrs = layout::default_attrs();
    layout::set_text([mut, bor]buf, "High-precision typography for terminals and overlays.", attrs);

    var lines: vec[layout::LayoutLine] = grid::layout_text_buffer(
        [mut, bor]sys,
        [mut, bor]sh,
        [bor]buf,
    );

    var cursor: layout::Cursor = layout::hit_test([bor]lines, lh, 48.0, 6.0);
    var sel: layout::Selection = {
        start_line = 0,
        start_byte = 0,
        end_line = cursor.line,
        end_byte = cursor.byte_index,
    };
    var rects: vec[layout::Rect] = layout::selection_rects([bor]lines, lh, [bor]sel);

    shape::close([mov]sh);
    fontdb::close([mov]sys);
    return 0;
};
```

For headless or monospace-only overlays without HarfBuzz, `layout::layout_monospace([bor]buf, cell_adv)` runs entirely in pure FOL.
