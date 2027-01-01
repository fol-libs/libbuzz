# Installation & Dependencies

`libbuzz` builds as both a static FOL library (`libbuzz-lib`, exported as `libbuzz`) and a standalone diagnostic executable (`libbuzz`), plus a headless pure-FOL test binary (`libbuzz-test`).

## System Dependencies

The native layer links dynamically against three standard Linux typography libraries discovered through `pkg-config`:

| Library | `pkg-config` Name | Headers Imported in `build.fol` | Role |
| --- | --- | --- | --- |
| **FreeType2** | `freetype2` | `freetype/freetype.h`, `freetype/ftcolor.h`, `freetype/ftmodapi.h`, `freetype/ftlcdfil.h` | Glyph loading, TrueType hinting, stem darkening, LCD filtering, color bitmaps/COLR, rasterization |
| **Fontconfig** | `fontconfig` | `fontconfig/fontconfig.h` | System font enumeration, pattern matching, `FcFontSort` fallback resolution |
| **HarfBuzz** | `harfbuzz` | `hb.h` | OpenType `GSUB`/`GPOS` shaping, ligatures, variable axes, complex script layout |

> **Note:** The headless pure-FOL unit test target (`libbuzz-test`, root `test/main.fol`) imports only `std` and pure-FOL modules (`unicode`, `spec`, `metrics`, `constraint`, `sprites`, `cache`, `layout`). It compiles and executes with zero C dependencies or installed system fonts.

## Nix Development Shell

The repository includes a complete `flake.nix` that provisions the `fol` toolchain, `clang`, `mold`, `pkg-config`, `git-cliff`, and all development headers and runtime libraries for FreeType2, HarfBuzz, and Fontconfig:

```sh
nix develop
```

`flake.nix` automatically configures `PKG_CONFIG_PATH` (pointing to `freetype.dev`, `harfbuzz.dev`, and `fontconfig.dev`) and `LD_LIBRARY_PATH` (pointing to `freetype`, `harfbuzz`, and `fontconfig.lib`), so `pkg-config` and runtime dynamic loading work immediately out of the box.

## Build Graph (`build.fol`)

`build.fol` defines three targets under `fol_model = "memo"` with package metadata `{ name = "libbuzz", version = "0.2.2" }` and standard library dependency `std`:

1. **Static library `libbuzz-lib`** (`root = "src/lib.fol"`), exported via `build.export_artifact({ name = "libbuzz", artifact = lib })`.
2. **CLI executable `libbuzz`** (`root = "src/main.fol"`), installed and runnable via `graph.install(app)` and `graph.add_run(app)`.
3. **Headless test executable `libbuzz-test`** (`root = "test/main.fol"`), registered via `graph.add_test(...)` without any C imports.

Both `libbuzz-lib` and `libbuzz` attach the three dynamic `pkg_config` C imports (`ft`, `fc`, `hb`):

```fol
var ft_pkg = graph.pkg_config("freetype2");
var fc_pkg = graph.pkg_config("fontconfig");
var hb_pkg = graph.pkg_config("harfbuzz");
```

Each `add_c_import` block declares:
- `provider_kind = "dynamic"` and `default_error = "infallible"`.
- Opaque/record handles (`FtLibrary`, `FtFace`, `FtSize`, `FtSizeMetrics`, `FtGlyphSlot`, `FtGlyphMetrics`, `FtVector`, `FtBitmap`; `FcConfig`, `FcPattern`, `FcCharSet`, `FcObjectSet`, `FcFontSet`; `HbBlob`, `HbFace`, `HbFont`, `HbBuffer`) with only the exact struct fields, byte buffers, string fields, or array fields needed by `libbuzz`.
- Explicit ownership metadata on every C routine (`handle_role = "produces"`, `"borrows"`, `"consumes"`, `nullable_result`, `status_ok`/`status_error`, `out`, `string`, `buffer`/`buffer_length`, `borrowed_array_length`).

### Consuming `libbuzz` from Another FOL Project

Add `libbuzz` as a dependency in your project's `build.fol`:

```fol
build.add_dep({
    alias = "buzz",
    source = "git",
    target = "git+https://github.com/fol-libs/libbuzz.git",
    version = "branch:main",
});
```

Any consumer target that invokes the native `fontdb`, `shape`, `raster`, or `grid` modules must also link the `ft`, `fc`, and `hb` `pkg_config` libraries (matching the C import aliases declared in `libbuzz/build.fol`). Consumers that only use pure-FOL modules (`unicode`, `spec`, `metrics`, `constraint`, `sprites`, `cache`, `layout`) need no C libraries at all.

## Build & Workflow Recipes (`.make.lua`)

`libbuzz` uses `oslo make` recipes defined in `.make.lua`. Run `oslo make` to list available recipes:

| Recipe | Alias | Description |
| --- | --- | --- |
| `oslo make verify` | `v` | Full local quality gate: `fmt-check` -> `check` -> `test` -> `test-native` |
| `oslo make build` | `b` | Build binary (`PROFILE=release` by default) to `.fol/install/bin/libbuzz` and report size & linkage |
| `oslo make run [words] [--args "..."]` | `r` | Run `libbuzz` via `fol code run -- ...` |
| `oslo make test` | `t` | Run the pure-FOL headless unit test suite (`fol code test`) |
| `oslo make test-native` | `tn` | Run live FreeType2/HarfBuzz/Fontconfig integration tests (`fol code run -- selftest`) |
| `oslo make check` | `vet` | Typecheck and verify proofs without building (`fol code check`) |
| `oslo make fmt` | — | Format `build.fol`, `src/**/*.fol`, and `test/*.fol` with `fol tool format` |
| `oslo make fmt-check` | — | Fail if any `.fol` file is unformatted |
| `oslo make clean` | — | Remove `.fol` build artifacts and output binary |
| `oslo make compile` | `c` | Clean, then build |
| `oslo make install` | — | Build and install binary to `$PREFIX/bin/libbuzz` (default `$HOME/.local/bin`) |
| `oslo make uninstall` | — | Remove `$PREFIX/bin/libbuzz` |
| `oslo make version` | — | Print resolved checkout version (`libbuzz v0.2.2`) |
| `oslo make changelog` | — | Regenerate `CHANGELOG.md` via `git-cliff` |
| `oslo make release --type <kind>` | — | Cut a release (`patch`, `minor`, `major`, or `M.m.p`) via `git-rel` |
| `oslo make configs [--dest <dir>]` | — | Sync `config/` (if present) into `$XDG_CONFIG_HOME/libbuzz` |

Set `PROFILE=debug` to build an unoptimized debug binary, or `PREFIX=/usr/local` to override the installation prefix:

```sh
PROFILE=debug oslo make build
PREFIX=$HOME/.local oslo make install
```
