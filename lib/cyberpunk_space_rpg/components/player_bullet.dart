import 'dart:math';

import 'package:bonfire/bonfire.dart';
import 'package:bonfire/util/collision_game_component.dart';
import 'package:flutter/material.dart';

import 'drone_spawn.dart';
import 'pixel_combat_draw.dart';
import 'sentinel_drone.dart';
import 'uec_drone.dart';
import '../game/progression.dart';
import '../game/well_rested.dart';

enum BulletKind { auto, pulse }

/// Player projectile. Uses [GameComponent] (not [GameDecoration]) so Bonfire
/// cannot treat a null animation as finished and remove the shot on web.
class PlayerBullet extends GameComponent {
  static const double _autoSpeed = 420;
  static const double _pulseSpeed = 520;
  static const double _autoRange = 540;
  static const double _pulseRange = 240;
  static const int _autoDamage = 18;
  static const int _pulseDamage = 28;
  static const double bulletSize = 14;
  static final Vector2 spriteSize = Vector2(28, 12);
  static final Vector2 pulseSpriteSize = Vector2(36, 16);

  /// Ignore map collisions until the shot has cleared Kaela's feet tile.
  static const double _muzzleClear = 22;

  final Vector2 _velocity;
  final double _angle;
  final BulletKind kind;
  final double _maxDistance;
  final int _damage;
  final double _slowSeconds;
  int _pierceLeft;
  double _traveled = 0;
  bool _done = false;
  final Set<int> _hitIds = {};

  PlayerBullet(
    Vector2 position,
    Vector2 direction, {
    this.kind = BulletKind.auto,
  })  : _velocity = direction *
            (kind == BulletKind.pulse ? _pulseSpeed : _autoSpeed),
        _angle = atan2(direction.y, direction.x),
        _maxDistance = kind == BulletKind.pulse ? _pulseRange : _autoRange,
        _damage = WellRested.applyDamage(
          (kind == BulletKind.pulse ? _pulseDamage : _autoDamage) +
              Progression.bonusDamage,
        ),
        _slowSeconds = kind == BulletKind.pulse ? 1.4 : 0,
        _pierceLeft = kind == BulletKind.pulse ? 3 : 0 {
    this.position = position;
    size = (kind == BulletKind.pulse ? pulseSpriteSize : spriteSize).clone();
    renderAboveComponents = true;
  }

  @override
  Future<void> onLoad() async {
    paint.filterQuality = FilterQuality.none;
    final r = kind == BulletKind.pulse ? 8.0 : 6.0;
    add(CircleHitbox(
      radius: r,
      position: size / 2,
      anchor: Anchor.center,
      collisionType: CollisionType.active,
    ));
    return super.onLoad();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_done) return;
    final step = _velocity * min(dt, 1 / 30);
    position += step;
    _traveled += step.length;

    if (_traveled > _maxDistance) {
      removeFromParent();
    }
  }

  void _finish() {
    _done = true;
    removeFromParent();
  }

  @override
  void onCollisionStart(
      Set<Vector2> intersectionPoints, PositionComponent other) {
    if (_done) {
      super.onCollisionStart(intersectionPoints, other);
      return;
    }
    // Don't eat our own shots on Kaela / other bullets.
    if (other is SimplePlayer || other is PlayerBullet) {
      super.onCollisionStart(intersectionPoints, other);
      return;
    }
    if (other is UECDrone && !other.isDead) {
      _hitHostile(other, () {
        other.takeDamage(_damage, knockbackDir: _velocity);
        if (_slowSeconds > 0) other.applySlow(_slowSeconds);
      });
    } else if (other is SentinelDrone &&
        !other.isDead &&
        !other.combatSuppressed) {
      _hitHostile(other, () {
        other.takeDamage(_damage, knockbackDir: _velocity);
        if (_slowSeconds > 0) other.applySlow(_slowSeconds);
      });
    } else if (other is DroneSpawnPoint && !other.isDead) {
      _hitHostile(other, () {
        other.takeDamage(_damage, knockbackDir: _velocity);
      });
    } else if (_traveled >= _muzzleClear &&
        (other is TileWithCollision ||
            other is CollisionMapComponent ||
            other is GameDecorationWithCollision)) {
      _finish();
    }
    super.onCollisionStart(intersectionPoints, other);
  }

  void _hitHostile(PositionComponent other, void Function() apply) {
    final id = identityHashCode(other);
    if (!_hitIds.add(id)) return;
    apply();
    if (kind == BulletKind.pulse && _pierceLeft > 1) {
      _pierceLeft--;
      return;
    }
    _finish();
  }

  @override
  void render(Canvas canvas) {
    final cx = size.x / 2;
    final cy = size.y / 2;
    final pulse = kind == BulletKind.pulse;
    final shell = Color(pulse ? 0xFF22CCBB : 0xFF00B8CC);
    final core = Color(pulse ? 0xFFAAFFF8 : 0xFF66F0FF);
    final rimCol = Color(pulse ? 0xFF66FFEE : 0xFF00E5FF);

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(_angle);
    PixelCombatDraw.bolt(
      canvas,
      center: Offset.zero,
      length: pulse ? 28 : 22,
      thickness: pulse ? 6 : 4,
      shell: shell,
      core: core,
      tip: const Color(0xFFFFFFFF),
    );
    // Outer shell rim so the bolt still reads at world zoom.
    final halfL = (pulse ? 14.0 : 11.0);
    final halfT = (pulse ? 3.0 : 2.0);
    canvas.drawRect(
      PixelCombatDraw.snapRect(-halfL, -halfT, halfL * 2, halfT * 2),
      PixelCombatDraw.stroke(rimCol),
    );
    canvas.restore();
  }
}
