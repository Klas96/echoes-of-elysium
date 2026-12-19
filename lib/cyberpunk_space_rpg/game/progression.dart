import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../components/uec_drone.dart';
import '../creatures/bonds.dart';
import '../creatures/interaction.dart';
import '../ui/mmo_feedback.dart';
import 'save_service.dart';
import 'trade.dart';

enum GearSlot { rifle, suit, relic }

/// A piece of gear Kaela can equip. MMO-light: small flat bonuses.
@immutable
class GearItem {
  final String id;
  final String name;
  final String blurb;
  final GearSlot slot;
  final int damage;
  final int health;
  /// Multiplier on fire cooldown (< 1 = shoots faster).
  final double fireCooldown;

  const GearItem({
    required this.id,
    required this.name,
    required this.blurb,
    required this.slot,
    this.damage = 0,
    this.health = 0,
    this.fireCooldown = 1.0,
  });

  int get score => damage * 3 + health + ((1.0 - fireCooldown) * 40).round();
}

/// XP, levels and loot — the Runescape/WoW-lite progression layer.
///
/// Main quest stays in [GameState] / memories; this only tracks power growth.
class Progression {
  Progression._();

  /// Player level required before Phase Step (combat Space) unlocks.
  /// Phase (dodge dash) early so the combat skill loop starts in the Woods.
  static const int phaseUnlockLevel = 2;
  /// Player level required before Pulse (combat Q) unlocks.
  static const int pulseUnlockLevel = 5;
  /// Player level required before Ward (combat F) unlocks.
  static const int wardUnlockLevel = 7;
  /// Player level required before Anchor (combat R) unlocks.
  static const int anchorUnlockLevel = 9;

  static final revision = ValueNotifier<int>(0);
  static final _rng = Random();

  static const catalog = <String, GearItem>{
    'scrap_plating': GearItem(
      id: 'scrap_plating',
      name: 'Scrap Plating',
      blurb: 'Bent UEC hull plates strapped to the suit.',
      slot: GearSlot.suit,
      health: 15,
    ),
    'pulse_optic': GearItem(
      id: 'pulse_optic',
      name: 'Pulse Optic',
      blurb: 'Sniper lens tuned for Kaela\'s rifle.',
      slot: GearSlot.rifle,
      damage: 5,
    ),
    'barrier_coil': GearItem(
      id: 'barrier_coil',
      name: 'Barrier Coil',
      blurb: 'Shield capacitor bolted into the suit lining.',
      slot: GearSlot.suit,
      health: 30,
      damage: 2,
    ),
    'swarm_thrusters': GearItem(
      id: 'swarm_thrusters',
      name: 'Swarm Thrusters',
      blurb: 'Tiny jets scavenged from pack drones.',
      slot: GearSlot.relic,
      fireCooldown: 0.85,
      damage: 1,
    ),
    'sentinel_core': GearItem(
      id: 'sentinel_core',
      name: 'Sentinel Core',
      blurb: 'A still-warm UEC command crystal.',
      slot: GearSlot.relic,
      damage: 6,
      health: 20,
      fireCooldown: 0.9,
    ),
    'lantern_charm': GearItem(
      id: 'lantern_charm',
      name: 'Lantern Charm',
      blurb: 'Colony glass that hums when Mira smiles.',
      slot: GearSlot.relic,
      health: 10,
      damage: 2,
      fireCooldown: 0.95,
    ),
    'kinship_charm': GearItem(
      id: 'kinship_charm',
      name: 'Kinship Charm',
      blurb:
          'A soft lattice bead from the woods friendship ring. It warms when every stone is lit.',
      slot: GearSlot.relic,
      health: 18,
      damage: 3,
      fireCooldown: 0.92,
    ),
  };

  static SaveData get _d => SaveService.data;

  static int get level => _d.level;
  static int get xp => _d.xp;
  static List<String> get inventory => _d.inventory;
  static Map<String, String> get equipped => _d.equipped;

  static int xpToNext(int forLevel) => 50 + (forLevel - 1) * 35;

  static double get xpProgress {
    final need = xpToNext(level);
    return need <= 0 ? 0 : (xp / need).clamp(0.0, 1.0);
  }

  /// Flat damage from level + rifle/relic.
  static int get bonusDamage {
    var n = level ~/ 2; // +1 every 2 levels
    for (final id in equipped.values) {
      n += catalog[id]?.damage ?? 0;
    }
    return n;
  }

  static int get bonusHealth {
    var n = (level - 1) * 5;
    for (final id in equipped.values) {
      n += catalog[id]?.health ?? 0;
    }
    return n;
  }

  /// Multiplies base shoot cooldown (lower = faster).
  static double get fireCooldownMult {
    var m = 1.0;
    for (final id in equipped.values) {
      final item = catalog[id];
      if (item != null) m *= item.fireCooldown;
    }
    return m.clamp(0.55, 1.0);
  }

  static GearItem? equippedIn(GearSlot slot) {
    final id = equipped[slot.name];
    return id == null ? null : catalog[id];
  }

  static String slotLabel(GearSlot slot) => switch (slot) {
        GearSlot.rifle => 'RIFLE',
        GearSlot.suit => 'SUIT',
        GearSlot.relic => 'RELIC',
      };

  static String statsLine(GearItem item) {
    final parts = <String>[];
    if (item.damage != 0) parts.add('+${item.damage} DMG');
    if (item.health != 0) parts.add('+${item.health} HP');
    if (item.fireCooldown < 1.0) {
      final pct = ((1.0 - item.fireCooldown) * 100).round();
      parts.add('+$pct% RATE');
    }
    return parts.isEmpty ? '—' : parts.join('  ·  ');
  }

  /// Buy catalog gear with glimmer (shop). Returns false if already owned or broke.
  static bool buyWithGlimmer(String id, int price) {
    final item = catalog[id];
    if (item == null || inventory.contains(id)) return false;
    if (!Bonds.spendGlimmer(price)) return false;
    _grantGear(id);
    return true;
  }

  /// Equip an owned item into its slot.
  static void equip(String id) {
    final item = catalog[id];
    if (item == null || !inventory.contains(id)) return;
    _d.equipped = {...equipped, item.slot.name: id};
    _bump();
  }

  /// Clear a slot (item stays in inventory).
  static void unequip(GearSlot slot) {
    if (!equipped.containsKey(slot.name)) return;
    final next = Map<String, String>.from(equipped)..remove(slot.name);
    _d.equipped = next;
    _bump();
  }

  static void _bump() {
    revision.value++;
    SaveService.requestAutosave();
  }

  static void grantXp(int amount, {String? reason, bool float = true}) {
    if (amount <= 0) return;
    final before = _d.level;
    _d.xp += amount;
    var leveled = false;
    while (_d.xp >= xpToNext(_d.level)) {
      _d.xp -= xpToNext(_d.level);
      _d.level += 1;
      leveled = true;
    }
    _bump();
    if (float) {
      MmoFeedback.pushPop('+$amount XP', color: const Color(0xFFFFE08A));
    }
    if (leveled) {
      // Rare beats use toast only (no duplicate pushPop).
      GameToast.show(
        'LEVEL ${_d.level}',
        body: reason ?? '+${bonusHealth} max HP',
        color: const Color(0xFFFFE08A),
        compact: true,
      );
      if (before < Progression.phaseUnlockLevel &&
          _d.level >= Progression.phaseUnlockLevel) {
        GameToast.show(
          'PHASE UNLOCKED',
          body: 'Short dash · tap the button or press Space',
          color: const Color(0xFF88EEFF),
          compact: true,
          seconds: 3.5,
        );
      }
      if (before < Progression.pulseUnlockLevel &&
          _d.level >= Progression.pulseUnlockLevel) {
        GameToast.show(
          'PULSE UNLOCKED',
          body: 'Cone burst · tap the button or press Q',
          color: const Color(0xFF00FFCC),
          compact: true,
          seconds: 3.5,
        );
      }
      if (before < Progression.wardUnlockLevel &&
          _d.level >= Progression.wardUnlockLevel) {
        GameToast.show(
          'WARD UNLOCKED',
          body: 'Personal shield · tap the button or press F',
          color: const Color(0xFFE8D0FF),
          compact: true,
          seconds: 3.5,
        );
      }
      if (before < Progression.anchorUnlockLevel &&
          _d.level >= Progression.anchorUnlockLevel) {
        GameToast.show(
          'ANCHOR UNLOCKED',
          body: 'Radial slow · tap the button or press R',
          color: const Color(0xFFAA44FF),
          compact: true,
          seconds: 3.5,
        );
      }
    }
  }

  /// Called when a UEC drone is destroyed.
  static void onDroneKilled(DroneKind kind, {int? enemyLevel}) {
    final level = enemyLevel ?? kind.baseLevel;
    final scale = EnemyLevels.scale(level, kind.baseLevel);
    final xpGain = max(
      1,
      ((switch (kind) {
                DroneKind.scout => 15,
                DroneKind.sniper => 22,
                DroneKind.shield => 30,
                DroneKind.swarm => 10,
              }) *
              scale)
          .round(),
    );
    final glimmerGain = max(
      1,
      ((switch (kind) {
                DroneKind.scout => 2,
                DroneKind.sniper => 3,
                DroneKind.shield => 4,
                DroneKind.swarm => 1,
              }) *
              scale)
          .round(),
    );
    Bonds.addGlimmer(glimmerGain);
    // Kind-coloured kill confirm, then loot/XP pops.
    MmoFeedback.pushPop(
      '${kind.readLabel} DOWN',
      color: switch (kind) {
        DroneKind.scout => const Color(0xFFFF4444),
        DroneKind.sniper => const Color(0xFFFF6622),
        DroneKind.shield => const Color(0xFF33AAFF),
        DroneKind.swarm => const Color(0xFFFFCC33),
      },
    );
    MmoFeedback.pushPop('+$glimmerGain ◆', color: const Color(0xFF88DDFF));
    grantXp(xpGain);

    final drop = _rollDrop(kind);
    if (drop != null) _grantGear(drop);
    Trade.rollDroneJunk();
  }

  static void onSentinelKilled({int? enemyLevel}) {
    final level = enemyLevel ?? EnemyLevels.forSentinel();
    final scale = EnemyLevels.scale(level, 7);
    final glimmerGain = max(1, (15 * scale).round());
    final xpGain = max(1, (120 * scale).round());
    Bonds.addGlimmer(glimmerGain);
    MmoFeedback.pushPop('+$glimmerGain ◆', color: const Color(0xFF88DDFF));
    grantXp(xpGain, reason: 'The Sentinel falls. Kaela\'s neural attunement deepens.');
    _grantGear('sentinel_core');
  }

  static String? _rollDrop(DroneKind kind) {
    final (id, chance) = switch (kind) {
      DroneKind.scout => ('scrap_plating', 0.35),
      DroneKind.sniper => ('pulse_optic', 0.40),
      DroneKind.shield => ('barrier_coil', 0.45),
      DroneKind.swarm => ('swarm_thrusters', 0.30),
    };
    if (inventory.contains(id)) return null;
    return _rng.nextDouble() < chance ? id : null;
  }

  /// Quest / story grants (same rules as loot: duplicate → glimmer).
  static void grantGear(String id) => _grantGear(id);

  static void _grantGear(String id) {
    final item = catalog[id];
    if (item == null) return;
    if (inventory.contains(id)) {
      Bonds.addGlimmer(5);
      MmoFeedback.pushPop('+5 ◆ · ${item.name}', color: const Color(0xFFFFE08A));
      return;
    }
    _d.inventory = [...inventory, id];
    final current = equippedIn(item.slot);
    final shouldEquip = current == null || item.score > current.score;
    if (shouldEquip) {
      _d.equipped = {...equipped, item.slot.name: id};
    }
    _bump();
    // Routine loot: pop only (no toast duplicate).
    MmoFeedback.pushPop(
      shouldEquip ? 'Equip · ${item.name}' : 'Loot · ${item.name}',
      color: const Color(0xFF66CCFF),
    );
  }
}
