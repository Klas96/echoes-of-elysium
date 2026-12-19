/// Crossroads friendship stone ring: six satellite standing stones around the
/// central monolith. When a woods creature is befriended, that stone swaps to a
/// hard-pixel **lit engraving** sprite (not a soft glow overlay).
///
/// Stone **0** (north, tile 27,16) = **glowmoth** (`creatureOrder[0]`).
library;

import 'package:bonfire/bonfire.dart';
import 'package:flutter/material.dart';

import 'bonds.dart';
import 'creature_species.dart';

/// Creature id for satellite [index] (`creatureOrder[index]`).
String? friendshipStoneCreature(int index) {
  if (index < 0 || index >= creatureOrder.length) return null;
  return creatureOrder[index];
}

/// Soft tint kept for tests / UI labels (engraving art is cyan on the sheet).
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

/// Lit when that slot's creature (`creatureOrder[index]`) is befriended.
bool friendshipStoneLit(int index) {
  final id = friendshipStoneCreature(index);
  return id != null && Bonds.isBefriended(id);
}

bool friendshipMonolithLit() => Bonds.befriendedCount >= creatureOrder.length;

int friendshipStonesLitCount() =>
    [for (var i = 0; i < creatureOrder.length; i++) if (friendshipStoneLit(i)) i]
        .length;

/// Hard-pixel lit engraving sheet for satellite standing stones.
const friendshipStoneLitAsset = 'obstacles/standing_stone_lit.png';

/// Hard-pixel lit crystal sheet for the central monolith (1×2).
const friendshipMonolithLitAsset = 'obstacles/monolith_lit.png';

/// Draws the lit standing-stone sprite over the map prop when Bonds say so.
class FriendshipStone extends GameComponent {
  final int index;
  bool _lit = false;
  Sprite? _litSprite;
  final _paint = Paint()..filterQuality = FilterQuality.none;

  FriendshipStone(Vector2 position, Vector2 size, {required this.index}) {
    this.position = position;
    this.size = size;
  }

  /// Above the `dynamicAbove` standing_stone tile so the lit sheet covers it.
  @override
  int get priority => LayerPriority.getComponentPriority(
        (position.y + size.y).floor() + 2,
      );

  @override
  Future<void> onLoad() async {
    _litSprite = await Sprite.load(friendshipStoneLitAsset);
    return super.onLoad();
  }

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
  void render(Canvas canvas) {
    if (!_lit) return;
    final s = _litSprite;
    if (s == null) return;
    s.render(canvas, size: size, overridePaint: _paint);
  }
}

/// Draws the lit monolith sprite when all six woods creatures are friends.
class FriendshipMonolith extends GameComponent {
  bool _lit = false;
  Sprite? _litSprite;
  final _paint = Paint()..filterQuality = FilterQuality.none;

  FriendshipMonolith(Vector2 position, Vector2 size) {
    this.position = position;
    this.size = size;
  }

  @override
  int get priority => LayerPriority.getComponentPriority(
        (position.y + size.y).floor() + 2,
      );

  @override
  Future<void> onLoad() async {
    _litSprite = await Sprite.load(friendshipMonolithLitAsset);
    return super.onLoad();
  }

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
  void render(Canvas canvas) {
    if (!_lit) return;
    final s = _litSprite;
    if (s == null) return;
    s.render(canvas, size: size, overridePaint: _paint);
  }
}
