import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Layout pass #26 moved the roads, not the travel API: every edge exit must
/// stay on the same side of its map, lead to the same place, and land on an
/// arrival pad that exists on the far side.
void main() {
  List<Map> objects(String map) {
    final tmj = jsonDecode(File('assets/images/maps/$map.tmj').readAsStringSync()) as Map;
    final layer = (tmj['layers'] as List).firstWhere((l) => l['name'] == 'gameplay') as Map;
    return (layer['objects'] as List).cast<Map>();
  }

  Map<String, dynamic> props(Map o) =>
      {for (final p in (o['properties'] as List? ?? [])) p['name'] as String: p['value']};

  String sideOf(String map, Map o) {
    final tmj = jsonDecode(File('assets/images/maps/$map.tmj').readAsStringSync()) as Map;
    final w = (tmj['width'] as int) * 32.0, h = (tmj['height'] as int) * 32.0;
    final x = (o['x'] as num).toDouble(), y = (o['y'] as num).toDouble();
    if (y <= 0) return 'north';
    if (x <= 0) return 'west';
    if (y + (o['height'] as num) >= h) return 'south';
    if (x + (o['width'] as num) >= w) return 'east';
    return 'inside';
  }

  const files = {
    'woods': 'world',
    'city': 'world2',
    'ruins': 'world3',
    'town': 'world5',
    'works': 'world6',
    'winter': 'world7',
  };
  // map -> {exit side: (dest, entry side on dest)}
  const expected = {
    'world': {
      'south': ('city', 'north'),
      'north': ('winter', 'south'),
    },
    'world2': {
      'north': ('woods', 'south'),
      'south': ('ruins', 'north'),
      'east': ('town', 'west'),
      'west': ('works', 'east'),
    },
    'world5': {'west': ('city', 'east')},
    'world6': {'east': ('city', 'west')},
    'world3': {'north': ('city', 'south')},
    'world7': {'south': ('woods', 'north')},
  };

  for (final MapEntry(key: map, value: exits) in expected.entries) {
    test('$map edge exits keep their sides and destinations', () {
      final found = {
        for (final o in objects(map).where((o) => o['name'] == 'mapexit'))
          sideOf(map, o): (props(o)['dest'] as String, props(o)['entry'] as String),
      };
      expect(found, exits);
      for (final (dest, entry) in exits.values) {
        final pads = objects(files[dest]!).where((o) => o['name'] == 'entry').map((o) => props(o)['side']);
        expect(pads, contains(entry), reason: '$dest needs an arrival pad for $entry');
      }
    });
  }

  // Walk-on pads must stay on the tile layer (not dynamicAbove) or they
  // Y-sort over Kaela. junkyard renames portal_hexpad → crane_pad.
  test('world6 crane_pad tiles are not dynamicAbove', () {
    final tmj = jsonDecode(File('assets/images/maps/world6.tmj').readAsStringSync()) as Map;
    final tiles = ((tmj['tilesets'] as List).first as Map)['tiles'] as List;
    final crane = tiles.where((t) {
      final props = {
        for (final p in ((t as Map)['properties'] as List? ?? []))
          p['name'] as String: p['value'],
      };
      return props['prop'] == 'crane_pad';
    }).toList();
    expect(crane, isNotEmpty);
    for (final t in crane) {
      expect((t as Map)['type'], isNot(equals('dynamicAbove')),
          reason: 'crane_pad tile ${t['id']} must stay under Kaela');
    }
  });
}
