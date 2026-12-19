import 'dart:math';
import 'dart:ui';

import 'package:bonfire/bonfire.dart';
import 'package:flutter/material.dart';

import 'pixel_combat_draw.dart';

/// Short cyan flare at the shot origin — hard pixels, no soft blur bloom.
class MuzzleFlash extends GameComponent {
  final Vector2 dir;
  double _age = 0;
  static const _life = 0.11;
  final _rng = Random();
  late final List<Offset> _sparks;

  MuzzleFlash(Vector2 center, this.dir) {
    position = center - Vector2.all(12);
    size = Vector2.all(24);
    _sparks = List.generate(5, (_) {
      final spread = (_rng.nextDouble() - 0.5) * 0.9;
      final len = 4.0 + _rng.nextDouble() * 7;
      final ang = atan2(dir.y, dir.x) + spread;
      return Offset(cos(ang) * len, sin(ang) * len);
    });
  }

  @override
  void update(double dt) {
    super.update(dt);
    _age += dt;
    if (_age >= _life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final u = (_age / _life).clamp(0.0, 1.0);
    final fade = (1.0 - u);
    final stretch = 1.0 + u * 1.8;
    final cx = size.x / 2;
    final cy = size.y / 2;
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(atan2(dir.y, dir.x));
    PixelCombatDraw.muzzle(
      canvas,
      fade: fade,
      sparks: _sparks.map((s) => s * (0.6 + u)).toList(),
      stretch: stretch,
    );
    canvas.restore();
  }
}

/// Expanding ring for Anchor (and similar radial abilities).
/// Hard 1px square stroke — no MaskFilter blur.
class AbilityRing extends GameComponent {
  final Color color;
  final double maxRadius;
  final double life;
  final double stroke;
  double _age = 0;

  AbilityRing(
    Vector2 center, {
    this.color = const Color(0xFFAA44FF),
    this.maxRadius = 90,
    this.life = 0.35,
    this.stroke = 2,
  }) {
    final pad = maxRadius + 12;
    position = center - Vector2.all(pad);
    size = Vector2.all(pad * 2);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _age += dt;
    if (_age >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final u = (_age / life).clamp(0.0, 1.0);
    final fade = (1.0 - u);
    if (fade <= 0.2) return; // binary on/off — expand, then pop
    final r = (maxRadius * (0.2 + 0.8 * u)).roundToDouble();
    final c = Offset(size.x / 2, size.y / 2);
    final ring = PixelCombatDraw.stroke(
      color,
      width: max(1.0, stroke.roundToDouble()),
    );
    canvas.drawCircle(c, r, ring);
    // Cardinal ticks so the ring still reads as pixel FX, not a soft disc.
    final tick = PixelCombatDraw.fill(color);
    final t = max(1.0, (r * 0.08).roundToDouble());
    canvas.drawRect(
      PixelCombatDraw.snapRect(c.dx - t / 2, c.dy - r, t, t),
      tick,
    );
    canvas.drawRect(
      PixelCombatDraw.snapRect(c.dx - t / 2, c.dy + r - t, t, t),
      tick,
    );
    canvas.drawRect(
      PixelCombatDraw.snapRect(c.dx - r, c.dy - t / 2, t, t),
      tick,
    );
    canvas.drawRect(
      PixelCombatDraw.snapRect(c.dx + r - t, c.dy - t / 2, t, t),
      tick,
    );
  }
}
