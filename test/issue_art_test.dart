import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/components/ambient_prop_fx.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/adventure.dart';
import 'package:flutter_test/flutter_test.dart';

/// Designer's art batch for #24 #25 #28 #29 #33 #34: files exist with the
/// sizes the code slices them at.
void main() {
  Future<(int, int)> dims(String path) async {
    final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
    final image = (await codec.getNextFrame()).image;
    return (image.width, image.height);
  }

  const sprites = 'assets/images/sprites';

  Future<void> expectSize(WidgetTester tester, String path, int w, int h) async {
    await tester.runAsync(() async {
      expect(File(path).existsSync(), isTrue, reason: path);
      expect(await dims(path), (w, h), reason: path);
    });
  }

  testWidgets('Kaela shoot sheet is 4x4 frames of 32px (#24)', (tester) async {
    await expectSize(tester, '$sprites/kaela_shoot.png', 128, 128);
  });

  testWidgets('key item icons, drops and sparkles (#25)', (tester) async {
    for (final id in itemsWithArt) {
      await expectSize(tester, '$sprites/items/$id.png', 32, 32);
      await expectSize(tester, '$sprites/items/${id}_16.png', 16, 16);
      await expectSize(tester, '$sprites/items/${id}_drop.png', 32, 32);
      await expectSize(tester, '$sprites/items/${id}_drop_sparkle.png', 64, 32);
      expect(itemIconAsset(id), '$sprites/items/$id.png');
      expect(itemIconAsset(id, small: true), '$sprites/items/${id}_16.png');
      expect(itemDropSparkle(id), 'sprites/items/${id}_drop_sparkle.png');
    }
  });

  testWidgets('quest examine world props have drop sparkles', (tester) async {
    expect(examineWorldArt.isNotEmpty, isTrue);
    for (final e in examineWorldArt.entries) {
      final art = e.value;
      await expectSize(tester, '$sprites/items/${art}_drop.png', 32, 32);
      await expectSize(tester, '$sprites/items/${art}_drop_sparkle.png', 64, 32);
      expect(
        examineDropSparkle(e.key, null),
        'sprites/items/${art}_drop_sparkle.png',
        reason: e.key,
      );
    }
    expect(
      examineDropSparkle('woods_moonflower_pick', 'moonflower_bloom'),
      'sprites/items/moonflower_bloom_drop_sparkle.png',
    );
  });

  test('every item the game hands out has a journal label (#25)', () {
    for (final id in ['uec_override', 'archive_seal', 'ruins_gate_key', 'moonflower_bloom', 'sweetroot', 'pebble']) {
      expect(itemLabels[id], isNotNull, reason: id);
    }
    expect(itemsWithArt.every(itemLabels.containsKey), isTrue);
    expect(File(itemIconAsset('pebble')!).existsSync(), isTrue);
    expect(File(itemIconAsset('sweetroot')!).existsSync(), isTrue);
  });

  testWidgets('UEC drone sprites per kind + Sentinel (#28)', (tester) async {
    for (final k in ['scout', 'shield', 'sniper']) {
      await expectSize(tester, '$sprites/uec_$k.png', 32, 32);
      await expectSize(tester, '$sprites/uec_${k}_hover.png', 64, 32);
    }
    // Swarm uses a 64px source (#56 / Cursor-gen) so the silhouette stays readable.
    await expectSize(tester, '$sprites/uec_swarm.png', 64, 64);
    await expectSize(tester, '$sprites/uec_swarm_hover.png', 128, 64);
    await expectSize(tester, '$sprites/sentinel_boss.png', 64, 64);
    final src = File('lib/cyberpunk_space_rpg/components/uec_drone.dart').readAsStringSync();
    for (final k in ['scout', 'shield', 'sniper', 'swarm']) {
      expect(src, contains("'sprites/uec_$k.png'"), reason: k);
    }
  });

  testWidgets('Mira has her own walk sheet and Lantern Town uses it (#29)', (tester) async {
    await expectSize(tester, '$sprites/mira_walk.png', 192, 128);
    await expectSize(tester, '$sprites/npc_mira.png', 30, 30);
    final tmj = jsonDecode(File('assets/images/maps/world5.tmj').readAsStringSync()) as Map;
    final npcs = [
      for (final l in (tmj['layers'] as List).cast<Map>())
        for (final o in (l['objects'] as List? ?? const []).cast<Map>())
          if (o['name'] == 'npc') {for (final p in (o['properties'] as List).cast<Map>()) p['name']: p['value']}
    ];
    final mira = npcs.singleWhere((p) => p['name'] == 'mira');
    expect(mira['sprite'], 'mira');
  });

  testWidgets('Elias junk vendor walk sheet lives in Canal Works (EOE-110)', (tester) async {
    await expectSize(tester, '$sprites/elias_walk.png', 192, 128);
    await expectSize(tester, '$sprites/npc_elias.png', 30, 30);
    final tmj = jsonDecode(File('assets/images/maps/world6.tmj').readAsStringSync()) as Map;
    final npcs = [
      for (final l in (tmj['layers'] as List).cast<Map>())
        for (final o in (l['objects'] as List? ?? const []).cast<Map>())
          if (o['name'] == 'npc') {for (final p in (o['properties'] as List).cast<Map>()) p['name']: p['value']}
    ];
    final elias = npcs.singleWhere((p) => p['name'] == 'elias');
    expect(elias['sprite'], 'elias');
    final stalls = [
      for (final l in (tmj['layers'] as List).cast<Map>())
        for (final o in (l['objects'] as List? ?? const []).cast<Map>())
          if (o['name'] == 'examine') {for (final p in (o['properties'] as List).cast<Map>()) p['name']: p['value']}
    ];
    final stall = stalls.singleWhere((p) => p['id'] == 'works_junk_stall');
    expect(stall['junkShop'], isTrue);
  });

  testWidgets('ambient FX loops match their json (#33)', (tester) async {
    for (final kind in ['steam', 'smoke', 'ember', 'fire', 'mist']) {
      for (final cyan in [false, true]) {
        final sheet = AmbientPropFx.sheetFor(kind, cyan: cyan);
        final meta = jsonDecode(File('$sprites/fx/$sheet.json').readAsStringSync()) as Map;
        await expectSize(tester, '$sprites/fx/$sheet.png', (meta['frameWidth'] as int) * (meta['frames'] as int),
            meta['frameHeight'] as int);
      }
    }
    expect(AmbientPropFx.sheetFor('steam', cyan: true), 'steam_loop_cyan');
    expect(AmbientPropFx.sheetFor('ember'), 'fire_loop');
  });

  test('Core energy_brazier keeps cyan tile flame without orange ember FX', () {
    // Brazier sprite already has turquoise fire; ambient ember → fire_loop was
    // stacking a second orange flame (EOE-126). Campfires still use ember.
    final core = jsonDecode(File('assets/images/maps/world4.tmj').readAsStringSync()) as Map;
    final woods = jsonDecode(File('assets/images/maps/world.tmj').readAsStringSync()) as Map;
    List<String> ambientKinds(Map tmj) => [
          for (final l in (tmj['layers'] as List).cast<Map>())
            for (final o in (l['objects'] as List? ?? const []).cast<Map>())
              if (o['name'] == 'ambient')
                for (final p in (o['properties'] as List).cast<Map>())
                  if (p['name'] == 'kind') p['value'] as String
        ];
    expect(ambientKinds(core), isNot(contains('ember')),
        reason: 'world4 braziers must not emit orange fire_loop');
    expect(ambientKinds(woods), contains('ember'),
        reason: 'woods campfires still get ember ambient');
    final energyLights = [
      for (final l in (core['layers'] as List).cast<Map>())
        for (final o in (l['objects'] as List? ?? const []).cast<Map>())
          if (o['name'] == 'light')
            for (final p in (o['properties'] as List).cast<Map>())
              if (p['name'] == 'kind' && p['value'] == 'energy') p
    ];
    expect(energyLights, isNotEmpty, reason: 'cyan night pool on braziers stays');
  });

  testWidgets('Canal Works vent_stack has steam ambient and no baked plume', (tester) async {
    // Plate art must not carry a static smoke underlay (EOE-124); ambient
    // steam_loop is the single plume. vent_stack = junkyard local id 198.
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(
          File('assets/images/maps/tilesets/junkyard.png').readAsBytesSync());
      final image = (await codec.getNextFrame()).image;
      final bd = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      expect(bd, isNotNull);
      const tid = 198, cols = 16, t = 32;
      final ox = (tid % cols) * t, oy = (tid ~/ cols) * t;
      var alpha150 = 0, aboveFrame = 0;
      for (var j = 0; j < t; j++) {
        for (var i = 0; i < t; i++) {
          final off = ((oy + j) * image.width + (ox + i)) * 4;
          final a = bd!.getUint8(off + 3);
          if (a == 150) alpha150++;
          if (j < 14 && a > 0) aboveFrame++;
        }
      }
      expect(alpha150, 0, reason: 'no translucent baked wisps on vent_stack');
      expect(aboveFrame, 0, reason: 'no floating baked plume above the grate frame');
    });

    final tmj = jsonDecode(File('assets/images/maps/world6.tmj').readAsStringSync()) as Map;
    final steam = [
      for (final l in (tmj['layers'] as List).cast<Map>())
        for (final o in (l['objects'] as List? ?? const []).cast<Map>())
          if (o['name'] == 'ambient')
            for (final p in (o['properties'] as List).cast<Map>())
              if (p['name'] == 'kind' && p['value'] == 'steam') p
    ];
    expect(steam, isNotEmpty, reason: 'world6 vents emit ambient steam');
  });

  testWidgets('story gate closed / open / pulse art (#34)', (tester) async {
    await expectSize(tester, '$sprites/obstacles/story_gate.png', 96, 96);
    await expectSize(tester, '$sprites/obstacles/story_gate_open.png', 96, 96);
    await expectSize(tester, '$sprites/obstacles/story_gate_pulse.png', 192, 96);
  });

  test('new asset folders are listed in pubspec', () {
    final pub = File('pubspec.yaml').readAsStringSync();
    for (final d in ['fx', 'items', 'obstacles']) {
      expect(pub, contains('- assets/images/sprites/$d/'), reason: d);
    }
  });
}
