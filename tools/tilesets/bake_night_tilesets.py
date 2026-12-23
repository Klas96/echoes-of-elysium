#!/usr/bin/env python3
"""Bake night variants of overworld tilesheets + building/obstacle props (EOE-99).

Night sheets are the day art with [DayCycle.tint] at full night (colour
0x0A1236, alpha 0.46) source-over blended onto opaque pixels. Light-fixture
tiles stay day-bright so lanterns/lamps still read as lit without a HUD
redraw over Kaela. Building / obstacle props restore day-bright window /
lamp / neon pixels the same way (shell gets the wash; panes stay lit).

  python3 tools/tilesets/bake_night_tilesets.py
"""

from __future__ import annotations

import os
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
IMAGES = ROOT / "assets" / "images"
ASSETS = IMAGES / "maps"
TILESETS = ASSETS / "tilesets"
BUILDINGS = ASSETS / "buildings"

# Standalone scenery (Flame paths under assets/images/). Keep in sync with
# NightTilesets.props — skip anims / FX / always-lit overlays.
PROP_DAYS = (
    "obstacles/sweetroot_stump_plain.png",
    "obstacles/rock_moss.png",
    "obstacles/standing_stone.png",
    "obstacles/monolith.png",
    "obstacles/road_boulder_closed.png",
    "obstacles/road_boulder_open.png",
    "obstacles/road_boulder_open_ground.png",
    "obstacles/bramble_closed.png",
    "obstacles/bramble_open.png",
    "obstacles/chest_plain.png",
    "obstacles/glyph.png",
    "obstacles/pond_grotto_dark.png",
    "obstacles/pond_grotto_lit.png",
    "obstacles/woods_south_exit_locked.png",
    "obstacles/woods_north_exit_locked.png",
    "obstacles/drone_spawn_scout.png",
    "obstacles/drone_spawn_swarm.png",
    "obstacles/drone_spawn_sniper.png",
    "obstacles/drone_spawn_shield.png",
    "sprites/obstacles/story_gate.png",
    "sprites/obstacles/story_gate_open.png",
)

# Matches DayCycle.tint at darkness=1, strength=1.
NIGHT_RGB = np.array([0x0A, 0x12, 0x36], dtype=np.float64)
NIGHT_A = 0.46

# Local tile ids that stay day-bright (fixtureTileAtlas + junkyard yard_lamp).
BRIGHT_TILES = {
    "woods": {197, 204},  # campfire, lantern
    "city": {224},  # street_lamp
    "cyberpunk": {200},  # neon_streetlight
    "core": {207},  # energy_brazier
    "junkyard": {200},  # yard_lamp
    "winter": {197, 204},  # campfire, lantern (woods footprints)
}

SHEETS = ("woods", "city", "cyberpunk", "core", "junkyard", "winter")
TILE = 32


def bake_rgba(src: np.ndarray) -> np.ndarray:
    """Source-over night wash; preserve fully transparent pixels."""
    out = src.astype(np.float64)
    a = src[:, :, 3:4] / 255.0
    rgb = out[:, :, :3]
    washed = rgb * (1.0 - NIGHT_A) + NIGHT_RGB * NIGHT_A
    # Only blend where there is coverage; keep clear texels clear.
    out[:, :, :3] = np.where(a > 0, washed, rgb)
    return np.clip(out, 0, 255).astype(np.uint8)


def restore_bright_tiles(day: np.ndarray, night: np.ndarray, name: str) -> np.ndarray:
    ids = BRIGHT_TILES.get(name, set())
    if not ids:
        return night
    cols = day.shape[1] // TILE
    out = night.copy()
    for tid in ids:
        col = tid % cols
        row = tid // cols
        y0, x0 = row * TILE, col * TILE
        out[y0 : y0 + TILE, x0 : x0 + TILE] = day[y0 : y0 + TILE, x0 : x0 + TILE]
    return out


def bake_sheet(name: str) -> Path:
    src_path = TILESETS / f"{name}.png"
    day = np.array(Image.open(src_path).convert("RGBA"))
    night = bake_rgba(day)
    night = restore_bright_tiles(day, night, name)
    out_path = TILESETS / f"{name}_night.png"
    Image.fromarray(night, "RGBA").save(out_path, optimize=True)
    return out_path


def restore_emissive_pixels(day: np.ndarray, night: np.ndarray) -> np.ndarray:
    """Copy day texels back where the day art is already a lit fixture.

    Building day art paints lit panes / lamps / neon; the night wash would
    mute them. Match warm amber glass, cyan/magenta neon, and soft lavender
    interior glow — skip lime moss / foliage (high G ≈ R).
    """
    out = night.copy()
    r = day[:, :, 0].astype(np.int16)
    g = day[:, :, 1].astype(np.int16)
    b = day[:, :, 2].astype(np.int16)
    a = day[:, :, 3]
    warm = (
        (a >= 220)
        & (r >= 200)
        & (g >= 90)
        & (b <= 110)
        & ((r - b) >= 90)
        & (r >= g - 10)
    )
    moss = (
        (g >= 200)
        & (b <= 80)
        & ((g - b) >= 140)
        & (np.abs(r - g) <= 30)
    )
    warm &= ~moss
    cyan = (a >= 220) & (b >= 190) & (g >= 140) & (r <= 130) & ((b - r) >= 60)
    magenta = (a >= 220) & (r >= 180) & (b >= 180) & (g <= 120)
    lavender = (
        (a >= 220)
        & (r >= 160)
        & (g >= 120)
        & (b >= 180)
        & (b >= r)
        & ((r + g + b) >= 480)
    )
    mask = warm | cyan | magenta | lavender
    out[mask] = day[mask]
    return out


def bake_prop(path: Path) -> Path | None:
    """Bake one free-standing PNG (building or obstacle); skip night twins."""
    if path.name.endswith("_night.png"):
        return None
    day = np.array(Image.open(path).convert("RGBA"))
    night = bake_rgba(day)
    night = restore_emissive_pixels(day, night)
    out_path = path.with_name(f"{path.stem}_night.png")
    Image.fromarray(night, "RGBA").save(out_path, optimize=True)
    return out_path


def main() -> None:
    os.chdir(ROOT)
    written: list[Path] = []
    for name in SHEETS:
        written.append(bake_sheet(name))
    for path in sorted(BUILDINGS.glob("*.png")):
        out = bake_prop(path)
        if out is not None:
            written.append(out)
    for rel in PROP_DAYS:
        out = bake_prop(IMAGES / rel)
        if out is not None:
            written.append(out)
    for p in written:
        rel = p.relative_to(ROOT)
        print(f"wrote {rel} ({p.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
