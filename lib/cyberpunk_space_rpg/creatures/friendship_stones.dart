/// Crossroads friendship stone ring: six satellite standing stones around the
/// central monolith light with a soft aura as each woods creature is befriended.
///
/// Tile art stays hard-pixel (standing_stone / monolith props). Glow is a soft
/// radial aura under the sprites — same preference as Kaela / companions.
library;

import 'dart:math';

import 'package:bonfire/bonfire.dart';
import 'package:flutter/material.dart';

import '../components/soft_aura.dart';
import 'bonds.dart';
import 'creature_species.dart';
import 'day_cycle.dart';

/// Soft aura colour for the stone tied to [creatureOrder] index.
Color friendshipStoneColor(int index) {
  if (index < 0 || index >= creatureOrder.length) {
    return const Color(0xFFCFE8FF);
  }
  return switch (creatureOrder[index]) {
    'glowmoth' => const Color(0xFFE8D0FF),
    'vinefox' => const Color(0xFFA8E890),
    'stoneturtle' => const Color(0xFF9BB0C8),
    'puffcap' => const Color(0xFF88CC88),
    'brookling' => const Color(0xFF7EC8E8),
    'hushdeer' => const Color(0xFFE8E0B0),
    _ => const Color(0xFFCFE8FF),
  };
}

/// Whether satellite stone [index] should show its lit aura.
bool friendshipStoneLit(int index) {
  if (index < 0 || index >= creatureOrder.length) return false;
  return Bonds.isBefriended(creatureOrder[index]);
}

/// Central monolith wakes when every woods creature is a friend.
bool friendshipMonolithLit() => Bonds.befriendedCount >= creatureOrder.length;

/// How many satellite stones are currently lit (0..6).
int friendshipStonesLitCount() =>
    [for (var i = 0; i < creatureOrder.length; i++) if (friendshipStoneLit(i)) i]
        .length;

/// Soft aura over one satellite standing stone.
class FriendshipStone extends GameComponent {
  final int index;
  double _t = 0;
  int _rev = -1;
  bool _lit = false;
  final _auraPaint = Paint();

  FriendshipStone(Vector2 position, Vector2 size, {required this.index}) {
    this.position = position;
    this.size = size;
  }

  /// Under Y-sorted dynamicAbove props so the aura reads from the stone base.
  @override
  int get priority => LayerPriority.MAP + 2;

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    final rev = Bonds.revision.value;
    if (rev != _rev) {
      _rev = rev;
      _lit = friendshipStoneLit(index);
    }
  }

  @override
  void render(Canvas canvas) {
    if (!_lit) return;
    // Pulse alpha only — radius pulse was thrashing soft-aura shaders.
    final pulse = 0.85 + 0.15 * sin(_t * 1.8 + index);
    final night = DayCycle.darkness(DayCycle.time.value);
    final core = (0.18 + 0.16 * night) * pulse;
    final r = 14.0 + 6.0 * night;
    paintSoftAura(
      canvas,
      Offset(size.x / 2, size.y * 0.55),
      r,
      friendshipStoneColor(index),
      coreAlpha: core,
      paint: _auraPaint,
    );
  }
}

/// Soft aura over the central monolith (brighter once the ring is complete).
class FriendshipMonolith extends GameComponent {
  double _t = 0;
  int _rev = -1;
  bool _lit = false;
  final _auraPaint = Paint();

  FriendshipMonolith(Vector2 position, Vector2 size) {
    this.position = position;
    this.size = size;
  }

  @override
  int get priority => LayerPriority.MAP + 2;

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    final rev = Bonds.revision.value;
    if (rev != _rev) {
      _rev = rev;
      _lit = friendshipMonolithLit();
    }
  }

  @override
  void render(Canvas canvas) {
    if (!_lit) return;
    final pulse = 0.88 + 0.12 * sin(_t * 1.4);
    final night = DayCycle.darkness(DayCycle.time.value);
    final core = (0.22 + 0.2 * night) * pulse;
    final r = 22.0 + 10.0 * night;
    // Match the monolith's purple crystal inset (existing hard-pixel art).
    paintSoftAura(
      canvas,
      Offset(size.x / 2, size.y * 0.55),
      r,
      const Color(0xFFC8A0FF),
      coreAlpha: core,
      paint: _auraPaint,
    );
  }
}
