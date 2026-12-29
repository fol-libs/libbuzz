# Unicode Foundation (`unicode`)

The `unicode` module (`src/unicode/`) is a zero-dependency, pure-FOL implementation of the Unicode algorithms required for terminal typography and rich text layout.

| Source File | Standard / Scope |
| --- | --- |
| `src/unicode/lib.fol` | Validating UTF-8 <-> UTF-32 codecs |
| `src/unicode/width.fol` | UAX #11 East Asian Width & UTS #51 Emoji presentation width |
| `src/unicode/grapheme.fol` | UAX #29 Extended Grapheme Cluster segmentation state machine |
| `src/unicode/script.fol` | UAX #24 Unicode script classification & ISO-15924 tags |
| `src/unicode/category.fol` | Semantic glyph category classifier for fallback & cell constraints |
| `src/unicode/bidi.fol` | Lightweight UAX #9 BiDi level resolution & L2 visual run reordering |
| `src/unicode/linebreak.fol` | UAX #14 line-break class lookup & break opportunities |

---

## UTF-8 & UTF-32 Codecs (`lib.fol`)

`decode_utf8_at` performs strict RFC 3629 UTF-8 validation: it rejects overlong encodings (`min_cp` checks for 2-, 3-, and 4-byte sequences), truncated trailing sequences, invalid continuation bytes (`(bk & 0xC0) != 0x80`), surrogate codepoints (`U+D800..U+DFFF`), and values above `U+10FFFF`. Invalid sequences yield the replacement character `U+FFFD` (`65533`) with `valid = false` and advance by one byte.

```fol
typ[exp] Utf8Step: rec = {
    cp: int,
    next_pos: int,
    valid: bol,
};
```

| Symbol | Signature | Description |
| --- | --- | --- |
| `to_u8` | `fun[exp] to_u8(n: int): u8` | Masks `n & 0xFF` and narrows to `u8` |
| `decode_utf8_at` | `fun[exp] decode_utf8_at(bytes[bor]: vec[u8], pos: int): Utf8Step` | Decodes a single UTF-8 scalar value starting at byte offset `pos` |
| `decode_utf8` | `fun[exp] decode_utf8(text: str): vec[int]` | Decodes an entire UTF-8 string into a vector of Unicode codepoints |
| `push_utf8_cp` | `pro[exp] push_utf8_cp(out[mut, bor]: vec[u8], cp: int): non` | Encodes a single codepoint (sanitizing invalid/surrogate values to `U+FFFD`) onto `out` |
| `encode_utf8` | `fun[exp] encode_utf8(cps[bor]: vec[int]): str` | Encodes a vector of codepoints to a UTF-8 `str` |
| `encode_cp` | `fun[exp] encode_cp(cp: int): str` | Convenience wrapper encoding one codepoint into a `str` |

---

## Character & Cluster Width (`width.fol`)

`width.fol` implements UAX #11 East Asian Wide ranges, combining/control zero-width tables, and UTS #51 default emoji presentation ranges:

| Function | Signature | Behavior |
| --- | --- | --- |
| `is_zero_width` | `fun[exp] is_zero_width(cp: int): bol` | True for C0/C1 controls, `U+00AD` soft hyphen, combining diacritical marks (Latin, Cyrillic, Hebrew, Arabic, Devanagari, Thai, etc.), ZWSP/ZWNJ/ZWJ/LRM/RLM, variation selectors (`U+FE00..U+FE0F`, `U+E0100..U+E01EF`), and BOM |
| `is_emoji_presentation` | `fun[exp] is_emoji_presentation(cp: int): bol` | True for codepoints with UTS #51 default emoji presentation (e.g. `U+231A`, `U+2600..` emoji subset, `U+1F004..U+1FAF8`) |
| `is_extended_pictographic` | `fun[exp] is_extended_pictographic(cp: int): bol` | Superset of `is_emoji_presentation` including text-default pictographs eligible for `VS16` upgrade (`©`, `®`, `❄`, arrows, dingbats) |
| `is_east_asian_wide` | `fun[exp] is_east_asian_wide(cp: int): bol` | True for Hangul Jamo, CJK radicals/ideographs/extensions, Kana, Hangul syllables, fullwidth ASCII/punctuation |
| `is_skin_tone` | `fun[exp] is_skin_tone(cp: int): bol` | True for Fitzpatrick modifiers `U+1F3FB..U+1F3FF` (`127995..127999`) |
| `is_regional_indicator` | `fun[exp] is_regional_indicator(cp: int): bol` | True for Regional Indicator symbols `U+1F1E6..U+1F1FF` (`127462..127487`) |
| `char_width` | `fun[exp] char_width(cp: int): int` | Returns `1` for Kitty placeholder `U+10EEEE` (`1109742`), `0` for zero-width, `2` for emoji presentation or East Asian wide, otherwise `1` |
| `cluster_width` | `fun[exp] cluster_width(cps[bor]: vec[int], grapheme_mode: bol): int` | Computes terminal cell width of a grapheme cluster |

When `grapheme_mode` is `true`, `cluster_width` handles:
- Kitty `U+10EEEE` placeholder -> `1`
- Regional Indicator flag pairs -> `2`
- Any sequence containing `ZWJ` (`U+200D`), Fitzpatrick skin tone (`U+1F3FB..U+1F3FF`), or combining enclosing keycap (`U+20E3`) -> `2`
- `VS15` (`U+FE0E`, without `VS16`) -> forces narrow width `1`
- `VS16` (`U+FE0F`) on an `Extended_Pictographic` base -> promotes to wide width `2`
- Otherwise -> `char_width(cps[0])`

When `grapheme_mode` is `false`, `cluster_width` sums `char_width(cp)` across all codepoints in `cps`.

---

## Extended Grapheme Clusters (`grapheme.fol`)

`grapheme.fol` implements a UAX #29 Extended Grapheme Cluster state machine with an extra class for Kitty image placeholders (`GB_KITTY` for `U+10EEEE`):

```fol
typ[exp] ClusterSpan: rec = {
    start: int,
    end_ex: int,
};
```

Exported break-class constants (`0..15`):
`GB_OTHER`, `GB_CR`, `GB_LF`, `GB_CONTROL`, `GB_EXTEND`, `GB_ZWJ`, `GB_RI`, `GB_PREPEND`, `GB_SPACING_MARK`, `GB_L`, `GB_V`, `GB_T`, `GB_LV`, `GB_LVT`, `GB_EXTPICT`, `GB_KITTY`.

| Function | Signature | Description |
| --- | --- | --- |
| `gb_class` | `fun[exp] gb_class(cp: int): int` | Maps a codepoint to its `GB_*` grapheme break property |
| `next_cluster` | `fun[exp] next_cluster(cps[bor]: vec[int], start: int): ClusterSpan` | Scans the next Extended Grapheme Cluster `[start, end_ex)` covering `CRLF`, Hangul `L/V/T/LV/LVT` syllables, `Extend`/`ZWJ`/`SpacingMark`, `Prepend`, `ExtPict Extend* ZWJ ExtPict` chains, odd/even `RI` flag pairs, and `GB_KITTY + GB_EXTEND` |
| `segment_clusters` | `fun[exp] segment_clusters(cps[bor]: vec[int]): vec[ClusterSpan]` | Segments an entire codepoint slice into contiguous `ClusterSpan` ranges |

---

## Script Detection (`script.fol`)

`script.fol` classifies codepoints into `SCRIPT_COUNT` (`21`) scripts and maps them to both 4-byte ISO-15924 OpenType tags (`script_tag`) and human-readable names (`script_name`):

| Constant | ID | `script_tag` | `script_name` |
| --- | --- | --- | --- |
| `SCRIPT_COMMON` | `0` | `"Zyyy"` | `"Common"` |
| `SCRIPT_LATIN` | `1` | `"Latn"` | `"Latin"` |
| `SCRIPT_GREEK` | `2` | `"Grek"` | `"Greek"` |
| `SCRIPT_CYRILLIC` | `3` | `"Cyrl"` | `"Cyrillic"` |
| `SCRIPT_ARABIC` | `4` | `"Arab"` | `"Arabic"` |
| `SCRIPT_HEBREW` | `5` | `"Hebr"` | `"Hebrew"` |
| `SCRIPT_DEVANAGARI` | `6` | `"Deva"` | `"Devanagari"` |
| `SCRIPT_THAI` | `7` | `"Thai"` | `"Thai"` |
| `SCRIPT_HAN` | `8` | `"Hani"` | `"Han"` |
| `SCRIPT_HIRAGANA` | `9` | `"Hira"` | `"Hiragana"` |
| `SCRIPT_KATAKANA` | `10` | `"Kana"` | `"Katakana"` |
| `SCRIPT_HANGUL` | `11` | `"Hang"` | `"Hangul"` |
| `SCRIPT_INHERITED` | `12` | `"Zinh"` | `"Inherited"` |
| `SCRIPT_BENGALI` | `13` | `"Beng"` | `"Bengali"` |
| `SCRIPT_TAMIL` | `14` | `"Taml"` | `"Tamil"` |
| `SCRIPT_GEORGIAN` | `15` | `"Geor"` | `"Georgian"` |
| `SCRIPT_ARMENIAN` | `16` | `"Armn"` | `"Armenian"` |
| `SCRIPT_ETHIOPIC` | `17` | `"Ethi"` | `"Ethiopic"` |
| `SCRIPT_KHMER` | `18` | `"Khmr"` | `"Khmer"` |
| `SCRIPT_MYANMAR` | `19` | `"Mymr"` | `"Myanmar"` |
| `SCRIPT_TIBETAN` | `20` | `"Tibt"` | `"Tibetan"` |

Helper predicates:
- `detect_script(cp: int): int`
- `is_rtl_script(sc: int): bol` (`SCRIPT_ARABIC` or `SCRIPT_HEBREW`)
- `is_cjk_script(sc: int): bol` (`SCRIPT_HAN`, `SCRIPT_HIRAGANA`, `SCRIPT_KATAKANA`, or `SCRIPT_HANGUL`)

---

## Semantic Glyph Categories (`category.fol`)

Instead of scattering ad-hoc range checks across fallback resolvers and rasterizers, `category.fol` assigns every codepoint a single semantic category that drives both `fontdb` fallback tiers and `constraint::rule_for`:

| Constant | ID | `category_name` | Covered Ranges |
| --- | --- | --- | --- |
| `CAT_TEXT` | `0` | `"text"` | Default for letters, digits, and general punctuation |
| `CAT_NERD_PUA` | `1` | `"nerd_pua"` | BMP PUA `U+E000..U+F8FF` (excluding sprites), Plane 15 PUA `U+F0000..U+FFFFD`, IEC power symbols `U+23FB..U+23FE` & `U+2B58` |
| `CAT_EMOJI` | `2` | `"emoji"` | `is_emoji_presentation` or remaining `is_extended_pictographic` |
| `CAT_DINGBAT` | `3` | `"dingbat"` | Miscellaneous Symbols & Dingbats `U+2600..U+27BF` (non-emoji-default, e.g. `❄`) |
| `CAT_MATH_ARROW` | `4` | `"math_arrow"` | Arrows, Mathematical Operators & Technical Symbols `U+2190..U+23FF`, `U+27C0..U+2BFF` |
| `CAT_GEOMETRIC` | `5` | `"geometric"` | Geometric Shapes `U+25A0..U+25FF` |
| `CAT_SPRITE` | `6` | `"sprite"` | Box Drawing & Blocks (`U+2500..U+259F`), Braille (`U+2800..U+28FF`), Powerline (`U+E0B0..U+E0D7`), FiraCode Progress (`U+EE00..U+EE0B`), Octants (`U+1CD00..U+1CEAF`), Legacy Computing (`U+1FB00..U+1FBEF`) |
| `CAT_CJK` | `7` | `"cjk"` | `is_cjk_script` or Fullwidth ASCII/punctuation `U+FF01..U+FF60` |

Exported functions: `is_sprite_cp(cp)`, `is_nerd_pua(cp)`, `classify_category(cp)`, `category_name(cat)`.

---

## Bidirectional Algorithm (`bidi.fol`)

`bidi.fol` implements a lightweight UAX #9 resolver supporting paragraph base-direction detection, weak-type resolution (W1 `NSM`, W2/W3 `AL -> R` and `EN -> AN`), neutral resolution (N1/N2 `WS`/`ON`), embedding level assignment (I1/I2), and L2 visual run reversal.

```fol
con[exp] DIR_LTR: int = 0;
con[exp] DIR_RTL: int = 1;

con[exp] BIDI_L: int = 0;
con[exp] BIDI_R: int = 1;
con[exp] BIDI_AL: int = 2;
con[exp] BIDI_EN: int = 3;
con[exp] BIDI_AN: int = 4;
con[exp] BIDI_WS: int = 5;
con[exp] BIDI_ON: int = 6;
con[exp] BIDI_NSM: int = 7;

typ[exp] BidiRun: rec = {
    start: int,
    end_ex: int,
    level: int,
    dir: int,
};
```

- `bidi_class(cp: int): int`
- `paragraph_dir(cps[bor]: vec[int], force_ltr: bol): int` — Scans for the first strong `L`, `R`, or `AL` character (or returns `DIR_LTR` immediately when `force_ltr` is `true`).
- `resolve_runs(cps[bor]: vec[int], force_ltr: bol): vec[BidiRun]` — Returns visual-order directional runs; when `force_ltr` is `true`, returns a single `{ start = 0, end_ex = n, level = 0, dir = DIR_LTR }` run.

---

## Line Breaking (`linebreak.fol`)

`linebreak.fol` implements UAX #14 break classes (`LB_BK`, `LB_CR`, `LB_LF`, `LB_SP`, `LB_ZW`, `LB_OP`, `LB_CL`, `LB_EX`, `LB_IS`, `LB_HY`, `LB_BA`, `LB_AL`, `LB_NU`, `LB_ID`, `LB_CM`, `LB_GL`, `LB_WJ`) and computes per-codepoint break opportunities for `layout::layout_shaped`:

```fol
con[exp] BREAK_PROHIBITED: int = 0;
con[exp] BREAK_ALLOWED: int = 1;
con[exp] BREAK_MANDATORY: int = 2;
```

- `lb_class(cp: int): int`
- `break_opportunities(cps[bor]: vec[int]): vec[int]` — Returns a vector of length `.len(cps)` giving the break opportunity immediately **after** index `i` (with the final element always `BREAK_MANDATORY`). Handles `CRLF` keeping together, mandatory breaks after `BK`/`LF`/`CR`, prohibited breaks around `GL` (NBSP), `WJ`, `OP`/`CL`/`EX`/`IS`, and combining marks, plus allowed breaks after spaces, zero-width space, break-after punctuation/hyphens (when not followed by digits), and around CJK/emoji ideographs (`LB_ID`).

## Example

```fol
use unicode: loc = {"unicode"};

fun[] inspect_text(): int = {
    var cps: vec[int] = unicode::decode_utf8("e\u{0301} مرحبا 中");
    var clusters: vec[unicode::ClusterSpan] = unicode::segment_clusters([bor]cps);
    var bidi: vec[unicode::BidiRun] = unicode::resolve_runs([bor]cps, false);
    var breaks: vec[int] = unicode::break_opportunities([bor]cps);
    return .len(clusters) + .len(bidi) + .len(breaks);
};
```
