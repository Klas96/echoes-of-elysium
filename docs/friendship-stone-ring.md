# Friendship stone ring (crossroads)

At the Whispering Woods crossroads (~tile **27,20**) a hexagon of **six standing stones** surrounds a **central monolith**. Each satellite stone wakes with a soft aura when Kaela befriends its woods creature; the monolith lights when all six are friends.

## Layout

| Slot | Tile | Creature (`creatureOrder`) |
|------|------|------------------------------|
| N | 27,16 | glowmoth |
| NE | 30,17 | vinefox |
| SE | 30,22 | stoneturtle |
| S | 27,23 | puffcap |
| SW | 24,22 | brookling |
| NW | 24,17 | hushdeer |
| center | 27,19–20 (1×2 monolith) | all six |

Props come from the woods tileset (`standing_stone`, `monolith`). Gameplay objects `friendshipstone` (property `index` 0–5) and `friendshipmonolith` carry the auras — stamped by `tools/make_tiled_maps.py` (`place_friendship_stone_ring`).

## Look

- **Hard-pixel** stone art unchanged (mossy grey + cyan runes / purple crystal inset).
- **Soft radial auras** (no hard circles / blur discs) under the props, stronger at night — same preference as Kaela and companion glows.
- Per-creature tint: moth lavender, fox green, turtle slate, puffcap hush-green, brookling cyan, hushdeer pale gold. Monolith uses a soft purple matching its crystal.

## Runtime

`lib/cyberpunk_space_rpg/creatures/friendship_stones.dart` listens to `Bonds.revision`. Lighting is by creature identity (not befriend chronology), so the ring still reads correctly if friends are made out of journal order.
