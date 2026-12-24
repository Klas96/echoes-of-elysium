import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../components/custom_player.dart';
import '../creatures/bonds.dart';
import '../creatures/gates.dart';
import '../creatures/region_gates.dart';
import 'adventure.dart';
import 'game_state.dart';
import 'memories.dart';
import 'save_service.dart';

/// One pin on the menu area map. Coordinates are world pixels (object centre).
@immutable
class AreaMapMarker {
  final String id;
  final String label;
  final double x;
  final double y;
  final bool done;

  const AreaMapMarker({
    required this.id,
    required this.label,
    required this.x,
    required this.y,
    this.done = false,
  });
}

/// Walk/block silhouette of the current Tiled map, used by the menu map.
class AreaMapLayout {
  final String mapId;
  final int cols;
  final int rows;
  final double tile;
  final List<bool> blocked;
  final double spawnX;
  final double spawnY;

  const AreaMapLayout({
    required this.mapId,
    required this.cols,
    required this.rows,
    required this.tile,
    required this.blocked,
    required this.spawnX,
    required this.spawnY,
  });

  double get worldWidth => cols * tile;
  double get worldHeight => rows * tile;

  bool isBlocked(int tx, int ty) {
    if (tx < 0 || ty < 0 || tx >= cols || ty >= rows) return true;
    return blocked[ty * cols + tx];
  }

  static final _cache = <String, AreaMapLayout>{};

  /// Test seam: skip asset IO and paint this silhouette.
  @visibleForTesting
  static AreaMapLayout? debugLayout;

  /// Load and cache `assets/images/maps/<mapId>.tmj`.
  static Future<AreaMapLayout> load(String mapId) async {
    final injected = debugLayout;
    if (injected != null && injected.mapId == mapId) return injected;
    final hit = _cache[mapId];
    if (hit != null) return hit;
    final raw = await rootBundle.loadString('assets/images/maps/$mapId.tmj');
    final layout = fromTmj(jsonDecode(raw) as Map<String, dynamic>, mapId: mapId);
    _cache[mapId] = layout;
    return layout;
  }

  /// Parse a Tiled JSON map into a tile silhouette.
  ///
  /// A tile is blocked when the ground is empty (void) or its tileset entry
  /// carries a collision object. Props are ignored so the schematic stays
  /// readable at menu size.
  static AreaMapLayout fromTmj(Map<String, dynamic> data, {required String mapId}) {
    final cols = (data['width'] as num?)?.toInt() ?? 0;
    final rows = (data['height'] as num?)?.toInt() ?? 0;
    final tile = (data['tilewidth'] as num?)?.toDouble() ?? 32;
    final coll = <int>{};
    for (final ts in (data['tilesets'] as List? ?? const [])) {
      if (ts is! Map) continue;
      final firstGid = (ts['firstgid'] as num?)?.toInt() ?? 1;
      for (final t in (ts['tiles'] as List? ?? const [])) {
        if (t is! Map) continue;
        final id = (t['id'] as num?)?.toInt();
        if (id == null) continue;
        final objs = t['objectgroup'] is Map
            ? (t['objectgroup'] as Map)['objects'] as List? ?? const []
            : const [];
        var solid = false;
        for (final o in objs) {
          if (o is! Map) continue;
          final w = (o['width'] as num?)?.toDouble() ?? 0;
          final h = (o['height'] as num?)?.toDouble() ?? 0;
          if (w > 0 && h > 0) {
            solid = true;
            break;
          }
        }
        if (solid) coll.add(firstGid + id);
      }
    }

    final blocked = List<bool>.filled(cols * rows, false);
    List? ground;
    for (final layer in (data['layers'] as List? ?? const [])) {
      if (layer is Map && layer['type'] == 'tilelayer' && layer['name'] == 'ground') {
        ground = layer['data'] as List?;
        break;
      }
    }
    if (ground != null) {
      for (var i = 0; i < blocked.length && i < ground.length; i++) {
        final gid = ((ground[i] as num?)?.toInt() ?? 0) & 0x1FFFFFFF;
        blocked[i] = gid == 0 || coll.contains(gid);
      }
    }

    var spawnX = tile;
    var spawnY = tile;
    for (final layer in (data['layers'] as List? ?? const [])) {
      if (layer is! Map || layer['type'] != 'objectgroup') continue;
      for (final o in (layer['objects'] as List? ?? const [])) {
        if (o is! Map || o['name'] != 'spawn') continue;
        spawnX = ((o['x'] as num?)?.toDouble() ?? 0) +
            ((o['width'] as num?)?.toDouble() ?? tile) / 2;
        spawnY = ((o['y'] as num?)?.toDouble() ?? 0) +
            ((o['height'] as num?)?.toDouble() ?? tile) / 2;
      }
    }

    return AreaMapLayout(
      mapId: mapId,
      cols: cols,
      rows: rows,
      tile: tile,
      blocked: blocked,
      spawnX: spawnX,
      spawnY: spawnY,
    );
  }

  /// Test seam: drop cached maps between cases.
  @visibleForTesting
  static void debugClearCache() {
    _cache.clear();
    debugLayout = null;
  }
}

/// Main-story pins for the map currently on screen. Side jobs stay off.
class AreaObjectives {
  AreaObjectives._();

  static const jobMarkerIds = {
    'drone_nest',
    'moonflower_draft',
    'friendship_ring',
    'city_east_nest',
    'city_west_cache',
    'city_se_patrol',
    'ruins_shrine_waymarker',
    'core_console_reading',
    'courier_pack',
    'woods_nest',
    'woods_moonflower',
    'job_board',
  };

  static String currentMapId() {
    final saved = SaveService.data.mapId;
    if (GameState.mapIds.containsValue(saved)) return saved;
    final level = GameState.level;
    return GameState.mapIds[level] ?? 'world';
  }

  /// Player body centre in world px, falling back to the last save / spawn.
  static ({double x, double y}) playerWorld({
    required double spawnX,
    required double spawnY,
  }) {
    final live = CustomPlayer.current;
    if (live != null && live.isMounted) {
      return (x: live.position.x + 16, y: live.position.y + 16);
    }
    final saved = SaveService.data.player;
    if (saved != null) {
      return (x: saved.x + 16, y: saved.y + 16);
    }
    return (x: spawnX, y: spawnY);
  }

  static List<AreaMapMarker> forCurrentArea() => forMap(currentMapId());

  static List<AreaMapMarker> forMap(String mapId) {
    final d = SaveService.data;
    bool talked(String npc) => d.flag('talked:$npc');
    bool took(String id) => d.collected.contains(id);

    switch (mapId) {
      case 'world':
        return [
          AreaMapMarker(
            id: 'gaia',
            label: 'GAIA',
            x: 352,
            y: 256,
            done: talked('gaia'),
          ),
          AreaMapMarker(
            id: 'asha',
            label: 'ASHA',
            x: 768,
            y: 1056,
            done: talked('asha') || Gates.goalSet('woods'),
          ),
          AreaMapMarker(
            id: 'glowmoth',
            label: 'GLOWMOTH',
            x: 1360,
            y: 400,
            done: Bonds.isBefriended('glowmoth'),
          ),
          AreaMapMarker(
            id: 'vinefox',
            label: 'VINE FOX',
            x: 1520,
            y: 656,
            done: Bonds.isBefriended('vinefox'),
          ),
          AreaMapMarker(
            id: 'stoneturtle',
            label: 'TURTLE',
            x: 1808,
            y: 240,
            done: Bonds.isBefriended('stoneturtle'),
          ),
          AreaMapMarker(
            id: 'grotto',
            label: 'GROTTO',
            x: 1200,
            y: 384,
            done: took(woodsPondFragment),
          ),
          AreaMapMarker(
            id: 'grove',
            label: 'EAST GROVE',
            x: 1632,
            y: 944,
            done: took(woodsGroveFragment),
          ),
          AreaMapMarker(
            id: 'boulder',
            label: 'BOULDER',
            x: 1328,
            y: 1632,
            done: Gates.isOpen('woods_boulder'),
          ),
          const AreaMapMarker(
            id: 'city_road',
            label: 'CITY ROAD',
            x: 1360,
            y: 1696,
          ),
        ];
      case 'world2':
        final markers = <AreaMapMarker>[
          AreaMapMarker(
            id: 'echo7',
            label: 'ECHO-7',
            x: 192,
            y: 528,
            done: talked('echo7'),
          ),
          AreaMapMarker(
            id: 'archivist',
            label: 'ARCHIVIST',
            x: 848,
            y: 592,
            done: talked('archivist') && d.flag('sentinelDefeated'),
          ),
          AreaMapMarker(
            id: 'voss',
            label: 'VOSS',
            x: 624,
            y: 1232,
            done: talked('voss'),
          ),
          AreaMapMarker(
            id: 'sentinel',
            label: 'SENTINEL',
            x: 848,
            y: 1024,
            done: d.flag('sentinelDefeated'),
          ),
          AreaMapMarker(
            id: 'south_road',
            label: 'SOUTH ROAD',
            x: 848,
            y: 1376,
            done: GameState.citySouthOpen,
          ),
        ];
        if (!Adventure.openedArchive &&
            (Bonds.hasItem('archive_seal') ||
                Bonds.usedItem('archive_seal') ||
                Adventure.hasClue('archivist_seal'))) {
          markers.add(const AreaMapMarker(
            id: 'archive',
            label: 'ARCHIVE',
            x: 1040,
            y: 624,
          ));
        }
        return markers;
      case 'world3':
        final hasKey = Bonds.hasItem('ruins_gate_key') ||
            Bonds.usedItem('ruins_gate_key') ||
            d.flag('ruins_gate_open');
        return [
          const AreaMapMarker(
            id: 'clearing',
            label: 'CLEARING',
            x: 512,
            y: 608,
          ),
          AreaMapMarker(
            id: 'keystone',
            label: 'KEYSTONE',
            x: 1264,
            y: 208,
            done: hasKey,
          ),
          AreaMapMarker(
            id: 'se_gate',
            label: 'SE GATE',
            x: 1200,
            y: 1016,
            done: d.flag('ruins_gate_open'),
          ),
          AreaMapMarker(
            id: 'core_portal',
            label: 'CORE',
            x: 1264,
            y: 1264,
            done: d.flag('ruins_gate_open'),
          ),
        ];
      case 'world4':
        return [
          AreaMapMarker(
            id: 'gaia',
            label: 'GAIA',
            x: 480,
            y: 640,
            done: GameState.portalUnlocked.value,
          ),
          AreaMapMarker(
            id: 'core_record',
            label: 'CORE RECORD',
            x: 480,
            y: 960,
            done: d.flag('portalUnlocked:world4'),
          ),
        ];
      case 'world5':
        return const [
          AreaMapMarker(id: 'mira', label: 'MIRA', x: 320, y: 432),
          AreaMapMarker(id: 'west_road', label: 'CITY ROAD', x: 32, y: 432),
        ];
      case 'world6':
        return const [
          AreaMapMarker(id: 'elias', label: 'ELIAS', x: 720, y: 816),
          AreaMapMarker(id: 'east_road', label: 'CITY ROAD', x: 1376, y: 528),
        ];
      case 'world7':
        return [
          AreaMapMarker(
            id: 'ice_shard',
            label: 'ICE SHARD',
            x: 499,
            y: 483,
            done: took('world7:fragment:490_474'),
          ),
          AreaMapMarker(
            id: 'ridge_shard',
            label: 'RIDGE SHARD',
            x: 1037,
            y: 390,
            done: took('world7:fragment:1028_381') ||
                Memories.has(Memories.frostMemory),
          ),
          const AreaMapMarker(
            id: 'south_path',
            label: 'WOODS PATH',
            x: 784,
            y: 1120,
          ),
        ];
      default:
        return const [];
    }
  }
}
