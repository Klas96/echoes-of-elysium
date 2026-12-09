# Pond grotto interior sources

AI image-gen JPGs → `assemble_grotto_gen.py` (hard NN 32×32) → `tiles/<id>.png`
→ `build_rooms.py`.

Gameplay tiles are **only** `tiles/<id>.png` at 32×32. Soft `_raw_*.png`
intermediates are **not** written. Playbook:
`docs/interior-pixel-art-lessons.md` (store).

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
- Props (hard NN): crystal, rock, fern; opaque warm-olive doormat (`MAT_CAVE`)
- Props: binary alpha only; clear **exterior** void (border flood) — never punch
  dark interior pixels; fill interior alpha holes; snap silhouette to a 1px ink
  outline. Rocks/crystal fully inset (≥2px); lift rock midtones vs dark floor.

## Exterior boundary

Do **not** remake `assets/images/obstacles/pond_grotto_*.png` while iterating
this interior. Match its mossy rock + cyan glow in wall strips only.

Do **not** Pillow-invent tiles. Re-gen AI sources, then re-run assemble.
