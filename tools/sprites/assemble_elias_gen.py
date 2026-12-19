#!/usr/bin/env python3
"""EOE-123: Elias portrait + walk sheet from large intentional pixel art.

Pipeline (locked recipe):
  AI gen large intentional pixel art
    → nearest-neighbour to true 32×32 (walk cells) / 30×30 still
    → hard post-pass: binary alpha · 1px ink · no soft fringes · ≥2px inset

Sources (tools/sprites/gen_src/elias/):
  elias-portrait-raw.jpg|png  — full-body front redesign
  elias-walk-raw.jpg|png      — 4×6 walk sheet redesign

Outputs:
  assets/images/sprites/npc_elias.png   (30×30)
  assets/images/sprites/elias_walk.png  (192×128)
  tools/sprites/gen_src/elias/ copies of gameplay PNGs
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = Path(__file__).resolve().parent / "gen_src" / "elias"
OUT_SPRITES = ROOT / "assets" / "images" / "sprites"

T = 32
STILL = 30
COLS, ROWS = 6, 4
SHEET_W, SHEET_H = T * COLS, T * ROWS
INK = (18, 14, 22, 255)


def binary_alpha(im: Image.Image, threshold: int = 128) -> Image.Image:
    im = im.convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            px[x, y] = (r, g, b, 255 if a >= threshold else 0)
    return im


def clear_near_black_bg(im: Image.Image, thr: int = 28) -> Image.Image:
    """Treat near-black sheet backing as void (walk sheets)."""
    im = im.convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a < 8 or (r <= thr and g <= thr and b <= thr):
                px[x, y] = (0, 0, 0, 0)
    return im


def flood_clear_corners(im: Image.Image) -> Image.Image:
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    for sx, sy in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
        if px[sx, sy][3] == 0:
            continue
        r0, g0, b0, _ = px[sx, sy]
        # Only flood soft/light/dark backing, not cobalt jacket.
        if not (r0 < 40 and g0 < 40 and b0 < 40) and not (
            abs(r0 - g0) < 18 and abs(g0 - b0) < 18 and r0 > 200
        ):
            continue
        stack = [(sx, sy)]
        seen: set[tuple[int, int]] = set()
        while stack:
            x, y = stack.pop()
            if (x, y) in seen or x < 0 or y < 0 or x >= w or y >= h:
                continue
            seen.add((x, y))
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            if abs(r - r0) + abs(g - g0) + abs(b - b0) > 36:
                continue
            px[x, y] = (0, 0, 0, 0)
            stack.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    return im


def content_box(im: Image.Image) -> tuple[int, int, int, int]:
    px = im.load()
    w, h = im.size
    min_x, min_y, max_x, max_y = w, h, 0, 0
    for y in range(h):
        for x in range(w):
            if px[x, y][3] < 128:
                continue
            min_x = min(min_x, x)
            min_y = min(min_y, y)
            max_x = max(max_x, x)
            max_y = max(max_y, y)
    if max_x < min_x:
        return (0, 0, w, h)
    return (min_x, min_y, max_x + 1, max_y + 1)


def fill_interior_holes(im: Image.Image) -> Image.Image:
    im = binary_alpha(im.convert("RGBA"))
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
    fill = INK
    for y in range(h):
        for x in range(w):
            if px[x, y][3] == 0 and not exterior[y][x]:
                # sample nearest opaque
                for r in range(1, 6):
                    found = None
                    for dy in range(-r, r + 1):
                        for dx in range(-r, r + 1):
                            nx, ny = x + dx, y + dy
                            if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] == 255:
                                found = px[nx, ny]
                                break
                        if found:
                            break
                    if found:
                        fill = found
                        break
                px[x, y] = fill
    return im


def ensure_inset(im: Image.Image, margin: int = 2) -> Image.Image:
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
    out.paste(body, ((w - nw) // 2, (h - nh) // 2), body)
    return binary_alpha(out)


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


def hard_pixel(im: Image.Image, size: int, colours: int = 14) -> Image.Image:
    im = binary_alpha(im.convert("RGBA"))
    out = im.resize((size, size), Image.Resampling.NEAREST)
    out = binary_alpha(out)
    rgb = out.convert("RGB").quantize(colors=colours, method=Image.Quantize.MEDIANCUT)
    rgb = rgb.convert("RGBA")
    src_a = out.split()[-1]
    r, g, b, _ = rgb.split()
    return binary_alpha(Image.merge("RGBA", (r, g, b, src_a)))


def hard_post(im: Image.Image, size: int, colours: int = 14, inset: int = 2) -> Image.Image:
    out = binary_alpha(im)
    out = fill_interior_holes(out)
    out = hard_pixel(out, size=size, colours=colours)
    out = fill_interior_holes(out)
    out = ensure_inset(out, margin=inset)
    out = harden_outline(out)
    return binary_alpha(out)


def find_src(*names: str) -> Path:
    for n in names:
        p = SRC / n
        if p.exists():
            return p
    raise FileNotFoundError(f"Missing sources under {SRC}: {names}")


def assemble_still() -> Image.Image:
    src = find_src("elias-portrait-raw.png", "elias-portrait-raw.jpg")
    raw = Image.open(src).convert("RGBA")
    raw = flood_clear_corners(raw)
    box = content_box(raw)
    subject = raw.crop(box)
    # Fit into STILL with inset room, NEAREST only.
    canvas = Image.new("RGBA", (STILL, STILL), (0, 0, 0, 0))
    max_w = STILL - 4
    max_h = STILL - 4
    sw, sh = subject.size
    scale = min(max_w / sw, max_h / sh)
    # First NN to an intentional large pixel grid (~8× target), then NN to still.
    mid_w = max(STILL * 8, int(round(sw * scale * 8)))
    mid_h = max(STILL * 8, int(round(sh * scale * 8)))
    mid = subject.resize((mid_w, mid_h), Image.Resampling.NEAREST)
    fitted = mid.resize((max(1, int(round(sw * scale))), max(1, int(round(sh * scale)))), Image.Resampling.NEAREST)
    ox = (STILL - fitted.width) // 2
    oy = (STILL - fitted.height) // 2
    canvas.paste(fitted, (ox, oy), fitted)
    return hard_post(canvas, size=STILL, colours=14, inset=2)


def sheet_cells(raw: Image.Image) -> list[Image.Image]:
    raw = clear_near_black_bg(raw)
    raw = flood_clear_corners(raw)
    box = content_box(raw)
    grid = raw.crop(box)
    gw, gh = grid.size
    cw, ch = gw // COLS, gh // ROWS
    pad = max(2, min(cw, ch) // 24)
    cells: list[Image.Image] = []
    for r in range(ROWS):
        for c in range(COLS):
            x0, y0 = c * cw + pad, r * ch + pad
            x1, y1 = (c + 1) * cw - pad, (r + 1) * ch - pad
            cell = grid.crop((x0, y0, x1, y1))
            cell = clear_near_black_bg(cell)
            cells.append(cell)
    return cells


def _row_face_score(cells: list[Image.Image], row: int) -> float:
    """Heuristic: front-facing (down) rows show more mid-tone skin in upper half."""
    score = 0.0
    for col in range(COLS):
        cell = cells[row * COLS + col]
        box = content_box(cell)
        sub = cell.crop(box).resize((32, 32), Image.Resampling.NEAREST)
        px = sub.load()
        for y in range(4, 14):
            for x in range(10, 22):
                r, g, b, a = px[x, y]
                if a < 128:
                    continue
                # skin-ish peach
                if r > 140 and g > 90 and b > 70 and r > b + 20 and r >= g:
                    score += 1.0
    return score


def reorder_rows_down_up_right_left(cells: list[Image.Image]) -> list[Image.Image]:
    """Normalize AI sheet row order to elias_walk.json: down, up, right, left."""
    # Score first two rows — higher face score = down.
    s0 = _row_face_score(cells, 0)
    s1 = _row_face_score(cells, 1)
    if s1 >= s0:
        order = [1, 0, 2, 3]  # AI put up then down
    else:
        order = [0, 1, 2, 3]
    out: list[Image.Image] = []
    for r in order:
        out.extend(cells[r * COLS : (r + 1) * COLS])
    return out


def assemble_walk() -> Image.Image:
    src = find_src("elias-walk-raw.png", "elias-walk-raw.jpg")
    raw = Image.open(src).convert("RGBA")
    cells = reorder_rows_down_up_right_left(sheet_cells(raw))
    sheet = Image.new("RGBA", (SHEET_W, SHEET_H), (0, 0, 0, 0))
    for i, cell in enumerate(cells):
        col, row = i % COLS, i // COLS
        # content-fit into 32 with inset via hard_post
        box = content_box(cell)
        subject = cell.crop(box)
        canvas = Image.new("RGBA", (T, T), (0, 0, 0, 0))
        max_w, max_h = T - 4, T - 4
        sw, sh = subject.size
        scale = min(max_w / sw, max_h / sh)
        nw = max(1, int(round(sw * scale)))
        nh = max(1, int(round(sh * scale)))
        fitted = subject.resize((nw, nh), Image.Resampling.NEAREST)
        canvas.paste(fitted, ((T - nw) // 2, (T - nh) // 2), fitted)
        out = hard_post(canvas, size=T, colours=14, inset=2)
        sheet.paste(out, (col * T, row * T), out)
    return sheet


def main() -> int:
    still = assemble_still()
    walk = assemble_walk()
    OUT_SPRITES.mkdir(parents=True, exist_ok=True)
    SRC.mkdir(parents=True, exist_ok=True)
    still_path = OUT_SPRITES / "npc_elias.png"
    walk_path = OUT_SPRITES / "elias_walk.png"
    still.save(still_path)
    walk.save(walk_path)
    still.save(SRC / "npc_elias.png")
    walk.save(SRC / "elias_walk.png")
    print(f"wrote {still_path} {still.size}")
    print(f"wrote {walk_path} {walk.size}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
