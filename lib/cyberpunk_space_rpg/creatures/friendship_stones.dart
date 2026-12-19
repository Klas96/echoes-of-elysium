/// Crossroads friendship stone ring: six satellite standing stones around the
/// central monolith light with a soft aura as each woods creature is befriended.
///
/// Tile art stays hard-pixel (standing_stone / monolith props). Glow is a soft
/// radial aura — same preference as Kaela / companions — drawn **above** the
/// Y-sorted stone props (MAP+2 sat under dynamicAbove and was invisible).
library;

import 'dart:math';

import 'package:bonfire/bonfire.dart';
import 'package:flutter/material.dart';

import '../components/soft_aura.dart';
import 'bonds.dart';
import 'creature_species.dart';
import 'day_cycle.dart';

/// Creature id for satellite [index] (`creatureOrder[index]`).
/// Stone **0** (north, tile 27,16) = **glowmoth**.
String? friendshipStoneCreature(int index) {
  if (index < 0 || index >= creatureOrder.length) return null;
  return creatureOrder[index];
}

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
/// Lit when that slot's creature (`creatureOrder[index]`) is befriended —
/// not by befriend chronology. First friend only lights stone 0 if it is
/// glowmoth.
bool friendshipStoneLit(int index) {
  final id = friendshipStoneCreature(index);
  return id != null && Bonds.isBefriended(id);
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
  bool _lit = false;
  final _auraPaint = Paint();
  final _corePaint = Paint()..blendMode = BlendMode.plus;

  FriendshipStone(Vector2 position, Vector2 size, {required this.index}) {
    this.position = position;
    this.size = size;
  }

  /// Above the standing_stone `dynamicAbove` prop (same fix as AmbientPropFx
  /// over campfires). MAP+2 left the aura under opaque stone tiles.
  @override
  int get priority => LayerPriority.getComponentPriority(
        (position.y + size.y).floor() + 2,
      );

  @override
  void onMount() {
    super.onMount();
    _syncLit();
    Bonds.revision.addListener(_syncLit);
  }

  @override
  void onRemove() {
    Bonds.revision.removeListener(_syncLit);
    super.onRemove();
  }

  void _syncLit() {
    final next = friendshipStoneLit(index);
    if (next != _lit) _lit = next;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_lit) _t += dt;
  }

  @override
  void render(Canvas canvas) {
    if (!_lit) return;
    // Pulse alpha only — radius pulse thrashing soft-aura shaders (EOE-118).
    final pulse = 0.85 + 0.15 * sin(_t * 1.8 + index);
    final night = DayCycle.darkness(DayCycle.time.value);
    // Day must still read as "lit"; night can bloom more.
    final core = (0.34 + 0.22 * night) * pulse;
    final r = 18.0 + 8.0 * night;
    final color = friendshipStoneColor(index);
    final c = Offset(size.x / 2, size.y * 0.45);
    paintSoftAura(
      canvas,
      c,
      r,
      color,
      coreAlpha: core,
      paint: _auraPaint,
    );
    // Hard bright nucleus on the rune face so the wake reads through moss.
    final a = (0.55 + 0.25 * night) * pulse;
    _corePaint.color = color.withValues(alpha: a);
    canvas.drawCircle(c, 3.5 + night * 0.4, _corePaint);
  }
}

/// Soft aura over the central monolith (brighter once the ring is complete).
class FriendshipMonolith extends GameComponent {
  double _t = 0;
  bool _lit = false;
  final _auraPaint = Paint();
  final _corePaint = Paint()..blendMode = BlendMode.plus;

  FriendshipMonolith(Vector2 position, Vector2 size) {
    this.position = position;
    this.size = size;
  }

  @override
  int get priority => LayerPriority.getComponentPriority(
        (position.y + size.y).floor() + 2,
      );

  @override
  void onMount() {
    super.onMount();
    _syncLit();
    Bonds.revision.addListener(_syncLit);
  }

  @override
  void onRemove() {
    Bonds.revision.removeListener(_syncLit);
    super.onRemove();
  }

  void _syncLit() {
    final next = friendshipMonolithLit();
    if (next != _lit) _lit = next;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_lit) _t += dt;
  }

  @override
  void render(Canvas canvas) {
    if (!_lit) return;
    final pulse = 0.88 + 0.12 * sin(_t * 1.4);
    final night = DayCycle.darkness(DayCycle.time.value);
    final core = (0.38 + 0.24 * night) * pulse;
    final r = 26.0 + 12.0 * night;
    const color = Color(0xFFC8A0FF);
    final c = Offset(size.x / 2, size.y * 0.45);
    paintSoftAura(
      canvas,
      c,
      r,
      color,
      coreAlpha: core,
      paint: _auraPaint,
    );
    final a = (0.6 + 0.25 * night) * pulse;
    _corePaint.color = color.withValues(alpha: a);
    canvas.drawCircle(c, 5.0 + pulse * 0.5, _corePaint);
  }
}
