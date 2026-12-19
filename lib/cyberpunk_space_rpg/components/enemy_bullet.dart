import 'dart:math';
import 'package:bonfire/bonfire.dart';
import 'package:flutter/material.dart';
import 'custom_player.dart';
import 'pixel_combat_draw.dart';

/// Orange UEC pulse fired by sniper drones — hard-pixel bolt, no soft glow.
class EnemyBullet extends GameDecoration {
  static const double _speed = 260;
  static const double _maxDistance = 480;
  static const double _hitRadius = 14;
  static const double bulletSize = 10;

  final Vector2 _velocity;
  final double _angle;
  final int damage;
  double _traveled = 0;
  bool _hit = false;

  EnemyBullet(Vector2 position, Vector2 direction, {this.damage = 14})
      : _velocity = direction.normalized() * _speed,
        _angle = atan2(direction.y, direction.x),
        super(position: position, size: Vector2.all(bulletSize));

  @override
  void update(double dt) {
    super.update(dt);
    if (_hit) return;

    final step = _velocity * min(dt, 1 / 30);
    position += step;
    _traveled += step.length;
    if (_traveled > _maxDistance) {
      removeFromParent();
      return;
    }

    final player = gameRef.player;
    if (player == null) return;
    final toPlayer =
        (player.position + player.size / 2) - (position + size / 2);
    if (toPlayer.length < _hitRadius) {
      _hit = true;
      CustomPlayer.applyDamage(damage);
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    // Opaque hard pixels only — no travel fade (that softens binary alpha).
    final cx = size.x / 2;
    final cy = size.y / 2;
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(_angle);
    PixelCombatDraw.bolt(
      canvas,
      center: Offset.zero,
      length: 10,
      thickness: 4,
      shell: const Color(0xFFFF6622),
      core: const Color(0xFFFFCC66),
      tip: const Color(0xFFFFEEAA),
    );
    canvas.restore();
  }
}
