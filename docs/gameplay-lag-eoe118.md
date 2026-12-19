# EOE-118 / EOE-119 — Gameplay lag pass

Soft gradient body auras stay. Engine-side wins only.

## EOE-119 regression (after #175)

Phone felt **more** laggy after the first pass. Root causes:

| Change in #175 | Why it hurt |
| --- | --- |
| SFX warm + unawaited stop→resume on footstep/etc. | Shoot needs a **4-slot** MediaPlayer pool so overlapping stop/resume never hits the same player. Footsteps use **one** player and fire ~5×/s while jogging — unawaited stop→resume thrashed it (same failure mode the shoot pool was built to avoid). |
| Night tileset ~1 Hz catch-up | Early-out was good, but a full `spriteCache` × 12 sheet walk every ~60 frames became a periodic hitch (worse feel than the old steady cost). |
| A* buffer reuse + 250 ms barrier snapshot | Dart for-loop refill of ~15k cells + `Set.of` copy on every chase repath (0.7s > TTL; `invalidateDynamicBarriers` never wired) added pathfinding cost without a win. |

### Kept from #175

- Night early-out when day/night **and** sprite-cache size are unchanged (catch-up only when cache grows).
- Soft-aura quantization + alpha-only pulse on NPC / friendship stones (soft look unchanged).

### Reverted / fixed in EOE-119

- Fixed one-shots back to awaited `stop` → `setVolume` → `play(AssetSource)`.
- Pathfinder back to fresh `List.filled` + live barrier scan each find.
- Night catch-up keyed on `spriteCache.length`, not a frame timer.

## Verify

```bash
flutter test test/sfx_manager_native_test.dart test/night_tilesets_test.dart \
  test/click_pathfinder_test.dart test/lamp_light_test.dart test/friendship_stones_test.dart
```
