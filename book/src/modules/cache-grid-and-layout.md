# Glyph Cache, Terminal Grid & Rich Layout (`cache`, `grid`, `layout`)

This chapter covers the top of the `libbuzz` stack: renderer-agnostic caching and atlas packing (`cache`), the high-speed terminal row shaper (`grid`), and the multi-line rich text buffer (`layout`).

---

## Unified `GlyphCache` & `AtlasPacker` (`src/cache/`)

Both `src/cache/lib.fol` and `src/cache/atlas.fol` are pure FOL and produce CPU-side pixel buffers plus dirty upload rectangles (`AtlasUploadOp`) so GPU and CPU renderers share a single rasterization pass.

### Image Formats & Cache Key (`src/cache/lib.fol`)

```fol
con[exp] IMG_NONE: int = 0;
con[exp] IMG_MONO8: int = 1;      // 1 byte/pixel alpha coverage
con[exp] IMG_COLOR_RGBA: int = 2; // 4 bytes/pixel RGBA
con[exp] IMG_LCD_RGB: int = 3;    // 3 bytes/pixel RGB subpixel coverage

typ[exp] GlyphKey: rec = {
    face_id: int,
    glyph_id: int,
    style: int,
    px_size: int,
    width_cells: int,
    subpixel_x: int,
};

typ[exp] RasterImage: rec = {
    kind: int,
    w: int,
    h: int,
    bytes: vec[u8],
};

typ[exp] CachedGlyph: rec = {
    key: GlyphKey,
    kind: int,
    w: int,
    h: int,
    atlas_x: int,
    atlas_y: int,
    last_use: int,
    alive: bol,
    bytes: vec[u8],
};
```

### `GlyphCache` Operations

`GlyphCache` maintains 1024 FNV-1a hash buckets (`key_hash`, `key_eq`), a free-slot recycling stack (`free_slots`) so `entries` remains bounded under repeated evictions, a monotonic logical `clock` for LRU eviction, a `generation` counter, and an embedded `packer: AtlasPacker`.

| Symbol | Signature | Description |
| --- | --- | --- |
| `new_cache` | `fun[exp] new_cache(max_entries: int, atlas_size: int): GlyphCache` | Creates a cache (minimum 16 entries) with an `atlas_size x atlas_size` packer for all three planes |
| `lookup` | `pro[exp] lookup(c[mut, bor]: GlyphCache, k[bor]: GlyphKey): opt[int]` | O(1) average bucket lookup; bumps `clock` and `last_use` on hit |
| `insert` | `pro[exp] insert(c[mut, bor]: GlyphCache, k[bor]: GlyphKey, img[bor]: RasterImage): int` | Returns existing slot if present; otherwise evicts LRU when `live_count >= max_entries`, packs into `packer`, retires stale entries of that plane if the atlas wrapped (bumping `generation`), and inserts the new `CachedGlyph` |
| `clear` | `pro[exp] clear(c[mut, bor]: GlyphCache): non` | Empties all entries/buckets, bumps `generation`, and calls `reset_all` on the packer |

### Three-Plane `AtlasPacker` (`src/cache/atlas.fol`)

```fol
con[exp] TEX_MONO8: int = 1;
con[exp] TEX_COLOR_RGBA: int = 2;
con[exp] TEX_LCD_RGB: int = 3;

typ[exp] AtlasUploadOp: rec = {
    tex_kind: int,
    x: int,
    y: int,
    w: int,
    h: int,
    bytes: vec[u8],
};

typ[exp] AtlasRect: rec = {
    ok: bol,
    x: int,
    y: int,
    w: int,
    h: int,
    evicted: bol,
};
```

`AtlasPacker` manages three independent 1px-padded shelf planes (`mono`, `color`, `lcd`), selecting the best-fit existing shelf with vertical waste `<= 8 px` before opening a new shelf.

- `new_packer(mono_size, color_size, lcd_size): AtlasPacker`
- `pack_image(packer, tex_kind, w, h, bytes): AtlasRect` — Packs into the plane matching `tex_kind`. When a plane fills up, resets only that plane, bumps `atlas_gen`, sets `rect.evicted = true`, and retries packing cleanly. Appends an `AtlasUploadOp` to `packer.upload_ops`.
- `drain_uploads(packer): vec[AtlasUploadOp]` — Moves out and clears the pending upload queue for the renderer's texture upload pass.
- `reset_all(packer)` — Resets all three planes, clears `upload_ops`, and increments `atlas_gen`.

---

## Terminal Grid Adapter (`src/grid/`)

`grid` is a single-pass terminal row shaper built for low-latency terminal emulators, plus the native `TextBuffer` shaping bridge.

### Grid Types (`src/grid/row.fol`)

```fol
typ[exp] GridCellIn: rec = {
    cp: int,
    extra_cps: vec[int],
    style_bits: int,
    width: int,
    is_continuation: bol,
};

typ[exp] CellGlyphSlot: rec = {
    col: int,
    span: int,
    face_id: int,
    glyph_id: int,
    cache_id: int,
    is_color: bol,
    is_sprite: bol,
    x_offset: int,
    y_offset: int,
    atlas_x: int,
    atlas_y: int,
    w: int,
    h: int,
};

typ[exp] GridRowOut: rec = {
    slots: vec[CellGlyphSlot],
    hb_calls: int,
    fast_path_cells: int,
    cache_hits: int,
    cache_misses: int,
};
```

### Procedures (`src/grid/lib.fol`, `src/grid/row.fol`)

| Symbol | Signature | Description |
| --- | --- | --- |
| `cells_from_text` | `fun[exp] cells_from_text(text: str, style_bits: int): vec[GridCellIn]` | Decodes UTF-8 into terminal cells, attaching zero-width combining marks, ZWJ followers, and skin-tone modifiers into `extra_cps`, promoting `VS16` to 2-cell width, and inserting `is_continuation = true` trailer cells for wide glyphs |
| `shape_row` | `pro[exp] shape_row(sys, sh, gcache, rcfg, cells, ligatures): GridRowOut` | Shapes a cell row without cursor splitting (`cursor_col = -1`) |
| `shape_row_ex` | `pro[exp] shape_row_ex(sys, sh, gcache, rcfg, cells, ligatures, cursor_col): GridRowOut` | Full terminal row shaper |
| `shape_text_row` | `pro[exp] shape_text_row(sys, sh, gcache, rcfg, text, style_bits, ligatures): GridRowOut` | Convenience wrapper calling `cells_from_text` then `shape_row_ex` |
| `shape_text_row_cursor` | `pro[exp] shape_text_row_cursor(sys, sh, gcache, rcfg, text, style_bits, ligatures, cursor_col): GridRowOut` | Same as above with `cursor_col` ligature breaking |

### Key Terminal Optimizations in `shape_row_ex`

1. **O(1) ASCII fast-path**: Printable ASCII cells (`32..126`) with no `extra_cps`, `width <= 1`, and no ligature trigger character (or with `ligatures = false`, or isolated at `cursor_col`) resolve via `fontdb::resolve_glyph` and hit `GlyphCache` directly with **zero HarfBuzz calls** (`hb_calls == 0`).
2. **Cursor-aware ligature splitting**: Passing `cursor_col >= 0` isolates the cell under the terminal cursor from surrounding ligature runs so typing or navigating across `->` or `!==` shows the raw character under the cursor.
3. **Multi-cell ligature spans**: For LTR HarfBuzz runs, cluster deltas automatically compute multi-cell ligature spans up to **8 cells** wide.
4. **Opt-in `narrow_symbols` overflow**: If `spec::lookup_narrow_cells` specifies `2..4` cells for a codepoint and the trailing cells are blank (`cp == 0` or `cp == 32`), `gspan` expands into those trailing empty cells.
5. **Telemetry**: `GridRowOut` reports exact `hb_calls`, `fast_path_cells`, `cache_hits`, and `cache_misses` per row.

---

## Rich Multi-Line Text Layout (`src/layout/` + `src/grid/textbuf.fol`)

The `layout` module provides a pure-FOL multi-line `TextBuffer` modeled after `cosmic-text`, usable both headlessly (`layout_monospace`) and with full HarfBuzz shaping (`grid::layout_text_buffer`, also re-exported as top-level `layout_text_buffer` in `src/lib.fol`).

### Wrap & Alignment Constants (`src/layout/model.fol`)

```fol
con[exp] WRAP_NONE: int = 0;
con[exp] WRAP_WORD: int = 1;
con[exp] WRAP_GLYPH: int = 2;

con[exp] ALIGN_LEFT: int = 0;
con[exp] ALIGN_CENTER: int = 1;
con[exp] ALIGN_RIGHT: int = 2;
```

### Model Types (`src/layout/model.fol`)

```fol
typ[exp] Metrics: rec = { font_size: flt, line_height: flt };
typ[exp] Attrs: rec = { family: str, weight: int, italic: bol, underline: bol, color_rgba: int };
typ[exp] TextSpan: rec = { text: str, attrs: Attrs };

typ[exp] ShapedInputGlyph: rec = {
    glyph_id: int, face_id: int, cp: int,
    byte_start: int, byte_end: int, span_idx: int,
    x_advance: flt, x_offset: flt, y_offset: flt,
    break_kind: int,
};

typ[exp] LayoutGlyph: rec = {
    glyph_id: int, face_id: int, cp: int,
    byte_start: int, byte_end: int, span_idx: int,
    x: flt, y: flt, w: flt, h: flt,
    x_offset: flt, y_offset: flt,
    color_rgba: int,
};

typ[exp] LayoutLine: rec = {
    line_index: int, byte_start: int, byte_end: int,
    y: flt, width: flt, glyphs: vec[LayoutGlyph],
};

typ[exp] TextBuffer: rec = {
    metrics: Metrics, max_w: flt, max_h: flt,
    wrap: int, align: int, spans: vec[TextSpan],
};
```

### Buffer Configuration & Wrapping (`model.fol`, `wrap.fol`, `grid/textbuf.fol`)

- `default_attrs(): Attrs` — `{ family = "", weight = 400, italic = false, underline = false, color_rgba = 0xFFFFFFFF }`.
- `new_buffer(font_size, line_height): TextBuffer` — Defaults to `WRAP_WORD` and `ALIGN_LEFT`.
- `set_size(buf, max_w, max_h)`, `set_wrap(buf, wrap)`, `set_align(buf, align)`, `set_text(buf, text, attrs)`, `set_rich_text(buf, spans)`.
- `layout_shaped(buf, items): vec[LayoutLine]` — Splits on mandatory newlines (`\n`), wraps on `max_w` using `BREAK_ALLOWED` positions for `WRAP_WORD` (or glyph boundaries for `WRAP_GLYPH`), and computes per-line horizontal offsets for `ALIGN_LEFT`, `ALIGN_CENTER`, and `ALIGN_RIGHT`.
- `layout_monospace(buf, cell_adv): vec[LayoutLine]` — Pure-FOL headless layout computing UAX #14 breaks and `char_width(cp) * cell_adv` advances directly from `buf.spans`.
- `grid::layout_text_buffer(sys, sh, buf): vec[LayoutLine]` (also `layout_text_buffer` in `src/lib.fol`) — Decodes all `buf.spans` with UTF-8 byte offsets and span bold/italic styles, computes UAX #14 `break_opportunities`, shapes via `shape::shape_codepoints` (preserving BiDi and multi-font fallback), converts 26.6 advances to `flt`, and runs `layout::layout_shaped`.

### Cursor Hit-Testing & Selection Rectangles (`src/layout/cursor.fol`)

```fol
typ[exp] Cursor: rec = { line: int, byte_index: int, x: flt, y: flt };
typ[exp] Selection: rec = { start_line: int, start_byte: int, end_line: int, end_byte: int };
typ[exp] Rect: rec = { x: flt, y: flt, w: flt, h: flt };
```

- `hit_test(lines, line_height, x, y): Cursor` — Maps pixel `(x, y)` to the line index (`floor(y / line_height)` clamped to valid lines) and splits each glyph at its horizontal midpoint `g.x + g.w * 0.5` to return the nearest `byte_start` or `byte_end` and caret coordinates.
- `selection_rects(lines, line_height, sel): vec[Rect]` — Normalizes forward or backward byte ranges (`[start_byte, end_byte)`) and emits one bounding `Rect` per intersected visual line for highlight rendering.
