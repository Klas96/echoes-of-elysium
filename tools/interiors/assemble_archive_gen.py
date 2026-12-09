#!/usr/bin/env python3
"""Pixelize AI-gen archive library sources into hard 32×32 tile overrides.

Locked default art recipe (2026-12-09):
  1) AI gen large intentional pixel art (or clean line art)
  2) nearest-neighbour downsample to true 32×32
  3) hard post-pass: binary alpha · 1px ink · no soft fringes ·
     full inset (≥2px) · strong value contrast vs floor
  4) one object per prop cell — never Pillow-invent pixels
  5) void only outside the room box

Walls: continuous tan sandstone face strip (`archive_wall_strip.jpg`) matching
the exterior archive masonry → NEAREST to a 12×3 grid → slice (aligned rows);
purple-glow lattice windows + bookshelf alcoves sit low in the strip.
Side cutaway from `archive_side_strip.jpg` keeps AI black void + thin stone rim.
Opaque doormat/rug. No soft `_raw_*`. Does not touch outdoor archive_library prop.

Run:
  python3 tools/interiors/assemble_archive_gen.py
  python3 tools/interiors/build_rooms.py
"""
from __future__ import annotations

import json
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
GEN = Path(__file__).resolve().parent / "gen_src" / "archive"
TILES = GEN / "tiles"
OUT_SHEET = ROOT / "assets" / "images" / "interiors" / "tileset.png"
SYS_TOOLS = ROOT / "tools"
sys.path.insert(0, str(SYS_TOOLS))
from pixelize_gen import pixelize  # noqa: E402

T = 32
COLS = 16
MAX_COLOURS = 28

STONE, STONE2 = 6, 7
MAT_ARCHIVE = 14
W_BOOKS = 22
J_BOOK_L, J_BOOK_R = 34, 35
ARCHIVE_RUG = 36
DESK, LAMP = 51, 54
LECTERN, GLYPH = 66, 67
W_BOOKS_S, W_BOOKS_C = 73, 78
# Tall cutaway companions + continuous N-wall strip (12 cols).
W_BOOKS_S_MID, W_BOOKS_S_BASE = 302, 303
W_BOOKS_S_E, W_BOOKS_S_MID_E, W_BOOKS_S_BASE_E, W_BOOKS_C_E = 304, 305, 306, 307
ARCHIVE_STRIP_TOP0, ARCHIVE_STRIP_MID0, ARCHIVE_STRIP_BASE0 = 266, 278, 290
ARCHIVE_STRIP_COLS = 12

INK = (18, 12, 14, 255)


def binary_alpha(im: Image.Image, threshold: int = 128) -> Image.Image:
    im = im.convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            px[x, y] = (r, g, b, 255 if a >= threshold else 0)
    return im


def hard_pixel(im: Image.Image, size: int = T, colours: int = 16) -> Image.Image:
    im = binary_alpha(im.convert("RGBA"))
    out = im.resize((size, size), Image.Resampling.NEAREST)
    out = binary_alpha(out)
    rgb = out.convert("RGB").quantize(colors=colours, method=Image.Quantize.MEDIANCUT)
    rgb = rgb.convert("RGBA")
    src_a = out.split()[-1]
    r, g, b, _ = rgb.split()
    return binary_alpha(Image.merge("RGBA", (r, g, b, src_a)))


def opaque_tile(im: Image.Image, size: int = T) -> Image.Image:
    out = hard_pixel(im, size=size, colours=16)
    px = out.load()
    for y in range(size):
        for x in range(size):
            r, g, b, _a = px[x, y]
            px[x, y] = (r, g, b, 255)
    return out


def find_content_box(im: Image.Image, dark: int = 28) -> tuple[int, int, int, int]:
    px = im.load()
    w, h = im.size
    min_x, min_y, max_x, max_y = w, h, 0, 0
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            if r > dark or g > dark or b > dark:
                min_x = min(min_x, x)
                min_y = min(min_y, y)
                max_x = max(max_x, x)
                max_y = max(max_y, y)
    if max_x <= min_x:
        return (0, 0, w, h)
    return (min_x, min_y, max_x + 1, max_y + 1)


def trim_floor_below_baseboard(im: Image.Image) -> Image.Image:
    """Drop floor rows under the wall so the baseboard sits on the tile bottom."""
    px = im.load()
    w, h = im.size
    last_wall = 0
    for y in range(h):
        wallish = 0
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            # Tan sandstone, dark wood crown, purple window glow, book spines.
            if (
                (90 < r < 220 and 70 < g < 190 and 40 < b < 160 and r >= g >= b - 20)
                or (40 < r < 120 and 20 < g < 80 and b < 70)
                or (r > 90 and b > 120 and g < 120 and b >= g)
                or (r > 140 and g > 80 and b < 100)
            ):
                wallish += 1
        if wallish > w // 25:
            last_wall = y
    if last_wall < h // 3:
        return im
    baseboard_pad = max(4, h // 16)
    cut = min(h, last_wall + baseboard_pad)
    return im.crop((0, 0, w, cut))


def scale_strip(src: Path, cols: int, rows: int) -> Image.Image:
    raw = Image.open(src).convert("RGBA")
    box = find_content_box(raw, dark=18)
    grid = trim_floor_below_baseboard(raw.crop(box))
    return grid.resize((cols * T, rows * T), Image.Resampling.NEAREST)


def scale_side_cutaway(src: Path) -> Image.Image:
    """AI side strip → 1×3 hard NN while keeping outside as black void."""
    raw = Image.open(src).convert("RGBA")
    x0, y0, x1, y1 = find_content_box(raw, dark=18)
    rim_w = max(1, x1 - x0)
    rim_h = max(1, y1 - y0)
    target_rim_px = 3
    total_w = max(rim_w * T // target_rim_px, rim_w + 8)
    left_void = x0
    right_void = raw.width - x1
    if left_void >= right_void:
        nx1 = min(raw.width, x1)
        nx0 = max(0, nx1 - total_w)
    else:
        nx0 = max(0, x0)
        nx1 = min(raw.width, nx0 + total_w)
    pad_y = max(2, rim_h // 40)
    ny0 = max(0, y0 - pad_y)
    ny1 = min(raw.height, y1 + pad_y)
    crop = raw.crop((nx0, ny0, nx1, ny1))
    return crop.resize((T, 3 * T), Image.Resampling.NEAREST)


def slice_strip_cells(grid: Image.Image, cols: int, rows: int) -> list[list[Image.Image]]:
    out: list[list[Image.Image]] = []
    for r in range(rows):
        row: list[Image.Image] = []
        for c in range(cols):
            row.append(opaque_tile(grid.crop((c * T, r * T, c * T + T, r * T + T))))
        out.append(row)
    return out


def _cell_purple_score(cell: Image.Image) -> float:
    """Score purple lattice-window glow (archive exterior dome hue)."""
    px = cell.load()
    purple = n = 0
    for y in range(T):
        for x in range(T):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            n += 1
            if r > 90 and b > 120 and g < 130 and b >= g and r + b > g * 2 + 40:
                purple += 1
    if n == 0 or purple < 6:
        return 0.0
    return purple / n


def _cell_wood_score(cell: Image.Image) -> float:
    """Dark shelf/frame wood — plain sandstone should score near zero."""
    px = cell.load()
    wood = n = 0
    for y in range(T):
        for x in range(T):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            n += 1
            if 40 < r < 130 and 20 < g < 85 and b < 75 and r > g > b and (r - b) > 25:
                wood += 1
    if n == 0:
        return 0.0
    return wood / n


def _cell_book_score(cell: Image.Image) -> float:
    """Score bookshelf cells: dark wood frame + colourful spines together."""
    px = cell.load()
    books = wood = n = 0
    for y in range(T):
        for x in range(T):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            n += 1
            if 40 < r < 130 and 20 < g < 85 and b < 75 and r > g > b and (r - b) > 25:
                wood += 1
            elif r > 100 and b > 110 and g < 100 and b >= g:
                books += 1  # purple spines
            elif g > 110 and g >= r and g >= b and r < 150:
                books += 1  # green spines
    if n == 0 or books < 4 or wood < 8:
        return 0.0
    return (books / n) * (1.0 + min(1.0, wood / max(1, books)))


def _cell_stone_score(cell: Image.Image) -> float:
    """Score calm tan sandstone face (no purple glass / book spines)."""
    px = cell.load()
    stone = n = 0
    for y in range(T):
        for x in range(T):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            n += 1
            if 100 < r < 220 and 80 < g < 190 and 50 < b < 150 and r >= g >= b - 15:
                if not (r > 90 and b > 120 and g < 120):
                    stone += 1
    if n == 0:
        return 0.0
    return stone / n


def slice_walls_from_strips(face_src: Path, side_src: Path) -> dict[int, Image.Image]:
    face = scale_strip(face_src, ARCHIVE_STRIP_COLS, 3)
    probe = slice_strip_cells(face, ARCHIVE_STRIP_COLS, 3)
    inner = list(range(1, ARCHIVE_STRIP_COLS - 1))

    # Prefer purple windows on mid or base (low on face).
    # Prefer insets away from the E/W posts so flavour spots stay approachable.
    prefer = list(range(2, ARCHIVE_STRIP_COLS - 2))
    ranked_mid = sorted(prefer, key=lambda c: _cell_purple_score(probe[1][c]), reverse=True)
    ranked_base = sorted(prefer, key=lambda c: _cell_purple_score(probe[2][c]), reverse=True)
    win_cols = [c for c in ranked_mid if _cell_purple_score(probe[1][c]) > 0.02][:2]
    win_row = 1
    if len(win_cols) < 2:
        for c in ranked_base:
            if c not in win_cols and _cell_purple_score(probe[2][c]) > 0.02:
                win_cols.append(c)
            if len(win_cols) >= 2:
                break
        if win_cols and all(_cell_purple_score(probe[1][c]) <= 0.02 for c in win_cols):
            win_row = 2
    if not win_cols:
        win_cols = [ARCHIVE_STRIP_COLS // 3, (2 * ARCHIVE_STRIP_COLS) // 3]
        win_row = 1

    book_ranked = sorted(
        prefer,
        key=lambda c: _cell_book_score(probe[1][c]) + _cell_book_score(probe[2][c]),
        reverse=True,
    )
    book_cols = [
        c
        for c in book_ranked
        if c not in win_cols and (_cell_book_score(probe[1][c]) + _cell_book_score(probe[2][c])) > 0.02
    ][:2]

    # Prefer the more centered purple window as primary.
    primary = min(win_cols, key=lambda c: abs(c - (ARCHIVE_STRIP_COLS // 2)))
    plain_candidates = [
        c
        for c in prefer
        if all(abs(c - w) > 1 for w in win_cols) and c not in book_cols
    ] or [c for c in prefer if c not in win_cols]
    # South / legacy W_BOOKS face must be plain sandstone — never a shelf cell.
    plain = max(
        plain_candidates,
        key=lambda c: _cell_stone_score(probe[1][c])
        - 4.0 * _cell_book_score(probe[1][c])
        - 4.0 * _cell_purple_score(probe[1][c])
        - 4.0 * _cell_book_score(probe[2][c])
        - 4.0 * _cell_purple_score(probe[2][c]),
    )

    cells = slice_strip_cells(face, ARCHIVE_STRIP_COLS, 3)
    out: dict[int, Image.Image] = {}
    for c in range(ARCHIVE_STRIP_COLS):
        out[ARCHIVE_STRIP_TOP0 + c] = cells[0][c]
        out[ARCHIVE_STRIP_MID0 + c] = cells[1][c]
        out[ARCHIVE_STRIP_BASE0 + c] = cells[2][c]

    # South / legacy face: slide a 32px window across the mid strip for the
    # cleanest sandstone (insets often straddle grid cells). Reject any
    # window that still reads as bookshelf or purple glass.
    mid_band = face.crop((0, T, ARCHIVE_STRIP_COLS * T, 2 * T))
    best_plain = cells[1][plain]
    best_score = -1e9
    best_x = plain * T
    for x0 in range(0, ARCHIVE_STRIP_COLS * T - T + 1):
        probe_cell = opaque_tile(mid_band.crop((x0, 0, x0 + T, T)))
        book = _cell_book_score(probe_cell)
        wood = _cell_wood_score(probe_cell)
        purple = _cell_purple_score(probe_cell)
        stone = _cell_stone_score(probe_cell)
        if book > 0.05 or wood > 0.18 or purple > 0.04:
            continue
        if stone < 0.40:
            continue
        score = stone - wood - purple
        if score > best_score:
            best_score = score
            best_plain = probe_cell
            best_x = x0
    if best_score < 0:
        # Fallback: expand the stone-heavy half of the best mid cell.
        donor = max(
            prefer,
            key=lambda c: _cell_stone_score(cells[1][c])
            - _cell_wood_score(cells[1][c])
            - _cell_book_score(cells[1][c]),
        )
        raw = face.crop((donor * T, T, donor * T + T, 2 * T))
        left = opaque_tile(raw.crop((0, 0, 20, T)).resize((T, T), Image.Resampling.NEAREST))
        right = opaque_tile(raw.crop((12, 0, T, T)).resize((T, T), Image.Resampling.NEAREST))
        best_plain = (
            left
            if _cell_stone_score(left) - _cell_wood_score(left)
            >= _cell_stone_score(right) - _cell_wood_score(right)
            else right
        )
        best_x = donor * T
        best_score = _cell_stone_score(best_plain) - _cell_wood_score(best_plain)
    out[W_BOOKS] = best_plain
    # Legacy W_BOOKS id stays a plain mid face; primary purple window for flavour.
    win_cell = cells[win_row][primary]
    if _cell_purple_score(win_cell) <= 0 and _cell_purple_score(cells[2][primary]) > 0:
        win_row = 2
        win_cell = cells[2][primary]

    meta = {
        "window_cols": win_cols,
        "primary_window": primary,
        "window_row": win_row,
        "book_cols": book_cols,
        "plain_col": plain,
        "plain_x": best_x,
        "plain_score": round(best_score, 3),
        "cols": ARCHIVE_STRIP_COLS,
        "inset": "purple_window",
    }
    (GEN / "wall_strip_meta.json").write_text(json.dumps(meta, indent=2) + "\n")
    print(
        f"archive strip windows={win_cols} row={win_row} primary={primary} "
        f"books={book_cols} plain_x={best_x} score={best_score:.3f} "
        f"purple={_cell_purple_score(win_cell):.3f}"
    )

    side = scale_side_cutaway(side_src)
    side_cells = slice_strip_cells(side, 1, 3)
    west = [side_cells[0][0], side_cells[1][0], side_cells[2][0]]
    east = [t.transpose(Image.Transpose.FLIP_LEFT_RIGHT) for t in west]
    out[W_BOOKS_S] = west[0]
    out[W_BOOKS_S_MID] = west[1]
    out[W_BOOKS_S_BASE] = west[2]
    out[W_BOOKS_C] = west[0]
    out[W_BOOKS_S_E] = east[0]
    out[W_BOOKS_S_MID_E] = east[1]
    out[W_BOOKS_S_BASE_E] = east[2]
    out[W_BOOKS_C_E] = east[0]

    jamb_src = GEN / "archive_door_jamb.jpg"
    if jamb_src.exists():
        jamb_raw = Image.open(jamb_src).convert("RGBA")
        jamb = opaque_tile(jamb_raw.crop(find_content_box(jamb_raw, dark=18)))
    else:
        jamb = cells[1][1]
    out[J_BOOK_L] = jamb
    out[J_BOOK_R] = jamb.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    return out


def _fill_dark_gutters(tile: Image.Image, fill_hint: tuple[int, int, int, int]) -> Image.Image:
    px = tile.load()
    for y in range(T):
        for x in range(T):
            r, g, b_, al = px[x, y]
            if al < 255 or (r < 20 and g < 20 and b_ < 20):
                fill = fill_hint
                for yy in range(max(0, y - 2), min(T, y + 3)):
                    for xx in range(max(0, x - 2), min(T, x + 3)):
                        rr, gg, bb, aa = px[xx, yy]
                        if aa >= 255 and not (rr < 20 and gg < 20 and bb < 20):
                            fill = (rr, gg, bb, 255)
                            break
                px[x, y] = fill
    return tile


def slice_floor(src: Path) -> dict[int, Image.Image]:
    """Grey-tan flagstone paving that fully fills each 32×32 (no black gutters)."""
    raw = Image.open(src).convert("RGBA")
    crop = raw.crop(find_content_box(raw, dark=18))
    side = min(crop.size)
    left = (crop.width - side) // 2
    top = (crop.height - side) // 2
    crop = crop.crop((left, top, left + side, top + side))
    grid = crop.resize((T * 4, T * 2), Image.Resampling.NEAREST)
    a = opaque_tile(grid.crop((0, 0, T, T)))
    b = opaque_tile(grid.crop((T, 0, T * 2, T)))
    hint = (72, 68, 78, 255)
    return {STONE: _fill_dark_gutters(a, hint), STONE2: _fill_dark_gutters(b, hint)}


def opaque_source_tile(src: Path) -> Image.Image:
    raw = Image.open(src).convert("RGBA")
    crop = raw.crop(find_content_box(raw, dark=18))
    side = min(crop.size)
    left = (crop.width - side) // 2
    top = (crop.height - side) // 2
    crop = crop.crop((left, top, left + side, top + side))
    return opaque_tile(crop)


def mat_tile(src: Path) -> Image.Image:
    return opaque_source_tile(src)


def rug_tile(src: Path) -> Image.Image:
    """Inset crop so neighbouring rug cells join as one runner (no frame)."""
    raw = Image.open(src).convert("RGBA")
    crop = raw.crop(find_content_box(raw, dark=18))
    side = min(crop.size)
    left = (crop.width - side) // 2
    top = (crop.height - side) // 2
    crop = crop.crop((left, top, left + side, top + side))
    pad = max(1, int(side * 0.10))
    inner = crop.crop((pad, pad, side - pad, side - pad))
    return opaque_tile(inner)


def _is_exterior_void(r: int, g: int, b: int, a: int) -> bool:
    if a < 128:
        return True
    if r < 22 and g < 22 and b < 22:
        return True
    if r < 36 and g < 36 and b < 36 and max(r, g, b) - min(r, g, b) < 6:
        return True
    return False


def clear_exterior_void(im: Image.Image) -> Image.Image:
    im = binary_alpha(im.convert("RGBA"))
    px = im.load()
    w, h = im.size
    stack: list[tuple[int, int]] = []
    seen = [[False] * w for _ in range(h)]
    for x in range(w):
        stack.append((x, 0))
        stack.append((x, h - 1))
    for y in range(h):
        stack.append((0, y))
        stack.append((w - 1, y))
    while stack:
        x, y = stack.pop()
        if x < 0 or y < 0 or x >= w or y >= h or seen[y][x]:
            continue
        seen[y][x] = True
        r, g, b, a = px[x, y]
        if not _is_exterior_void(r, g, b, a):
            continue
        px[x, y] = (0, 0, 0, 0)
        stack.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    return im


def fill_interior_holes(im: Image.Image) -> Image.Image:
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    exterior = [[False] * w for _ in range(h)]
    stack: list[tuple[int, int]] = []
    for x in range(w):
        stack.append((x, 0))
        stack.append((x, h - 1))
    for y in range(h):
        stack.append((0, y))
        stack.append((w - 1, y))
    while stack:
        x, y = stack.pop()
        if x < 0 or y < 0 or x >= w or y >= h or exterior[y][x]:
            continue
        if px[x, y][3] != 0:
            continue
        exterior[y][x] = True
        stack.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    changed = True
    while changed:
        changed = False
        for y in range(h):
            for x in range(w):
                if px[x, y][3] != 0 or exterior[y][x]:
                    continue
                fill = None
                for yy in range(max(0, y - 2), min(h, y + 3)):
                    for xx in range(max(0, x - 2), min(w, x + 3)):
                        rr, gg, bb, aa = px[xx, yy]
                        if aa == 255 and not (rr < 18 and gg < 18 and bb < 18):
                            fill = (rr, gg, bb, 255)
                            break
                    if fill:
                        break
                if fill is None:
                    fill = INK
                px[x, y] = fill
                changed = True
    return im


def harden_outline(im: Image.Image) -> Image.Image:
    im = binary_alpha(im.convert("RGBA"))
    px = im.load()
    w, h = im.size
    edge: list[tuple[int, int]] = []
    for y in range(h):
        for x in range(w):
            if px[x, y][3] != 255:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if nx < 0 or ny < 0 or nx >= w or ny >= h or px[nx, ny][3] == 0:
                    edge.append((x, y))
                    break
    for x, y in edge:
        r, g, b, _a = px[x, y]
        if r > 48 or g > 40 or b > 36:
            px[x, y] = INK
    return im


def ensure_inset(im: Image.Image, margin: int = 1) -> Image.Image:
    im = binary_alpha(im.convert("RGBA"))
    px = im.load()
    w, h = im.size
    xs = [x for y in range(h) for x in range(w) if px[x, y][3] == 255]
    ys = [y for y in range(h) for x in range(w) if px[x, y][3] == 255]
    if not xs:
        return im
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    if x0 >= margin and y0 >= margin and x1 < w - margin and y1 < h - margin:
        return im
    body = im.crop((x0, y0, x1 + 1, y1 + 1))
    max_w = max(1, w - 2 * margin)
    max_h = max(1, h - 2 * margin)
    bw, bh = body.size
    scale = min(max_w / bw, max_h / bh)
    nw = max(1, int(round(bw * scale)))
    nh = max(1, int(round(bh * scale)))
    body = body.resize((nw, nh), Image.Resampling.NEAREST)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ox = (w - nw) // 2
    oy = (h - nh) // 2
    out.paste(body, (ox, oy), body)
    return binary_alpha(out)


def lift_desk_contrast(im: Image.Image) -> Image.Image:
    """Warm honey oak so desk/lectern separate from dark stone floor."""
    im = binary_alpha(im.convert("RGBA"))
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a != 255:
                continue
            if r <= 48 and g <= 40 and b <= 36:
                continue
            # Leave bright parchment / cyan glyph alone.
            if r > 200 and g > 180 and b > 140:
                continue
            if b > 150 and g > 140 and r < 140:
                continue
            nr = min(255, int(r * 1.28 + 24))
            ng = min(255, int(g * 1.18 + 14))
            nb = min(255, int(b * 1.05 + 6))
            px[x, y] = (nr, ng, nb, 255)
    return im


def prop_tile(src: Path, tid: int, *, pad: float = 0.12) -> Image.Image:
    """Hard NN prop: binary alpha, no interior holes, ≥2px inset, 1px ink."""
    with tempfile.TemporaryDirectory(prefix=f"archive_prop_{tid}_") as tmpdir:
        tmp = Path(tmpdir) / f"{tid}.png"
        pixelize(src, tmp, T, T, pad=pad, soft_fit=False)
        raw = Image.open(tmp).convert("RGBA")
    out = clear_exterior_void(raw)
    out = fill_interior_holes(out)
    out = hard_pixel(out, size=T, colours=12)
    out = fill_interior_holes(out)
    if tid in (DESK, LECTERN, LAMP):
        out = lift_desk_contrast(out)
    out = ensure_inset(out, margin=2)
    out = harden_outline(out)
    return binary_alpha(out)


def assemble_props() -> dict[int, Image.Image]:
    mapping = {
        DESK: ("archive_desk.jpg", 0.14),
        LAMP: ("archive_lamp.jpg", 0.14),
        LECTERN: ("archive_lectern.jpg", 0.14),
        GLYPH: ("archive_glyph.jpg", 0.14),
    }
    out = {
        tid: prop_tile(GEN / name, tid, pad=pad) for tid, (name, pad) in mapping.items()
    }
    out[MAT_ARCHIVE] = mat_tile(GEN / "archive_doormat.jpg")
    out[ARCHIVE_RUG] = rug_tile(GEN / "archive_rug.jpg")
    return out


def patch_sheet(tiles: dict[int, Image.Image]) -> None:
    sheet = Image.open(OUT_SHEET).convert("RGBA")
    rows_needed = max(tiles) // COLS + 1
    need_h = rows_needed * T
    if sheet.height < need_h:
        bigger = Image.new("RGBA", (COLS * T, need_h), (0, 0, 0, 0))
        bigger.paste(sheet, (0, 0))
        sheet = bigger
    for tid, tile in tiles.items():
        assert tile.size == (T, T), (tid, tile.size)
        n = len(tile.getcolors(T * T) or [])
        if n > MAX_COLOURS:
            raise SystemExit(f"tile {tid} too soft/noisy ({n} colours > {MAX_COLOURS})")
        x, y = (tid % COLS) * T, (tid // COLS) * T
        sheet.paste(Image.new("RGBA", (T, T), (0, 0, 0, 0)), (x, y))
        sheet.alpha_composite(tile, (x, y))
    sheet.save(OUT_SHEET)
    print(f"patched {OUT_SHEET} ({len(tiles)} archive tiles)")


def main() -> int:
    TILES.mkdir(parents=True, exist_ok=True)
    for stale in TILES.glob("*.png"):
        stale.unlink()
    tiles: dict[int, Image.Image] = {}
    tiles.update(slice_floor(GEN / "archive_floor_sheet.jpg"))
    face_strip = GEN / "archive_wall_strip.jpg"
    side_strip = GEN / "archive_side_strip.jpg"
    if not face_strip.exists() or not side_strip.exists():
        raise FileNotFoundError(
            f"need {face_strip.name} + {side_strip.name} (continuous wall strips)"
        )
    tiles.update(slice_walls_from_strips(face_strip, side_strip))
    tiles.update(assemble_props())
    for tid, im in tiles.items():
        assert im.size == (T, T), (tid, im.size)
        path = TILES / f"{tid}.png"
        im.save(path)
        n = len(im.getcolors(T * T) or [])
        print(f"wrote {path} ({im.size[0]}×{im.size[1]}, {n} colours)")
    leftovers = [p.name for p in TILES.glob("_raw_*.png")]
    if leftovers:
        raise SystemExit(f"soft _raw_ files must not remain: {leftovers}")
    soft = [p.name for p in TILES.glob("*.png") if Image.open(p).size != (T, T)]
    if soft:
        raise SystemExit(f"non-32×32 tiles: {soft}")
    patch_sheet(tiles)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
