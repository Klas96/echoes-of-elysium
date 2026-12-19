import 'dart:convert';
import 'dart:io';

import 'package:bonfire/bonfire.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/bonds.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/creature_species.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/friendship_stones.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/interaction.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/adventure.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/progression.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/quests.dart';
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

  List<Map<String, dynamic>> objects(String name) {
    final tmj = jsonDecode(File('assets/images/maps/world.tmj').readAsStringSync()) as Map;
    final layer = (tmj['layers'] as List).firstWhere((l) => l['name'] == 'gameplay') as Map;
    return [
      for (final o in (layer['objects'] as List).cast<Map>())
        if (o['name'] == name)
          {
            ...o,
            'props': {
              for (final p in (o['properties'] as List? ?? []))
                p['name'] as String: p['value'],
            },
          },
    ];
  }

  group('woods friendship stone ring', () {
    test('map has six satellite stones + one monolith around ~27,20', () {
      final stones = objects('friendshipstone');
      final mono = objects('friendshipmonolith');
      expect(stones, hasLength(6));
      expect(mono, hasLength(1));

      final indices = stones.map((o) => o['props']['index'] as int).toList()..sort();
      expect(indices, [0, 1, 2, 3, 4, 5]);

      // Monolith footprint covers the crossroads tile (27,20) and the cell above.
      final m = mono.single;
      final mx = (m['x'] as num) / 32;
      final my = (m['y'] as num) / 32;
      final mw = (m['width'] as num) / 32;
      final mh = (m['height'] as num) / 32;
      expect(mx, 27);
      expect(my, 19);
      expect(mw, 1);
      expect(mh, 2);

      // Art is on friendshipstone objects (NightTilesets) — no atlas stamps.
      final positions = {
        for (final o in stones)
          ((o['x'] as num) / 32, (o['y'] as num) / 32),
      };
      expect(positions, {
        (27.0, 16.0),
        (30.0, 17.0),
        (30.0, 22.0),
        (27.0, 23.0),
        (24.0, 22.0),
        (24.0, 17.0),
      });

      final tmj = jsonDecode(File('assets/images/maps/world.tmj').readAsStringSync()) as Map;
      final ts = (tmj['tilesets'] as List).first as Map;
      final first = ts['firstgid'] as int;
      final stoneTid = {
        for (final t in (ts['tiles'] as List).cast<Map>())
          if ({
                for (final p in (t['properties'] as List? ?? []))
                  p['name'] as String: p['value'],
              }['prop'] ==
              'standing_stone')
            t['id'] as int,
      }.single;
      final props = (tmj['layers'] as List).firstWhere((l) => l['name'] == 'props') as Map;
      final w = props['width'] as int;
      final h = props['height'] as int;
      final data = (props['data'] as List).cast<int>();
      final want = stoneTid + first;
      final atlasLeft = <(int, int)>[];
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (data[y * w + x] == want) atlasLeft.add((x, y));
        }
      }
      expect(atlasLeft, isEmpty);
    });

    test('stone 0 is glowmoth; mapping follows creatureOrder not befriend order', () {
      expect(friendshipStoneCreature(0), 'glowmoth');
      expect(creatureOrder[0], 'glowmoth');
      for (var i = 0; i < creatureOrder.length; i++) {
        expect(friendshipStoneCreature(i), creatureOrder[i]);
      }

      // Vine fox first → only NE (index 1), not north (0).
      Bonds.befriend('vinefox');
      expect(friendshipStoneLit(0), isFalse);
      expect(friendshipStoneLit(1), isTrue);
      expect(friendshipStonesLitCount(), 1);
    });

    test('stones light one-per-animal; monolith needs all six', () {
      expect(friendshipStonesLitCount(), 0);
      expect(friendshipMonolithLit(), isFalse);
      for (var i = 0; i < creatureOrder.length; i++) {
        expect(friendshipStoneLit(i), isFalse);
      }

      Bonds.befriend('glowmoth');
      expect(friendshipStoneLit(0), isTrue);
      expect(friendshipStonesLitCount(), 1);
      expect(friendshipMonolithLit(), isFalse);

      Bonds.befriend('vinefox');
      Bonds.befriend('stoneturtle');
      expect(friendshipStonesLitCount(), 3);
      expect(friendshipStoneLit(1), isTrue);
      expect(friendshipStoneLit(2), isTrue);
      expect(friendshipStoneLit(3), isFalse);

      for (final id in creatureOrder) {
        Bonds.befriend(id);
      }
      expect(friendshipStonesLitCount(), 6);
      expect(friendshipMonolithLit(), isTrue);
    });

    test('each stone has a distinct label colour', () {
      final colors = {for (var i = 0; i < 6; i++) friendshipStoneColor(i)};
      expect(colors, hasLength(6));
    });

    test('unlit + lit sprites exist; stones y-sort above the map', () {
      expect(File('assets/images/$friendshipStoneUnlitAsset').existsSync(), isTrue);
      expect(File('assets/images/$friendshipMonolithUnlitAsset').existsSync(), isTrue);
      expect(File('assets/images/obstacles/standing_stone_night.png').existsSync(), isTrue);
      expect(File('assets/images/obstacles/monolith_night.png').existsSync(), isTrue);
      expect(File('assets/images/$friendshipStoneLitAsset').existsSync(), isTrue);
      expect(File('assets/images/$friendshipMonolithLitAsset').existsSync(), isTrue);
      final stonePng = File('assets/images/$friendshipStoneLitAsset').readAsBytesSync();
      final monoPng = File('assets/images/$friendshipMonolithLitAsset').readAsBytesSync();
      // PNG signature + non-trivial size (hard-pixel sheet, not empty).
      expect(stonePng.length, greaterThan(200));
      expect(monoPng.length, greaterThan(400));

      final stone = FriendshipStone(Vector2(864, 512), Vector2.all(32), index: 0);
      final mono = FriendshipMonolith(Vector2(864, 608), Vector2(32, 64));
      expect(stone.priority, greaterThan(LayerPriority.MAP + 2));
      expect(mono.priority, greaterThan(LayerPriority.MAP + 2));
    });

    test('monolith is interactable; cold until lit, then claims the quest reward', () {
      final mono = FriendshipMonolith(Vector2(864, 608), Vector2(32, 64));
      expect(mono.canFocus, isTrue);
      expect(mono.prompt.enabled, isFalse);
      expect(mono.prompt.note, contains('0/6'));

      for (final id in creatureOrder) {
        Bonds.befriend(id);
      }
      // Mimic Bonds.revision listener without mounting.
      mono.interact();
      expect(Quests.status('friendship_ring'), QuestStatus.turnedIn);
      expect(Progression.inventory, contains('kinship_charm'));
      expect(Adventure.hasClue('friendship_ring'), isTrue);
      expect(GameToast.current.value?.title, contains('FRIENDSHIP RING'));
    });
  });
}
