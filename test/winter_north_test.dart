import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/bonds.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/creature_species.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/winter_north.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/save_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SaveService.data = SaveData();
    SaveService.hasSave.value = false;
    SaveService.snapshot = null;
  });

  test('all animals means the existing six befriendable woods creatures', () {
    expect(WinterNorth.requiredFriends, creatureOrder);
    expect(creatureOrder, [
      'glowmoth',
      'vinefox',
      'stoneturtle',
      'puffcap',
      'brookling',
      'hushdeer',
    ]);
  });

  test('Frost Hollow stays closed until every creature is befriended', () {
    expect(WinterNorth.isOpen, isFalse);
    for (final id in creatureOrder.take(5)) {
      Bonds.befriend(id);
      expect(WinterNorth.isOpen, isFalse,
          reason: 'still missing friends after $id');
    }
    Bonds.befriend(creatureOrder.last);
    expect(WinterNorth.isOpen, isTrue);
  });

  test('woods north exit unlocks on the friendship gate, not the south portal',
      () {
    final tmj =
        jsonDecode(File('assets/images/maps/world.tmj').readAsStringSync())
            as Map;
    final layer = (tmj['layers'] as List)
        .firstWhere((l) => l['name'] == 'gameplay') as Map;
    final northObj = (layer['objects'] as List).cast<Map>().firstWhere((o) {
      if (o['name'] != 'mapexit') return false;
      final p = {
        for (final prop in (o['properties'] as List? ?? []))
          prop['name'] as String: prop['value'],
      };
      return p['dest'] == 'winter';
    });
    final north = {
      for (final p in (northObj['properties'] as List? ?? []))
        p['name'] as String: p['value'],
    };
    expect(north['unlock'], 'friends');
    expect(north['entry'], 'south');
    expect(north['lockedTitle'], 'FROST GATE');
    // Northeast of the 72-wide Woods: willow / watchtower corner, not the ridge.
    expect((northObj['x'] as num) / 32, greaterThan(56));
  });

  Map<String, dynamic> tileProps(Map tile) => {
        for (final p in (tile['properties'] as List? ?? []))
          p['name'] as String: p['value'],
      };

  bool tileCollides(Map tile) {
    final objs = (tile['objectgroup'] as Map?)?['objects'] as List? ?? const [];
    return objs.isNotEmpty;
  }

  bool isIce(Map<String, dynamic> props) {
    final blob = props['blob']?.toString() ?? '';
    return props['ground'] == 'water' || blob.contains('water');
  }

  test('Frost Hollow frozen pond ice is walkable', () {
    final tmj =
        jsonDecode(File('assets/images/maps/world7.tmj').readAsStringSync())
            as Map;
    final winter = (tmj['tilesets'] as List)
        .cast<Map>()
        .firstWhere((t) => t['name'] == 'winter');
    final firstGid = winter['firstgid'] as int;
    final tiles = {
      for (final t in (winter['tiles'] as List).cast<Map>()) t['id'] as int: t,
    };
    final ground = (tmj['layers'] as List)
        .cast<Map>()
        .firstWhere((l) => l['name'] == 'ground');
    final propsLayer = (tmj['layers'] as List)
        .cast<Map>()
        .firstWhere((l) => l['name'] == 'props');
    final w = tmj['width'] as int;
    final h = tmj['height'] as int;
    final data = (ground['data'] as List).cast<num>();
    final propData = (propsLayer['data'] as List).cast<num>();

    var ice = 0;
    var forestWalls = 0;
    var solidProps = 0;
    for (var i = 0; i < w * h; i++) {
      final gid = data[i].toInt();
      if (gid > 0) {
        final tile = tiles[gid - firstGid];
        if (tile != null) {
          final props = tileProps(tile);
          if (isIce(props)) {
            ice++;
            expect(tileCollides(tile), isFalse,
                reason: 'ice tile ${tile['id']} at ${i % w},${i ~/ w}');
          }
          if (props['ground'] == 'forest' || props['blob'] == 'grass-forest') {
            // Tile 112 is the all-snow grass-forest fringe; every denser wall stays solid.
            if (tile['id'] == 112) {
              expect(tileCollides(tile), isFalse);
            } else {
              forestWalls++;
              expect(tileCollides(tile), isTrue,
                  reason: 'forest tile ${tile['id']} at ${i % w},${i ~/ w}');
            }
          }
        }
      }
      final pgid = propData[i].toInt();
      if (pgid > 0) {
        final tile = tiles[pgid - firstGid];
        if (tile != null && tileCollides(tile)) solidProps++;
      }
    }
    expect(ice, greaterThan(8),
        reason: 'Frost Hollow should still have a frozen pond');
    expect(forestWalls, greaterThan(0));
    expect(solidProps, greaterThan(0), reason: 'trees and rocks stay solid');

    // Map-edge forest walls stay blocked.
    expect(tileCollides(tiles[data[0].toInt() - firstGid]!), isTrue);
    expect(tileCollides(tiles[data[w - 1].toInt() - firstGid]!), isTrue);
  });

  test('Frost Hollow memory shard sits on the frozen pond', () {
    final tmj =
        jsonDecode(File('assets/images/maps/world7.tmj').readAsStringSync())
            as Map;
    final winter = (tmj['tilesets'] as List)
        .cast<Map>()
        .firstWhere((t) => t['name'] == 'winter');
    final firstGid = winter['firstgid'] as int;
    final tiles = {
      for (final t in (winter['tiles'] as List).cast<Map>()) t['id'] as int: t,
    };
    final ground = (tmj['layers'] as List)
        .cast<Map>()
        .firstWhere((l) => l['name'] == 'ground');
    final w = tmj['width'] as int;
    final data = (ground['data'] as List).cast<num>();
    final layer = (tmj['layers'] as List)
        .firstWhere((l) => l['name'] == 'gameplay') as Map;
    final shards = (layer['objects'] as List)
        .cast<Map>()
        .where((o) => o['name'] == 'fragment')
        .toList();
    expect(shards, hasLength(2));
    final shard = shards.singleWhere((o) {
      final props = {
        for (final p in (o['properties'] as List? ?? []))
          p['name'] as String: p['value'],
      };
      return props['memory'] != 6;
    });
    final cx = ((shard['x'] as num) + (shard['width'] as num) / 2) / 32;
    final cy = ((shard['y'] as num) + (shard['height'] as num) / 2) / 32;
    final tx = cx.floor();
    final ty = cy.floor();
    final gid = data[ty * w + tx].toInt();
    final tile = tiles[gid - firstGid]!;
    final props = tileProps(tile);
    expect(isIce(props), isTrue, reason: 'shard should sit on ice at $tx,$ty');
    expect(tileCollides(tile), isFalse);
    // Pickup ids persist like other map fragments: world7:fragment:<x>_<y>
    expect(
        'world7:fragment:${(shard['x'] as num).round()}_${(shard['y'] as num).round()}',
        'world7:fragment:490_474');

    final ridge = shards.singleWhere((o) {
      final props = {
        for (final p in (o['properties'] as List? ?? []))
          p['name'] as String: p['value'],
      };
      return props['memory'] == 6;
    });
    final rcx = ((ridge['x'] as num) + (ridge['width'] as num) / 2) / 32;
    final rcy = ((ridge['y'] as num) + (ridge['height'] as num) / 2) / 32;
    expect(rcx, closeTo(32.4, 0.05));
    expect(rcy, closeTo(12.2, 0.05));
    final rgid = data[rcy.floor() * w + rcx.floor()].toInt();
    final rtile = tiles[rgid - firstGid]!;
    expect(tileCollides(rtile), isFalse,
        reason: 'ridge shard should sit on walkable snow');
    expect(
        'world7:fragment:${(ridge['x'] as num).round()}_${(ridge['y'] as num).round()}',
        'world7:fragment:1028_381');
  });

  test('Whispering Woods pond water still blocks walking', () {
    final tmj =
        jsonDecode(File('assets/images/maps/world.tmj').readAsStringSync())
            as Map;
    final woods = (tmj['tilesets'] as List)
        .cast<Map>()
        .firstWhere((t) => t['name'] == 'woods');
    final water =
        (woods['tiles'] as List).cast<Map>().firstWhere((t) => t['id'] == 12);
    expect(tileProps(water)['ground'], 'water');
    expect(tileCollides(water), isTrue);
  });

  testWidgets(
      'Frost Hollow lantern is a hard snowy woods lantern; woods art stays',
      (tester) async {
    await tester.runAsync(() async {
      Future<(int, int, Uint8List)> rgba(String path) async {
        final codec =
            await ui.instantiateImageCodec(File(path).readAsBytesSync());
        final image = (await codec.getNextFrame()).image;
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        return (image.width, image.height, data!.buffer.asUint8List());
      }

      Uint8List tile(int width, Uint8List px, int id) {
        const frame = 32;
        const cols = 16;
        final ox = (id % cols) * frame;
        final oy = (id ~/ cols) * frame;
        final out = Uint8List(frame * frame * 4);
        for (var y = 0; y < frame; y++) {
          for (var x = 0; x < frame; x++) {
            final src = ((oy + y) * width + ox + x) * 4;
            final dst = (y * frame + x) * 4;
            out.setRange(dst, dst + 4, px, src);
          }
        }
        return out;
      }

      final (lw, lh, lantern) = await rgba('tools/tilesets/winter_lantern.png');
      expect(lw, 32);
      expect(lh, 32);
      var snowCap = 0;
      var snowBase = 0;
      var icyGlass = 0;
      for (var i = 0; i < lantern.length; i += 4) {
        final a = lantern[i + 3];
        expect(a == 0 || a == 255, isTrue, reason: 'binary alpha');
        if (a == 0) continue;
        final r = lantern[i];
        final g = lantern[i + 1];
        final b = lantern[i + 2];
        final y = (i ~/ 4) ~/ 32;
        if (y <= 5 && r > 190 && g > 190 && b > 200) snowCap++;
        if (y >= 27 && r > 190 && g > 190 && b > 200) snowBase++;
        if (b > r + 30 && g > r + 20) icyGlass++;
      }
      expect(snowCap, greaterThan(8), reason: 'snow cap on the lantern roof');
      expect(snowBase, greaterThan(8), reason: 'snow drifts at the base');
      expect(icyGlass, greaterThan(8), reason: 'icy glass highlights');

      final (ww, _, woodsPx) = await rgba('tools/tilesets/woods.png');
      final (nw, _, winterPx) = await rgba('tools/tilesets/winter.png');
      final woodsLantern = tile(ww, woodsPx, 204);
      final winterLantern = tile(nw, winterPx, 204);
      expect(winterLantern, lantern,
          reason: 'winter sheet stamps winter_lantern.png');
      expect(winterLantern, isNot(equals(woodsLantern)));

      var woodsSnow = 0;
      for (var i = 0; i < woodsLantern.length; i += 4) {
        if (woodsLantern[i + 3] == 0) continue;
        if (woodsLantern[i] > 190 &&
            woodsLantern[i + 1] > 190 &&
            woodsLantern[i + 2] > 200) {
          woodsSnow++;
        }
      }
      expect(woodsSnow, lessThan(4),
          reason: 'outdoor forest lantern stays unsnowed');

      final (aw, _, assetPx) =
          await rgba('assets/images/maps/tilesets/winter.png');
      expect(tile(aw, assetPx, 204), lantern);
    });
  });
}
