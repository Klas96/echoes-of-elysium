# Archive library interior sources

Locked default art recipe (2026-12-09):

1. Generate large intentional pixel art (or clean line art).
2. Nearest-neighbour downsample to true 32×32.
3. Hard post-pass: binary alpha, 1px ink outlines, no soft fringes,
   full inset in cell (≥2px), strong value contrast vs floor.
4. One object per prop cell; don’t invent pixels with Pillow.
5. Void only outside the room box.

AI JPGs → `assemble_archive_gen.py` (`soft_fit=False` + post-pass) →
`tiles/<id>.png` → `build_rooms.py`. Soft `_raw_*.png` are **not** written.
Playbook: store `docs/interior-pixel-art-lessons.md`.

## Walls (EOE-73 — cabin / tea / noodle / grotto recipe)

- `archive_wall_strip.jpg` — continuous back-wall face (tan sandstone masonry
  matching the outdoor `archive_library` building), hard NN to **12×3**, slice
  so rows align
- Purple lattice windows + bookshelf alcoves sit low in the strip (mid/base);
  do not stamp over mid cells after slice
- `archive_side_strip.jpg` — void + thin stone rim via `scale_side_cutaway`
- `archive_door_jamb.jpg` — opaque sandstone posts (not the void rim)
- Tall N face (rows 0–2), room bake **12×10**
- Strip ids: top `266–277`, mid `278–289`, base `290–301`; sides `73/302/303`
  (+ east flips `304–307`)

## Floor / props

- `archive_floor_sheet.jpg` — grey-tan flagstone paving (full-bleed; assemble
  fills gutters so tiles have no black seams)
- Props (one object each): desk, lamp, lectern, glyph; opaque doormat
  (`MAT_ARCHIVE`); purple/gold rug (`ARCHIVE_RUG`)
- Props: binary alpha; exterior-only void flood; fill interior holes; 1px ink;
  **≥2px inset** for every prop; lift desk/lectern/lamp midtones vs dark floor

## Exterior boundary

Do **not** remake `assets/images/maps/buildings/archive_library.png` (or
`_night`) while iterating this interior. Match its tan stone + purple glow in
wall strips only.

Do **not** Pillow-invent tiles. Re-gen AI sources, then re-run assemble.
