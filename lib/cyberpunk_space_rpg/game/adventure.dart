import 'package:flutter/foundation.dart';

import '../creatures/bonds.dart';
import 'save_service.dart';

/// A journal clue unlocked by examining, talking, or using a key item.
@immutable
class ClueDef {
  final String id;
  final String title;
  final String body;
  final String where;

  const ClueDef({
    required this.id,
    required this.title,
    required this.body,
    required this.where,
  });
}

/// Player-facing names for key items carried via Bonds (`item:<id>`).
const itemLabels = <String, String>{
  'uec_override': 'UEC Override Key',
  'archive_seal': 'Archive Seal',
  'moonflower_bloom': 'Moonflower Bloom',
  'ruins_gate_key': 'Aetherian Keystone',
  // creature bond items (obstacles.dart)
  'sweetroot': 'Sweetroot',
  'pebble': 'River Pebble',
  // Dao's daily errand (#31, interiors/room_services.dart)
  'dao_moonflower': 'Moonflower for Dao',
};

/// Key items with Designer art under `assets/images/sprites/items/`:
/// `<id>.png` 32px, `<id>_16.png`, `<id>_drop.png` and a 2-frame
/// `<id>_drop_sparkle.png` (64x32) for world pickups.
const itemsWithArt = <String>{
  'uec_override',
  'archive_seal',
  'ruins_gate_key',
  'moonflower_bloom',
  'sweetroot',
};

/// Items whose icon reuses existing world art instead of `sprites/items/`.
const _itemIconFallback = <String, String>{
  'pebble': 'assets/images/creatures/river_pebble.png',
  'dao_moonflower': 'assets/images/sprites/items/moonflower_bloom.png',
};

/// Flutter asset path of an item's icon ([small]: the 16px variant), or
/// null if the item has no art yet.
String? itemIconAsset(String? id, {bool small = false}) {
  if (id == null) return null;
  if (itemsWithArt.contains(id)) {
    return 'assets/images/sprites/items/$id${small ? '_16' : ''}.png';
  }
  return _itemIconFallback[id];
}

/// Flame image path (relative to assets/images/) of the 2-frame world-drop
/// sparkle sheet, or null if the item has none.
String? itemDropSparkle(String? id) =>
    id != null && itemsWithArt.contains(id) ? 'sprites/items/${id}_drop_sparkle.png' : null;

/// Examine hotspots that show a world prop sprite instead of a cyan dot.
/// Values are art ids under `sprites/items/<id>_drop_sparkle.png` (not
/// inventory items — quest / gated props that used to be bare examine dots).
const examineWorldArt = <String, String>{
  'woods_courier_pack': 'courier_pack',
  'woods_nest_slate': 'nest_field_slate',
  'city_west_cache': 'marked_crate',
  'city_se_slate': 'patrol_slate',
  'city_uec_terminal': 'uec_terminal',
  'ruins_se_gate': 'sealed_gate_lock',
};

/// World-drop sparkle for an examine: inventory [giveItem] art first, else
/// [examineWorldArt] for the hotspot id.
String? examineDropSparkle(String examineId, String? giveItem) {
  final fromGive = itemDropSparkle(giveItem);
  if (fromGive != null) return fromGive;
  final art = examineWorldArt[examineId];
  if (art == null) return null;
  return 'sprites/items/${art}_drop_sparkle.png';
}

/// Branching talk options shown on the last line of an [NpcDialogue].
@immutable
class DialogueChoice {
  final String label;
  final List<String> replyLines;
  final List<String> replyVoicePaths;
  final String? giveItem;
  final String? setFlag;
  final String? discoverClue;
  /// Accept this quest id on pick (giver / board jobs).
  final String? acceptQuest;
  /// Turn in this quest id on pick (must be done; item gates apply).
  final String? turnInQuest;
  /// Hide this choice once the flag is already set.
  final String? requireFlagUnset;
  /// Hide once the player already carries or has used this item.
  final String? requireNoItem;

  const DialogueChoice({
    required this.label,
    this.replyLines = const [],
    this.replyVoicePaths = const [],
    this.giveItem,
    this.setFlag,
    this.discoverClue,
    this.acceptQuest,
    this.turnInQuest,
    this.requireFlagUnset,
    this.requireNoItem,
  });

  bool get visible {
    if (requireFlagUnset != null && Adventure.flag(requireFlagUnset!)) return false;
    if (requireNoItem != null &&
        (Bonds.hasItem(requireNoItem!) || Bonds.usedItem(requireNoItem!))) {
      return false;
    }
    return true;
  }

  void apply() {
    if (giveItem != null) Bonds.giveItem(giveItem!);
    if (setFlag != null) Adventure.setFlag(setFlag!);
    if (discoverClue != null) Adventure.discover(discoverClue!);
    // acceptQuest / turnInQuest applied by dialogue / panel callers (avoids
    // adventure ↔ quests import cycle).
  }
}

/// Examine / talk / key-item adventure layer on top of [SaveService] flags.
class Adventure {
  static final revision = ValueNotifier<int>(0);

  static SaveData get _d => SaveService.data;

  static void _bump({bool now = false}) {
    revision.value++;
    Bonds.revision.value++;
    if (now) {
      SaveService.saveNow();
    } else {
      SaveService.requestAutosave();
    }
  }

  static bool flag(String key) => _d.flag(key);
  static void setFlag(String key, [bool value = true]) {
    if (_d.flag(key) == value) return;
    _d.setFlag(key, value);
    _bump();
  }

  static bool hasClue(String id) => _d.flag('clue:$id');

  /// Returns true the first time this clue is found.
  static bool discover(String id) {
    if (hasClue(id)) return false;
    _d.setFlag('clue:$id');
    _bump();
    return true;
  }

  static List<ClueDef> get found =>
      [for (final c in catalog) if (hasClue(c.id)) c];

  static ClueDef? byId(String id) {
    for (final c in catalog) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Used the override on the City UEC terminal (or has the clue).
  static bool get readUecOrders => hasClue('uec_orders') || flag('read_uec_orders');

  /// Opened the Archive Library with the seal.
  /// True once Kaela takes the First Memory Draft inside the Archive stacks
  /// (door unlock is the separate `archive_opened` flag).
  static bool get openedArchive => hasClue('archive_first_memory');

  /// Extra victory paragraphs when key clues shaped the ending.
  static String get endingCoda {
    final parts = <String>[];
    if (flag('voss_stood_down') || hasClue('voss_resignation')) {
      parts.add(
        'Voss\'s open-channel confession still hangs in the colony net: countermand, Core package, resignation. '
        'The Nest will remember that a UEC commander chose a people over his clearance — and paid for it on the record.');
    }
    if (flag('gaia_hacked_drones') || hasClue('core_drone_hack')) {
      parts.add(
        'Before the stand-down, his swarm still answered the wipe. Gaia took their code — and the Core kept its light.');
    }
    if (readUecOrders) {
      parts.add(
        'The Station Seven orders stay on your slate — not as a weapon, but as proof that fear already wrote UEC policy once.');
    }
    if (openedArchive) {
      parts.add(
        'The archive draft travels with Gaia\'s waking: each merge was a voluntary choosing, and you chose to remember their names.');
    }
    if (flag('said_trust_gaia') && flag('promised_echo')) {
      parts.add(
        'Asha\'s trust and Echo-7\'s promise both held. The living and the remembered share the same sky tonight.');
    }
    if (flag('asha_archive_ack') || hasClue('asha_on_archive')) {
      parts.add(
        'Asha\'s channel still echoes: carry the names with the hope. Voss heard a people tonight — not only a lattice.');
    }
    // Quests.turnedInCount via save flags to avoid a circular import.
    final jobs = [
      'quest:drone_nest:turned_in',
      'quest:moonflower_draft:turned_in',
      'quest:city_east_nest:turned_in',
      'quest:city_west_cache:turned_in',
      'quest:ruins_shrine_waymarker:turned_in',
      'quest:core_console_reading:turned_in',
    ].where(flag).length;
    if (jobs >= 2) {
      parts.add(
        'Lantern Town\'s errands followed you into the Core — woods trails and city alleys both. The colony still believes in small kindnesses.');
    }
    if (flag('ruins_gate_open') || hasClue('ruins_keystone')) {
      parts.add(
        'You carried the keystone through the SE gate. The Core did not open for the UEC — it opened for a living hand.');
    }
    return parts.join('\n\n');
  }

  static const catalog = <ClueDef>[
    ClueDef(
      id: 'boot_print',
      title: 'UEC Boot Print',
      body:
          'Fresh composite sole marks in the moss — patrol size. Someone from the coalition walked this trail after the rain.',
      where: 'Woods · near Asha',
    ),
    ClueDef(
      id: 'gaia_plaque',
      title: 'Weathered Plaque',
      body:
          '"We did not conquer this world. We asked to stay." Beneath, a later cut: "Bodies to soil. Minds to Gaia." — not sleep. Merge.',
      where: 'Woods · crash site',
    ),
    ClueDef(
      id: 'skiff_crash',
      title: 'Diagnostic Skiff',
      body:
          'Kaela\'s orbital diagnostic skiff. Gaia answered on the childhood neural lock mid-pass — instruments died, canopy rushed up. She woke in this wreck; Gaia was already waiting. Whether the lattice pulled her down or the channel simply fried the craft is still unclear.',
      where: 'Woods · crash site',
    ),
    ClueDef(
      id: 'aetherian_merge',
      title: 'The Merge',
      body:
          'The colony tagged Gaia as a caretaker AI. Incomplete: she is also an Aetherian upload lattice — minds that chose to take root, bodies returned to soil. The path into her was open long before any human crisis. She ran quiet in caretaker mode until Kaela\'s diagnostic skiff opened the channel — and went down in the woods.',
      where: 'Woods · Gaia',
    ),
    ClueDef(
      id: 'asha_warning',
      title: "Asha's Warning",
      body:
          'She kept a UEC override after Station Seven. Trust is not the same as certainty — she wants a way out if Gaia lies.',
      where: 'Woods · Asha',
    ),
    ClueDef(
      id: 'friendship_ring',
      title: 'Circle of Friends',
      body:
          'Six standing stones and a central monolith at the woods crossroads. When every woods creature is a friend, the ring wakes and leaves a kinship charm — an Aetherian thank-you the forest still knows how to give.',
      where: 'Woods · crossroads ring',
    ),
    ClueDef(
      id: 'override_key',
      title: 'Override Key Taken',
      body:
          'Asha handed you a single-use UEC field override. It opens coalition terminals — and could still cut a lattice signal.',
      where: 'Woods · Asha',
    ),
    ClueDef(
      id: 'echo_split',
      title: 'The Choosing',
      body:
          'Echo-7 remembers those who merged and those who did not. Every path was voluntary — the lattice was never a scare-vote.',
      where: 'City · Echo-7',
    ),
    ClueDef(
      id: 'archivist_seal',
      title: 'Archive Seal',
      body:
          'The Archivist entrusted you with the seal to the library across the avenue. Inside: Gaia\'s first written memory.',
      where: 'City · Archivist',
    ),
    ClueDef(
      id: 'city_archive_hint',
      title: 'Archive Plaque',
      body:
          'The library holds first-memory drafts — not the Core itself. Worth opening before you face Voss\'s wipe.',
      where: 'City · Archive',
    ),
    ClueDef(
      id: 'city_yard_memo',
      title: 'Scout Slate',
      body:
          'UEC scouts were ordered to avoid the archive walls. Something there still hums on Aetherian frequencies.',
      where: 'City · west yard',
    ),
    ClueDef(
      id: 'ruins_landing',
      title: 'Landing Mark',
      body:
          'Wipe paint on Aetherian stone — scratched out by a later hand. Someone already doubted the order.',
      where: 'Ruins · landing',
    ),
    ClueDef(
      id: 'ruins_ring',
      title: 'Broken Ring',
      body:
          'A cracked memory circle. The south-west shrine path feels warmer — Memory 5 waits off the main road.',
      where: 'Ruins · clearing',
    ),
    ClueDef(
      id: 'ruins_dead_end',
      title: 'Dead-End Terminal',
      body:
          'UEC noted a \"civilian anomaly\" by the shrine. The south-west dead end holds a memory fragment — worth the detour before the Core.',
      where: 'Ruins · south-west',
    ),
    ClueDef(
      id: 'station_seven',
      title: 'Station Seven',
      body:
          'Three hundred colonists went dark when a lattice woke. Voss still carries their names. That is why he hunts Gaia.',
      where: 'City · talk',
    ),
    ClueDef(
      id: 'voss_motive',
      title: "Voss's Motive",
      body:
          'He is not erasing history for sport. He is choosing the living over the dead — and he believes you will bury another colony.',
      where: 'City · Voss',
    ),
    ClueDef(
      id: 'voss_resignation',
      title: 'Open Channel · Voss',
      body:
          'UEC Command record: countermand of the Gaia wipe, Core evidence attached, commission resigned. '
          'He chose a people over his clearance — and put both on the record, knowing Earth would try him for it.',
      where: 'Core · Ending A',
    ),
    ClueDef(
      id: 'core_drone_hack',
      title: 'Core · Swarm Override',
      body:
          'At the Core, Voss\'s drones opened fire on the lattice. Gaia rewrote their code mid-volley — blue for red. '
          'Only then did he order every unit to stand down.',
      where: 'Core · Ending A',
    ),
    ClueDef(
      id: 'uec_orders',
      title: 'Field Orders · Station Seven',
      body:
          'Terminal log: "Sympathetic AI classified for erasure. Collateral risk accepted." Voss signed the follow-up quarantine. Asha\'s name is on the desertion list.',
      where: 'City · UEC terminal',
    ),
    ClueDef(
      id: 'archive_field_notes',
      title: 'Field Notes, author unknown',
      body: 'A fragment was carried south, toward the alleys where the drones now hum.',
      where: 'City · Archive Library',
    ),
    ClueDef(
      id: 'archive_first_memory',
      title: 'First Memory Draft',
      body:
          'A brittle page of names: each who chose to merge into Gaia — bodies to soil, minds to lattice. The offer was open long before any sun failed. No scare-vote. One choosing at a time.',
      where: 'City · Archive Library',
    ),
    ClueDef(
      id: 'asha_on_archive',
      title: "Asha's Channel",
      body:
          'Asha caught the Archive spike on her comms. She heard individual choosings — not panic, people who meant to become the world. She wants those names carried to the Core, where Voss only hears weapons.',
      where: 'City · Archive · Asha link',
    ),
    ClueDef(
      id: 'mira_rumour',
      title: "Mira's Rumour",
      body:
          'Lantern Town traders say UEC drones avoid the old archive. Something in the walls still hums on Aetherian frequencies.',
      where: 'Lantern Town · Mira',
    ),
    ClueDef(
      id: 'quest_courier',
      title: 'Courier Pack Found',
      body:
          'You recovered a sealed town pack on the west woods trail. Proof that travellers still finish errands.',
      where: 'Woods · west loop',
    ),
    ClueDef(
      id: 'quest_nest',
      title: 'Nest Cleared',
      body:
          'Two UEC units held the west loop. Their slate called it a nest until recall. Asha sleeps easier with them gone.',
      where: 'Woods · west loop · Asha',
    ),
    ClueDef(
      id: 'quest_nest_slate',
      title: 'Nest Field Slate',
      body:
          'UEC roster for a quiet mid-woods nest: hold until recall. Someone in Town already knew.',
      where: 'Woods · west loop',
    ),
    ClueDef(
      id: 'quest_moonflower',
      title: 'Moonflower Delivered',
      body:
          'A bloom from the SCENT trail, cold as glass. Dao needed it for the sick — and for the lamps that keep Town honest.',
      where: 'Woods · moonflowers · Dao',
    ),
    ClueDef(
      id: 'quest_city_east',
      title: 'East Lot Cleared',
      body:
          'The east lot nest is quiet. Mira sleeps easier knowing the road from the Lantern Gate is clear.',
      where: 'City · east lot · Mira',
    ),
    ClueDef(
      id: 'quest_city_east_slate',
      title: 'East Lot Slate',
      body:
          'UEC nest roster for the east lot. Someone in Lantern Town already had the job posted.',
      where: 'City · east lot',
    ),
    ClueDef(
      id: 'quest_city_se',
      title: 'South Alley Sweep',
      body:
          'You recovered the dead patrol pad from the SE alley. Another quiet UEC hole plugged.',
      where: 'City · SE alley',
    ),
    ClueDef(
      id: 'quest_city_west',
      title: 'West Cache Recovered',
      body:
          'Trader salvage from the west alley, marked for Echo-7. The colony still shares.',
      where: 'City · west alley · Echo-7',
    ),
    ClueDef(
      id: 'quest_ruins_landing',
      title: 'Paint Over Stone',
      body:
          '"Wipe authorized" in UEC paint on Aetherian stone, and someone\'s nails through it. Not everyone in the Coalition signed.',
      where: 'Ruins · landing mark',
    ),
    ClueDef(
      id: 'quest_ruins_sweep',
      title: 'Lattice Swept',
      body:
          'Three drones down around the old lattice. The scavengers are already back with their carts.',
      where: 'Ruins · lattice',
    ),
    ClueDef(
      id: 'quest_ruins_shrine',
      title: 'Shrine Reading',
      body:
          'The SW waymarker still logs an anomaly past the ruin. The Archivist filed the reading with the rest.',
      where: 'Ruins · SW waymarker · Archivist',
    ),
    ClueDef(
      id: 'quest_core_static',
      title: 'Core Quieted',
      body:
          'Two drones fewer in Gaia\'s halls. For a moment the Core sounded almost like breathing.',
      where: 'Core · halls',
    ),
    ClueDef(
      id: 'quest_core_console',
      title: 'Wipe Queue, in Writing',
      body:
          'The console waits on a living neural match, and a remote wipe is already queued. The Archivist read it twice and said nothing.',
      where: 'Core · console · Archivist',
    ),
    ClueDef(
      id: 'ruins_keystone',
      title: 'Aetherian Keystone',
      body:
          'A cold keystone from the north-east wing. The SE gate toward the Core will accept only this.',
      where: 'Ruins · NE key wing',
    ),
    ClueDef(
      id: 'ruins_gate_open',
      title: 'SE Gate Opened',
      body:
          'The lattice lock accepted the keystone. The road to the Core is a choice you unlocked — not a UEC breach.',
      where: 'Ruins · SE gate',
    ),
    ClueDef(
      id: 'shrine_note',
      title: 'Shrine Scratching',
      body:
          'Someone carved into the ruin shrine base: "Core below. Choose before he does." The cut is recent.',
      where: 'Ruins · shrine',
    ),
    ClueDef(
      id: 'core_console',
      title: 'Core Console',
      body:
          'Activation requires a living neural match — yours. The console will not choose for you. Voss\'s remote wipe is already queued.',
      where: 'Core · threshold',
    ),
  ];
}
