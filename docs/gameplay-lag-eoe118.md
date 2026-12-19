# EOE-118 — Gameplay lag pass

Soft gradient body auras stay. Wins are engine-side (night tilesets, pathfinding, SFX, aura shader cache).

## Measured / reasoned hotspots

| Hot path | Evidence | Cost while walking |
| --- | --- | --- |
| `NightTilesets.apply` via `_CameraProbe` every frame | Walked **every** `MapAssetsManager.spriteCache` entry × **12** day/night sheet pairs every update, even when day↔night was unchanged | Thousands of string/`identical` checks per frame on large maps |
| `ClickPathfinder._astar` | Allocated `List`s of size `cols×rows` (~15k on woods) every click / chase repath | GC + fill on each A* |
| `ClickPathfinder._combinedBarriers` | Full `collisions(onlyVisible: false)` + boulder/gate scan every find | Hitch on click-move / 0.7s chase repath |
| Fixed SFX one-shots (esp. footsteps) | `play(AssetSource)` re-`setSource`/`prepareAsync` every step (same bug as EOE-103 shoot) | Audio hitch while jogging on phones |
| Soft auras | `RadialGradient.createShader` when radius pulsed with `sin()` (NPC / friendship stones) | Extra GPU shader allocs per lit entity |

Prior passes (#103 / #108 / EOE-84 / EOE-103) already capped lamp cookies, culled ambient FX, and fixed shoot SFX. Soft auras were intentionally kept.

### Microbench (Dart VM, no Flutter GPU)

Woods-sized A* grid (`n ≈ 15 552`) and a 4 000-entry fake sprite cache:

| Case | Result |
| --- | --- |
| Alloc A* buffers ×200 | **28.4 ms** |
| Reuse + refill ×200 | **7.4 ms** (~3.8× cheaper) |
| spriteCache walk (4k × 12 sheets) × 120 frames | **~1.94 ms/frame** steady cost removed by early-out |

## Changes

1. **Night tilesets** — Full sprite-cache retarget only on day↔night transition; ~1 Hz catch-up for late-cached tiles. Probe may still call `syncToCycle` every frame; `apply` early-outs.
2. **Pathfinding** — Reuse A* buffers + heap; 250 ms combined-barrier snapshot (boulder/gate opens clear within TTL; `invalidateDynamicBarriers` for explicit drops).
3. **SFX** — Warm `setSource` for footstep/damage/portal/chime/heal; fire with `stop` → `setVolume` → `resume` (unawaited), same as shoot.
4. **Soft auras** — Coarser radius/alpha quantization in `paintSoftAura`; pulse **alpha** only on friendship stones / NPC (radius fixed). Soft look unchanged.

No gameplay speed / damage / detection changes. Soft body auras remain.

## Verify

```bash
flutter test test/sfx_manager_native_test.dart test/night_tilesets_test.dart \
  test/click_pathfinder_test.dart test/lamp_light_test.dart test/friendship_stones_test.dart
```

Phone FPS capture still useful; CI cannot hear step timing or measure Impeller frame time.
