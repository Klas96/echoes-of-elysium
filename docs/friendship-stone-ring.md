# Friendship stone ring (crossroads)

At the Whispering Woods crossroads (~tile **27,20**) a hexagon of **six standing stones** surrounds a **central monolith**. Each satellite stone wakes with a soft aura when Kaela befriends its woods creature; the monolith lights when all six are friends.

## Mapping (stone → animal)

Lighting is by **creature identity**, not befriend order. **Stone 0 (north) lights only for Glowmoth.** Befriending Vine Fox first lights stone 1 (NE), not the north stone.

| Index | Slot | Tile | Creature (`creatureOrder`) |
|------:|------|------|------------------------------|
| 0 | N | 27,16 | **glowmoth** |
| 1 | NE | 30,17 | vinefox |
| 2 | SE | 30,22 | stoneturtle |
| 3 | S | 27,23 | puffcap |
| 4 | SW | 24,22 | brookling |
| 5 | NW | 24,17 | hushdeer |
| — | center | 27,19–20 (1×2 monolith) | all six |

Props come from the woods tileset (`standing_stone`, `monolith`). Gameplay objects `friendshipstone` (property `index` 0–5) and `friendshipmonolith` carry the auras — stamped by `tools/make_tiled_maps.py` (`place_friendship_stone_ring`).

## Look

- **Hard-pixel** stone art unchanged (mossy grey + cyan runes / purple crystal inset).
- **Soft radial auras** (plus a small additive nucleus) drawn **above** the `dynamicAbove` stone props so the wake is visible by day. Stronger at night.
- Per-creature tint: moth lavender, fox green, turtle slate, puffcap hush-green, brookling cyan, hushdeer pale gold. Monolith uses a soft purple matching its crystal.

## Runtime

`lib/cyberpunk_space_rpg/creatures/friendship_stones.dart` listens to `Bonds.revision`. Priority uses `LayerPriority.getComponentPriority` (not `MAP+2`) so auras are not buried under standing-stone tiles.
