#!/usr/bin/env python3
"""Draws the colored line badges as a font, because Ubuntu's menu shrinks pictures to 16 x 16 px. 4xs.dev
Usage: make-font.py <Barlow Semi Condensed Bold .woff2 or .ttf> <out.ttf>   (needs: pip install fonttools brotli)
Each color has a block of 64 characters from U+100000: A-Z, 0-9, space, then left and right ends for names of 1 to 4 letters,
which make all badges equally wide. core.py puts them together."""
import os
import sys
from fontTools.fontBuilder import FontBuilder
from fontTools.misc.transform import Offset
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/../app")
import core

CELL, WIDTH, LOW, HIGH, R = 530, 2250, -250, 950, 220   # in thousandths of the text size
src = TTFont(sys.argv[1])
shapes, cmap = src.getGlyphSet(), src.getBestCmap()
glyphs, widths, chars, layers = {}, {}, {}, {}


def add(name, width, draw=None):
    pen = TTGlyphPen(None)
    if draw:
        draw(pen)
    glyphs[name], widths[name] = pen.glyph(), width


def end(width, left):
    """A rectangle with two round corners. It reaches a little under its neighbor, so that no gap shows."""
    def draw(pen):
        x, inner, d = (0, width + 20, 1) if left else (width, -20, -1)
        points = [("moveTo", (inner, LOW)), ("lineTo", (x + d * R, LOW)), ("qCurveTo", (x, LOW), (x, LOW + R)), ("lineTo", (x, HIGH - R)),
                  ("qCurveTo", (x, HIGH), (x + d * R, HIGH)), ("lineTo", (inner, HIGH))]
        for step, *p in points:
            getattr(pen, step)(*p)
        pen.closePath()
    return draw


def cell(pen, points=((-20, LOW), (-20, HIGH), (CELL + 20, HIGH), (CELL + 20, LOW))):
    pen.moveTo(points[0])
    for p in points[1:]:
        pen.lineTo(p)
    pen.closePath()


def cut_out(pen):
    """The other way round, so that a letter in it becomes a hole. Seen where colors don't work; it also tells the size of the colored parts."""
    cell(pen, ((-20, LOW), (CELL + 20, LOW), (CELL + 20, HIGH), (-20, HIGH)))


add(".notdef", CELL)
add("cell", CELL, cell)
for c in core.BADGE_CHARS:
    shape, bounds = shapes[cmap[ord(c)]], BoundsPen(shapes)
    shape.draw(bounds)
    x0, _, x1, _ = bounds.bounds or (0, 0, 0, 0)
    letter = lambda pen: shape.draw(TransformPen(pen, Offset((CELL - x1 - x0) / 2, 0)))
    add(f"char{ord(c)}", CELL, letter)
    add(f"hole{ord(c)}", CELL, lambda pen: (cut_out(pen), letter(pen)))
for n in range(1, 5):
    for side in ("left", "right"):
        w = max(130, (WIDTH - n * CELL) // 2)
        add(f"{side}{n}", w, end(w, side == "left"))

palette = [(0, 0, 0, 1), (1, 1, 1, 1)]
for k, (kind, dark) in enumerate(core.BADGE_COLORS):
    color = core.COLORS[kind][dark]
    palette.append(tuple(int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)) + (1,))
    parts = [(f"hole{ord(c)}", ["cell", f"char{ord(c)}"]) for c in core.BADGE_CHARS] + [(f"{s}{n}", [f"{s}{n}"]) for s in ("left", "right") for n in range(1, 5)]
    for j, (base, stack) in enumerate(parts):
        name = f"b{k}.{j}"
        glyphs[name], widths[name], chars[core.BADGE_START + 64 * k + j] = glyphs[base], widths[base], name
        layers[name] = [(part, (kind not in core.DARK_TEXT) * 1 if part.startswith("char") else k + 2) for part in stack]

fb = FontBuilder(1000, isTTF=True)
fb.setupGlyphOrder(list(glyphs))
fb.setupCharacterMap(chars)
fb.setupGlyf(glyphs)
fb.setupHorizontalMetrics({g: (w, glyphs[g].xMin if glyphs[g].numberOfContours else 0) for g, w in widths.items()})
fb.setupHorizontalHeader(ascent=HIGH, descent=LOW)
fb.setupNameTable({"familyName": "Odjezdy PID Badges", "styleName": "Regular", "copyright": "Letters: Copyright 2017 The Barlow Project Authors (https://github.com/jpt/barlow)",
                   "licenseDescription": "SIL Open Font License 1.1", "licenseInfoURL": "https://openfontlicense.org"})
fb.setupOS2(sTypoAscender=HIGH, sTypoDescender=LOW, usWinAscent=HIGH, usWinDescent=-LOW)
fb.setupPost()
fb.setupCOLR(layers, version=0)
fb.setupCPAL([palette])
fb.save(sys.argv[2])
