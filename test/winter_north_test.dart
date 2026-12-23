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
}
