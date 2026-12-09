# Noodle shop interior sources

AI image-gen JPGs → `assemble_noodle_gen.py` (hard NN 32×32) → `tiles/<id>.png`
→ `build_rooms.py`.

Gameplay tiles are **only** `tiles/<id>.png` at 32×32. Soft `_raw_*.png`
intermediates are **not** written. Playbook:
`docs/interior-pixel-art-lessons.md` (store).

## Walls (EOE-72 — cabin / tea recipe rolled here)

- `noodle_wall_strip.jpg` — continuous back-wall face (dark vertical wood matching
  the exterior noodle shop timber), hard NN to **12×3**, slice so rows align
- Warm orange windows sit in mid strip cells (low on the face); optional thin
  cyan neon accent stays in the strip (do not stamp `W_NEON` over mid cells)
- `noodle_side_strip.jpg` — void + thin wood rim via `scale_side_cutaway`
- `noodle_door_jamb.jpg` — opaque wood posts (not the void rim)
- Tall N face (rows 0–2), room bake **12×10**
- Strip ids: top `182–193`, mid `194–205`, base `206–217`; sides `71/218/219`
  (+ east flips `220–223`)

## Floor / props

- `noodle_floor_sheet.jpg` — dark warm wood planks (full-bleed; assemble fills
  gutters so tiles have no black seams)
- Props (hard NN): pots, tin, crate, fridge, bowl, stool, barrel
- **Do not emit** shared `COUNTER` (40) — tea owns that id in load order; wood
  tea counter reads fine on the pass. Doormat stays shared `MAT` (12)
- Props: binary alpha only; clear **exterior** void (border flood) — never punch
  dark interior pixels; fill interior alpha holes; snap silhouette to a 1px ink
  outline (no soft anti-aliased fringe). Same habit for future interiors.
- Crates/boxes: keep the **full** silhouette inset (≥2px) inside the 32×32 cell
  (extra pad + `ensure_inset`); lift fill toward honey oak so boxes contrast with
  dark floor planks.

## Exterior boundary

Do **not** remake `assets/images/maps/buildings/noodle_shop.png` while iterating
this interior. Match its dark wood + quiet cyan in wall strips only.

Do **not** Pillow-invent tiles. Re-gen AI sources, then re-run assemble.
