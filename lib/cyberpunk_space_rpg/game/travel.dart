import 'game_state.dart';

/// A warp destination shown in the portal travel menu.
class TravelDest {
  final int level;
  final String title;
  final String blurb;
  final String regionId;

  const TravelDest({
    required this.level,
    required this.title,
    required this.blurb,
    required this.regionId,
  });
}

/// Shared travel network: portals offer a clear forward path plus quieter returns.
/// Adjacent maps also use [MapEdgeExit] — walk off the border instead of a warp pad.
class Travel {
  Travel._();

  /// Side of the *destination* map to spawn on after an edge exit
  /// (`north` / `south` / `east` / `west`). Cleared by [_PlayerSpawn].
  static String? pendingSpawnEntry;

  /// Dest level queued by [MapEdgeExit]; consumed by the `edgeTravel` overlay.
  static int? pendingEdgeLevel;

  /// Queue a seamless walk-off transition (no portal menu).
  static void requestEdge(int destLevel, {required String entrySide}) {
    pendingSpawnEntry = entrySide;
    pendingEdgeLevel = destLevel;
  }

  static String? takePendingEntry() {
    final s = pendingSpawnEntry;
    pendingSpawnEntry = null;
    return s;
  }

  static int? takePendingEdgeLevel() {
    final l = pendingEdgeLevel;
    pendingEdgeLevel = null;
    return l;
  }

  static const List<TravelDest> all = [
    TravelDest(
      level: 1,
      title: 'Whispering Woods',
      blurb: 'Gaia\'s glade — first light before the breach.',
      regionId: 'woods',
    ),
    TravelDest(
      level: 2,
      title: 'The City',
      blurb: 'Neon streets, tea steam, and a UEC checkpoint.',
      regionId: 'city',
    ),
    TravelDest(
      level: 5,
      title: 'Lantern Town',
      blurb: 'Quiet market alleys — Mira trades glimmer for gear.',
      regionId: 'town',
    ),
    TravelDest(
      level: 6,
      title: 'Canal Works',
      blurb: 'Elias buys and sells trashed scrap · oil pans · east to City.',
      regionId: 'works',
    ),
    TravelDest(
      level: 7,
      title: 'Frost Hollow',
      blurb: 'Winter north of the Woods · opens when every woods animal is a friend.',
      regionId: 'winter',
    ),
    TravelDest(
      level: 3,
      title: 'The Ruins',
      blurb: 'Dead neon districts on the road to the Core.',
      regionId: 'ruins',
    ),
    TravelDest(
      level: 4,
      title: 'Gaia\'s Core',
      blurb: 'Sacred chamber beneath the ruins. The Record waits.',
      regionId: 'core',
    ),
  ];

  static void markVisited(int level) {
    final region = GameState.regionIds[level];
    if (region == null || region.isEmpty) return;
    GameState.markRegionVisited(region);
  }

  /// Story-forward level from [fromLevel], if any (side hubs excluded).
  static int? storyNextLevel(int fromLevel) {
    switch (fromLevel) {
      case 1:
        return 2;
      case 2:
        return 3;
      case 3:
        return 4;
      case 5:
        return 2; // leave town → city
      case 6:
        return 2; // leave works → city
      case 7:
        return 1; // leave winter → woods
      default:
        return null;
    }
  }

  /// Destinations the player may travel to (excluding [fromLevel]).
  static List<TravelDest> availableFrom(int fromLevel) {
    final unlocked = GameState.portalUnlocked.value;
    return all.where((d) {
      if (d.level == fromLevel) return false;
      // Return travel to anywhere already visited.
      if (GameState.hasVisitedRegion(d.regionId)) return true;
      // First-time story / side unlocks.
      if (d.level == 1) return true; // woods is always a home return
      if (d.level == 2 && fromLevel == 1 && unlocked) return true;
      if (d.level == 5 && fromLevel == 2) return true; // city → town side gate
      if (d.level == 6 && fromLevel == 2) return true; // city → canal works
      if (d.level == 3 && fromLevel == 2 && unlocked) return true;
      if (d.level == 4 && fromLevel == 3) return true;
      return false;
    }).toList();
  }

  /// Forward destination (highlighted) plus quieter return / side list.
  /// Lantern Town is never the story "continue" — it stays a side option so
  /// players who miss the Upper Street gate still see it at the south portal.
  static ({TravelDest? continueTo, List<TravelDest> returns}) menuFrom(int fromLevel) {
    final available = availableFrom(fromLevel);

    final nextId = storyNextLevel(fromLevel);
    TravelDest? cont;
    if (nextId != null) {
      for (final d in available) {
        if (d.level == nextId) {
          cont = d;
          break;
        }
      }
    }
    final returns = [
      for (final d in available)
        if (d.level != cont?.level) d,
    ];
    // Prefer side hubs near the top of return destinations from the city.
    if (fromLevel == 2) {
      returns.sort((a, b) {
        int rank(int level) => switch (level) { 5 => 0, 6 => 1, _ => 2 };
        return rank(a.level).compareTo(rank(b.level));
      });
    }
    return (continueTo: cont, returns: returns);
  }

  /// Whether the portal on [level] should open (story unlock or return options).
  static bool portalUsable(int level) {
    if (GameState.portalUnlocked.value) return true;
    return availableFrom(level).isNotEmpty;
  }

  static TravelDest? byLevel(int level) {
    for (final d in all) {
      if (d.level == level) return d;
    }
    return null;
  }

  static String mapIdFor(int level) => GameState.mapIds[level]!;
}
