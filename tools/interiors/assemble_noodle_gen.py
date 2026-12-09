#!/usr/bin/env python3
"""Pixelize AI-gen noodle shop sources into hard 32×32 tile overrides.

Walls: continuous dark-wood face strip (`noodle_wall_strip.jpg`) → NEAREST to a
12×3 grid → slice (aligned rows); warm windows + optional cyan accent stay in
the mid strip. Side cutaway from `noodle_side_strip.jpg` keeps AI black void +
thin wood rim. Props: AI JPG → hard NN 32×32. No soft `_raw_*`, no Pillow invent.
Does not touch the exterior building prop.

Run:
  python3 tools/interiors/assemble_noodle_gen.py
  python3 tools/interiors/build_rooms.py
"""
from __future__ import annotations

import json
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
GEN = Path(__file__).resolve().parent / "gen_src" / "noodle"
TILES = GEN / "tiles"
OUT_SHEET = ROOT / "assets" / "images" / "interiors" / "tileset.png"
SYS_TOOLS = ROOT / "tools"
sys.path.insert(0, str(SYS_TOOLS))
from pixelize_gen import pixelize  # noqa: E402

T = 32
COLS = 16
MAX_COLOURS = 28

NOODLE, NOODLE2 = 2, 3
W_NOODLE, W_NEON = 18, 19
J_NOODLE_L, J_NOODLE_R = 28, 29
# Shared COUNTER(40) is tea's — noodle does not emit it (tea loads later anyway).
POTS, TIN = 42, 43
CRATE, FRIDGE, BOWL = 55, 56, 57
STOOL, BARREL = 62, 68
W_NOODLE_S, W_NOODLE_C = 71, 76
# Tall cutaway companions + continuous N-wall strip (12 cols).
W_NOODLE_S_MID, W_NOODLE_S_BASE = 218, 219
W_NOODLE_S_E, W_NOODLE_S_MID_E, W_NOODLE_S_BASE_E, W_NOODLE_C_E = 220, 221, 222, 223
NOODLE_STRIP_TOP0, NOODLE_STRIP_MID0, NOODLE_STRIP_BASE0 = 182, 194, 206
NOODLE_STRIP_COLS = 12


INK = (16, 10, 8, 255)


def binary_alpha(im: Image.Image, threshold: int = 128) -> Image.Image:
    """Snap every pixel to fully opaque or fully transparent — no soft fringes."""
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
    """Wall/floor cells: hard NN + force every texel opaque (no accidental alpha).

    Side cutaway keeps pure-black void as opaque black (room bake sits on black).
    Face/floor content must not carry semi-transparent texels.
    """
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
    """Drop floor-plank rows under the wall so the baseboard sits on the tile bottom."""
    px = im.load()
    w, h = im.size
    last_wall = 0
    for y in range(h):
        wallish = 0
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            # Dark wood panels, warm window glow, or cyan accent — not floor-only.
            if (
                (40 < r < 160 and 20 < g < 110 and b < 90)
                or (r > 170 and g > 100 and b < 130)
                or (b > 140 and g > 120 and r < 120)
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


def _cell_window_score(cell: Image.Image) -> float:
    px = cell.load()
    warm = dark = n = 0
    for y in range(T):
        for x in range(T):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            n += 1
            if r > 170 and g > 100 and b < 130 and r >= g > b:
                warm += 1
            elif r < 100 and g < 80 and b < 60:
                dark += 1
    if n == 0 or warm < 8:
        return 0.0
    return (warm / n) * (1.0 + min(1.0, dark / max(1, warm)))


def _cell_cyan_score(cell: Image.Image) -> float:
    px = cell.load()
    cyan = n = 0
    for y in range(T):
        for x in range(T):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            n += 1
            if b > 130 and g > 110 and r < 120 and b >= r:
                cyan += 1
    if n == 0 or cyan < 4:
        return 0.0
    return cyan / n


def slice_walls_from_strips(face_src: Path, side_src: Path) -> dict[int, Image.Image]:
    face = scale_strip(face_src, NOODLE_STRIP_COLS, 3)
    probe = slice_strip_cells(face, NOODLE_STRIP_COLS, 3)
    inner = list(range(1, NOODLE_STRIP_COLS - 1))
    ranked = sorted(inner, key=lambda c: _cell_window_score(probe[1][c]), reverse=True)
    win_cols = [c for c in ranked if _cell_window_score(probe[1][c]) > 0.02][:3]
    if not win_cols:
        win_cols = [NOODLE_STRIP_COLS // 2]
    primary = win_cols[0]
    cyan_ranked = sorted(inner, key=lambda c: _cell_cyan_score(probe[1][c]), reverse=True)
    neon_col = cyan_ranked[0] if _cell_cyan_score(probe[1][cyan_ranked[0]]) > 0.01 else None
    plain_candidates = [
        c for c in inner if all(abs(c - w) > 1 for w in win_cols) and c != neon_col
    ] or [c for c in inner if c not in win_cols]
    plain = min(plain_candidates, key=lambda c: _cell_window_score(probe[1][c]))
    cells = slice_strip_cells(face, NOODLE_STRIP_COLS, 3)
    out: dict[int, Image.Image] = {}
    for c in range(NOODLE_STRIP_COLS):
        out[NOODLE_STRIP_TOP0 + c] = cells[0][c]
        out[NOODLE_STRIP_MID0 + c] = cells[1][c]
        out[NOODLE_STRIP_BASE0 + c] = cells[2][c]

    out[W_NOODLE] = cells[1][plain]
    out[W_NEON] = cells[1][neon_col] if neon_col is not None else cells[1][primary]

    meta = {
        "window_cols": win_cols,
        "primary_window": primary,
        "neon_col": neon_col,
        "plain_col": plain,
        "cols": NOODLE_STRIP_COLS,
        "inset": "window",
    }
    (GEN / "wall_strip_meta.json").write_text(json.dumps(meta, indent=2) + "\n")
    print(
        f"noodle strip windows={win_cols} primary={primary} neon={neon_col} "
        f"plain={plain} win_score={_cell_window_score(cells[1][primary]):.3f}"
    )

    side = scale_side_cutaway(side_src)
    side_cells = slice_strip_cells(side, 1, 3)
    west = [side_cells[0][0], side_cells[1][0], side_cells[2][0]]
    east = [t.transpose(Image.Transpose.FLIP_LEFT_RIGHT) for t in west]
    out[W_NOODLE_S] = west[0]
    out[W_NOODLE_S_MID] = west[1]
    out[W_NOODLE_S_BASE] = west[2]
    out[W_NOODLE_C] = west[0]
    out[W_NOODLE_S_E] = east[0]
    out[W_NOODLE_S_MID_E] = east[1]
    out[W_NOODLE_S_BASE_E] = east[2]
    out[W_NOODLE_C_E] = east[0]

    jamb_src = GEN / "noodle_door_jamb.jpg"
    if jamb_src.exists():
        jamb_raw = Image.open(jamb_src).convert("RGBA")
        jamb = opaque_tile(jamb_raw.crop(find_content_box(jamb_raw, dark=18)))
    else:
        jamb = cells[1][1]
    out[J_NOODLE_L] = jamb
    out[J_NOODLE_R] = jamb.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    return out


def slice_floor(src: Path) -> dict[int, Image.Image]:
    """Dark warm plank variants that fully fill each 32×32 (no black gutters)."""
    raw = Image.open(src).convert("RGBA")
    crop = raw.crop(find_content_box(raw, dark=18))
    side = min(crop.size)
    left = (crop.width - side) // 2
    top = (crop.height - side) // 2
    crop = crop.crop((left, top, left + side, top + side))
    grid = crop.resize((T * 4, T * 2), Image.Resampling.NEAREST)
    a = opaque_tile(grid.crop((0, 0, T, T)))
    b = opaque_tile(grid.crop((T, 0, T * 2, T)))
    for tile in (a, b):
        px = tile.load()
        for y in range(T):
            for x in range(T):
                r, g, b_, al = px[x, y]
                if al < 255 or (r < 20 and g < 20 and b_ < 20):
                    fill = (88, 56, 36, 255)
                    for yy in range(max(0, y - 2), min(T, y + 3)):
                        for xx in range(max(0, x - 2), min(T, x + 3)):
                            rr, gg, bb, aa = px[xx, yy]
                            if aa >= 255 and not (rr < 20 and gg < 20 and bb < 20):
                                fill = (rr, gg, bb, 255)
                                break
                    px[x, y] = fill
    return {NOODLE: a, NOODLE2: b}


def _is_exterior_void(r: int, g: int, b: int, a: int) -> bool:
    """True for clear / pure-black / flat near-black that belongs outside the prop."""
    if a < 128:
        return True
    if r < 22 and g < 22 and b < 22:
        return True
    if r < 36 and g < 36 and b < 36 and max(r, g, b) - min(r, g, b) < 6:
        return True
    return False


def clear_exterior_void(im: Image.Image) -> Image.Image:
    """Clear only void connected to the tile border — never punch interior holes."""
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
    """Fill accidental transparent pockets inside the opaque silhouette."""
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    # Mark exterior void reachable from the border through transparent cells.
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
    # Any remaining transparent cell is an interior hole — fill from neighbours.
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
    """Force a crisp 1px dark outline on silhouette edges (no soft mid-tone fringe)."""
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
        # Keep already-dark edge pixels; snap lighter fringe to ink.
        if r > 48 or g > 40 or b > 36:
            px[x, y] = INK
    return im


def ensure_inset(im: Image.Image, margin: int = 1) -> Image.Image:
    """Keep the full silhouette inside the cell — no edge clipping."""
    im = binary_alpha(im.convert("RGBA"))
    px = im.load()
    w, h = im.size
    xs = [x for y in range(h) for x in range(w) if px[x, y][3] == 255]
    ys = [y for y in range(h) for x in range(w) if px[x, y][3] == 255]
    if not xs:
        return im
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    # Already clear of the rim → nothing to do.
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


def lift_crate_contrast(im: Image.Image) -> Image.Image:
    """Push crate fills toward honey oak so they separate from dark floor planks."""
    im = binary_alpha(im.convert("RGBA"))
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a != 255:
                continue
            # Keep ink outline / deep gaps.
            if r <= 48 and g <= 40 and b <= 36:
                continue
            # Lift mid browns toward warmer honey; leave already-light highlights.
            nr = min(255, int(r * 1.35 + 28))
            ng = min(255, int(g * 1.25 + 18))
            nb = min(255, int(b * 1.05 + 6))
            px[x, y] = (nr, ng, nb, 255)
    return im


def prop_tile(src: Path, tid: int, *, pad: float = 0.08) -> Image.Image:
    """Hard NN prop: binary alpha, no interior holes, crisp dark outline."""
    with tempfile.TemporaryDirectory(prefix=f"noodle_prop_{tid}_") as tmpdir:
        tmp = Path(tmpdir) / f"{tid}.png"
        pixelize(src, tmp, T, T, pad=pad, soft_fit=False)
        raw = Image.open(tmp).convert("RGBA")
    out = clear_exterior_void(raw)
    out = fill_interior_holes(out)
    out = hard_pixel(out, size=T, colours=10)
    out = fill_interior_holes(out)
    if tid == CRATE:
        out = lift_crate_contrast(out)
        out = ensure_inset(out, margin=2)
    else:
        out = ensure_inset(out, margin=1)
    out = harden_outline(out)
    return binary_alpha(out)


def assemble_props() -> dict[int, Image.Image]:
    # Do not emit COUNTER(40) — tea owns that shared id after load order.
    # Crates use extra pad so the full box silhouette stays inside the cell.
    mapping = {
        POTS: ("noodle_pots.jpg", 0.08),
        TIN: ("noodle_tin.jpg", 0.08),
        CRATE: ("noodle_crate.jpg", 0.14),
        FRIDGE: ("noodle_fridge.jpg", 0.08),
        BOWL: ("noodle_bowl.jpg", 0.08),
        STOOL: ("noodle_stool.jpg", 0.08),
        BARREL: ("noodle_barrel.jpg", 0.10),
    }
    return {
        tid: prop_tile(GEN / name, tid, pad=pad) for tid, (name, pad) in mapping.items()
    }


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
    print(f"patched {OUT_SHEET} ({len(tiles)} noodle tiles)")


def main() -> int:
    TILES.mkdir(parents=True, exist_ok=True)
    for stale in TILES.glob("*.png"):
        stale.unlink()
    tiles: dict[int, Image.Image] = {}
    tiles.update(slice_floor(GEN / "noodle_floor_sheet.jpg"))
    face_strip = GEN / "noodle_wall_strip.jpg"
    side_strip = GEN / "noodle_side_strip.jpg"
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
