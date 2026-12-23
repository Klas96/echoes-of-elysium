import 'dart:convert';
import 'dart:io';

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
      expect(WinterNorth.isOpen, isFalse, reason: 'still missing friends after $id');
    }
    Bonds.befriend(creatureOrder.last);
    expect(WinterNorth.isOpen, isTrue);
  });

  test('woods north exit unlocks on the friendship gate, not the south portal', () {
    final tmj = jsonDecode(File('assets/images/maps/world.tmj').readAsStringSync()) as Map;
    final layer = (tmj['layers'] as List).firstWhere((l) => l['name'] == 'gameplay') as Map;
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
    final tmj = jsonDecode(File('assets/images/maps/world7.tmj').readAsStringSync()) as Map;
    final winter = (tmj['tilesets'] as List).cast<Map>().firstWhere((t) => t['name'] == 'winter');
    final firstGid = winter['firstgid'] as int;
    final tiles = {
      for (final t in (winter['tiles'] as List).cast<Map>()) t['id'] as int: t,
    };
    final ground = (tmj['layers'] as List).cast<Map>().firstWhere((l) => l['name'] == 'ground');
    final propsLayer = (tmj['layers'] as List).cast<Map>().firstWhere((l) => l['name'] == 'props');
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
            expect(tileCollides(tile), isFalse, reason: 'ice tile ${tile['id']} at ${i % w},${i ~/ w}');
          }
          if (props['ground'] == 'forest' || props['blob'] == 'grass-forest') {
            // Tile 112 is the all-snow grass-forest fringe; every denser wall stays solid.
            if (tile['id'] == 112) {
              expect(tileCollides(tile), isFalse);
            } else {
              forestWalls++;
              expect(tileCollides(tile), isTrue, reason: 'forest tile ${tile['id']} at ${i % w},${i ~/ w}');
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
    expect(ice, greaterThan(8), reason: 'Frost Hollow should still have a frozen pond');
    expect(forestWalls, greaterThan(0));
    expect(solidProps, greaterThan(0), reason: 'trees and rocks stay solid');

    // Map-edge forest walls stay blocked.
    expect(tileCollides(tiles[data[0].toInt() - firstGid]!), isTrue);
    expect(tileCollides(tiles[data[w - 1].toInt() - firstGid]!), isTrue);
  });

  test('Frost Hollow memory shard sits on the frozen pond', () {
    final tmj = jsonDecode(File('assets/images/maps/world7.tmj').readAsStringSync()) as Map;
    final winter = (tmj['tilesets'] as List).cast<Map>().firstWhere((t) => t['name'] == 'winter');
    final firstGid = winter['firstgid'] as int;
    final tiles = {
      for (final t in (winter['tiles'] as List).cast<Map>()) t['id'] as int: t,
    };
    final ground = (tmj['layers'] as List).cast<Map>().firstWhere((l) => l['name'] == 'ground');
    final w = tmj['width'] as int;
    final data = (ground['data'] as List).cast<num>();
    final layer = (tmj['layers'] as List).firstWhere((l) => l['name'] == 'gameplay') as Map;
    final shards = (layer['objects'] as List).cast<Map>().where((o) => o['name'] == 'fragment').toList();
    expect(shards, hasLength(1));
    final shard = shards.single;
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
    expect('world7:fragment:${(shard['x'] as num).round()}_${(shard['y'] as num).round()}',
        'world7:fragment:490_474');
  });

  test('Whispering Woods pond water still blocks walking', () {
    final tmj = jsonDecode(File('assets/images/maps/world.tmj').readAsStringSync()) as Map;
    final woods = (tmj['tilesets'] as List).cast<Map>().firstWhere((t) => t['name'] == 'woods');
    final water = (woods['tiles'] as List).cast<Map>().firstWhere((t) => t['id'] == 12);
    expect(tileProps(water)['ground'], 'water');
    expect(tileCollides(water), isTrue);
  });

  test('winter lantern sheet differs from the woods lantern, woods art stays', () {
    final woods = File('tools/tilesets/woods.png').readAsBytesSync();
    final winter = File('tools/tilesets/winter.png').readAsBytesSync();
    expect(winter, isNot(equals(woods)));
    expect(File('tools/tilesets/winter_lantern.png').existsSync(), isTrue);
    expect(File('assets/images/maps/tilesets/winter.png').existsSync(), isTrue);
  });
}
