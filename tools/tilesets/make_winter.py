#!/usr/bin/env python3
"""Assemble the Frost Hollow winter tileset as true 32×32 pixel art.

Keeps the woods wang footprints so map generation stays valid. Frozen lake /
pond ice (water fills and grass-water shores) is walkable; forest walls, props,
and map edges keep the woods collision. Terrain is remapped to a snow / ice /
packed-path palette taken from the AI winter tilesheet. Snow-pine and ice-rock
stamps from the AI prop sheet replace the woods tree / rock cells after
nearest-neighbour + hard post-pass. Also writes the enter-zone banner and the
locked north-gate sprite.

    python3 tools/tilesets/make_winter.py
"""
from __future__ import annotations

import os
import shutil
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
GEN = os.path.join(HERE, "gen_src", "winter")
T = 32
COLS = 16
ROWS = 17
TILECOUNT = COLS * ROWS
PROP_START = 160

# Hard winter ramps (RGB), few steps, game-like shading.
SNOW = [(176, 198, 214), (204, 222, 234), (224, 236, 244), (238, 246, 252), (252, 254, 255)]
PATH = [(78, 96, 118), (102, 120, 142), (128, 146, 166), (154, 170, 188), (176, 190, 206)]
ICE = [(12, 52, 88), (20, 92, 136), (36, 138, 180), (72, 182, 214), (132, 216, 236)]
PINE = [(8, 20, 28), (14, 36, 42), (20, 56, 54), (32, 80, 74), (150, 190, 206)]


def _luma(rgb: np.ndarray) -> np.ndarray:
    return (0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]).astype(np.float32)


def _ramp_by_luma(rgb: np.ndarray, palette: list[tuple[int, int, int]]) -> np.ndarray:
    lum = _luma(rgb)
    lo, hi = np.percentile(lum, [5, 95])
    t = np.clip((lum - lo) / max(1.0, hi - lo), 0, 1)
    n = len(palette) - 1
    idx = np.clip(np.round(t * n).astype(np.int32), 0, n)
    p = np.array(palette, dtype=np.uint8)
    return p[idx]


def _chroma_key(im: Image.Image) -> Image.Image:
    """Key the generated hot-pink / magenta backdrop (JPEG-tolerant)."""
    arr = np.array(im.convert("RGBA"))
    r = arr[..., 0].astype(np.int16)
    g = arr[..., 1].astype(np.int16)
    b = arr[..., 2].astype(np.int16)
    # Corner sample: generated plates sit on a hot pink field.
    cr, cg, cb = int(r[0, 0]), int(g[0, 0]), int(b[0, 0])
    dist = np.abs(r - cr) + np.abs(g - cg) + np.abs(b - cb)
    near_corner = dist < 90
    hot_pink = (r > 170) & (b > 140) & (g < 90) & (r + b > 2 * g + 80)
    arr[near_corner | hot_pink, 3] = 0
    return Image.fromarray(arr, "RGBA")


def _hard_alpha(im: Image.Image, cut: int = 96) -> Image.Image:
    arr = np.array(im.convert("RGBA"))
    arr[..., 3] = np.where(arr[..., 3] >= cut, 255, 0).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


def _nn(im: Image.Image, size: tuple[int, int]) -> Image.Image:
    return im.resize(size, Image.Resampling.NEAREST)


def _content_bbox(im: Image.Image) -> tuple[int, int, int, int]:
    a = np.array(im.convert("RGBA"))[..., 3]
    ys, xs = np.where(a > 0)
    if len(xs) == 0:
        return (0, 0, im.width, im.height)
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def _fit_prop(src: Image.Image, tw: int, th: int) -> Image.Image:
    """NN-fit a keyed prop into tw×th with ≥2px inset, binary alpha."""
    keyed = _hard_alpha(_chroma_key(src))
    box = _content_bbox(keyed)
    crop = keyed.crop(box)
    inset = 2
    inner_w, inner_h = max(1, tw - inset * 2), max(1, th - inset * 2)
    scale = min(inner_w / crop.width, inner_h / crop.height)
    nw, nh = max(1, int(round(crop.width * scale))), max(1, int(round(crop.height * scale)))
    # Prefer integer NN: resize via NEAREST to the fitted size.
    fitted = _nn(crop, (nw, nh))
    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    canvas.paste(fitted, ((tw - nw) // 2, th - inset - nh), fitted)
    return _hard_alpha(canvas)


def _crop_frac(im: Image.Image, x0: float, y0: float, x1: float, y1: float) -> Image.Image:
    w, h = im.size
    return im.crop((int(x0 * w), int(y0 * h), int(x1 * w), int(y1 * h)))


def _tile_rgb(rgb: np.ndarray, tid: int) -> np.ndarray:
    ox, oy = (tid % COLS) * T, (tid // COLS) * T
    return rgb[oy : oy + T, ox : ox + T]


def _classify_terrain(tile: np.ndarray, prototypes: dict[str, np.ndarray]) -> np.ndarray:
    """Nearest woods fill colour: grass / path / water / forest, per pixel."""
    names = list(prototypes)
    proto = np.stack([prototypes[n] for n in names], axis=0).astype(np.int16)
    pix = tile.astype(np.int16)
    # (H, W, 1, 3) - (1, 1, K, 3)
    dist = np.abs(pix[:, :, None, :] - proto[None, None, :, :]).sum(axis=3)
    return dist.argmin(axis=2)


def winter_sheet_from_woods() -> Image.Image:
    woods = Image.open(os.path.join(HERE, "woods.png")).convert("RGBA")
    arr = np.array(woods)
    rgb = arr[..., :3].copy()
    a = arr[..., 3]
    src = arr[..., :3]

    # Fill-tile centres from the woods sheet. Wang blobs mix these colours, so
    # remap per pixel instead of painting a whole tile id one palette.
    prototypes = {
        "grass": np.median(_tile_rgb(src, 0).reshape(-1, 3), axis=0),
        "path": np.median(_tile_rgb(src, 8).reshape(-1, 3), axis=0),
        "water": np.median(_tile_rgb(src, 12).reshape(-1, 3), axis=0),
        "forest": np.median(_tile_rgb(src, 14).reshape(-1, 3), axis=0),
    }
    palettes = {"grass": SNOW, "path": PATH, "water": ICE, "forest": PINE}

    for tid in range(TILECOUNT):
        ox, oy = (tid % COLS) * T, (tid // COLS) * T
        tile = src[oy : oy + T, ox : ox + T]
        if tid < PROP_START:
            kinds = _classify_terrain(tile, prototypes)
            remapped = np.zeros_like(tile)
            for idx, name in enumerate(("grass", "path", "water", "forest")):
                mask = kinds == idx
                if not mask.any():
                    continue
                ramp = _ramp_by_luma(tile, palettes[name])
                remapped[mask] = ramp[mask]
            if tid in range(14, 16) or tid in range(112, 159):
                # Forest walls stay a touch darker so snow paths still read.
                forest = kinds == 3
                remapped[forest] = (remapped[forest].astype(np.float32) * 0.92).astype(np.uint8)
        else:
            # Props: cool the woods silhouettes toward snow / ice; keep alpha.
            remapped = _ramp_by_luma(tile, SNOW)
            lum = _luma(tile)
            dark = lum < 50
            remapped[dark] = np.array(PINE[1], dtype=np.uint8)
        rgb[oy : oy + T, ox : ox + T] = remapped

    # Overlay AI snow pines / ice rocks onto the matching woods prop cells.
    props = Image.open(os.path.join(GEN, "props_gen.jpg"))
    stamps = {
        # tile-id origin (top-left of stamp), size in tiles, crop of props_gen
        (160, 2, 2): _crop_frac(props, 0.02, 0.02, 0.34, 0.36),   # tree_green
        (162, 2, 2): _crop_frac(props, 0.34, 0.02, 0.66, 0.36),   # tree_teal
        (164, 2, 2): _crop_frac(props, 0.66, 0.02, 0.98, 0.36),   # tree_blue
        (166, 2, 2): _crop_frac(props, 0.02, 0.02, 0.34, 0.36),   # tree_purple (reuse snow pine)
        (171, 2, 2): _crop_frac(props, 0.66, 0.02, 0.98, 0.36),   # tree_pine
        (168, 3, 3): _crop_frac(props, 0.34, 0.02, 0.66, 0.36),   # tree_big
        (173, 1, 1): _crop_frac(props, 0.02, 0.36, 0.34, 0.64),   # bush_green
        (174, 1, 1): _crop_frac(props, 0.34, 0.68, 0.62, 0.98),   # bush_glow → ice flowers
        (175, 1, 1): _crop_frac(props, 0.36, 0.38, 0.62, 0.64),   # rock_small
        (189, 1, 1): _crop_frac(props, 0.36, 0.38, 0.62, 0.64),   # rock_moss
        (192, 2, 1): _crop_frac(props, 0.64, 0.38, 0.98, 0.64),   # log
        (194, 1, 1): _crop_frac(props, 0.02, 0.68, 0.32, 0.98),   # stump
        (196, 1, 1): _crop_frac(props, 0.34, 0.68, 0.62, 0.98),   # flowers
        (205, 1, 1): _crop_frac(props, 0.80, 0.68, 0.98, 0.98),   # signpost
    }
    sheet = Image.fromarray(np.dstack([rgb, a]), "RGBA")
    for (tid, tw, th), crop in stamps.items():
        stamp = _fit_prop(crop, tw * T, th * T)
        # tree_big occupies 168-170 / 184-186 / 200-202 — 3×3 at id 168.
        ox, oy = (tid % COLS) * T, (tid // COLS) * T
        # Clear destination cells then paste.
        clear = Image.new("RGBA", stamp.size, (0, 0, 0, 0))
        sheet.paste(clear, (ox, oy))
        sheet.paste(stamp, (ox, oy), stamp)
    # Forest lantern silhouette, snow-capped — not the AI crop (that stamp
    # did not read as a lantern). Woods tile 204 stays the forest original.
    lantern = Image.open(os.path.join(HERE, "winter_lantern.png")).convert("RGBA")
    if lantern.size != (T, T):
        raise SystemExit(f"winter_lantern.png must be {T}×{T}, got {lantern.size}")
    ox, oy = (204 % COLS) * T, (204 // COLS) * T
    clear = Image.new("RGBA", (T, T), (0, 0, 0, 0))
    sheet.paste(clear, (ox, oy))
    sheet.paste(lantern, (ox, oy), lantern)
    return sheet


def bake_banner() -> Image.Image:
    src = Image.open(os.path.join(GEN, "banner_gen.jpg"))
    keyed = _hard_alpha(_chroma_key(src), cut=80)
    box = _content_bbox(keyed)
    crop = keyed.crop(box)
    # Existing plates are 240×80 (3:1). NN to that plate size, then re-key
    # any magenta that survived the downsample.
    plate = _hard_alpha(_chroma_key(_nn(crop, (240, 80))), cut=80)
    return plate


def bake_locked_gate() -> Image.Image:
    src = Image.open(os.path.join(GEN, "north_exit_locked_gen.jpg"))
    keyed = _hard_alpha(_chroma_key(src), cut=80)
    box = _content_bbox(keyed)
    crop = keyed.crop(box)
    # South locked exit is 160×64 (5×2 tiles). Match that strip.
    return _hard_alpha(_chroma_key(_nn(crop, (160, 64))), cut=80)


def rewrite_tsx(src_path: str, out_path: str) -> None:
    tree = ET.parse(src_path)
    root = tree.getroot()
    root.set("name", "winter")
    img = root.find("image")
    img.set("source", "winter.png")
    thaw_frozen_water(root)
    ET.indent(tree, space=" ")
    tree.write(out_path, encoding="utf-8", xml_declaration=True)


def thaw_frozen_water(root: ET.Element) -> None:
    """Drop woods water collision so Frost Hollow ice can be walked on."""
    for tile in root.findall("tile"):
        props = {
            p.get("name"): p.get("value")
            for p in tile.findall("properties/property")
        }
        ground = props.get("ground")
        blob = props.get("blob") or ""
        if ground != "water" and "water" not in blob:
            continue
        properties = tile.find("properties")
        if properties is not None:
            for prop in list(properties):
                if prop.get("name") == "collides":
                    properties.remove(prop)
        for group in list(tile.findall("objectgroup")):
            tile.remove(group)


def tsx_to_tsj(tsx_path: str, tsj_path: str) -> None:
    import json

    root = ET.parse(tsx_path).getroot()
    tiles = []
    for t in root.findall("tile"):
        d: dict = {"id": int(t.get("id"))}
        if t.get("probability"):
            d["probability"] = float(t.get("probability"))
        props = []
        for p in t.findall("properties/property"):
            entry = {"name": p.get("name"), "type": p.get("type", "string"), "value": p.get("value")}
            if entry["type"] == "bool":
                entry["value"] = entry["value"] == "true"
            elif entry["type"] == "int":
                entry["value"] = int(entry["value"])
            elif entry["type"] == "float":
                entry["value"] = float(entry["value"])
            props.append(entry)
        if props:
            d["properties"] = props
        objs = []
        for o in t.findall("objectgroup/object"):
            objs.append({
                "id": int(o.get("id", 1)),
                "x": float(o.get("x", 0)),
                "y": float(o.get("y", 0)),
                "width": float(o.get("width", 0)),
                "height": float(o.get("height", 0)),
                "rotation": 0,
            })
        if objs:
            d["objectgroup"] = {"draworder": "index", "id": 1, "name": "", "objects": objs, "x": 0, "y": 0}
        tiles.append(d)
    wangsets = []
    for ws in root.findall("wangsets/wangset"):
        wangsets.append({
            "name": ws.get("name"),
            "type": ws.get("type", "mixed"),
            "colors": [{
                "color": c.get("color"),
                "name": c.get("name"),
                "probability": float(c.get("probability", 1)),
                "tile": int(c.get("tile", 0)),
            } for c in ws.findall("wangcolor")],
            "wangtiles": [{
                "tileid": int(w.get("tileid")),
                "wangid": [int(v) for v in w.get("wangid").split(",")],
            } for w in ws.findall("wangtile")],
        })
    doc = {
        "columns": COLS,
        "image": "winter.png",
        "imageheight": ROWS * T,
        "imagewidth": COLS * T,
        "margin": 0,
        "name": "winter",
        "spacing": 0,
        "tilecount": TILECOUNT,
        "tiledversion": "1.10.2",
        "tileheight": T,
        "tilewidth": T,
        "type": "tileset",
        "version": "1.10",
        "tiles": tiles,
        "wangsets": wangsets,
    }
    with open(tsj_path, "w") as f:
        json.dump(doc, f, indent=2)
        f.write("\n")


def main() -> None:
    os.makedirs(GEN, exist_ok=True)
    sheet = winter_sheet_from_woods()
    png = os.path.join(HERE, "winter.png")
    sheet.save(png)
    print(f"wrote {png}")
    tsx = os.path.join(HERE, "winter.tsx")
    rewrite_tsx(os.path.join(HERE, "woods.tsx"), tsx)
    print(f"wrote {tsx}")
    tsj = os.path.join(HERE, "winter.tsj")
    tsx_to_tsj(tsx, tsj)
    print(f"wrote {tsj}")

    banner = bake_banner()
    banner_path = os.path.join(ROOT, "assets", "images", "ui", "zone_banners", "winter.png")
    os.makedirs(os.path.dirname(banner_path), exist_ok=True)
    banner.save(banner_path)
    print(f"wrote {banner_path} {banner.size}")

    gate = bake_locked_gate()
    gate_path = os.path.join(ROOT, "assets", "images", "obstacles", "woods_north_exit_locked.png")
    gate.save(gate_path)
    print(f"wrote {gate_path} {gate.size}")

    assets_ts = os.path.join(ROOT, "assets", "images", "maps", "tilesets")
    os.makedirs(assets_ts, exist_ok=True)
    shutil.copy(png, os.path.join(assets_ts, "winter.png"))
    print(f"copied winter.png → {assets_ts}")


if __name__ == "__main__":
    main()
