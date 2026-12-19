#!/usr/bin/env python3
"""Build hard-pixel lit friendship-stone props from unlit tileset cells + gen.

Recipe (locked prefs):
  1) Large intentional gen in tools/tilesets/gen_src/woods/prop_*_lit_gen.jpg
  2) NEAREST downscale / stamp bright glyphs onto the exact unlit tileset cell
  3) Binary alpha · hard cyan/purple engraving ladder (no soft fringe,
     no near-white text glow / aura around glyphs)

    python3 tools/build_friendship_stone_lit.py

Writes:
  assets/images/obstacles/standing_stone_lit.png  (32×32)
  assets/images/obstacles/monolith_lit.png        (32×64)
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
WOODS = ROOT / "assets/images/maps/tilesets/woods.png"
OUT = ROOT / "assets/images/obstacles"
GEN = ROOT / "tools/tilesets/gen_src/woods"
COLS = 16
T = 32


def cell(sheet: Image.Image, tid: int) -> Image.Image:
    x, y = (tid % COLS) * T, (tid // COLS) * T
    return sheet.crop((x, y, x + T, y + T)).convert("RGBA")


def binary_alpha(im: Image.Image, thr: int = 128) -> Image.Image:
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            px[x, y] = (r, g, b, 255 if a >= thr else 0)
    return im


def is_moss(r: int, g: int, b: int) -> bool:
    return g > r + 12 and g > b + 8


def flood_clear_bg(im: Image.Image) -> Image.Image:
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size

    def bg(r, g, b, a):
        if a < 8:
            return True
        if r < 22 and g < 22 and b < 22:
            return True
        if r > 245 and g > 245 and b > 245:
            return True
        if abs(r - g) < 10 and abs(g - b) < 10 and 40 < r < 230:
            return True
        return False

    for cx, cy in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
        if not bg(*px[cx, cy]):
            continue
        stack = [(cx, cy)]
        seen: set[tuple[int, int]] = set()
        while stack:
            x, y = stack.pop()
            if (x, y) in seen or x < 0 or y < 0 or x >= w or y >= h:
                continue
            seen.add((x, y))
            r, g, b, a = px[x, y]
            if not bg(r, g, b, a):
                continue
            px[x, y] = (0, 0, 0, 0)
            stack.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    return im


def hard_nn(src: Path, tw: int, th: int, colours: int = 16) -> Image.Image:
    raw = flood_clear_bg(Image.open(src).convert("RGBA"))
    box = raw.split()[-1].getbbox() or (0, 0, raw.width, raw.height)
    sub = raw.crop(box)
    pad = 2
    max_w, max_h = tw - 2 * pad, th - 2 * pad
    sw, sh = sub.size
    scale = min(max_w / sw, max_h / sh)
    nw, nh = max(1, int(sw * scale)), max(1, int(sh * scale))
    sub = sub.resize((nw, nh), Image.Resampling.NEAREST)
    sub = binary_alpha(sub)
    rgb = sub.convert("RGB").quantize(colors=colours, method=Image.Quantize.MEDIANCUT).convert("RGBA")
    r, g, b, _ = rgb.split()
    a = sub.split()[-1]
    sub = binary_alpha(Image.merge("RGBA", (r, g, b, a)))
    out = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    ox = (tw - nw) // 2
    oy = max(pad, th - pad - nh)
    out.paste(sub, (ox, oy), sub)
    return binary_alpha(out)


def stamp_glyphs(unlit: Image.Image, gen: Image.Image, *, purple: bool) -> Image.Image:
    out = unlit.copy()
    up, gp = out.load(), gen.load()
    w, h = out.size
    for y in range(h):
        for x in range(w):
            gr, gg, gb, ga = gp[x, y]
            if ga < 200:
                continue
            ur, ug, ub, ua = up[x, y]
            if ua < 200 or is_moss(ur, ug, ub):
                continue
            if purple:
                lit = (gr > 160 and gb > 160 and gg < gr) or (gb > 180 and gr > 120)
            else:
                lit = (gr > 180 and gg > 180 and gb > 180) or (gb > 200 and gg > 160)
            if not lit:
                continue
            lum = (gr + gg + gb) / 3
            # Skip near-white highlight tier — that reads as a blown-out text glow.
            if purple:
                if lum > 200:
                    continue
                up[x, y] = (
                    (232, 150, 255, 255) if lum > 140 else (200, 110, 245, 255)
                )
            else:
                if lum > 210:
                    continue
                up[x, y] = (
                    (150, 240, 255, 255) if lum > 160 else (80, 200, 236, 255)
                )
    return binary_alpha(out)


def light_stone_grooves(base: Image.Image) -> Image.Image:
    out = base.copy()
    px = out.load()
    w, h = out.size
    marks: list[tuple[int, int, float]] = []
    for y in range(7, 23):
        for x in range(11, 21):
            r, g, b, a = px[x, y]
            if a < 200 or is_moss(r, g, b):
                continue
            lum = (r + g + b) / 3
            tealish = b >= r - 5 and g >= r - 10 and lum < 155
            if not (tealish or lum < 125):
                continue
            lighter = False
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h:
                    rr, gg, bb, aa = px[nx, ny]
                    if aa > 200 and not is_moss(rr, gg, bb) and (rr + gg + bb) / 3 > lum + 12:
                        lighter = True
            if lighter or (tealish and 12 <= x <= 19):
                marks.append((x, y, lum))
    for x, y, lum in marks:
        # Skip former near-white tier (lum < 105) — that was the glyph glow/aura.
        if lum < 105:
            continue
        if lum < 125:
            px[x, y] = (140, 236, 255, 255)
        else:
            px[x, y] = (72, 200, 236, 255)
    return binary_alpha(out)


def light_mono_crystal(base: Image.Image) -> Image.Image:
    out = base.copy()
    px = out.load()
    orig = base.load()
    w, h = out.size
    marks: list[tuple[int, int, float]] = []
    for y in range(h):
        for x in range(w):
            r, g, b, a = orig[x, y]
            if a < 200 or is_moss(r, g, b):
                continue
            purple = (b > g + 20 and r > g + 10) or (
                r >= 100 and b >= 120 and g <= 105 and abs(r - b) < 80
            )
            if abs(x - 15.5) <= 2.5 and 3 <= y <= 58:
                lum = (r + g + b) / 3
                fl = []
                for nx in (x - 3, x + 3):
                    if 0 <= nx < w:
                        rr, gg, bb, aa = orig[nx, y]
                        if aa > 200 and not is_moss(rr, gg, bb):
                            fl.append((rr + gg + bb) / 3)
                if (fl and lum < sum(fl) / len(fl) - 8) or purple:
                    marks.append((x, y, lum))
            elif purple:
                marks.append((x, y, (r + g + b) / 3))
    for x, y, lum in marks:
        # Skip former near-white bloom (lum < 80); keep purple engraving ladder.
        if lum < 80:
            continue
        if lum < 120:
            px[x, y] = (232, 150, 255, 255)
        else:
            px[x, y] = (200, 110, 245, 255)
    return binary_alpha(out)


def merge_lit(unlit: Image.Image, *srcs: Image.Image, purple: bool = False) -> Image.Image:
    out = unlit.copy()
    op = out.load()
    for src in srcs:
        sp = src.load()
        w, h = out.size
        for y in range(h):
            for x in range(w):
                r, g, b, a = sp[x, y]
                if a < 200:
                    continue
                ur, ug, ub, ua = op[x, y]
                if ua < 200 or is_moss(ur, ug, ub):
                    continue
                if purple:
                    if r > 180 and b > 180 and g < r:
                        op[x, y] = (r, g, b, 255)
                else:
                    if b > 200 and g > 180:
                        op[x, y] = (r, g, b, 255)
    return binary_alpha(out)


def main() -> int:
    sheet = Image.open(WOODS).convert("RGBA")
    unlit_stone = cell(sheet, 208)
    unlit_mono = Image.new("RGBA", (T, T * 2), (0, 0, 0, 0))
    unlit_mono.paste(cell(sheet, 209), (0, 0))
    unlit_mono.paste(cell(sheet, 225), (0, T))

    gen_stone = GEN / "prop_standing_stone_lit_gen.jpg"
    gen_mono = GEN / "prop_monolith_lit_gen.jpg"
    if not gen_stone.exists() or not gen_mono.exists():
        print("missing gen jpg in", GEN, file=sys.stderr)
        return 1

    nn_stone = hard_nn(gen_stone, T, T)
    nn_mono = hard_nn(gen_mono, T, T * 2)
    stone = merge_lit(
        unlit_stone,
        stamp_glyphs(unlit_stone, nn_stone, purple=False),
        light_stone_grooves(unlit_stone),
    )
    mono = merge_lit(
        unlit_mono,
        stamp_glyphs(unlit_mono, nn_mono, purple=True),
        light_mono_crystal(unlit_mono),
        purple=True,
    )

    OUT.mkdir(parents=True, exist_ok=True)
    stone.save(OUT / "standing_stone_lit.png")
    mono.save(OUT / "monolith_lit.png")
    print("wrote", OUT / "standing_stone_lit.png")
    print("wrote", OUT / "monolith_lit.png")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
