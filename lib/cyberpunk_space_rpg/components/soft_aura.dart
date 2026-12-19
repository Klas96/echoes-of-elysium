import 'dart:math' show max;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class _AuraCache {
  ui.Shader? shader;
  Offset? center;
  int rKey = -1;
  int aKey = -1;
  int cKey = -1;
}

final _scratch = Paint();
final _caches = Expando<_AuraCache>('softAura');

/// Soft body glow without [MaskFilter.blur] (hard circle on web / laggy).
/// Radial falloff reads as a halo; draw under the sprite.
///
/// Caches the radial shader on the caller's [paint] (or a shared scratch)
/// so night walk/combat with many auras does not allocate a Gradient every
/// frame. Pulse alpha is quantized so small sin() wobble keeps the cache.
void paintSoftAura(
  Canvas canvas,
  Offset center,
  double radius,
  Color color, {
  double coreAlpha = 0.28,
  Paint? paint,
}) {
  final p = paint ?? _scratch;
  final cache = _caches[p] ??= _AuraCache();
  // Quantize pulse so sin()-wobble auras (NPC / stones / companions) reuse
  // one RadialGradient instead of createShader every frame (EOE-118).
  final aKey = (coreAlpha * 20).round();
  final rKey = ((radius + 1) / 2).floor(); // 2px radius buckets
  final cKey = Object.hash(color.r, color.g, color.b);
  final cx = center.dx.roundToDouble();
  final cy = center.dy.roundToDouble();
  final centerKey = Offset(cx, cy);
  final drawR = max(2.0, rKey * 2.0);
  if (cache.shader == null ||
      cache.center != centerKey ||
      cache.rKey != rKey ||
      cache.aKey != aKey ||
      cache.cKey != cKey) {
    final core = aKey / 20.0;
    cache
      ..center = centerKey
      ..rKey = rKey
      ..aKey = aKey
      ..cKey = cKey
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: core),
          color.withValues(alpha: core * 0.45),
          color.withValues(alpha: 0),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: centerKey, radius: drawR));
  }
  p
    ..maskFilter = null
    ..shader = cache.shader;
  canvas.drawCircle(centerKey, drawR, p);
  p.shader = null;
}
