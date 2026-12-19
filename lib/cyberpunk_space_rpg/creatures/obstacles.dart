import 'dart:math';
import 'dart:ui' as ui;

import 'package:bonfire/bonfire.dart';
import 'package:flutter/material.dart';

import '../audio/sfx_manager.dart';
import '../game/night_tilesets.dart';
import '../interiors/room_services.dart';
import 'bonds.dart';
import 'creature_components.dart';
import 'creature_species.dart';
import 'day_cycle.dart';
import 'gate_components.dart';
import 'interaction.dart';
import 'obstacle_masks.dart';

/// Ability-gated obstacles and the small finds they guard (M2). All of them
/// come from the Tiled 'gameplay' layer; art is in assets/images/obstacles/
/// (Designer files, see art/obstacles/README.md), swappable by file name.

const _glyphLore = <String, String>{
  'woods_nook': '"We moved the stones so the turtles could pass. In time, the turtles moved them for us."',
  'woods_pond': '"Light is only a memory that the dark agrees to keep."',
  'woods_gate': '"Before the gate there was only the forest, asking: who will remember us?"',
};

Vector2 _playerCenter(BonfireGameInterface g) {
  final p = g.player;
  return p == null ? Vector2.all(-9999) : p.position + p.size / 2;
}

/// PUSH: nook choke using the same road-boulder art / roll / open passage as
/// the Woods south exit ([FallenBoulderGate]). Stone turtle must be following.
/// Opens in place (no slide): closed plugs the 3×2; open leaves a west passage.
class Boulder extends GameComponent with Interactable, PointOfInterest {
  final String id;
  /// Kept for older maps; nook boulders open in place like the south exit.
  final Vector2 push;
  Sprite? _closed;
  Sprite? _open;
  Sprite? _groundSprite;
  SpriteAnimationTicker? _roll;
  BoulderOpenGround? _ground;
  final _hits = <RectangleHitbox>[];
  double _openT;
  bool _opening = false;

  Boulder(Vector2 position, Vector2 size, {required this.id, required this.push})
      : _openT = Bonds.secretDone(id) ? 1 : 0 {
    this.position = position;
    this.size = size;
  }

  bool get pushed => Bonds.secretDone(id);

  double get _k => size.x / 96;

  void _setColliders(List<Rect> rects) {
    for (final h in _hits) {
      h.removeFromParent();
    }
    _hits.clear();
    final k = _k;
    for (final r in rects) {
      final h = RectangleHitbox(
        position: Vector2(r.left * k, r.top * k),
        size: Vector2(r.width * k, r.height * k),
        isSolid: true,
        collisionType: CollisionType.active,
      );
      _hits.add(h);
      add(h);
    }
  }

  void refreshColliders() {
    _setColliders(pushed ? GateArt.boulderOpenColliders : GateArt.boulderClosedColliders);
  }

  void applyColliderRects(List<Rect> rects) => _setColliders(rects);

  void _mountGround() {
    if (_ground != null || !hasGameRef) return;
    final g = BoulderOpenGround(position.clone(), size.clone())
      ..sprite = _groundSprite
      ..opacityOf = () => _openT;
    _ground = g;
    gameRef.add(g);
  }

  @override
  Future<void> onLoad() async {
    await ObstacleMasks.ensureLoaded();
    _openT = pushed ? 1 : 0;
    _setColliders(pushed ? GateArt.boulderOpenColliders : GateArt.boulderClosedColliders);
    _closed = await NightTilesets.loadSprite(GateArt.boulderClosed);
    _open = await NightTilesets.loadSprite(GateArt.boulderOpen);
    _groundSprite = await NightTilesets.loadSprite(GateArt.boulderOpenGround);
    NightTilesets.syncToCycle();
    _openT = pushed ? 1 : 0;
    _setColliders(pushed ? GateArt.boulderOpenColliders : GateArt.boulderClosedColliders);
    if (pushed) _mountGround();
    return super.onLoad();
  }

  @override
  void onRemove() {
    _ground?.removeFromParent();
    _ground = null;
    super.onRemove();
  }

  @override
  int get priority {
    final foot = pushed ? size.y * (GateArt.boulderOpenFoot / GateArt.boulderArtHeight) : size.y * 0.92;
    return LayerPriority.getComponentPriority((position.y + foot).floor());
  }

  @override
  Ability get poiAbility => Ability.push;
  @override
  bool get poiPending => !pushed;
  @override
  bool get canFocus => !pushed && !_opening;

  /// West-tunnel stand (south exit uses [GateArt.boulderInteract] from the north).
  @override
  Vector2 get interactPoint => absolutePosition + Vector2(10, 40) * _k;
  @override
  double get interactRadius => 46;

  @override
  PromptInfo get prompt => Bonds.has(Ability.push)
      ? const PromptInfo('PUSH', hold: 0.5)
      : PromptInfo.note(Bonds.unlocked(Ability.push)
          ? 'Walk with the Stone Turtle — it has to be with you to shove this.'
          : 'A heavy boulder blocks the way. Too heavy to move alone.');

  @override
  void interact() {
    if (pushed || _opening || !Bonds.has(Ability.push)) return;
    _opening = true;
    final species = creatureSpecies['stoneturtle']!;
    final player = gameRef.player;
    final from = player == null ? interactPoint : player.position + player.size / 2;
    Companion.current?.lend(species.id, 2.6);
    gameRef.add(GateHelper(species, from, interactPoint - Vector2(0, 14), onArrive: _openNow));
  }

  void _openNow() {
    Bonds.markSecret(id);
    Flame.images.load(GateArt.boulderRoll).then((img) {
      _roll = SpriteAnimation.fromFrameData(
              img,
              SpriteAnimationData.sequenced(
                  amount: GateArt.boulderRollFrames,
                  stepTime: 1 / GateArt.boulderRollFps,
                  textureSize: Vector2(96, 64),
                  loop: false))
          .createTicker();
      _openT = 0;
    }).catchError((_) {
      _openT = 1;
      _mountGround();
    });
    _setColliders(GateArt.boulderOpenColliders);
    _opening = false;
    if (hasGameRef) {
      final g = gameRef;
      if (g is BonfireGame) g.requestUpdatePriority();
    }
    SfxManager().playChime();
    GameToast.show('PUSH', body: 'Boulder moved', compact: true);
  }

  @override
  void update(double dt) {
    super.update(dt);
    final r = _roll;
    if (r != null) {
      r.update(dt);
      if (r.done()) {
        _roll = null;
        _openT = 1;
        _mountGround();
      } else {
        _openT = 0;
      }
    } else if (pushed) {
      _openT = min(1, _openT + dt * 1.5);
      _mountGround();
    }
  }

  @override
  void render(Canvas canvas) {
    final paint = Paint()..filterQuality = FilterQuality.none;
    final r = _roll;
    if (r != null) {
      r.getSprite().render(canvas, size: size, overridePaint: paint);
      return;
    }
    if (_openT < 1) {
      paint.color = Color.fromRGBO(255, 255, 255, 1 - _openT);
      _closed?.render(canvas, size: size, overridePaint: paint);
    }
    if (_openT > 0) {
      paint.color = Color.fromRGBO(255, 255, 255, _openT);
      _open?.render(canvas, size: size, overridePaint: paint);
    }
    super.render(canvas);
  }
}

/// LIGHT: a patch of darkness (Designer darkness_overlay, 92%). With the
/// glowmoth along, light_mask cuts a soft circle around it; glyphs inside
/// only show while lit (or once read).
class DarkZone extends GameComponent with PointOfInterest {
  final String id;
  double lit = 0;
  double _t = 0;

  DarkZone(Vector2 position, Vector2 size, {required this.id}) {
    this.position = position;
    this.size = size;
    renderAboveComponents = true;
  }

  @override
  Ability get poiAbility => Ability.light;
  @override
  bool get poiPending => !Bonds.secretDone(id);

  Rect get _rect => Rect.fromLTWH(position.x, position.y, size.x, size.y);

  Vector2? get _lightSource {
    final c = Companion.current;
    if (c == null || !c.present || c.species.ability != Ability.light) return null;
    return c.bodyCenter;
  }

  bool covers(Vector2 p) => _rect.contains(Offset(p.x, p.y));

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    final src = _lightSource;
    final on = src != null && _rect.inflate(56).contains(Offset(src.x, src.y));
    lit = on ? min(1, lit + dt * 1.2) : max(0, lit - dt * 0.8);
    if (lit > 0.6 && !Bonds.secretDone(id)) {
      Bonds.markSecret(id);
      GameToast.show('LIGHT', body: 'Dark fades', compact: true);
    }
  }

  @override
  void render(Canvas canvas) {
    // Soft fog of shadow — not a hard "local night" rectangle. Skip drawing
    // when Kaela is far away so distant zones don't read as black tiles.
    final player = _playerCenter(gameRef);
    final cx = position.x + size.x / 2;
    final cy = position.y + size.y / 2;
    final dist = player.distanceTo(Vector2(cx, cy));
    if (dist > 280) return;

    final src = _lightSource;
    final k = src == null ? 0.0 : lit.toDouble();
    // The glow pools between Kaela and the moth hovering behind her.
    final centre =
        src == null ? player : player + (src - player) * (0.45 * k);
    final radius = 36 + (130 + sin(_t * 2) * 4 - 36) * k;
    final open = 0.5 + 0.5 * k;
    // ~70% max so unlit patches feel like shade, not a night box.
    const dark = Color(0xB30B0A1A);
    final inner = dark.withValues(alpha: dark.a * (1 - open));
    final c = centre - position;
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(c.x, c.y),
        max(radius, max(size.x, size.y) * 0.65),
        [
          inner,
          inner,
          dark.withValues(alpha: dark.a * 0.35),
          const Color(0x000B0A1A),
        ],
        const [0.0, 0.2, 0.72, 1.0],
      )
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    final rect = (Offset.zero & Size(size.x, size.y)).inflate(6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(14)),
      paint,
    );
    super.render(canvas);
  }
}

/// An Aetherian glyph tablet: READ shows a lore line. Inside a dark zone it
/// can only be seen (and read) while the glowmoth lights it.
class GlyphTablet extends GameComponent with Interactable {
  final String id;
  final String glyph;
  Sprite? _sprite;
  DarkZone? _zone;
  bool _zoneChecked = false;
  double _pulse = 0;

  GlyphTablet(Vector2 position, {required this.id, required this.glyph}) {
    this.position = position;
    size = Vector2.all(24);
  }

  bool get read => Bonds.secretDone(id);
  bool get visible => _zone == null || _zone!.lit > 0.5 || read;

  @override
  Future<void> onLoad() async {
    _sprite = await NightTilesets.loadSprite('obstacles/glyph.png');
    NightTilesets.syncToCycle();
    return super.onLoad();
  }

  @override
  bool get canFocus => visible;
  @override
  double get interactRadius => 36;
  @override
  PromptInfo get prompt =>
      read ? const PromptInfo.note('Already read') : const PromptInfo('READ');

  @override
  void interact() {
    if (read) return;
    SfxManager().playChime();
    Bonds.markSecret(id);
    // Lore only — no shouty "GLYPH" title; re-reads stay silent.
    GameToast.show(
      '',
      body: _glyphLore[glyph] ?? '...',
      color: const Color(0xFF66FFEE),
      seconds: 3.5,
    );
  }

  @override
  void update(double dt) {
    super.update(dt);
    _pulse += dt * 2.5;
    if (!_zoneChecked && isMounted) {
      _zoneChecked = true;
      for (final z in gameRef.query<DarkZone>()) {
        if (z.covers(absoluteCenter)) _zone = z;
      }
    }
  }

  @override
  void render(Canvas canvas) {
    if (!visible && _zoneChecked) return;
    if (!_zoneChecked) return;
    final a = _zone == null || read ? 1.0 : ((_zone!.lit - 0.5) * 2).clamp(0.0, 1.0);
    canvas.drawCircle(
        const Offset(12, 12),
        12 + sin(_pulse) * 2,
        Paint()
          ..color = const Color(0xFF66FFEE).withValues(alpha: (read ? 0.12 : 0.3) * a)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    _sprite?.render(canvas,
        size: size,
        overridePaint: Paint()
          ..filterQuality = FilterQuality.none
          ..color = Color.fromRGBO(255, 255, 255, a));
    super.render(canvas);
  }
}

/// A small glimmer chest behind a boulder: OPEN for glimmer.
class GlimmerStash extends GameComponent with Interactable {
  final String id;
  final int amount;
  Sprite? _chest;
  SpriteAnimation? _spark;
  SpriteAnimationTicker? _sparkT;

  GlimmerStash(Vector2 position, {required this.id, required this.amount}) {
    this.position = position;
    size = Vector2.all(32);
  }

  bool get opened => Bonds.secretDone(id);

  @override
  Future<void> onLoad() async {
    if (opened) {
      removeFromParent();
      return;
    }
    _chest = await NightTilesets.loadSprite('obstacles/chest_plain.png');
    NightTilesets.syncToCycle();
    final img = await Flame.images.load('obstacles/fetch_sparkle_anim.png');
    _spark = SpriteAnimation.fromFrameData(
        img, SpriteAnimationData.sequenced(amount: 4, stepTime: 1 / 6, textureSize: Vector2.all(16)));
    _sparkT = _spark!.createTicker();
    return super.onLoad();
  }

  @override
  bool get canFocus => !opened;
  @override
  PromptInfo get prompt => const PromptInfo('OPEN');

  @override
  void interact() {
    if (opened) return;
    Bonds.markSecret(id);
    Bonds.addGlimmer(amount);
    SfxManager().playChime();
    GameToast.show('+$amount glimmer', color: const Color(0xFFFFE08A), compact: true);
    removeFromParent();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _sparkT?.update(dt);
  }

  @override
  void render(Canvas canvas) {
    if (opened) return;
    final paint = Paint()..filterQuality = FilterQuality.none;
    _chest?.render(canvas, size: size, overridePaint: paint);
    _sparkT?.getSprite().render(canvas, position: Vector2(17, -2), size: Vector2.all(16), overridePaint: paint);
    super.render(canvas);
  }
}

/// DIG: something buried. Invisible until the brookling is along and close;
/// then a shimmer marks the spot and DIG finds glimmer.
class BuriedItem extends GameComponent with Interactable, PointOfInterest {
  final String id;
  final int amount;
  SpriteAnimationTicker? _shimmer;
  double _show = 0;

  BuriedItem(Vector2 position, {required this.id, required this.amount}) {
    this.position = position;
    size = Vector2.all(24);
  }

  bool get found => Bonds.secretDone(id);

  @override
  Future<void> onLoad() async {
    final img = await Flame.images.load('obstacles/shimmer_anim.png');
    _shimmer = SpriteAnimation.fromFrameData(
            img, SpriteAnimationData.sequenced(amount: 4, stepTime: 1 / 6, textureSize: Vector2.all(64)))
        .createTicker();
    return super.onLoad();
  }

  bool get _sensed => Bonds.has(Ability.dig) && _playerCenter(gameRef).distanceTo(absoluteCenter) < 110;

  @override
  Ability get poiAbility => Ability.dig;
  @override
  bool get poiPending => !found;
  @override
  bool get canFocus => !found && _show > 0.5;
  @override
  double get interactRadius => 40;
  @override
  PromptInfo get prompt => Bonds.has(Ability.dig)
      ? const PromptInfo('DIG', hold: 0.6)
      : PromptInfo.note(Bonds.unlocked(Ability.dig)
          ? 'Something buried. Walk with the brookling to dig it up.'
          : 'Disturbed earth. Something small might know what lies under.');

  @override
  void interact() {
    if (found || !Bonds.has(Ability.dig)) return;
    Bonds.markSecret(id);
    Bonds.addGlimmer(amount);
    SfxManager().playChime();
    GameToast.show('+$amount glimmer', color: const Color(0xFFFFE08A), compact: true);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _shimmer?.update(dt);
    final want = !found && _sensed ? 1.0 : 0.0;
    _show += (want - _show).clamp(-dt * 2, dt * 2);
  }

  @override
  void render(Canvas canvas) {
    if (_show <= 0.02) return;
    final paint = Paint()
      ..filterQuality = FilterQuality.none
      ..color = Color.fromRGBO(255, 255, 255, _show);
    canvas.drawOval(const Rect.fromLTWH(3, 12, 18, 9), Paint()..color = const Color(0xFF4A3A28).withValues(alpha: 0.7 * _show));
    _shimmer?.getSprite().render(canvas, position: Vector2(-12, -18), size: Vector2.all(48), overridePaint: paint);
    super.render(canvas);
  }
}

/// SCENT: Designer's 2x2 bramble (bramble_closed / bramble_open, 64x64,
/// swapped in place) plugging the path into the hushdeer's moonflower glade.
/// With the vine fox along, hold E to nose through; the open bramble keeps
/// only its side clumps solid, leaving a north-south passage ([passage],
/// x 16-48 px) that Kaela's feet hitbox fits through.
class HiddenPath extends GameComponent with Interactable, PointOfInterest {
  final String id;

  /// Solid rects (x, y, w, h in the 64x64 art) from bramble_closed.json /
  /// bramble_open.json.
  // Closed: plug from mid-north through the south row. A feet-only strip at
  // y=39 let Kaela walk through the foliage (approach is from the north).
  static List<Rect> get closedColliders => ObstacleMasks.brambleClosed;
  static List<Rect> get openColliders => ObstacleMasks.brambleOpen;

  /// The walkable middle of the open bramble ('passage' x 16, w 32).
  static const passage = (x: 16.0, w: 32.0);

  Sprite? _closed;
  Sprite? _openSprite;
  SpriteAnimationTicker? _motes;
  SpriteAnimationTicker? _shimmer;
  final _hits = <RectangleHitbox>[];
  double _open;
  bool _opening = false;

  HiddenPath(Vector2 position, Vector2 size, {required this.id}) : _open = Bonds.secretDone(id) ? 1 : 0 {
    this.position = position;
    this.size = size;
  }

  bool get revealed => Bonds.secretDone(id);

  // Default GameComponent sorts on rectCollision.bottom — open side-clumps
  // sit on the south edge, so Kaela walking the N→S gap drew under the
  // foliage. Open: sort as a low bush; closed: south thicket edge.
  @override
  int get priority {
    final foot = revealed ? size.y * 0.22 : size.y * 0.92;
    return LayerPriority.getComponentPriority((position.y + foot).floor());
  }

  @override
  Future<void> onLoad() async {
    await ObstacleMasks.ensureLoaded();
    // Solid before art awaits (add() needs gameRef — not safe in constructor).
    _open = revealed ? 1 : 0;
    _setColliders(revealed ? openColliders : closedColliders);
    _closed = await NightTilesets.loadSprite('obstacles/bramble_closed.png');
    _openSprite = await NightTilesets.loadSprite('obstacles/bramble_open.png');
    NightTilesets.syncToCycle();
    final motes = await Flame.images.load('obstacles/bramble_open_motes_anim.png');
    _motes = SpriteAnimation.fromFrameData(
            motes, SpriteAnimationData.sequenced(amount: 4, stepTime: 1 / 6, textureSize: Vector2.all(64)))
        .createTicker();
    final shimmer = await Flame.images.load('obstacles/shimmer_anim.png');
    _shimmer = SpriteAnimation.fromFrameData(
            shimmer, SpriteAnimationData.sequenced(amount: 4, stepTime: 1 / 6, textureSize: Vector2.all(64)))
        .createTicker();
    _open = revealed ? 1 : 0;
    _setColliders(revealed ? openColliders : closedColliders);
    return super.onLoad();
  }

  void _setColliders(List<Rect> rects) {
    for (final h in _hits) {
      h.removeFromParent();
    }
    _hits.clear();
    final k = size.x / 64; // art is 64 px; the object is 2x2 tiles
    for (final r in rects) {
      final h = RectangleHitbox(
        position: Vector2(r.left * k, r.top * k),
        size: Vector2(r.width * k, r.height * k),
        isSolid: true,
        collisionType: CollisionType.active,
      );
      _hits.add(h);
      add(h);
    }
  }

  void refreshColliders() {
    _setColliders(revealed ? openColliders : closedColliders);
  }

  void applyColliderRects(List<Rect> rects) => _setColliders(rects);

  @override
  Ability get poiAbility => Ability.scent;
  @override
  bool get poiPending => !revealed;

  // North trail approach (ridge → thorns → glade). A south interact point
  // sat behind the closed collider after the plug was thickened, so E never
  // focused. Matches the main-route bramble's stand point.
  @override
  Vector2 get interactPoint =>
      absolutePosition + Vector2(size.x / 2, size.y * 20 / 64);
  @override
  double get interactRadius => 46;
  @override
  bool get canFocus => !revealed && !_opening;

  // Same copy as woods_brambles (east-grove memory fragment) — one fox verb.
  @override
  PromptInfo get prompt => Bonds.has(Ability.scent)
      ? const PromptInfo('SNIFF A WAY THROUGH', hold: 0.5)
      : PromptInfo.note(Bonds.unlocked(Ability.scent)
          ? 'Thorns. Walk with the vine fox — it can sniff a way through.'
          : 'Thorns. Something with a good nose could find a way through.');

  @override
  void interact() {
    if (revealed || _opening || !Bonds.has(Ability.scent)) return;
    _opening = true;
    final species = creatureSpecies['vinefox']!;
    final player = gameRef.player;
    final from = player == null ? interactPoint : player.position + player.size / 2;
    Companion.current?.lend(species.id, 2.6);
    gameRef.add(GateHelper(species, from, interactPoint - Vector2(0, 14), onArrive: _openNow));
  }

  void _openNow() {
    Bonds.markSecret(id);
    _setColliders(openColliders);
    _open = max(_open, 0.05); // kick the swap so it doesn't look still shut
    _opening = false;
    if (hasGameRef) {
      final g = gameRef;
      if (g is BonfireGame) g.requestUpdatePriority();
    }
    SfxManager().playChime();
    GameToast.show('SNIFF', body: 'Path found', compact: true);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _shimmer?.update(dt);
    _motes?.update(dt);
    if (revealed) _open = min(1, _open + dt * 1.5);
  }

  @override
  void render(Canvas canvas) {
    final paint = Paint()..filterQuality = FilterQuality.none;
    if (_open < 1) {
      paint.color = Color.fromRGBO(255, 255, 255, 1 - _open);
      _closed?.render(canvas, size: size, overridePaint: paint);
    }
    if (_open > 0) {
      paint.color = Color.fromRGBO(255, 255, 255, _open.toDouble());
      _openSprite?.render(canvas, size: size, overridePaint: paint);
      _motes?.getSprite().render(canvas, size: size, overridePaint: paint);
    } else if (Bonds.has(Ability.scent)) {
      // the vine fox smells the moonflower path under the thorns
      paint.color = const Color(0xCCFFFFFF);
      _shimmer?.getSprite().render(canvas, size: size, overridePaint: paint);
    }
    super.render(canvas);
  }
}

/// Mossy rock clutter (woods `rock_moss`). Standalone night twin via
/// [NightTilesets] — was an atlas `dynamicAbove` tile that still read day-bright.
class RockMoss extends GameDecorationWithCollision {
  /// From woods tileset tile 189 collision object.
  static const collider = Rect.fromLTWH(5, 5, 27, 27);

  RockMoss(Vector2 position, [Vector2? size])
      : super.withSprite(
          sprite: NightTilesets.loadSprite('obstacles/rock_moss.png'),
          position: position,
          size: size ?? Vector2.all(32),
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

  @override
  int get priority => LayerPriority.getComponentPriority(
        (position.y + size.y * 0.92).floor(),
      );

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    NightTilesets.syncToCycle();
  }
}

/// Hollow stump scenery in the mossy hollow (sweetroot sits on grass nearby
/// as [SweetrootDrop]). Only the trunk base collides.
class SweetrootStump extends GameComponent with Interactable {
  /// From sweetroot_stump art (64x64 art px). Mutable for mask editor.
  static Rect collider = const Rect.fromLTWH(16, 30, 32, 25);
  static final pickAt = Vector2(31, 59);

  Sprite? _plain;

  SweetrootStump(Vector2 position, [Vector2? size]) {
    this.position = position;
    this.size = size ?? Vector2.all(64);
  }

  double get _k => size.x / 64;

  @override
  Future<void> onLoad() async {
    _plain = await NightTilesets.loadSprite('obstacles/sweetroot_stump_plain.png');
    NightTilesets.syncToCycle();
    applyColliderRects([collider]);
    return super.onLoad();
  }

  void applyColliderRects(List<Rect> rects) {
    if (rects.isEmpty) return;
    collider = rects.first;
    for (final h in children.whereType<RectangleHitbox>().toList()) {
      h.removeFromParent();
    }
    final r = collider;
    add(RectangleHitbox(
      position: Vector2(r.left, r.top) * _k,
      size: Vector2(r.width, r.height) * _k,
      isSolid: true,
      collisionType: CollisionType.passive,
    ));
  }

  @override
  Vector2 get interactPoint => absolutePosition + pickAt * _k;
  @override
  double get interactRadius => 28;

  @override
  PromptInfo get prompt => const PromptInfo.note('An old, hollow stump.');

  @override
  void interact() {}

  @override
  void render(Canvas canvas) {
    final paint = Paint()..filterQuality = FilterQuality.none;
    _plain?.render(canvas, size: size, overridePaint: paint);
    super.render(canvas);
  }
}

/// Vine fox sweetroot on the grass by the hollow stump — static drop art,
/// walk over to pick up (same feel as [RiverPebble]).
class SweetrootDrop extends GameComponent {
  Sprite? _drop;
  bool _gone;

  SweetrootDrop(Vector2 position)
      : _gone = Bonds.hasItem('sweetroot') || Bonds.usedItem('sweetroot') {
    this.position = position;
    size = Vector2.all(32);
  }

  @override
  Future<void> onLoad() async {
    try {
      _drop = await Sprite.load('sprites/items/sweetroot_drop.png');
    } catch (_) {
      _drop = null;
    }
    return super.onLoad();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_gone) return;
    if (_playerCenter(gameRef).distanceTo(absoluteCenter) < 22) {
      _gone = true;
      Bonds.giveItem('sweetroot');
      SfxManager().playChime();
      GameToast.show('SWEETROOT', color: const Color(0xFFFFC07A), compact: true, item: 'sweetroot');
    }
  }

  @override
  void render(Canvas canvas) {
    if (_gone) return;
    final paint = Paint()..filterQuality = FilterQuality.none;
    final drop = _drop;
    if (drop != null) {
      drop.render(canvas, size: size, overridePaint: paint);
    } else {
      canvas.drawCircle(
        Offset(size.x / 2, size.y / 2),
        6,
        Paint()..color = const Color(0xFFFFC07A),
      );
    }
    super.render(canvas);
  }
}

/// The brookling's river pebble: walk over it to pick it up.
class RiverPebble extends GameComponent {
  final String id;
  SpriteAnimationTicker? _anim;
  bool _gone;

  RiverPebble(Vector2 position, {required this.id}) : _gone = Bonds.secretDone(id) {
    this.position = position;
    size = Vector2.all(16);
  }

  @override
  Future<void> onLoad() async {
    // frame 0 = the pebble, frame 1 = a quick glint (1.2 s / 0.18 s)
    final img = await Flame.images.load('creatures/river_pebble_sparkle.png');
    final n = max(1, img.width ~/ 16);
    _anim = SpriteAnimation.fromFrameData(
            img,
            SpriteAnimationData.variable(
                amount: n, stepTimes: [for (var i = 0; i < n; i++) i == 0 ? 1.2 : 0.18], textureSize: Vector2.all(16)))
        .createTicker();
    return super.onLoad();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _anim?.update(dt);
    if (_gone) return;
    if (_playerCenter(gameRef).distanceTo(absoluteCenter) < 20) {
      _gone = true;
      Bonds.markSecret(id);
      Bonds.giveItem('pebble');
      SfxManager().playChime();
      GameToast.show('RIVER PEBBLE', color: const Color(0xFF9FD0FF), compact: true, item: 'pebble');
    }
  }

  @override
  void render(Canvas canvas) {
    if (_gone) return;
    _anim?.getSprite().render(canvas, size: size, overridePaint: Paint()..filterQuality = FilterQuality.none);
    super.render(canvas);
  }
}

/// Moonflowers: a hint trail to the hushdeer's glade. By day the plain
/// flower; as night falls its glow (moonflower_glow.png, 2 frames ping-pong
/// at 0.9 s) fades in on top. While Dao's errand (#31) is open, one can be
/// picked for him.
class Moonflower extends GameComponent with Interactable {
  Sprite? _plain;
  SpriteAnimationTicker? _glow;

  /// [position]: top-left of the 16x16 Tiled object; the 16x24 sprite
  /// stands on its bottom edge.
  Moonflower(Vector2 position) {
    this.position = position - Vector2(0, 8);
    size = Vector2(16, 24);
  }

  @override
  Future<void> onLoad() async {
    _plain = await Sprite.load('creatures/moonflower.png');
    final img = await Flame.images.load('creatures/moonflower_glow.png');
    _glow = SpriteAnimation.fromFrameData(img,
            SpriteAnimationData.sequenced(amount: max(1, img.width ~/ 16), stepTime: 0.9, textureSize: Vector2(16, 24)))
        .createTicker();
    return super.onLoad();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _glow?.update(dt);
  }

  @override
  bool get canFocus => DaoErrand.wantsFlower;

  @override
  double get interactRadius => 30;

  @override
  PromptInfo get prompt => const PromptInfo('PICK FOR DAO');

  @override
  void interact() {
    if (!DaoErrand.wantsFlower) return;
    DaoErrand.pick();
    SfxManager().playChime();
    GameToast.show('MOONFLOWER', body: 'For Dao at the noodle shop', compact: true);
  }

  @override
  void render(Canvas canvas) {
    final paint = Paint()..filterQuality = FilterQuality.none;
    _plain?.render(canvas, size: size, overridePaint: paint);
    final n = DayCycle.darkness(DayCycle.time.value);
    if (n > 0) {
      paint.color = Color.fromRGBO(255, 255, 255, n);
      _glow?.getSprite().render(canvas, size: size, overridePaint: paint);
    }
    super.render(canvas);
  }
}
