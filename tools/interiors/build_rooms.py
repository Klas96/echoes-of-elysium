#!/usr/bin/env python3
"""Bake Kaela-scale tiled interiors (#62).

Rooms are small top-down maps on a 12x8 grid of 32px tiles (384x256) by
default — same pixel density as the overworld and Kaela (32px). The tea
house hub pilot uses room_size(16, 10). One tileset:

  assets/images/interiors/tileset.png   16 columns, 32px, spacing 0 margin 0

Each room JSON is the map: `floor` (opaque ground and walls) and `props`
(transparent furniture, 0 = empty). Collision rects are the wall tiles, the
pool, and solid props — rugs and ferns do not block. NPCs stand on a floor
tile; the game blocks that tile itself.

    python3 tools/interiors/assemble_tea_gen.py
    python3 tools/interiors/assemble_noodle_gen.py
    python3 tools/interiors/assemble_cabin_gen.py
    python3 tools/interiors/assemble_grotto_gen.py
    python3 tools/interiors/assemble_archive_gen.py
    python3 tools/interiors/build_rooms.py

Rewrites tileset.png, each room PNG, and each room JSON. Deterministic.
If tools/interiors/gen_src/<room>/tiles/<id>.png exists, those tiles replace
the Pillow art for that id (all five rooms: tea, noodle, cabin, grotto, archive).
"""
from __future__ import annotations

import json
from contextlib import contextmanager
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "images" / "interiors"
GEN_SRC = Path(__file__).resolve().parent / "gen_src"
T = 32
COLS = 16
# Default domestic grid (#62). The tea-house hub pilot overrides via room_size().
W, H = 12, 8


@contextmanager
def room_size(w: int, h: int):
    """Temporarily set the bake grid (door centres on W)."""
    global W, H
    old = W, H
    W, H = w, h
    try:
        yield
    finally:
        W, H = old


def door_x() -> int:
    """Left tile of the 2-wide south door (centred)."""
    return W // 2 - 1

# --- palette (same family as the painted rooms, fewer colours) ---
def rgba(r: int, g: int, b: int, a: int = 255) -> tuple[int, int, int, int]:
    return (r, g, b, a)


INK = rgba(16, 10, 8)
WD = rgba(58, 36, 22)
WM = rgba(96, 62, 38)
WL = rgba(142, 98, 60)
WH = rgba(186, 142, 96)
FD = rgba(78, 50, 30)
FM = rgba(112, 74, 44)
FL = rgba(146, 102, 64)
PD = rgba(86, 54, 78)
PM = rgba(128, 82, 112)
PL = rgba(172, 126, 154)
CREAM = rgba(236, 216, 180)
GOLD = rgba(212, 168, 72)
BRASS = rgba(176, 140, 64)
FIRE = rgba(228, 112, 36)
FLAME = rgba(255, 196, 84)
EMBER = rgba(120, 48, 28)
NEON = rgba(255, 92, 156)
NEON_D = rgba(120, 32, 72)
CD = rgba(14, 28, 40)
CM = rgba(32, 58, 74)
CL = rgba(72, 118, 132)
CYAN = rgba(160, 232, 238)
CYAN_D = rgba(48, 120, 140)
MOSS = rgba(42, 112, 74)
MOSS_L = rgba(86, 156, 96)
SD = rgba(34, 30, 42)
SM = rgba(58, 52, 68)
SL = rgba(98, 90, 112)
PURP = rgba(156, 110, 186)
PAPER = rgba(236, 220, 188)
TEA = rgba(186, 176, 160)
RED = rgba(168, 64, 58)
RED_L = rgba(210, 96, 88)
GREEN = rgba(70, 120, 78)
GREEN_L = rgba(120, 164, 110)
WHITE = rgba(244, 236, 220)
SHADOW = rgba(0, 0, 0, 80)


def blank(alpha: int = 0) -> Image.Image:
    return Image.new("RGBA", (T, T), (0, 0, 0, alpha))


def fill(im: Image.Image, x: int, y: int, w: int, h: int, c: tuple[int, int, int, int]) -> None:
    if w <= 0 or h <= 0:
        return
    ImageDraw.Draw(im).rectangle([x, y, x + w - 1, y + h - 1], fill=c)


def pix(im: Image.Image, x: int, y: int, c: tuple[int, int, int, int]) -> None:
    if 0 <= x < T and 0 <= y < T:
        im.putpixel((x, y), c)


def disc(im: Image.Image, cx: int, cy: int, r: int, c: tuple[int, int, int, int]) -> None:
    r2 = r * r
    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r, cx + r + 1):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r2:
                pix(im, x, y, c)


def wood_floor(alt: int) -> Image.Image:
    im = blank(255)
    cols = (FM, FL, FD, FM) if alt == 0 else (FD, FM, FL, FD)
    for i, y in enumerate((0, 8, 16, 24)):
        c = cols[i]
        fill(im, 0, y, T, 8, c)
        fill(im, 0, y, T, 1, WD)
        fill(im, 0, y + 1, T, 1, WL if alt == 0 else WM)
        end = 6 + ((i * 9 + alt * 5) % 18)
        fill(im, end, y, 1, 8, WD)
        pix(im, end + 4, y + 4, WD)
        pix(im, (end * 2) % 28 + 2, y + 6, WL)
    return im


def noodle_floor(alt: int) -> Image.Image:
    im = blank(255)
    base = rgba(154, 114, 78) if alt == 0 else rgba(138, 100, 68)
    grout = rgba(72, 48, 32)
    fill(im, 0, 0, T, T, base)
    fill(im, 0, 0, T, 1, grout)
    fill(im, 0, 0, 1, T, grout)
    fill(im, 0, 16, T, 1, grout)
    fill(im, 16, 0, 1, T, grout)
    speck = WD if alt else WM
    for x, y in ((6, 6), (22, 8), (10, 24), (24, 22)):
        pix(im, x, y, speck)
    return im


def cabin_floor(alt: int) -> Image.Image:
    im = blank(255)
    a = rgba(96, 78, 48) if alt == 0 else rgba(84, 68, 42)
    b = rgba(112, 90, 54) if alt == 0 else rgba(100, 80, 48)
    fill(im, 0, 0, T, T, a)
    for y in range(0, T, 8):
        fill(im, 0, y, T, 1, rgba(62, 48, 28))
        fill(im, 0, y + 1, T, 1, b)
        fill(im, (y * 3 + alt * 7) % 26, y, 1, 8, rgba(62, 48, 28))
    # moss in the cracks
    if alt:
        pix(im, 4, 18, MOSS)
        pix(im, 5, 18, MOSS_L)
        pix(im, 27, 7, MOSS)
    return im


def stone_floor(alt: int) -> Image.Image:
    im = blank(255)
    fill(im, 0, 0, T, T, SD)
    blocks = ((1, 1, 14, 14), (17, 1, 14, 14), (1, 17, 14, 14), (17, 17, 14, 14))
    for i, (x, y, w, h) in enumerate(blocks):
        c = SM if (i + alt) % 2 == 0 else rgba(68, 60, 80)
        fill(im, x, y, w, h, c)
        fill(im, x, y, w, 1, SL)
    if alt:
        pix(im, 8, 8, PURP)
        pix(im, 24, 22, CYAN_D)
    return im


def cave_floor(alt: int) -> Image.Image:
    im = blank(255)
    fill(im, 0, 0, T, T, CD if alt == 0 else rgba(18, 36, 48))
    # wet rock facets
    fill(im, 2, 4, 10, 6, CM)
    fill(im, 16, 14, 12, 8, rgba(24, 48, 62))
    fill(im, 6, 22, 8, 5, CM)
    pix(im, 8, 6, CL)
    pix(im, 20, 18, CL)
    if alt:
        pix(im, 14, 24, MOSS)
        pix(im, 15, 25, MOSS_L)
    return im


def pool() -> Image.Image:
    im = blank(255)
    fill(im, 0, 0, T, T, rgba(10, 36, 52))
    fill(im, 2, 4, 28, 24, rgba(16, 64, 84))
    fill(im, 6, 8, 12, 3, rgba(48, 110, 130, 220))
    pix(im, 22, 12, CYAN)
    pix(im, 10, 18, CL)
    return im


def moss_floor() -> Image.Image:
    im = cave_floor(1)
    fill(im, 4, 18, 24, 8, MOSS)
    fill(im, 8, 16, 10, 4, MOSS_L)
    pix(im, 12, 20, rgba(180, 220, 140))
    return im


def mat(cave: bool = False) -> Image.Image:
    im = (cave_floor(0) if cave else wood_floor(0)).copy()
    # open night beyond the sill, coir mat on the near side
    fill(im, 0, 22, T, 10, rgba(6, 6, 10) if not cave else rgba(4, 8, 14))
    fill(im, 0, 20, T, 2, WD if not cave else CM)
    fill(im, 6, 8, 20, 12, rgba(120, 86, 48) if not cave else rgba(40, 56, 48))
    fill(im, 6, 8, 20, 1, WH if not cave else MOSS_L)
    for x in range(8, 24, 3):
        pix(im, x, 12, INK)
        pix(im, x + 1, 15, INK)
    return im


def wall_panels(base: tuple[int, int, int, int], trim: tuple[int, int, int, int], beam: tuple[int, int, int, int]) -> Image.Image:
    """North/south face: horizontal beam + panel recesses."""
    im = blank(255)
    fill(im, 0, 0, T, T, base)
    fill(im, 0, 0, T, 5, beam)
    fill(im, 0, 5, T, 2, trim)
    for x in (3, 15, 26):
        fill(im, x, 8, 3, 22, trim)
    fill(im, 7, 12, 7, 12, beam)
    fill(im, 19, 12, 6, 12, beam)
    # Inner sill (meets the floor) so N/S walls read as standing above the boards.
    fill(im, 0, T - 4, T, 4, rgba(beam[0] // 2, beam[1] // 2, beam[2] // 2))
    fill(im, 0, T - 4, T, 1, trim)
    return im


def wall_side_panels(base: tuple[int, int, int, int], trim: tuple[int, int, int, int], beam: tuple[int, int, int, int]) -> Image.Image:
    """East/west face: vertical posts so side walls are not the same as N/S."""
    im = blank(255)
    fill(im, 0, 0, T, T, base)
    for x in (0, 11, 22):
        fill(im, x, 0, 10, T, trim if x == 11 else beam)
        fill(im, x, 0, 1, T, rgba(beam[0] // 2, beam[1] // 2, beam[2] // 2))
        fill(im, x + 9, 0, 1, T, rgba(min(255, trim[0] + 30), min(255, trim[1] + 20), min(255, trim[2] + 10)))
    # Soft inner edges (both sides — tile is used on E and W).
    fill(im, 0, 0, 3, T, rgba(0, 0, 0, 90))
    fill(im, T - 3, 0, 3, T, rgba(0, 0, 0, 90))
    return im


def wall_corner_post(base: tuple[int, int, int, int], trim: tuple[int, int, int, int]) -> Image.Image:
    """Dark corner post where N/S and E/W walls meet."""
    im = blank(255)
    fill(im, 0, 0, T, T, rgba(base[0] // 2, base[1] // 2, base[2] // 2))
    fill(im, 6, 6, 20, 20, base)
    fill(im, 8, 8, 16, 16, trim)
    fill(im, 10, 10, 12, 12, rgba(trim[0] // 2, trim[1] // 2, trim[2] // 2))
    # Outer bevel
    fill(im, 0, 0, T, 2, INK)
    fill(im, 0, 0, 2, T, INK)
    fill(im, 0, T - 2, T, 2, INK)
    fill(im, T - 2, 0, 2, T, INK)
    return im


def tea_wall() -> Image.Image:
    return wall_panels(WD, WM, rgba(40, 24, 16))


def tea_wall_side() -> Image.Image:
    return wall_side_panels(WD, WM, rgba(40, 24, 16))


def tea_wall_corner() -> Image.Image:
    return wall_corner_post(WD, WM)


def tea_window() -> Image.Image:
    im = tea_wall()
    disc(im, 16, 18, 8, rgba(64, 40, 56))
    disc(im, 16, 18, 6, rgba(186, 140, 150))
    disc(im, 16, 18, 3, CREAM)
    # muntins
    fill(im, 15, 11, 1, 14, WD)
    fill(im, 10, 17, 12, 1, WD)
    # lantern under the beam
    fill(im, 23, 7, 4, 5, CREAM)
    pix(im, 24, 8, FLAME)
    return im


def noodle_wall() -> Image.Image:
    im = wall_panels(rgba(72, 40, 28), rgba(110, 64, 42), rgba(48, 26, 18))
    # stripe of awning along the top
    for x in range(0, T, 4):
        fill(im, x, 0, 2, 4, RED_L)
    return im


def noodle_wall_side() -> Image.Image:
    return wall_side_panels(rgba(72, 40, 28), rgba(110, 64, 42), rgba(48, 26, 18))


def noodle_wall_corner() -> Image.Image:
    return wall_corner_post(rgba(72, 40, 28), rgba(110, 64, 42))


def neon_wall() -> Image.Image:
    im = noodle_wall()
    fill(im, 7, 14, 18, 8, NEON_D)
    fill(im, 9, 16, 14, 4, NEON)
    pix(im, 12, 17, WHITE)
    pix(im, 18, 17, WHITE)
    return im


def log_wall() -> Image.Image:
    """North/south: stacked horizontal logs."""
    im = blank(255)
    bark = (rgba(72, 48, 28), rgba(96, 64, 36), rgba(64, 42, 24))
    for i, y in enumerate((0, 11, 22)):
        h = 10 if i < 2 else 10
        fill(im, 0, y, T, h, bark[i])
        fill(im, 0, y, T, 1, rgba(140, 100, 60))
        fill(im, 0, y + h - 1, T, 1, rgba(36, 22, 14))
        # knot
        disc(im, 8 + i * 7, y + 5, 2, rgba(48, 30, 18))
    # Floor contact sill
    fill(im, 0, T - 3, T, 3, rgba(36, 22, 14))
    fill(im, 0, T - 3, T, 1, rgba(140, 100, 60))
    return im


def log_wall_side() -> Image.Image:
    """East/west: end-grain log posts (not the same horizontal bark)."""
    im = blank(255)
    fill(im, 0, 0, T, T, rgba(48, 30, 18))
    rings = (rgba(140, 100, 60), rgba(96, 64, 36), rgba(72, 48, 28), rgba(48, 30, 18))
    for cx in (6, 16, 26):
        for cy in (6, 16, 26):
            for r, c in zip((5, 3, 1), rings):
                disc(im, cx, cy, r, c)
            pix(im, cx, cy, rgba(36, 22, 14))
    fill(im, 0, 0, 2, T, rgba(0, 0, 0, 100))
    fill(im, T - 2, 0, 2, T, rgba(0, 0, 0, 100))
    return im


def log_wall_corner() -> Image.Image:
    return wall_corner_post(rgba(72, 48, 28), rgba(140, 100, 60))


def fire_wall() -> Image.Image:
    im = log_wall()
    fill(im, 6, 6, 20, 22, rgba(40, 26, 22))
    fill(im, 8, 16, 16, 10, rgba(24, 14, 12))
    disc(im, 16, 16, 6, FIRE)
    disc(im, 16, 14, 3, FLAME)
    pix(im, 14, 10, FLAME)
    pix(im, 18, 11, CREAM)
    fill(im, 4, 26, 24, 5, rgba(80, 76, 72))
    return im


def map_wall() -> Image.Image:
    im = log_wall()
    fill(im, 3, 5, 26, 22, rgba(176, 154, 100))
    fill(im, 3, 5, 26, 1, rgba(96, 72, 40))
    fill(im, 6, 10, 12, 2, MOSS)
    fill(im, 16, 12, 2, 10, rgba(120, 80, 48))
    pix(im, 20, 10, RED)
    pix(im, 10, 18, rgba(40, 80, 120))
    pix(im, 22, 18, RED)
    return im


def books_wall() -> Image.Image:
    im = blank(255)
    fill(im, 0, 0, T, T, rgba(28, 22, 32))
    spines = (
        PURP, rgba(120, 70, 60), CYAN_D, rgba(90, 70, 50),
        PL, rgba(70, 90, 80), GOLD, rgba(80, 50, 70),
    )
    for shelf_y in (2, 12, 22):
        fill(im, 0, shelf_y + 8, T, 2, SM)
        x = 1
        for i, c in enumerate(spines):
            fill(im, x, shelf_y, 3, 8, c)
            pix(im, x + 1, shelf_y + 2, CREAM if i % 2 == 0 else WHITE)
            x += 4
    fill(im, 0, T - 3, T, 3, rgba(16, 12, 18))
    fill(im, 0, T - 3, T, 1, SM)
    return im


def books_wall_side() -> Image.Image:
    return wall_side_panels(rgba(28, 22, 32), SM, rgba(16, 12, 18))


def books_wall_corner() -> Image.Image:
    return wall_corner_post(rgba(28, 22, 32), SM)


def cave_wall() -> Image.Image:
    im = blank(255)
    fill(im, 0, 0, T, T, rgba(10, 18, 28))
    disc(im, 8, 10, 8, rgba(28, 44, 58))
    disc(im, 22, 16, 10, rgba(20, 36, 48))
    disc(im, 14, 26, 7, rgba(32, 52, 64))
    pix(im, 8, 8, CL)
    pix(im, 24, 14, rgba(20, 24, 32))
    fill(im, 0, T - 3, T, 3, rgba(6, 10, 16))
    return im


def cave_wall_side() -> Image.Image:
    """East/west: stacked boulder column (not the same face stamp)."""
    im = blank(255)
    fill(im, 0, 0, T, T, rgba(10, 18, 28))
    for cy, r, c in (
        (6, 7, rgba(28, 44, 58)),
        (16, 8, rgba(20, 36, 48)),
        (26, 7, rgba(32, 52, 64)),
    ):
        disc(im, 16, cy, r, c)
        disc(im, 10, cy - 2, r - 2, rgba(c[0] - 6, c[1] - 6, c[2] - 6))
    fill(im, 0, 0, 3, T, rgba(0, 0, 0, 110))
    fill(im, T - 3, 0, 3, T, rgba(0, 0, 0, 110))
    return im


def cave_wall_corner() -> Image.Image:
    return wall_corner_post(rgba(20, 36, 48), CL)


def drip_wall() -> Image.Image:
    im = cave_wall()
    for x, y in ((14, 6), (15, 10), (16, 16), (15, 22), (14, 28)):
        pix(im, x, y, CYAN)
        pix(im, x, y + 1, CL)
    return im


def jamb(base_fn, side: str, post: tuple[int, int, int, int] = WH) -> Image.Image:
    """Door post on the inner edge. side 'l' is the left jamb (post on the right)."""
    im = base_fn().copy()
    if side == "l":
        fill(im, 26, 0, 6, T, INK)
        fill(im, 27, 0, 4, T, post)
        fill(im, 27, 0, 1, T, CREAM)
    else:
        fill(im, 0, 0, 6, T, INK)
        fill(im, 1, 0, 4, T, post)
        fill(im, 4, 0, 1, T, CREAM)
    return im


def _shadow(im: Image.Image, x: int, y: int, w: int, h: int = 3) -> None:
    fill(im, x, y, w, h, SHADOW)


def counter(kind: str = "plain") -> Image.Image:
    """Counter top sits at Kaela's shoulder when she stands on the tile south."""
    im = blank()
    _shadow(im, 3, 29, 26)
    # top
    fill(im, 2, 18, 28, 5, WL)
    fill(im, 2, 18, 28, 1, WH)
    # front face ~ mid torso (short)
    fill(im, 2, 23, 28, 7, WM)
    fill(im, 2, 23, 28, 1, WD)
    fill(im, 6, 25, 6, 4, WD)
    fill(im, 18, 25, 6, 4, WD)
    if kind == "urn":
        fill(im, 3, 11, 6, 7, TEA)
        fill(im, 11, 8, 10, 10, BRASS)
        fill(im, 13, 6, 6, 3, GOLD)
        fill(im, 22, 11, 6, 7, RED)
    elif kind == "pots":
        disc(im, 10, 16, 5, rgba(70, 68, 76))
        disc(im, 22, 16, 5, rgba(86, 82, 90))
        fill(im, 8, 20, 6, 2, FIRE)
        fill(im, 20, 20, 6, 2, EMBER)
        pix(im, 10, 10, WHITE)
        pix(im, 11, 8, rgba(220, 220, 230, 200))
        pix(im, 22, 9, WHITE)
    elif kind == "tin":
        fill(im, 11, 12, 10, 7, RED)
        fill(im, 12, 14, 8, 2, CREAM)
        pix(im, 15, 17, WHITE)
    return im


def table() -> Image.Image:
    im = blank()
    _shadow(im, 6, 28, 20, 2)
    fill(im, 6, 20, 20, 4, WL)
    fill(im, 6, 20, 20, 1, WH)
    fill(im, 6, 24, 20, 4, WM)
    # cups
    disc(im, 12, 21, 2, CREAM)
    disc(im, 20, 21, 2, rgba(120, 150, 110))
    return im


def cushion() -> Image.Image:
    im = blank()
    disc(im, 16, 22, 7, PD)
    disc(im, 16, 22, 5, PM)
    pix(im, 16, 22, PL)
    return im


def bed(head: bool, cabin: bool = False) -> Image.Image:
    im = blank()
    blanket = GREEN if cabin else PM
    blanket_l = GREEN_L if cabin else PL
    wood = rgba(90, 64, 40)
    if head:
        _shadow(im, 4, 29, 24, 2)
        fill(im, 3, 12, 26, 5, rgba(36, 22, 14))  # headboard
        fill(im, 5, 16, 22, 6, CREAM)
        fill(im, 4, 22, 24, 8, blanket)
        fill(im, 8, 24, 5, 3, blanket_l)
    else:
        _shadow(im, 4, 28, 24, 2)
        fill(im, 4, 0, 24, 22, blanket)
        fill(im, 4, 22, 24, 6, wood)  # footboard
        fill(im, 10, 6, 5, 3, blanket_l)
        fill(im, 16, 12, 4, 3, CREAM if not cabin else rgba(200, 190, 140))
    return im


def plant() -> Image.Image:
    im = blank()
    fill(im, 12, 22, 8, 7, rgba(140, 90, 54))
    fill(im, 14, 20, 4, 3, rgba(90, 60, 40))
    disc(im, 16, 14, 6, GREEN)
    disc(im, 12, 16, 4, GREEN_L)
    disc(im, 20, 15, 3, rgba(40, 90, 54))
    return im


def screen() -> Image.Image:
    im = blank()
    # person-tall folding screen: three panels
    for i, x in enumerate((4, 12, 20)):
        fill(im, x, 6, 7, 22, PD if i != 1 else PM)
        fill(im, x, 6, 7, 1, PL)
        fill(im, x + 2, 12, 3, 8, rgba(200, 170, 180) if i == 1 else rgba(90, 60, 70))
    return im


def chest() -> Image.Image:
    im = blank()
    _shadow(im, 5, 28, 22, 2)
    fill(im, 5, 16, 22, 12, rgba(110, 72, 40))
    fill(im, 5, 16, 22, 3, rgba(140, 96, 52))
    fill(im, 14, 20, 4, 3, GOLD)
    fill(im, 5, 21, 22, 1, WD)
    return im


def desk(with_draft: bool) -> Image.Image:
    im = blank()
    _shadow(im, 3, 29, 26, 2)
    fill(im, 3, 18, 26, 5, rgba(110, 78, 48))
    fill(im, 3, 23, 26, 6, rgba(72, 50, 34))
    if with_draft:
        # brittle page — the TAKE target (#59 reads it; kept at one tile)
        fill(im, 8, 12, 14, 10, PAPER)
        fill(im, 8, 12, 14, 1, WHITE)
        for y in (15, 17, 19):
            fill(im, 10, y, 8, 1, rgba(90, 70, 60))
        pix(im, 18, 19, PURP)
    else:
        # open journal
        fill(im, 8, 13, 14, 8, PAPER)
        fill(im, 15, 13, 1, 8, rgba(90, 70, 60))
        fill(im, 10, 16, 4, 1, rgba(80, 60, 50))
        fill(im, 17, 15, 4, 1, rgba(80, 60, 50))
    return im


def note() -> Image.Image:
    im = blank()
    _shadow(im, 8, 26, 16, 2)
    fill(im, 9, 14, 14, 12, PAPER)
    fill(im, 11, 17, 10, 1, rgba(90, 70, 60))
    fill(im, 11, 20, 7, 1, rgba(90, 70, 60))
    pix(im, 12, 22, RED)
    return im


def lamp() -> Image.Image:
    im = blank()
    fill(im, 11, 16, 10, 7, CREAM)
    fill(im, 12, 18, 8, 3, FLAME)
    fill(im, 15, 23, 2, 4, WM)
    fill(im, 11, 27, 10, 3, GOLD)
    return im


def crate() -> Image.Image:
    im = blank()
    _shadow(im, 6, 28, 20, 2)
    fill(im, 6, 14, 20, 14, rgba(120, 82, 46))
    fill(im, 6, 14, 20, 2, rgba(156, 112, 64))
    fill(im, 6, 20, 20, 1, WD)
    fill(im, 15, 16, 1, 10, WD)
    return im


def fridge() -> Image.Image:
    im = blank()
    fill(im, 8, 4, 16, 26, rgba(150, 164, 170))
    fill(im, 8, 4, 16, 2, rgba(190, 200, 206))
    fill(im, 8, 16, 16, 1, rgba(90, 100, 108))
    fill(im, 20, 10, 2, 3, rgba(60, 70, 78))
    fill(im, 20, 20, 2, 3, rgba(60, 70, 78))
    return im


def bowl() -> Image.Image:
    im = blank()
    _shadow(im, 6, 28, 20, 2)
    fill(im, 5, 20, 22, 4, rgba(120, 48, 42))
    fill(im, 5, 20, 22, 1, RED_L)
    disc(im, 16, 20, 6, CREAM)
    disc(im, 16, 20, 3, rgba(220, 200, 140))
    # chopsticks
    fill(im, 22, 16, 1, 8, WM)
    return im


def crystal() -> Image.Image:
    im = blank()
    fill(im, 8, 22, 16, 6, SM)
    fill(im, 10, 22, 12, 1, SL)
    # shard, shorter than Kaela
    fill(im, 14, 8, 4, 14, CYAN)
    fill(im, 12, 12, 8, 8, rgba(190, 245, 248))
    pix(im, 15, 10, WHITE)
    pix(im, 18, 14, CYAN_D)
    return im


def rock() -> Image.Image:
    im = blank()
    disc(im, 16, 22, 8, rgba(36, 48, 58))
    disc(im, 14, 20, 5, rgba(58, 74, 86))
    pix(im, 12, 18, CL)
    return im


def logs() -> Image.Image:
    im = blank()
    fill(im, 4, 18, 24, 6, rgba(96, 64, 36))
    fill(im, 4, 24, 24, 5, rgba(72, 48, 28))
    for x in (8, 14, 20):
        disc(im, x, 20, 2, rgba(140, 100, 64))
    return im


def nightstand() -> Image.Image:
    im = blank()
    _shadow(im, 8, 28, 16, 2)
    fill(im, 8, 18, 16, 4, WL)
    fill(im, 8, 22, 16, 6, WM)
    # candle
    fill(im, 14, 12, 4, 6, CREAM)
    pix(im, 15, 10, FLAME)
    return im


def stool() -> Image.Image:
    im = blank()
    fill(im, 10, 20, 12, 3, WM)
    fill(im, 12, 23, 2, 6, WD)
    fill(im, 18, 23, 2, 6, WD)
    return im


def rug() -> Image.Image:
    # Full-bleed on the sides so neighbouring rug tiles read as one carpet.
    im = blank()
    fill(im, 0, 8, T, 18, PD)
    fill(im, 0, 10, T, 14, PM)
    fill(im, 14, 15, 4, 4, PL)
    return im


def lectern() -> Image.Image:
    im = blank()
    fill(im, 10, 22, 12, 7, rgba(70, 52, 40))
    fill(im, 6, 14, 20, 8, rgba(90, 64, 44))
    fill(im, 8, 15, 16, 5, PAPER)
    fill(im, 10, 17, 8, 1, rgba(80, 60, 50))
    return im


def glyph() -> Image.Image:
    im = blank()
    disc(im, 16, 20, 8, SM)
    disc(im, 16, 20, 5, rgba(40, 80, 96))
    disc(im, 16, 18, 3, CYAN)
    pix(im, 16, 18, WHITE)
    return im


def barrel() -> Image.Image:
    im = blank()
    fill(im, 10, 12, 12, 16, rgba(110, 72, 40))
    fill(im, 10, 16, 12, 2, WM)
    fill(im, 10, 22, 12, 2, WM)
    return im


def fern() -> Image.Image:
    im = blank()
    disc(im, 16, 22, 6, MOSS)
    disc(im, 12, 20, 3, MOSS_L)
    disc(im, 20, 18, 3, rgba(30, 80, 54))
    return im


# ids
WOOD, WOOD2 = 0, 1
NOODLE, NOODLE2 = 2, 3
CABIN, CABIN2 = 4, 5
STONE, STONE2 = 6, 7
CAVE, CAVE2 = 8, 9
POOL, MOSS_F = 10, 11
MAT, MAT_CAVE = 12, 13
MAT_ARCHIVE, MAT_CABIN = 14, 15
W_TEA, W_TEA_WIN = 16, 17
W_NOODLE, W_NEON = 18, 19
W_LOG, W_FIRE = 20, 21
W_BOOKS, W_CAVE = 22, 23
W_MAP, W_DRIP = 24, 25
J_TEA_L, J_TEA_R = 26, 27
J_NOODLE_L, J_NOODLE_R = 28, 29
J_LOG_L, J_LOG_R = 30, 31
J_CAVE_L, J_CAVE_R = 32, 33
J_BOOK_L, J_BOOK_R = 34, 35
ARCHIVE_RUG = 36
W_LOG_TOP, W_LOG_BASE = 37, 38
# Side + corner companions (E/W / posts). Face walls stay 16–25.
W_TEA_S, W_NOODLE_S, W_LOG_S, W_BOOKS_S, W_CAVE_S = 70, 71, 72, 73, 74
W_TEA_C, W_NOODLE_C, W_LOG_C, W_BOOKS_C, W_CAVE_C = 75, 76, 77, 78, 79
COUNTER, URN, POTS, TIN = 40, 41, 42, 43
TABLE, CUSHION = 44, 45
BED_H, BED_F = 46, 47
PLANT, SCREEN = 48, 49
CHEST, DESK, JOURNAL, NOTE = 50, 51, 52, 53
LAMP, CRATE, FRIDGE, BOWL = 54, 55, 56, 57
CRYSTAL, ROCK, LOGS, NIGHT = 58, 59, 60, 61
STOOL, RUG = 62, 63
BED_C_H, BED_C_F = 64, 65
LECTERN, GLYPH = 66, 67
BARREL, FERN = 68, 69
# Cabin continuous strip + tall side bands (assemble_cabin_gen).
W_LOG_S_MID, W_LOG_S_BASE = 116, 117
W_LOG_S_E, W_LOG_S_MID_E, W_LOG_S_BASE_E, W_LOG_C_E = 118, 119, 120, 121
STRIP_TOP0, STRIP_MID0, STRIP_BASE0 = 80, 92, 104
STRIP_COLS = 12
# Tea house continuous strip + tall cutaway (assemble_tea_gen) — 16 cols.
W_TEA_S_MID, W_TEA_S_BASE = 176, 177
W_TEA_S_E, W_TEA_S_MID_E, W_TEA_S_BASE_E, W_TEA_C_E = 178, 179, 180, 181
TEA_STRIP_TOP0, TEA_STRIP_MID0, TEA_STRIP_BASE0 = 128, 144, 160
TEA_STRIP_COLS = 16
# Noodle shop continuous strip + tall cutaway (assemble_noodle_gen) — 12 cols.
W_NOODLE_S_MID, W_NOODLE_S_BASE = 218, 219
W_NOODLE_S_E, W_NOODLE_S_MID_E, W_NOODLE_S_BASE_E, W_NOODLE_C_E = 220, 221, 222, 223
NOODLE_STRIP_TOP0, NOODLE_STRIP_MID0, NOODLE_STRIP_BASE0 = 182, 194, 206
NOODLE_STRIP_COLS = 12
# Pond grotto continuous strip + tall cutaway (assemble_grotto_gen) — 12 cols.
W_CAVE_S_MID, W_CAVE_S_BASE = 260, 261
W_CAVE_S_E, W_CAVE_S_MID_E, W_CAVE_S_BASE_E, W_CAVE_C_E = 262, 263, 264, 265
GROTTO_STRIP_TOP0, GROTTO_STRIP_MID0, GROTTO_STRIP_BASE0 = 224, 236, 248
GROTTO_STRIP_COLS = 12
# Archive library continuous strip + tall cutaway (assemble_archive_gen) — 12 cols.
W_BOOKS_S_MID, W_BOOKS_S_BASE = 302, 303
W_BOOKS_S_E, W_BOOKS_S_MID_E, W_BOOKS_S_BASE_E, W_BOOKS_C_E = 304, 305, 306, 307
ARCHIVE_STRIP_TOP0, ARCHIVE_STRIP_MID0, ARCHIVE_STRIP_BASE0 = 266, 278, 290
ARCHIVE_STRIP_COLS = 12

WALLS = (
    (set(range(16, 40)) - {ARCHIVE_RUG})  # Walkable floor between jamb and wall IDs.
    | set(range(70, 80))
    | set(range(80, 122))
    | set(range(128, 182))
    | set(range(182, 224))
    | set(range(224, 266))
    | set(range(266, 308))
)
SOLID_FLOOR = WALLS | {POOL}
SOLID_PROPS = {
    COUNTER, URN, POTS, TIN, TABLE, CUSHION, BED_H, BED_F, PLANT, SCREEN,
    CHEST, DESK, JOURNAL, NOTE, LAMP, CRATE, FRIDGE, BOWL, CRYSTAL, ROCK,
    LOGS, NIGHT, STOOL, BED_C_H, BED_C_F, LECTERN, GLYPH, BARREL,
}


def load_gen_overrides() -> dict[int, Image.Image]:
    """Cursor-gen tiles from assemble_*_gen.py under gen_src/<room>/tiles/.

    Room folders load in a fixed order; later rooms win on shared tile ids.
    Cabin wins plant (48). Tea loads after cabin and emits rug (63) so the hub
    gets the tea rug without tea rewriting plants or beds.
    """
    out: dict[int, Image.Image] = {}
    if not GEN_SRC.is_dir():
        return out
    room_order = {"archive": 0, "grotto": 1, "noodle": 2, "cabin": 3, "tea": 4}

    def _key(path: Path) -> tuple[int, str]:
        room = path.parent.parent.name
        return (room_order.get(room, 99), path.name)

    for path in sorted(GEN_SRC.glob("*/tiles/*.png"), key=_key):
        if path.name.startswith("_"):
            continue
        try:
            tid = int(path.stem)
        except ValueError:
            continue
        im = Image.open(path).convert("RGBA")
        if im.size != (T, T):
            im = im.resize((T, T), Image.Resampling.NEAREST)
        out[tid] = im
    return out


def _sample_face_colors(face: Image.Image, n: int = 4) -> list[tuple[int, int, int, int]]:
    """A few opaque colours from a Cursor-gen face wall (palette match)."""
    px = face.load()
    seen: list[tuple[int, int, int, int]] = []
    for y in range(0, T, 4):
        for x in range(0, T, 4):
            c = px[x, y]
            if c[3] < 200:
                continue
            if any(sum(abs(c[i] - s[i]) for i in range(3)) < 40 for s in seen):
                continue
            seen.append(c)
            if len(seen) >= n:
                return seen
    while len(seen) < n:
        seen.append(seen[-1] if seen else INK)
    return seen


def _side_from_face(face: Image.Image, kind: str) -> Image.Image:
    """E/W wall derived from a gen face so cabin/grotto sides share its palette."""
    cols = _sample_face_colors(face)
    im = blank(255)
    fill(im, 0, 0, T, T, cols[-1])
    if kind == "log":
        for cx in (6, 16, 26):
            for cy in (6, 16, 26):
                for r, c in zip((5, 3, 1), cols):
                    disc(im, cx, cy, r, c)
                pix(im, cx, cy, cols[-1])
    else:
        for cy, r in ((6, 7), (16, 8), (26, 7)):
            disc(im, 16, cy, r, cols[0])
            disc(im, 10, cy - 2, max(2, r - 2), cols[1])
    fill(im, 0, 0, 3, T, rgba(0, 0, 0, 100))
    fill(im, T - 3, 0, 3, T, rgba(0, 0, 0, 100))
    return im


def _corner_from_face(face: Image.Image) -> Image.Image:
    cols = _sample_face_colors(face, 3)
    return wall_corner_post(cols[-1], cols[0])


def build_sheet() -> Image.Image:
    tiles: dict[int, Image.Image] = {
        WOOD: wood_floor(0), WOOD2: wood_floor(1),
        NOODLE: noodle_floor(0), NOODLE2: noodle_floor(1),
        CABIN: cabin_floor(0), CABIN2: cabin_floor(1),
        STONE: stone_floor(0), STONE2: stone_floor(1),
        CAVE: cave_floor(0), CAVE2: cave_floor(1),
        POOL: pool(), MOSS_F: moss_floor(),
        MAT: mat(False), MAT_CAVE: mat(True),
        MAT_ARCHIVE: mat(False), MAT_CABIN: mat(False),
        W_TEA: tea_wall(), W_TEA_WIN: tea_window(),
        W_NOODLE: noodle_wall(), W_NEON: neon_wall(),
        W_LOG: log_wall(), W_FIRE: fire_wall(),
        W_BOOKS: books_wall(), W_CAVE: cave_wall(),
        W_MAP: map_wall(), W_DRIP: drip_wall(),
        W_TEA_S: tea_wall_side(), W_NOODLE_S: noodle_wall_side(),
        W_LOG_S: log_wall_side(), W_BOOKS_S: books_wall_side(), W_CAVE_S: cave_wall_side(),
        W_TEA_C: tea_wall_corner(), W_NOODLE_C: noodle_wall_corner(),
        W_LOG_C: log_wall_corner(), W_BOOKS_C: books_wall_corner(), W_CAVE_C: cave_wall_corner(),
        J_TEA_L: jamb(tea_wall, "l", WH), J_TEA_R: jamb(tea_wall, "r", WH),
        J_NOODLE_L: jamb(noodle_wall, "l", WH), J_NOODLE_R: jamb(noodle_wall, "r", WH),
        J_LOG_L: jamb(log_wall, "l", rgba(140, 100, 60)), J_LOG_R: jamb(log_wall, "r", rgba(140, 100, 60)),
        J_CAVE_L: jamb(cave_wall, "l", CL), J_CAVE_R: jamb(cave_wall, "r", CL),
        J_BOOK_L: jamb(books_wall, "l", SL), J_BOOK_R: jamb(books_wall, "r", SL),
        ARCHIVE_RUG: rug(),
        COUNTER: counter(), URN: counter("urn"), POTS: counter("pots"), TIN: counter("tin"),
        TABLE: table(), CUSHION: cushion(),
        BED_H: bed(True), BED_F: bed(False),
        PLANT: plant(), SCREEN: screen(),
        CHEST: chest(), DESK: desk(True), JOURNAL: desk(False), NOTE: note(),
        LAMP: lamp(), CRATE: crate(), FRIDGE: fridge(), BOWL: bowl(),
        CRYSTAL: crystal(), ROCK: rock(), LOGS: logs(), NIGHT: nightstand(),
        STOOL: stool(), RUG: rug(),
        BED_C_H: bed(True, cabin=True), BED_C_F: bed(False, cabin=True),
        LECTERN: lectern(), GLYPH: glyph(),
        BARREL: barrel(), FERN: fern(),
    }
    overrides = load_gen_overrides()
    if overrides:
        tiles.update(overrides)
        # Cursor-gen face walls need matching E/W + corners; derive if missing.
        if W_LOG in overrides and W_LOG_S not in overrides:
            tiles[W_LOG_S] = _side_from_face(overrides[W_LOG], "log")
            tiles[W_LOG_C] = _corner_from_face(overrides[W_LOG])
        if W_CAVE in overrides and W_CAVE_S not in overrides:
            tiles[W_CAVE_S] = _side_from_face(overrides[W_CAVE], "cave")
            tiles[W_CAVE_C] = _corner_from_face(overrides[W_CAVE])
        if W_BOOKS in overrides and W_BOOKS_S not in overrides:
            tiles[W_BOOKS_S] = _side_from_face(overrides[W_BOOKS], "cave")
            tiles[W_BOOKS_C] = _corner_from_face(overrides[W_BOOKS])
        print(f"gen overrides: {sorted(overrides)} ({len(overrides)} tiles)")
    rows = max(tiles) // COLS + 1
    sheet = Image.new("RGBA", (COLS * T, rows * T), (0, 0, 0, 0))
    for i, tile in tiles.items():
        sheet.alpha_composite(tile, ((i % COLS) * T, (i // COLS) * T))
    return sheet


SHEET: Image.Image | None = None


def blit_tile(dst: Image.Image, tid: int, x: int, y: int) -> None:
    assert SHEET is not None
    src = SHEET.crop(((tid % COLS) * T, (tid // COLS) * T, (tid % COLS) * T + T, (tid // COLS) * T + T))
    dst.alpha_composite(src, (x * T, y * T))


def shell(
    face: int,
    side: int,
    corner: int,
    floor: int,
    mat_id: int,
    jamb_l: int,
    jamb_r: int,
) -> tuple[list[list[int]], list[list[int]]]:
    """Room perimeter with directional walls (face N/S, side E/W, corner posts).

    Old shells stamped one wall tile on every edge; sides looked like rotated
    face art and corners had no post. Door gap unchanged.
    """
    F = [[floor for _ in range(W)] for _ in range(H)]
    for x in range(W):
        F[0][x] = face
        F[H - 2][x] = face
        F[H - 1][x] = face
    for y in range(H):
        F[y][0] = side
        F[y][W - 1] = side
    for y, x in (
        (0, 0), (0, W - 1),
        (H - 2, 0), (H - 2, W - 1),
        (H - 1, 0), (H - 1, W - 1),
    ):
        F[y][x] = corner
    # Door gap is two tiles (Kaela is one). Mat is the leave trigger.
    # One-tile-tall frame: Kaela (32px) fills the doorway. The mat row is the
    # leave trigger; the tile north of it is still inside. Centred on W.
    dx = door_x()
    F[H - 2][dx] = floor
    F[H - 2][dx + 1] = floor
    F[H - 1][dx] = mat_id
    F[H - 1][dx + 1] = mat_id
    F[H - 1][dx - 1] = jamb_l
    F[H - 1][dx + 2] = jamb_r
    P = [[0 for _ in range(W)] for _ in range(H)]
    return F, P


def vary(F: list[list[int]], base: int, alt: int) -> None:
    for y in range(H):
        for x in range(W):
            if F[y][x] == base and (x * 3 + y * 5) % 4 == 0:
                F[y][x] = alt


def solid_map(F: list[list[int]], P: list[list[int]]) -> list[list[bool]]:
    return [
        [F[y][x] in SOLID_FLOOR or P[y][x] in SOLID_PROPS for x in range(W)]
        for y in range(H)
    ]


def merge_rects(mask: list[list[bool]]) -> list[list[int]]:
    seen = [[False] * W for _ in range(H)]
    out: list[list[int]] = []
    for y in range(H):
        for x in range(W):
            if not mask[y][x] or seen[y][x]:
                continue
            w = 1
            while x + w < W and mask[y][x + w] and not seen[y][x + w]:
                w += 1
            h = 1
            while y + h < H and all(mask[y + h][x + dx] and not seen[y + h][x + dx] for dx in range(w)):
                h += 1
            for dy in range(h):
                for dx in range(w):
                    seen[y + dy][x + dx] = True
            out.append([x, y, w, h])
    return out


def reachable(mask: list[list[bool]], spawn: tuple[int, int]) -> set[tuple[int, int]]:
    if mask[spawn[1]][spawn[0]]:
        return set()
    seen = {spawn}
    q = [spawn]
    while q:
        x, y = q.pop(0)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if n in seen:
                continue
            if not (0 <= n[0] < W and 0 <= n[1] < H) or mask[n[1]][n[0]]:
                continue
            seen.add(n)
            q.append(n)
    return seen


def approaches(mask: list[list[bool]], rect: list[int]) -> set[tuple[int, int]]:
    x, y, w, h = rect
    cells = {(x + dx, y + dy) for dy in range(h) for dx in range(w)}
    out: set[tuple[int, int]] = set()
    for cx, cy in cells:
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (cx + dx, cy + dy)
            if (dx or dy) and n in cells:
                continue
            if 0 <= n[0] < W and 0 <= n[1] < H and not mask[n[1]][n[0]]:
                out.add(n)
    return out


def check(room: dict) -> None:
    F, P = room["floor"], room["props"]
    mask = solid_map(F, P)
    for n in room["npcs"]:
        tx, ty = n["tile"]
        if mask[ty][tx]:
            raise SystemExit(f"{room['id']}: NPC {n['name']} stands inside a solid tile {tx},{ty}")
        mask[ty][tx] = True
    spawn = tuple(room["spawn"])
    door = room["door"]
    door_cells = {(door[0] + dx, door[1] + dy) for dy in range(door[3]) for dx in range(door[2])}
    floor = reachable(mask, spawn)  # type: ignore[arg-type]
    if spawn not in floor:
        raise SystemExit(f"{room['id']}: spawn {spawn} sealed")
    if not door_cells & floor:
        raise SystemExit(f"{room['id']}: door unreachable")
    x, y = spawn
    steps = 0
    while (x, y) not in door_cells:
        if (x, y) not in floor:
            raise SystemExit(f"{room['id']}: blocked on the way to the mat at {x},{y}")
        y += 1
        steps += 1
        if steps > 4:
            raise SystemExit(f"{room['id']}: mat is not just south of spawn")
    if len(floor) < 20:
        raise SystemExit(f"{room['id']}: only {len(floor)} walkable tiles")
    for s in room["interact"]:
        if not approaches(mask, s["rect"]) & floor:
            raise SystemExit(f"{room['id']}: spot {s['id']} unreachable {s['rect']}")
    room["walkable_tiles"] = len(floor)


def _darken_strip(img: Image.Image, x0: int, y0: int, w: int, h: int, shade: int = 55) -> None:
    """Multiply RGB toward black on a strip (floor contact shadow)."""
    px = img.load()
    for y in range(max(0, y0), min(img.height, y0 + h)):
        for x in range(max(0, x0), min(img.width, x0 + w)):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            px[x, y] = (max(0, r - shade), max(0, g - shade), max(0, b - shade), a)


def polish_edges(img: Image.Image, F: list[list[int]]) -> None:
    """Floor contact shadow beside walls + 1px outer rim against the void.

    Uses the floor grid size (not globals) so hub rooms bake at their own
    dimensions after room_size() has exited.
    """
    h = len(F)
    w = len(F[0]) if F else 0
    for y in range(h):
        for x in range(w):
            if F[y][x] in WALLS:
                continue
            px, py = x * T, y * T
            if x > 0 and F[y][x - 1] in WALLS:
                _darken_strip(img, px, py, 4, T, 48)
            if x < w - 1 and F[y][x + 1] in WALLS:
                _darken_strip(img, px + T - 4, py, 4, T, 48)
            if y > 0 and F[y - 1][x] in WALLS:
                _darken_strip(img, px, py, T, 5, 60)
            if y < h - 1 and F[y + 1][x] in WALLS:
                _darken_strip(img, px, py + T - 3, T, 3, 40)
    # Outer rim so the room does not hard-cut into letterbox black.
    draw = ImageDraw.Draw(img)
    draw.rectangle([0, 0, w * T - 1, h * T - 1], outline=INK)
    draw.rectangle([1, 1, w * T - 2, h * T - 2], outline=rgba(0, 0, 0, 120))


def render(F: list[list[int]], P: list[list[int]]) -> Image.Image:
    """Bake a preview PNG from floor/props. Size comes from the grids so a
    16×10 hub still renders after room_size() restores the 12×8 defaults.
    """
    h = len(F)
    w = len(F[0]) if F else 0
    if len(P) != h or any(len(row) != w for row in F) or any(len(row) != w for row in P):
        raise SystemExit(f"render: floor/props size mismatch ({w}x{h})")
    img = Image.new("RGBA", (w * T, h * T), (0, 0, 0, 255))
    for y in range(h):
        for x in range(w):
            blit_tile(img, F[y][x], x, y)
            if P[y][x]:
                blit_tile(img, P[y][x], x, y)
    polish_edges(img, F)
    return img


def room(rid: str, title: str, F, P, spots, npcs, lights) -> dict:
    mask = solid_map(F, P)
    dx = door_x()
    data = {
        "id": rid,
        "title": title,
        "image": f"{rid}.png",
        "tileset": "tileset.png",
        "sheetCols": COLS,
        "size": [W, H],
        "tile": T,
        "floor": F,
        "props": P,
        "collision": merge_rects(mask),
        "door": [dx, H - 1, 2, 1],
        "spawn": [dx, H - 3],
        "npcs": npcs,
        "interact": spots,
        "lights": lights,
    }
    check(data)
    return data


def tea() -> dict:
    """Lantern Gate hub: tall wood/paper room-box N face + void cutaway sides.

    16×10 keeps the hub zones (shop / lounge / rest). Face tiles come from a
    sliced AI strip (aligned wood + cream panels); sides are thin-rim void.
    """
    with room_size(16, 10):
        F, P = shell(W_TEA, W_TEA_S, W_TEA_C, WOOD, MAT, J_TEA_L, J_TEA_R)
        # Continuous strip across the north face (rows 0–2).
        for x in range(TEA_STRIP_COLS):
            F[0][x] = TEA_STRIP_TOP0 + x
            F[1][x] = TEA_STRIP_MID0 + x
            F[2][x] = TEA_STRIP_BASE0 + x
        # Cutaway sides / corners meet the tall face (west rim; east = flipped).
        for y, west, east in (
            (0, W_TEA_C, W_TEA_C_E),
            (1, W_TEA_S_MID, W_TEA_S_MID_E),
            (2, W_TEA_S_BASE, W_TEA_S_BASE_E),
        ):
            F[y][0] = west
            F[y][W - 1] = east
        for y in range(3, H):
            if F[y][0] == W_TEA_S:
                F[y][0] = W_TEA_S_MID
            if F[y][W - 1] == W_TEA_S:
                F[y][W - 1] = W_TEA_S_MID_E
        for y, x, tid in (
            (H - 2, 0, W_TEA_C),
            (H - 1, 0, W_TEA_C),
            (H - 2, W - 1, W_TEA_C_E),
            (H - 1, W - 1, W_TEA_C_E),
        ):
            F[y][x] = tid
        # South short face uses plain AI face (not the cyber atlas).
        for x in range(1, W - 1):
            if F[H - 2][x] not in (WOOD, WOOD2):
                F[H - 2][x] = W_TEA
            if F[H - 1][x] not in (MAT, J_TEA_L, J_TEA_R):
                F[H - 1][x] = W_TEA
        meta_path = GEN_SRC / "tea" / "wall_strip_meta.json"
        win_cols = [4, 11, 12]
        meta: dict = {}
        if meta_path.is_file():
            meta = json.loads(meta_path.read_text())
            win_cols = [int(c) for c in meta.get("window_cols", win_cols)]
        # Strip mid cells already carry the glowing windows — do not stamp a
        # separate W_TEA_WIN over them (that reintroduced half-cut panes).
        vary(F, WOOD, WOOD2)
        # Props sit south of the tall wall (row 3+).
        # West: tea counter + host (talk + shop).
        P[3][1], P[3][2], P[3][3] = URN, COUNTER, COUNTER
        P[5][1] = PLANT
        # Lounge: seating, rug, Ferro by the window.
        P[3][10] = TABLE
        P[4][6] = CUSHION
        P[5][3] = TABLE
        P[6][3] = STOOL
        P[5][6], P[5][7] = RUG, RUG
        P[6][10] = PLANT
        # East alcove: screen + bed (rest).
        P[3][12] = SCREEN
        P[3][14] = BED_H
        P[4][14] = BED_F
        P[5][12] = PLANT
        P[5][14] = NIGHT
        P[6][14] = PLANT
        primary = int(meta.get("primary_window", win_cols[0] if win_cols else 6))
        # Stand beside the window, not on the only floor tile that approaches
        # window_seat on the baseboard row (cabin recipe: keep (inset,3) clear).
        ferro_x = primary + 1 if primary + 1 < W - 1 else primary - 1
        # Domestic #62: seat ≤4 wide. Cover the contiguous window run at
        # primary — do not span sparse panes across the whole N wall.
        seat_run = [primary]
        for c in range(primary + 1, primary + 4):
            if c in win_cols:
                seat_run.append(c)
            else:
                break
        for c in range(primary - 1, primary - 4, -1):
            if c in win_cols:
                seat_run.insert(0, c)
            else:
                break
        seat_x, seat_w = seat_run[0], min(4, len(seat_run))
        return room(
            "tea_house",
            "Tea house: Lantern Gate inn (hub)",
            F, P,
            [
                {"id": "rest_bed", "rect": [14, 3, 1, 2], "kind": "rest",
                 "note": "Wen: sleep here -> save + well_rested"},
                {"id": "ferro", "rect": [ferro_x, 3, 1, 1], "kind": "npc",
                 "note": "Old Ferro: riddle / rumour"},
                {"id": "wen", "rect": [2, 4, 1, 1], "kind": "npc", "note": "Wen, host"},
                {"id": "tea_menu", "rect": [1, 3, 3, 1], "kind": "shop",
                 "note": "Wen's tea counter: lantern tea / quiet cup for glimmer"},
                {"id": "window_seat", "rect": [seat_x, 2, seat_w, 1],
                 "kind": "flavour",
                 "note": "'Lantern Road runs east from here. The lamps were lit by hand, every one.'"},
                {"id": "lounge_table", "rect": [3, 5, 1, 1], "kind": "flavour",
                 "note": "'A low table between travellers. Cups cool; stories linger.'"},
                {"id": "rest_screen", "rect": [12, 3, 1, 1], "kind": "flavour",
                 "note": "'A paper screen softens the alcove. Beyond it, a bed waits.'"},
            ],
            [
                {"name": "wen", "sprite": "wen", "tile": [2, 4], "role": "host",
                 "note": "Serves tea from the brass urn; talk + ORDER at the counter"},
                {"name": "ferro", "sprite": "ferro", "tile": [ferro_x, 3], "role": "regular",
                 "note": "By the round window: one riddle or rumour per in-game day"},
            ],
            [
                {"tile": [primary, 1], "kind": "warm"},
                {"tile": [2, 3], "kind": "warm"},
                {"tile": [10, 3], "kind": "warm"},
                {"tile": [14, 3], "kind": "warm"},
                {"tile": [6, 5], "kind": "warm"},
            ],
        )


def noodle() -> dict:
    """Market Row noodle shop: tall dark-wood room-box N face + void cutaway.

    Face tiles come from a sliced AI strip (aligned wood rows); warm windows and
    a quiet cyan accent sit in the mid strip. Props sit south of the tall face.
    """
    with room_size(12, 10):
        F, P = shell(W_NOODLE, W_NOODLE_S, W_NOODLE_C, NOODLE, MAT, J_NOODLE_L, J_NOODLE_R)
        for x in range(NOODLE_STRIP_COLS):
            F[0][x] = NOODLE_STRIP_TOP0 + x
            F[1][x] = NOODLE_STRIP_MID0 + x
            F[2][x] = NOODLE_STRIP_BASE0 + x
        for y, west, east in (
            (0, W_NOODLE_C, W_NOODLE_C_E),
            (1, W_NOODLE_S_MID, W_NOODLE_S_MID_E),
            (2, W_NOODLE_S_BASE, W_NOODLE_S_BASE_E),
        ):
            F[y][0] = west
            F[y][W - 1] = east
        for y in range(3, H):
            if F[y][0] == W_NOODLE_S:
                F[y][0] = W_NOODLE_S_MID
            if F[y][W - 1] == W_NOODLE_S:
                F[y][W - 1] = W_NOODLE_S_MID_E
        for y, x, tid in (
            (H - 2, 0, W_NOODLE_C),
            (H - 1, 0, W_NOODLE_C),
            (H - 2, W - 1, W_NOODLE_C_E),
            (H - 1, W - 1, W_NOODLE_C_E),
        ):
            F[y][x] = tid
        for x in range(1, W - 1):
            if F[H - 2][x] not in (NOODLE, NOODLE2):
                F[H - 2][x] = W_NOODLE
            if F[H - 1][x] not in (MAT, J_NOODLE_L, J_NOODLE_R):
                F[H - 1][x] = W_NOODLE
        meta_path = GEN_SRC / "noodle" / "wall_strip_meta.json"
        win_cols = [3, 7, 8]
        neon_col = 9
        meta: dict = {}
        if meta_path.is_file():
            meta = json.loads(meta_path.read_text())
            win_cols = [int(c) for c in meta.get("window_cols", win_cols)]
            if meta.get("neon_col") is not None:
                neon_col = int(meta["neon_col"])
        # Strip mid cells already carry windows / cyan — do not stamp W_NEON over them.
        vary(F, NOODLE, NOODLE2)
        # Props south of the tall wall (row 3+). Keep (primary,3) clear so the
        # baseboard window flavour stays approachable (tea/cabin recipe).
        primary = int(meta.get("primary_window", win_cols[0] if win_cols else 4))
        P[3][1], P[3][2], P[3][3] = COUNTER, COUNTER, COUNTER
        P[3][4], P[3][5] = POTS, POTS
        if 7 != primary:
            P[3][7] = POTS
        tin_x = 7 if primary == 8 else 8
        if tin_x == primary:
            tin_x = 6
        P[3][tin_x] = TIN
        if 9 != primary:
            P[3][9] = FRIDGE
        else:
            P[3][10] = FRIDGE
        if 10 != primary and P[3][10] == 0:
            P[3][10] = CRATE
        P[4][1] = CRATE
        P[5][1] = CRATE
        P[5][3] = BOWL
        P[5][8] = BOWL
        P[5][10] = CRATE
        P[6][2] = STOOL
        P[6][9] = STOOL
        P[6][10] = BARREL
        return room(
            "noodle_shop",
            "Noodle shop on Market Row",
            F, P,
            [
                {"id": "dao", "rect": [4, 3, 4, 1], "kind": "shop",
                 "note": "Dao's menu for glimmer: ember_broth (faster regen), moss_noodles (faster run), night_bowl (see creatures further at night)"},
                {"id": "dao_errand", "rect": [4, 3, 4, 1], "kind": "errand",
                 "note": "Daily: bring one moonflower_bloom from the Woods -> tomorrow's bowl free"},
                {"id": "counter_tin", "rect": [tin_x, 3, 1, 1], "kind": "flavour",
                 "note": "'A tin of chopsticks. One pair is carved with a vine fox.'"},
                {"id": "tables", "rect": [3, 5, 1, 1], "kind": "flavour",
                 "note": "Steaming bowls (also the right table)"},
                {"id": "tables_right", "rect": [8, 5, 1, 1], "kind": "flavour",
                 "note": "Steaming bowls"},
                {"id": "window_glow", "rect": [primary, 2, 1, 1], "kind": "flavour",
                 "note": "'Warm broth-light pools on the baseboard. Outside, Market Row neon flickers cyan.'"},
            ],
            [
                {"name": "dao", "sprite": "dao", "tile": [6, 3], "role": "cook",
                 "note": "At the pass between the pots"},
            ],
            [
                {"tile": [4, 3], "kind": "fire"},
                {"tile": [primary, 1], "kind": "warm"},
                {"tile": [neon_col, 1], "kind": "neon"},
                {"tile": [6, 4], "kind": "warm"},
            ],
        )


def ranger() -> dict:
    """Cabin proving-ground: 3-tile-tall continuous masonry N wall vs Kaela.

    Face tiles come from a sliced AI strip (aligned mortar rows). Room grows to
    12×10 so the taller face still leaves a walkable floor.
    """
    with room_size(12, 10):
        F, P = shell(W_LOG_TOP, W_LOG_S, W_LOG_C, CABIN, MAT_CABIN, J_LOG_L, J_LOG_R)
        # Continuous strip across the north face (rows 0–2).
        for x in range(STRIP_COLS):
            F[0][x] = STRIP_TOP0 + x
            F[1][x] = STRIP_MID0 + x
            F[2][x] = STRIP_BASE0 + x
        # Cutaway sides / corners meet the tall face (west rim; east = flipped AI).
        for y, west, east in (
            (0, W_LOG_C, W_LOG_C_E),
            (1, W_LOG_S_MID, W_LOG_S_MID_E),
            (2, W_LOG_S_BASE, W_LOG_S_BASE_E),
        ):
            F[y][0] = west
            F[y][W - 1] = east
        # Remaining E/W below the tall face stay cutaway void (not dark columns).
        for y in range(3, H):
            if F[y][0] == W_LOG_S:
                F[y][0] = W_LOG_S_MID
            if F[y][W - 1] == W_LOG_S:
                F[y][W - 1] = W_LOG_S_MID_E
        for y, x, tid in (
            (H - 2, 0, W_LOG_C),
            (H - 1, 0, W_LOG_C),
            (H - 2, W - 1, W_LOG_C_E),
            (H - 1, W - 1, W_LOG_C_E),
        ):
            F[y][x] = tid
        # South short face uses band tiles (top + baseboard), not the strip.
        for x in range(1, W - 1):
            if F[H - 2][x] not in (CABIN, CABIN2):
                F[H - 2][x] = W_LOG_TOP
            if F[H - 1][x] not in (MAT_CABIN, J_LOG_L, J_LOG_R):
                F[H - 1][x] = W_LOG_BASE
        meta_path = GEN_SRC / "cabin" / "wall_strip_meta.json"
        fire_x, map_x = 2, 8
        if meta_path.is_file():
            meta = json.loads(meta_path.read_text())
            fire_x = int(meta.get("fire_col", fire_x))
            map_x = int(meta.get("map_col", map_x))
        F[2][fire_x] = W_FIRE
        F[2][map_x] = W_MAP
        vary(F, CABIN, CABIN2)
        # Props on floor south of the tall wall. Keep (fire_x,3) and (map_x,3)
        # clear so wall interacts stay approachable.
        P[4][1] = LOGS
        P[5][1] = CHEST
        P[4][8] = JOURNAL
        P[4][9] = NOTE
        P[4][10] = BED_C_H
        P[5][10] = BED_C_F
        P[6][2] = PLANT
        P[6][7] = PLANT
        P[5][5], P[5][6] = RUG, RUG
        # Interact rects sit on the base wall row so the floor below can approach.
        return room(
            "ranger_cabin",
            "Ranger cabin in the Woods: Asha's place",
            F, P,
            [
                {"id": "stash_chest", "rect": [1, 5, 1, 1], "kind": "stash",
                 "note": "Stash between trips (#32)"},
                {"id": "desk_journal", "rect": [8, 4, 1, 1], "kind": "journal",
                 "note": "Creature journal: 'N of 24 creatures befriended'"},
                {"id": "asha_note", "rect": [9, 4, 1, 1], "kind": "note",
                 "note": "'Kaela, use what you need. The chest is yours now. A.'"},
                {"id": "wall_window", "rect": [map_x, 2, 1, 1], "kind": "flavour",
                 "note": "Night presses against the glass. The woods are a dark quiet."},
                {"id": "stove", "rect": [fire_x, 2, 1, 1], "kind": "flavour",
                 "note": "'Cold ashes and a kettle. It smells of pine.'"},
            ],
            [],
            [
                {"tile": [fire_x, 2], "kind": "fire"},
                {"tile": [8, 4], "kind": "warm"},
                {"tile": [1, 5], "kind": "warm"},
            ],
        )


def archive() -> dict:
    """Archive library: tall sandstone room-box N face + void cutaway sides.

    Face tiles come from a sliced AI strip matching the exterior tan masonry;
    purple lattice windows and bookshelf alcoves sit low in the strip. Props
    sit south of the tall face. Exterior archive_library building untouched.
    """
    with room_size(12, 10):
        F, P = shell(W_BOOKS, W_BOOKS_S, W_BOOKS_C, STONE, MAT_ARCHIVE, J_BOOK_L, J_BOOK_R)
        for x in range(ARCHIVE_STRIP_COLS):
            F[0][x] = ARCHIVE_STRIP_TOP0 + x
            F[1][x] = ARCHIVE_STRIP_MID0 + x
            F[2][x] = ARCHIVE_STRIP_BASE0 + x
        for y, west, east in (
            (0, W_BOOKS_C, W_BOOKS_C_E),
            (1, W_BOOKS_S_MID, W_BOOKS_S_MID_E),
            (2, W_BOOKS_S_BASE, W_BOOKS_S_BASE_E),
        ):
            F[y][0] = west
            F[y][W - 1] = east
        for y in range(3, H):
            if F[y][0] == W_BOOKS_S:
                F[y][0] = W_BOOKS_S_MID
            if F[y][W - 1] == W_BOOKS_S:
                F[y][W - 1] = W_BOOKS_S_MID_E
        for y, x, tid in (
            (H - 2, 0, W_BOOKS_C),
            (H - 1, 0, W_BOOKS_C),
            (H - 2, W - 1, W_BOOKS_C_E),
            (H - 1, W - 1, W_BOOKS_C_E),
        ):
            F[y][x] = tid
        for x in range(1, W - 1):
            if F[H - 2][x] not in (STONE, STONE2):
                F[H - 2][x] = W_BOOKS
            if F[H - 1][x] not in (MAT_ARCHIVE, J_BOOK_L, J_BOOK_R):
                F[H - 1][x] = W_BOOKS
        meta_path = GEN_SRC / "archive" / "wall_strip_meta.json"
        win_cols = [3, 8]
        book_cols = [2, 6]
        meta: dict = {}
        if meta_path.is_file():
            meta = json.loads(meta_path.read_text())
            win_cols = [int(c) for c in meta.get("window_cols", win_cols)]
            book_cols = [int(c) for c in meta.get("book_cols", book_cols)]
        primary = int(meta.get("primary_window", win_cols[0] if win_cols else 4))
        # Strip mid/base already carry purple windows / shelves — do not stamp.
        vary(F, STONE, STONE2)
        # Quiet purple runner on the floor south of the tall wall.
        for x in range(4, 8):
            F[5][x] = ARCHIVE_RUG
        # Props south of tall face (row 3+). Keep primary window approachable —
        # never seal the tile under a window between a prop and the E/W wall.
        reserved = {primary, 0, W - 1}

        def _free(cands: list[int]) -> int:
            for x in cands:
                if x not in reserved and 1 <= x <= W - 2:
                    reserved.add(x)
                    return x
            raise SystemExit(f"archive_library: no free prop column among {cands}")

        lectern_x = _free([9, 8, 10, 7])
        glyph_x = _free([2, 1, 3])
        desk_x = _free([5, 4, 6])
        lamp_x = _free([desk_x + 1, desk_x - 1, 7, 6])
        P[3][lectern_x] = LECTERN
        P[3][glyph_x] = GLYPH
        P[3][desk_x] = DESK
        P[3][lamp_x] = LAMP
        # Archivist stands south of props, not under a window column.
        npc_x = _free([10, 9, 8, 7, 3])
        return room(
            "archive_library",
            "Archive library (Archive Square, opened by the Archivist's seal)",
            F, P,
            [
                {"id": "book_choosing", "rect": [1, 0, 10, 3], "kind": "lore",
                 "note": "Shelves: The Choosing. 'The Aetherians did not lose a war. They declined one.'"},
                {"id": "book_lattice_keys", "rect": [lectern_x, 3, 1, 1], "kind": "lore",
                 "note": "Lectern tome: Lattice Keys. 'A keystone fits only a gate that remembers it.' (Ruins gate hint)"},
                {"id": "book_field_notes", "rect": [glyph_x, 3, 1, 1], "kind": "clue",
                 "note": "Glyph pedestal: Field Notes, author unknown -> clue for the optional City fragment in the West Yard"},
                {"id": "merge_draft", "rect": [desk_x, 3, 1, 1], "kind": "clue",
                 "note": "First Memory Draft on the reading desk — voluntary merge choosings. TAKE triggers archive_ash."},
                {"id": "reading_lamp", "rect": [lamp_x, 3, 1, 1], "kind": "flavour",
                 "note": "'A lamp still lit. Someone was here not long ago.'"},
                {"id": "window_glow", "rect": [primary, 2, 1, 1], "kind": "flavour",
                 "note": "'Purple lattice-light pools on the baseboard. Outside, Archive Square hums under the dome.'"},
                {"id": "archivist", "rect": [npc_x, 5, 1, 1], "kind": "npc",
                 "note": "The Archivist"},
            ],
            [
                {"name": "archivist", "sprite": "archivist", "tile": [npc_x, 5], "role": "keeper",
                 "note": "'Few walk in here who aren't already dust. Read gently.'"},
            ],
            [
                {"tile": [lamp_x, 3], "kind": "warm"},
                {"tile": [glyph_x, 3], "kind": "cyan"},
                {"tile": [primary, 1], "kind": "neon"},
            ],
        )


def grotto() -> dict:
    """Pond grotto: tall mossy-rock room-box N face + void cutaway sides.

    Face tiles come from a sliced AI strip (aligned stone rows); cyan drip
    alcoves sit low in the strip. Props sit south of the tall face.
    """
    with room_size(12, 10):
        F, P = shell(W_CAVE, W_CAVE_S, W_CAVE_C, CAVE, MAT_CAVE, J_CAVE_L, J_CAVE_R)
        for x in range(GROTTO_STRIP_COLS):
            F[0][x] = GROTTO_STRIP_TOP0 + x
            F[1][x] = GROTTO_STRIP_MID0 + x
            F[2][x] = GROTTO_STRIP_BASE0 + x
        for y, west, east in (
            (0, W_CAVE_C, W_CAVE_C_E),
            (1, W_CAVE_S_MID, W_CAVE_S_MID_E),
            (2, W_CAVE_S_BASE, W_CAVE_S_BASE_E),
        ):
            F[y][0] = west
            F[y][W - 1] = east
        for y in range(3, H):
            if F[y][0] == W_CAVE_S:
                F[y][0] = W_CAVE_S_MID
            if F[y][W - 1] == W_CAVE_S:
                F[y][W - 1] = W_CAVE_S_MID_E
        for y, x, tid in (
            (H - 2, 0, W_CAVE_C),
            (H - 1, 0, W_CAVE_C),
            (H - 2, W - 1, W_CAVE_C_E),
            (H - 1, W - 1, W_CAVE_C_E),
        ):
            F[y][x] = tid
        for x in range(1, W - 1):
            if F[H - 2][x] not in (CAVE, CAVE2):
                F[H - 2][x] = W_CAVE
            if F[H - 1][x] not in (MAT_CAVE, J_CAVE_L, J_CAVE_R):
                F[H - 1][x] = W_CAVE
        meta_path = GEN_SRC / "grotto" / "wall_strip_meta.json"
        drip_cols = [3, 8]
        meta: dict = {}
        if meta_path.is_file():
            meta = json.loads(meta_path.read_text())
            drip_cols = [int(c) for c in meta.get("drip_cols", drip_cols)]
        primary = int(meta.get("primary_drip", drip_cols[0] if drip_cols else 4))
        # Strip mid/base already carry drip alcoves — do not stamp W_DRIP over them.
        vary(F, CAVE, CAVE2)
        # Pool + moss on the floor south of the tall wall.
        for x in range(5, 9):
            F[5][x] = POOL
        F[4][3] = MOSS_F
        F[4][4] = MOSS_F
        # Props south of tall face (row 3+). Keep primary drip approachable.
        # Memory shard is NOT a baked CRYSTAL prop — RoomMemoryFragment draws
        # sprites/fragment.png and hides it once woodsPondFragment is collected.
        # Baking tile 58 here left a permanent shard after TAKE (EOE-137).
        crystal_x = 6 if primary != 6 else 5
        if 2 != primary:
            P[3][2] = ROCK
        else:
            P[3][1] = ROCK
        if 9 != primary:
            P[3][9] = ROCK
        else:
            P[3][10] = ROCK
        P[4][1] = FERN
        P[4][10] = FERN
        P[6][1] = ROCK
        P[6][10] = ROCK
        return room(
            "pond_grotto",
            "Pond grotto: a lit cave by the water",
            F, P,
            [
                {"id": "pond_fragment", "rect": [crystal_x, 3, 1, 1], "kind": "clue",
                 "note": "A memory fragment rests in the crystal alcove."},
                {"id": "drip_wall", "rect": [primary, 2, 1, 1], "kind": "flavour",
                 "note": "Water ticks from the stone. The Light still hums in the moss."},
                {"id": "pool_edge", "rect": [5, 5, 4, 1], "kind": "flavour",
                 "note": "A shallow pool mirrors the mouth you came through."},
            ],
            [],
            [
                {"tile": [crystal_x, 3], "kind": "cyan"},
                {"tile": [primary, 1], "kind": "cyan"},
                {"tile": [3, 4], "kind": "cyan"},
                {"tile": [9, 3], "kind": "warm"},
            ],
        )


def dump(obj, indent: int = 0) -> str:
    sp = " " * indent
    if isinstance(obj, dict):
        parts = []
        for k, v in obj.items():
            if k in ("floor", "props"):
                rows = ",\n".join(
                    " " * (indent + 2) + "[" + ", ".join(str(n) for n in row) + "]" for row in v
                )
                parts.append(f'{sp}"{k}": [\n{rows}\n{sp}]')
            else:
                parts.append(f'{sp}"{k}": {dump(v, indent + 1).strip()}')
        return "{\n" + ",\n".join(parts) + "\n" + sp + "}"
    if isinstance(obj, list):
        if obj and all(isinstance(x, int) for x in obj):
            return "[" + ", ".join(str(x) for x in obj) + "]"
        if not obj:
            return "[]"
        inner = ",\n".join(dump(x, indent + 1) for x in obj)
        return "[\n" + inner + "\n" + sp + "]"
    if isinstance(obj, str):
        return json.dumps(obj, ensure_ascii=False)
    if isinstance(obj, bool):
        return "true" if obj else "false"
    return str(obj)


def main() -> None:
    global SHEET
    SHEET = build_sheet()
    OUT.mkdir(parents=True, exist_ok=True)
    SHEET.save(OUT / "tileset.png")
    rooms = [tea(), noodle(), ranger(), archive(), grotto()]
    for data in rooms:
        img = render(data["floor"], data["props"])
        img.convert("RGB").save(OUT / data["image"])
        text = dump(data) + "\n"
        (OUT / f"{data['id']}.json").write_text(text)
        # round-trip
        json.loads(text)
        print(f"{data['id']}: walkable {data['walkable_tiles']}, collision {len(data['collision'])}")
    print(f"tileset {SHEET.size}")


if __name__ == "__main__":
    main()
