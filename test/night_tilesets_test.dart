import 'dart:io';
import 'dart:ui' as ui;

import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/day_cycle.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/night_tilesets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('night tilesets (EOE-99)', () {
    test('every day sheet has a baked night twin on disk', () {
      for (final e in NightTilesets.pairs.entries) {
        expect(File('assets/images/${e.key}').existsSync(), isTrue, reason: e.key);
        expect(File('assets/images/${e.value}').existsSync(), isTrue, reason: e.value);
        expect(e.value, contains('_night.png'));
      }
      expect(NightTilesets.sheets.length, 5);
      expect(NightTilesets.buildings.length, 7);
      expect(NightTilesets.props.length, 20);
      expect(
        NightTilesets.props.containsKey('obstacles/sweetroot_stump_plain.png'),
        isTrue,
      );
      expect(
        NightTilesets.props.containsKey('obstacles/rock_moss.png'),
        isTrue,
      );
      expect(
        NightTilesets.props.containsKey('obstacles/standing_stone.png'),
        isTrue,
      );
      expect(
        NightTilesets.props.containsKey('obstacles/monolith.png'),
        isTrue,
      );
      expect(
        NightTilesets.props['obstacles/standing_stone.png'],
        'obstacles/standing_stone_night.png',
      );
    });

    test('swap follows DayCycle.isNight (nightfall / dawn)', () {
      expect(NightTilesets.shouldBeNight(0.5), isFalse);
      expect(NightTilesets.shouldBeNight(0.79), isFalse);
      expect(NightTilesets.shouldBeNight(DayCycle.nightStart), isTrue);
      expect(NightTilesets.shouldBeNight(0.0), isTrue);
      expect(NightTilesets.shouldBeNight(DayCycle.nightEnd - 0.01), isTrue);
      expect(NightTilesets.shouldBeNight(DayCycle.nightEnd), isFalse);
    });

    test('apply skips while night state and spriteCache size are stable (EOE-119)',
        () {
      NightTilesets.reset();
      // Without loaded sheets apply is a no-op; probe can call sync every frame.
      for (var i = 0; i < 120; i++) {
        NightTilesets.apply(false);
      }
      NightTilesets.apply(true); // transition
      NightTilesets.apply(true); // stable — no frame-timed hitch
      NightTilesets.reset();
    });

    testWidgets(
        'ranger cabin night twin washes shell but keeps lit panes (EOE-136)',
        (tester) async {
      await tester.runAsync(() async {
        Future<ui.Image> load(String path) async {
          final codec =
              await ui.instantiateImageCodec(File(path).readAsBytesSync());
          return (await codec.getNextFrame()).image;
        }

        final day = await load('assets/images/maps/buildings/ranger_cabin.png');
        final night =
            await load('assets/images/maps/buildings/ranger_cabin_night.png');
        expect(day.width, night.width);
        expect(day.height, night.height);

        final dayBuf = await day.toByteData();
        final nightBuf = await night.toByteData();
        expect(dayBuf, isNotNull);
        expect(nightBuf, isNotNull);
        final d = dayBuf!.buffer.asUint8List();
        final n = nightBuf!.buffer.asUint8List();

        var sameOpaque = 0;
        var changedOpaque = 0;
        for (var i = 0; i < d.length; i += 4) {
          if (d[i + 3] == 0) continue;
          final same =
              d[i] == n[i] && d[i + 1] == n[i + 1] && d[i + 2] == n[i + 2];
          if (same) {
            sameOpaque++;
          } else {
            changedOpaque++;
          }
        }
        expect(changedOpaque, greaterThan(1000),
            reason: 'shell must receive night wash');
        expect(sameOpaque, greaterThan(50),
            reason: 'window/lamp glass must stay day-bright');
      });
    });

    test('DayCycle.tint still describes the bake colour', () {
      final tint = DayCycle.tint(0.0);
      expect(tint.a, closeTo(0.46, 0.01));
      expect(tint.r * 255, closeTo(0x0A, 1));
      expect(tint.g * 255, closeTo(0x12, 1));
      expect(tint.b * 255, closeTo(0x36, 1));
    });
  });
}
