# Friendship stone ring (crossroads)

At the Whispering Woods crossroads (~tile **27,20**) a hexagon of **six standing stones** surrounds a **central monolith**. Each satellite stone wakes with a hard-pixel lit engraving when Kaela befriends its woods creature; the monolith lights when all six are friends.

## Quest reward (EOE-120)

Completing the ring settles Asha’s woods job **Circle of Friends** (`friendship_ring`):

| Grant | Detail |
|-------|--------|
| **Kinship Charm** | Relic gear (`kinship_charm`) — +18 HP, +3 DMG, slightly faster fire |
| **Glimmer** | +30 |
| **XP** | +40 |
| **Lore** | Journal clue `friendship_ring` — Circle of Friends |

Rewards auto-turn-in on the sixth befriend (toast **FRIENDSHIP RING COMPLETE**). Accept the job from Asha anytime for HUD progress `n/6`. The lit monolith is interactable (**TOUCH** / **READ THE RING**). Journal Creatures header shows **ring complete**; Asha acknowledges after turn-in.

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

Gameplay objects `friendshipstone` (property `index` 0–5) and `friendshipmonolith` own the art — stamped by `tools/make_tiled_maps.py` (`place_friendship_stone_ring`). No atlas `dynamicAbove` stamps (those stayed day-bright at night; same NightTilesets path as rock_moss / #195).

## Look

- **Unlit:** `obstacles/standing_stone.png` / `monolith.png` with night twins via `NightTilesets`.
- **Lit:** hard-pixel sprite swap — bright cyan engraving ladder on satellites, bright purple crystal on the monolith (always day-bright). No soft glow overlay.
- Assets: unlit + `_night` twins; lit `standing_stone_lit.png` (32×32), `monolith_lit.png` (32×64). Rebuild lit: `python3 tools/build_friendship_stone_lit.py`. Bake nights: `python3 tools/tilesets/bake_night_tilesets.py`.
- Readable from distance: hard cyan (or purple) engraving cores — no near-white text glow/aura — same silhouette as the unlit prop.

## Runtime

`FriendshipStone` / `FriendshipMonolith` load unlit day + night twins (`NightTilesets.loadSprite` / `loadNightTwin`), pick by `DayCycle`, and swap to the lit sheet when bonded. `Quests.onCreatureBefriended()` runs from the befriend interact path (and again if the monolith is on-screen when the sixth friend lands).
