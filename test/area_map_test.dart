import 'dart:convert';
import 'dart:io';

import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/bonds.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/journal_ui.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/area_map.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/game_state.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/quests.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/save_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SaveService.data = SaveData();
    Bonds.revision.value = 0;
    Quests.revision.value = 0;
    AreaMapLayout.debugClearCache();
    GameState.resetMap1();
  });

  Map<String, dynamic> tmj(String mapId) =>
      jsonDecode(File('assets/images/maps/$mapId.tmj').readAsStringSync())
          as Map<String, dynamic>;

  test('woods silhouette matches the Tiled map size and spawn', () {
    final layout = AreaMapLayout.fromTmj(tmj('world'), mapId: 'world');
    expect(layout.cols, 72);
    expect(layout.rows, 54);
    expect(layout.blocked, hasLength(72 * 54));
    expect(layout.spawnX, closeTo(256, 1));
    expect(layout.spawnY, closeTo(288, 1));
    expect(layout.blocked.any((b) => b), isTrue);
    expect(layout.blocked.any((b) => !b), isTrue);
  });

  test('every outdoor map parses a walkable silhouette', () {
    for (final id in GameState.mapIds.values) {
      final data = tmj(id);
      final layout = AreaMapLayout.fromTmj(data, mapId: id);
      expect(layout.cols, data['width']);
      expect(layout.rows, data['height']);
      expect(layout.blocked.where((b) => !b), isNotEmpty, reason: id);
    }
  });

  test('woods map marks main objectives and never side jobs', () {
    SaveService.data.setFlag('quest:drone_nest:accepted');
    SaveService.data.setFlag('quest:moonflower_draft:accepted');
    SaveService.data.setFlag('quest:friendship_ring:accepted');
    final ids = AreaObjectives.forMap('world').map((m) => m.id).toSet();
    expect(
      ids,
      {
        'gaia',
        'asha',
        'glowmoth',
        'vinefox',
        'stoneturtle',
        'grotto',
        'grove',
        'boulder',
        'city_road',
      },
    );
    expect(ids.intersection(AreaObjectives.jobMarkerIds), isEmpty);
    expect(ids.contains('puffcap'), isFalse);
    expect(ids.contains('brookling'), isFalse);
    expect(ids.contains('hushdeer'), isFalse);
  });

  test('city, ruins, town, works, and frost maps keep jobs off the pins', () {
    SaveService.data.setFlag('quest:city_east_nest:accepted');
    SaveService.data.setFlag('quest:city_west_cache:accepted');
    for (final mapId in GameState.mapIds.values) {
      final ids = AreaObjectives.forMap(mapId).map((m) => m.id).toSet();
      expect(ids, isNotEmpty, reason: mapId);
      expect(ids.intersection(AreaObjectives.jobMarkerIds), isEmpty, reason: mapId);
    }
    expect(
      AreaObjectives.forMap('world5').map((m) => m.id),
      ['mira', 'west_road'],
    );
    expect(
      AreaObjectives.forMap('world7').map((m) => m.id),
      ['ice_shard', 'ridge_shard', 'south_path'],
    );
  });

  test('asset loader reads the woods map', () async {
    final layout = await AreaMapLayout.load('world');
    expect(layout.cols, 72);
    expect(layout.rows, 54);
  });

  test('player pin uses the saved position when Kaela is not live', () {
    SaveService.data.player = const SavePoint(240, 272);
    final you = AreaObjectives.playerWorld(spawnX: 10, spawnY: 10);
    expect(you.x, 256);
    expect(you.y, 288);
  });

  testWidgets('menu MAP tab shows player and woods objective pins, not jobs',
      (tester) async {
    SaveService.data.mapId = 'world';
    SaveService.data.regionId = 'woods';
    SaveService.data.player = const SavePoint(240, 272);
    SaveService.data.setFlag('quest:drone_nest:accepted');
    GameState.resetMap1();

    AreaMapLayout.debugLayout = AreaMapLayout.fromTmj(tmj('world'), mapId: 'world');
    Journal.show(tab: Journal.tabMap);
    await tester.pumpWidget(const MaterialApp(home: JournalOverlay()));
    await tester.pump();
    await tester.pump();

    expect(find.text('MAP'), findsWidgets);
    expect(find.text('LOADING MAP'), findsNothing);
    expect(find.text('MAP UNAVAILABLE'), findsNothing);
    expect(find.byKey(const ValueKey('menu-area-map')), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-map-you')), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-map-pin-gaia')), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-map-pin-asha')), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-map-pin-grotto')), findsOneWidget);
    expect(find.text('Quiet the Nest'), findsNothing);
    expect(find.textContaining('Moonflower'), findsNothing);
    expect(find.text('JOB BOARD'), findsNothing);
    Journal.hide();
  });
}
