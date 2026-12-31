# CLI Reference (`libbuzz`)

`libbuzz` builds a standalone diagnostic executable (`src/main.fol` -> `src/cli/lib.fol`) for inspecting system fonts, cell metrics, fallback tiers, HarfBuzz shaping, rasterized bitmaps, PNG specimens, and live native integration tests directly from the terminal.

## Synopsis

```sh
libbuzz list
libbuzz metrics --font <spec> [--size <pt>] [--dpi <dpi>]
libbuzz resolve --font <spec> [--size <pt>] [--symbol-map <line>] <text>
libbuzz shape   --font <spec> [--size <pt>] [--features <f>] [--axes <a>] [--ltr] <text>
libbuzz render  --font <spec> [--size <pt>] [--lcd] [--png <file>] <text>
libbuzz selftest
```

You can also run the CLI without installing it via `oslo make`:

```sh
oslo make run metrics --args "--font Goku --size 13"
```

## Global Flags & Options

Parsed in `src/cli/lib.fol` into `cli::CliOpts`:

| Flag | Short | Default | Description |
| --- | --- | --- | --- |
| `--font <spec>` | `-f` | `"monospace"` | Font family name or Kitty-style `key=value` `FontSpec` |
| `--size <pt>` | `-s` | `13.0` | Font size in points (`flt`) |
| `--dpi <dpi>` | — | `96.0` | Display DPI (`flt`) used for `pt_to_px` |
| `--features <spec>` | — | `""` | OpenType features (`+liga,-calt,PS:+ss01`) passed to `spec::parse_features` |
| `--axes <spec>` | — | `""` | Variable font axes (`wght=700,wdth=100`) passed to `spec::parse_axes` |
| `--symbol-map <line>` | — | *(repeatable)* | Kitty `symbol_map` override applied via `fontdb::add_symbol_map` |
| `--narrow <line>` | — | *(repeatable)* | Kitty `narrow_symbols` override applied via `fontdb::add_narrow_symbol` |
| `--lcd` | — | `false` | Enable 5-tap RGB subpixel LCD rasterization in `render` |
| `--ltr` | — | `false` | Force LTR direction during BiDi/shaping in `shape` |
| `--png <path>` | — | `""` | Write rendered specimen as an uncompressed RGBA PNG in `render` |
| `--help` / `help` | `-h` | — | Print usage help and exit `0` |
| `--version` | `-V` | — | Print `libbuzz 0.2.0` and exit `0` |

Any non-flag positional arguments are concatenated with spaces into `opts.text`.

---

## Subcommands

### `list` (`src/cli/inspect.fol`)

Enumerates every font discovered by Fontconfig, printing family, style, CSS weight (`100..900`), spacing (`mono` when `spacing >= 100`, otherwise `prop`), and file path:

```sh
libbuzz list
```

Output format:
```text
Installed fonts: 248
DejaVu Sans Mono | Book | w=400 | mono | /usr/share/fonts/.../DejaVuSansMono.ttf
...
```

### `metrics` (`src/cli/inspect.fol`)

Initializes `fontdb::FontSystem` for the selected `--font`, `--size`, and `--dpi` and dumps primary metadata and derived `CellMetrics`:

```sh
libbuzz metrics --font "DejaVu Sans Mono" --size 13 --dpi 96
```

Reports: `family`, `style`, `postscript`, `path`, `pt / dpi`, `primary_px`, `cell` (`WxH px`), `baseline`, `optical_mid`, `cap / x_h`, `underline` (`y`, `h`), `strikeout` (`y`, `h`), and `loaded faces`.

### `resolve` (`src/cli/inspect.fol`)

Decodes `<text>` to codepoints and runs `fontdb::resolve_glyph` on each codepoint after applying any `--symbol-map` / `--narrow` flags:

```sh
libbuzz resolve --font Goku --size 13 --symbol-map "U+2744 = DejaVu Sans" "a❄─مرحبا"
```

For each codepoint, prints:
- Unicode scalar (`U+XXXX`) and character
- `cat=<category_name>` and `script=<script_name>`
- `tier=<tier_name>` (from the 8-tier fallback chain or `sprite`)
- Resolved face family, style, `gid`, `cal_px`, `scale` (`FaceCalibration.scale_ratio`), and `bshift` (`baseline_shift`) — or `<analytical sprite>` / `<missing>`.

### `shape` (`src/cli/render.fol`)

Runs BiDi-aware itemization and HarfBuzz shaping via `shape::shape_line` with optional `--features`, `--axes`, `--ltr`, and `--symbol-map`:

```sh
libbuzz shape --font "DejaVu Sans Mono" --size 13 --features +liga,-calt "fn -> a !== b"
```

Prints total run count, then for each `ShapedRun`: direction (`LTR`/`RTL`), ISO-15924 `script` tag, resolved `face` family (or `<sprite>`), glyph count, and per-glyph `gid`, `cluster`, integer `adv` (px), and `(x_offset, y_offset)` (px).

### `render` (`src/cli/render.fol`, `src/cli/png.fol`)

Resolves and rasterizes every codepoint in `<text>` with `raster::rasterize_cell_cp` (respecting `--lcd`, `--symbol-map`, and `--narrow`):

```sh
libbuzz render --font Goku --size 13 --png /tmp/specimen.png "a❄"
```

For each codepoint:
- Prints box dimensions (`box=WxH`), ink bounding box (`ink=WxH`), placement coordinates (`dst=(x,y)`), `clipped=<n>`, and `px=<used_px>`.
- When input has **4 or fewer codepoints**, prints an ASCII pixel preview directly to stdout using 5 alpha levels (`" "`, `.`, `+`, `#`, `@` via `cli::shade_char`).
- When `--png <path>` is given, alpha-blends all cells onto a dark slate background (`rgb(24, 24, 32)`) and writes a standard 8-bit RGBA PNG using `cli::write_png_file` (a minimal pure-FOL PNG encoder in `src/cli/png.fol` implementing IEEE CRC32, Adler32, and stored zlib blocks with zero external `libpng`/`zlib` dependencies).

### `selftest` (`src/cli/selftest.fol`)

Executes the live native integration test suite against installed system fonts, FreeType2, HarfBuzz, and Fontconfig, returning exit code `0` on full pass or `1` if any assertion fails:

```sh
libbuzz selftest
```

See [Testing & Acknowledgments](reference/testing-and-acknowledgments.md) for the full list of verified assertions.
