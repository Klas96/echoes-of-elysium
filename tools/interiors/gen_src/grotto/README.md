# Pond grotto interior sources

Locked default art recipe (2026-12-09):

1. Generate large intentional pixel art (or clean line art).
2. Nearest-neighbour downsample to true 32×32.
3. Hard post-pass: binary alpha, 1px ink outlines, no soft fringes,
   full inset in cell (≥2px), strong value contrast vs floor.
4. One object per prop cell; don’t invent pixels with Pillow.
5. Void only outside the room box.

AI JPGs → `assemble_grotto_gen.py` (`soft_fit=False` + post-pass) →
`tiles/<id>.png` → `build_rooms.py`. Soft `_raw_*.png` are **not** written.
Playbook: store `docs/interior-pixel-art-lessons.md`.

## Walls (EOE-71 — cabin / tea / noodle recipe)

- `grotto_wall_strip.jpg` — continuous back-wall face (mossy grey-blue cave rock
  matching the outdoor pond grotto obstacle), hard NN to **12×3**, slice so rows
  align
- Cyan drip alcoves sit low in the strip (mid/base); do not stamp `W_DRIP` over
  mid cells after slice
- `grotto_side_strip.jpg` — void + thin rock rim via `scale_side_cutaway`
- `grotto_door_jamb.jpg` — opaque stone posts (not the void rim)
- Tall N face (rows 0–2), room bake **12×10**
- Strip ids: top `224–235`, mid `236–247`, base `248–259`; sides `74/260/261`
  (+ east flips `262–265`)

## Floor / props

- `grotto_floor_sheet.jpg` — dark slate paving (full-bleed; assemble fills
  gutters so tiles have no black seams)
- `grotto_pool.jpg` / `grotto_moss.jpg` — opaque floor accents
- Props (one object each): rock, fern; opaque warm-olive doormat (`MAT_CAVE`)
- **Memory shard** is drawn at runtime by `RoomMemoryFragment`
  (`sprites/fragment.png`), not baked as props tile 58 — a baked crystal
  stayed visible after TAKE. Tile 58 may still exist on the sheet for
  overworld parity; do not place it in `pond_grotto` props.
- Props: binary alpha; exterior-only void flood; fill interior holes; 1px ink;
  **≥2px inset** for every prop; lift rock midtones vs dark floor

## Exterior boundary

Do **not** remake `assets/images/obstacles/pond_grotto_*.png` while iterating
this interior. Match its mossy rock + cyan glow in wall strips only.

Do **not** Pillow-invent tiles. Re-gen AI sources, then re-run assemble.
