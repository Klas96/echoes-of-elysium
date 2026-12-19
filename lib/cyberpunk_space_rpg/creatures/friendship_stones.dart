/// Crossroads friendship stone ring: six satellite standing stones around the
/// central monolith. When a woods creature is befriended, that stone swaps to a
/// hard-pixel **lit engraving** sprite (not a soft glow overlay). Completing
/// all six settles the Circle of Friends quest (Kinship Charm + glimmer + lore).
///
/// Stone **0** (north, tile 27,16) = **glowmoth** (`creatureOrder[0]`).
///
/// Unlit bases use baked NightTilesets twins. We **select** the night sprite
/// explicitly (not only rely on [NightTilesets.apply] image retarget) — Klas
/// still saw day-bright satellites after #199 while the monolith night twin
/// matched. Lit engraving sheets stay day-bright on purpose.
library;

import 'package:bonfire/bonfire.dart';
import 'package:flutter/material.dart';

import '../audio/sfx_manager.dart';
import '../game/adventure.dart';
import '../game/night_tilesets.dart';
import '../game/quests.dart';
import 'bonds.dart';
import 'creature_species.dart';
import 'day_cycle.dart';
import 'interaction.dart';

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

/// Unlit standing-stone sheet (NightTilesets twin at night).
const friendshipStoneUnlitAsset = 'obstacles/standing_stone.png';

/// Hard-pixel lit engraving sheet for satellite standing stones (always bright).
const friendshipStoneLitAsset = 'obstacles/standing_stone_lit.png';

/// Unlit monolith sheet (NightTilesets twin at night).
const friendshipMonolithUnlitAsset = 'obstacles/monolith.png';

/// Hard-pixel lit crystal sheet for the central monolith (1×2, always bright).
const friendshipMonolithLitAsset = 'obstacles/monolith_lit.png';

/// Satellite standing stone: night-aware unlit base; lit engraving when bonded.
class FriendshipStone extends GameDecorationWithCollision {
  final int index;
  bool _lit = false;
  Sprite? _day;
  Sprite? _night;
  Sprite? _litSprite;

  /// From woods tileset tile 208 collision object.
  static const collider = Rect.fromLTWH(4, 4, 26, 27);

  FriendshipStone(Vector2 position, Vector2 size, {required this.index})
      : super.withSprite(
          sprite: NightTilesets.loadSprite(friendshipStoneUnlitAsset),
          position: position,
          size: size,
          collisions: [
            RectangleHitbox(
              position: Vector2(collider.left, collider.top),
              size: Vector2(collider.width, collider.height),
              isSolid: true,
              collisionType: CollisionType.passive,
            ),
          ],
        ) {
    paint.filterQuality = FilterQuality.none;
  }

  /// Above any leftover atlas `dynamicAbove` stamps (same +2 as the old lit overlay).
  @override
  int get priority => LayerPriority.getComponentPriority(
        (position.y + size.y * 0.92).floor() + 2,
      );

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    await NightTilesets.ensureLoaded();
    _day = sprite;
    _night = await NightTilesets.loadNightTwin(friendshipStoneUnlitAsset);
    _litSprite = await Sprite.load(friendshipStoneLitAsset);
    NightTilesets.syncToCycle();
    _syncVisual();
  }

  @override
  void onMount() {
    super.onMount();
    _syncVisual();
    Bonds.revision.addListener(_syncVisual);
    DayCycle.time.addListener(_syncVisual);
  }

  @override
  void onRemove() {
    Bonds.revision.removeListener(_syncVisual);
    DayCycle.time.removeListener(_syncVisual);
    super.onRemove();
  }

  void _syncVisual() {
    _lit = friendshipStoneLit(index);
    final next = _lit
        ? _litSprite
        : (NightTilesets.shouldBeNight() ? _night : _day);
    if (next != null) sprite = next;
  }
}

/// Central monolith: night-aware unlit base; lit crystal when all six are friends.
/// Interactable: cold-stone hint until lit; READ/TOUCH settles or re-reads lore.
class FriendshipMonolith extends GameDecorationWithCollision with Interactable {
  bool _lit = false;
  Sprite? _day;
  Sprite? _night;
  Sprite? _litSprite;

  /// Woods tiles 209 + 225 collision objects (top + bottom of the 1×2).
  static const colliders = [
    Rect.fromLTWH(6, 3, 22, 29),
    Rect.fromLTWH(6, 32, 22, 31),
  ];

  FriendshipMonolith(Vector2 position, Vector2 size)
      : super.withSprite(
          sprite: NightTilesets.loadSprite(friendshipMonolithUnlitAsset),
          position: position,
          size: size,
          collisions: [
            for (final r in colliders)
              RectangleHitbox(
                position: Vector2(r.left, r.top),
                size: Vector2(r.width, r.height),
                isSolid: true,
                collisionType: CollisionType.passive,
              ),
          ],
        ) {
    paint.filterQuality = FilterQuality.none;
  }

  @override
  int get priority => LayerPriority.getComponentPriority(
        (position.y + size.y * 0.92).floor() + 2,
      );

  @override
  double get interactRadius => 40;

  @override
  bool get canFocus => true;

  @override
  PromptInfo get prompt {
    if (!_lit) {
      return PromptInfo.note(
        'Cold stone · ${friendshipStonesLitCount()}/${creatureOrder.length} friends lit',
      );
    }
    if (Quests.status('friendship_ring') != QuestStatus.turnedIn) {
      return const PromptInfo('TOUCH THE RING');
    }
    return const PromptInfo('READ THE RING');
  }

  @override
  void interact() {
    _syncVisual();
    if (!_lit) {
      GameToast.show(
        'FRIENDSHIP RING',
        body:
            'Befriend every woods creature — each stone wakes, then the monolith.',
        color: const Color(0xFFCFE8FF),
        compact: true,
        seconds: 3.2,
      );
      return;
    }
    // Heal saves where all six friends exist but the quest never settled.
    if (Quests.onCreatureBefriended()) return;
    SfxManager().playChime();
    final clue = Adventure.byId('friendship_ring');
    GameToast.show(
      'CIRCLE OF FRIENDS',
      body: clue?.body ??
          'The monolith hums. Six friends woke the lattice.',
      color: const Color(0xFFE8D0FF),
      seconds: 4.2,
    );
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    await NightTilesets.ensureLoaded();
    _day = sprite;
    _night = await NightTilesets.loadNightTwin(friendshipMonolithUnlitAsset);
    _litSprite = await Sprite.load(friendshipMonolithLitAsset);
    NightTilesets.syncToCycle();
    _syncVisual();
  }

  @override
  void onMount() {
    super.onMount();
    _syncVisual();
    Bonds.revision.addListener(_onBonds);
    DayCycle.time.addListener(_syncVisual);
  }

  @override
  void onRemove() {
    Bonds.revision.removeListener(_onBonds);
    DayCycle.time.removeListener(_syncVisual);
    super.onRemove();
  }

  void _onBonds() {
    final wasLit = _lit;
    _syncVisual();
    // If the sixth friend was made while this marker is on-screen, settle
    // the quest even if the befriend call site forgot to notify Quests.
    if (!wasLit && _lit) Quests.onCreatureBefriended();
  }

  void _syncVisual() {
    _lit = friendshipMonolithLit();
    final next = _lit
        ? _litSprite
        : (NightTilesets.shouldBeNight() ? _night : _day);
    if (next != null) sprite = next;
  }
}
