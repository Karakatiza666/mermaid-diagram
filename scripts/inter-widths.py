#!/usr/bin/env python3
"""Write package/InterWidths.roc: the advance widths of the Inter typeface (OFL-1.1).

Usage: python3 -I scripts/inter-widths.py FontInter.ttf > package/InterWidths.roc
The font is package-mermaid/FontInter.ttf of lukewilliamboswell/roc-graph-layout at tag 0.5.0.
"""
import struct
import sys

# The blocks with an entry for each character: Latin, Greek and Cyrillic, more Latin,
# punctuation, currency signs, arrows, mathematical signs.
BLOCKS = [(0x20, 0x17F), (0x370, 0x45F), (0x1E80, 0x1EFF), (0x2010, 0x2044), (0x20A0, 0x20BF), (0x2190, 0x2199), (0x2200, 0x2265)]

data = open(sys.argv[1], "rb").read()
tables = {}
for i in range(struct.unpack_from(">H", data, 4)[0]):
    tag, _, offset, length = struct.unpack_from(">4sIII", data, 12 + 16 * i)
    tables[tag] = offset
units = struct.unpack_from(">H", data, tables[b"head"] + 18)[0]
metrics = struct.unpack_from(">H", data, tables[b"hhea"] + 34)[0]


def advance(glyph):
    return struct.unpack_from(">H", data, tables[b"hmtx"] + 4 * min(glyph, metrics - 1))[0]


def characters():
    cmap = tables[b"cmap"]
    found = {}
    for i in range(struct.unpack_from(">H", data, cmap + 2)[0]):
        at = cmap + struct.unpack_from(">I", data, cmap + 4 + 8 * i + 4)[0]
        kind = struct.unpack_from(">H", data, at)[0]
        if kind == 12:
            for g in range(struct.unpack_from(">I", data, at + 12)[0]):
                first, last, glyph = struct.unpack_from(">III", data, at + 16 + 12 * g)
                for c in range(first, last + 1):
                    found.setdefault(c, glyph + c - first)
        elif kind == 4:
            count = struct.unpack_from(">H", data, at + 6)[0] // 2
            for s in range(count):
                last = struct.unpack_from(">H", data, at + 14 + 2 * s)[0]
                first = struct.unpack_from(">H", data, at + 16 + 2 * count + 2 * s)[0]
                delta = struct.unpack_from(">H", data, at + 16 + 4 * count + 2 * s)[0]
                place = at + 16 + 6 * count + 2 * s
                shift = struct.unpack_from(">H", data, place)[0]
                for c in range(first, min(last, 0xFFFE) + 1):
                    glyph = c if shift == 0 else struct.unpack_from(">H", data, place + shift + 2 * (c - first))[0]
                    if glyph:
                        found.setdefault(c, (glyph + delta) & 0xFFFF)
    return found


glyphs = characters()
missing = round(1000 * advance(0) / units)
out = [
    "## Advance widths of the Inter typeface (SIL Open Font License 1.1, see NOTICE), in",
    "## thousandths of the font size. Written by scripts/inter-widths.py: do not edit.",
    "InterWidths :: [].{",
    "",
    "\t## A run of characters from the code point `first`, with a width for each.",
    "\tBlock : { first : U32, widths : List(U16) }",
    "",
    "\t## The width of a character that the font does not have.",
    "\tmissing : U16",
    f"\tmissing = {missing}",
    "",
    "\tblocks : List(Block)",
    "\tblocks = [",
]
for first, last in BLOCKS:
    widths = [round(1000 * advance(glyphs[c]) / units) if c in glyphs else missing for c in range(first, last + 1)]
    out.append("\t\t{")
    out.append(f"\t\t\tfirst: 0x{first:X},")
    out.append(f"\t\t\twidths: [{', '.join(map(str, widths))}],")
    out.append("\t\t},")
out += ["\t]", "}"]
print("\n".join(out))
