# Font Specifications & Features (`spec`)

The `spec` module (`src/spec/`) is a pure-FOL configuration parser inspired by Kitty's font configuration grammar. It parses font specifications, PostScript-scoped OpenType feature overrides, variable font axes, `symbol_map` bindings, and `narrow_symbols` width overrides.

| Source File | Responsibility |
| --- | --- |
| `src/spec/lib.fol` | `FontSpec`, CSS weight/slant constants, and `parse_font_spec` |
| `src/spec/features.fol` | `FeatureTag`, `VarAxis`, `tag_to_u32`, PostScript-scoped feature filtering, decimal parsers |
| `src/spec/symmap.fol` | `CodepointRange`, `SymbolMapEntry`, `NarrowSymbolEntry`, hex & range lookup tables |

---

## `FontSpec` Parser (`lib.fol`)

### Weight and Slant Constants

```fol
con[exp] WEIGHT_THIN: int = 100;
con[exp] WEIGHT_EXTRALIGHT: int = 200;
con[exp] WEIGHT_LIGHT: int = 300;
con[exp] WEIGHT_REGULAR: int = 400;
con[exp] WEIGHT_MEDIUM: int = 500;
con[exp] WEIGHT_SEMIBOLD: int = 600;
con[exp] WEIGHT_BOLD: int = 700;
con[exp] WEIGHT_EXTRABOLD: int = 800;
con[exp] WEIGHT_BLACK: int = 900;

con[exp] SLANT_NORMAL: int = 0;
con[exp] SLANT_ITALIC: int = 1;
con[exp] SLANT_OBLIQUE: int = 2;
```

### `FontSpec` Record

```fol
typ[exp] FontSpec: rec = {
    family: str,
    style: str,
    postscript_name: str,
    full_name: str,
    weight: int,
    slant: int,
    features: vec[FeatureTag],
    axes: vec[VarAxis],
};
```

### Accepted Input Formats

`parse_font_spec(raw: str): FontSpec` accepts two forms:

1. **Plain family name** (no `=` byte present): e.g. `"IBM Plex Mono"` or `"Goku"`. Sets `family` directly with `weight = WEIGHT_REGULAR` (`400`) and `slant = SLANT_NORMAL` (`0`).
2. **Kitty-style `key=value` clauses** separated by spaces, tabs, or colons (with single- or double-quoted values preserved, and colons preserved inside `features=` so PostScript scopes like `Goku:+ss01` parse intact):

| Key | Alias | Parsed By | Example |
| --- | --- | --- | --- |
| `family` | — | string | `family="JetBrains Mono"` |
| `style` | — | string | `style="SemiBold Italic"` |
| `postscript_name` | `ps` | string | `ps=Goku-Regular` |
| `full_name` | — | string | `full_name="IBM Plex Mono Medium"` |
| `weight` | — | `weight_from_name` | `weight=bold`, `weight=semibold`, `weight=550` (clamped `100..900`) |
| `slant` | — | `slant_from_name` | `slant=normal`, `slant=italic`, `slant=oblique` |
| `features` | — | `parse_features` | `features=+liga,-calt,Goku:+ss01` |
| `axes` | — | `parse_axes` | `axes=wght=550,wdth=100` |

`weight_from_name` recognizes numeric weights (`100..900`) as well as case-insensitive names: `thin`, `extralight`/`ultralight`, `light`, `medium`, `semibold`/`demibold`, `bold`, `extrabold`/`ultrabold`, `black`/`heavy` (defaulting to `WEIGHT_REGULAR`).

---

## OpenType Features & Variable Axes (`features.fol`)

```fol
typ[exp] FeatureTag: rec = {
    tag: str,
    value: int,
    scope_ps: str,
};

typ[exp] VarAxis: rec = {
    tag: str,
    value: flt,
};
```

### Feature Syntax (`parse_feature` / `parse_features`)

`parse_features(list_str)` splits tokens on commas or whitespace. Each token may optionally start with a `<PostScriptName>:` scope prefix:

| Syntax | `tag` | `value` | `scope_ps` | Meaning |
| --- | --- | --- | --- | --- |
| `+liga` | `"liga"` | `1` | `""` | Enable globally |
| `-calt` | `"calt"` | `0` | `""` | Disable globally |
| `ss01` | `"ss01"` | `1` | `""` | Bare 4-char tag enables globally |
| `cv02=3` | `"cv02"` | `3` | `""` | Explicit stylistic alternate value |
| `Goku:+ss01` | `"ss01"` | `1` | `"Goku"` | Apply only when the shaped face's `postscript_name == "Goku"` |

`features_for_ps(items[bor]: vec[FeatureTag], ps_name: str): vec[FeatureTag]` filters a feature list to include every unscoped entry (`scope_ps == ""`) plus entries whose `scope_ps` matches `ps_name`. `tag_to_u32(tag: str): int` packs a 4-byte ASCII OpenType tag into its big-endian 32-bit integer value (e.g., `"liga"` -> `1818847073` / `0x6C696761`).

### Variable Axis Syntax (`parse_axis` / `parse_axes`)

Variable font axes use `<4-char-tag>=<float>` separated by commas or whitespace, e.g. `wght=550,wdth=100` or `slnt=-10.5`.

Additional utility helpers exported by `features.fol`:
- `trim(s: str): str`
- `parse_int_dec(s: str): opt[int]`
- `parse_flt_dec(s: str): opt[flt]`

---

## `symbol_map` & `narrow_symbols` (`symmap.fol`)

```fol
typ[exp] CodepointRange: rec = {
    start: int,
    end_in: int,
};

typ[exp] SymbolMapEntry: rec = {
    ranges: vec[CodepointRange],
    family: str,
};

typ[exp] NarrowSymbolEntry: rec = {
    ranges: vec[CodepointRange],
    cells: int,
};
```

### Codepoint & Range Grammar

`parse_hex_cp` accepts hexadecimal codepoints with optional `U+`, `u+`, `0x`, or `0X` prefixes up to `U+10FFFF` (`1114111`). `parse_range` parses either a single codepoint (`U+2744`) or an inclusive range (`U+EA60-U+EBBC`). `parse_ranges` parses comma-separated lists of ranges (`U+E0A0-U+E0A3,U+2744`).

Both `parse_symbol_map_line` and `parse_narrow_symbol_line` accept either `=` or whitespace between the range list and the target value:

- `symbol_map`:
  - `"U+EA60-U+EBBC = codicon"`
  - `"U+2744 DejaVu Sans"`
- `narrow_symbols` (cell count must be in `1..4`):
  - `"U+E0A0-U+E0A3,U+2744 = 2"`
  - `"U+2744 2"`

### Lookup Procedures

| Function | Signature | Return |
| --- | --- | --- |
| `ranges_contain` | `fun[exp] ranges_contain(ranges[bor]: vec[CodepointRange], cp: int): bol` | `true` if `cp` falls inside any `[start, end_in]` |
| `lookup_symbol_map` | `fun[exp] lookup_symbol_map(entries[bor]: vec[SymbolMapEntry], cp: int): opt[str]` | First matching `family`, or `nil` |
| `lookup_narrow_cells` | `fun[exp] lookup_narrow_cells(entries[bor]: vec[NarrowSymbolEntry], cp: int): int` | First matching cell count (`1..4`), or `0` if unmapped |

## Example

```fol
use spec: loc = {"spec"};

fun[] parse_example(): int = {
    var fs: spec::FontSpec = spec::parse_font_spec(
        "family=\"JetBrains Mono\" weight=bold slant=italic features=+liga,-calt,Goku:+ss01 axes=wght=550,wdth=100"
    );
    var goku_only: vec[spec::FeatureTag] = spec::features_for_ps([bor]fs.features, "Goku");
    return .len(goku_only) + .len(fs.axes);
};
```
