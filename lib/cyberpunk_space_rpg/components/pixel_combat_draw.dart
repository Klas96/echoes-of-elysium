import 'dart:math' as math;
import 'dart:ui';

/// Crisp integer-pixel helpers for combat FX/UI.
///
/// Prefer these over [MaskFilter.blur], rounded capsules, and anti-aliased
/// strokes so shots and bars match the hard 32×32 nearest-neighbour look.
class PixelCombatDraw {
  PixelCombatDraw._();

  static Paint fill(Color color) => Paint()
    ..color = color
    ..style = PaintingStyle.fill
    ..isAntiAlias = false
    ..filterQuality = FilterQuality.none;

  static Paint stroke(Color color, {double width = 1}) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.square
    ..strokeJoin = StrokeJoin.miter
    ..isAntiAlias = false
    ..filterQuality = FilterQuality.none;

  /// Snap a world/UI rect to whole pixels so scaled canvases stay hard-edged.
  static Rect snapRect(double x, double y, double w, double h) {
    final left = x.floorToDouble();
    final top = y.floorToDouble();
    final right = (x + w).ceilToDouble();
    final bottom = (y + h).ceilToDouble();
    return Rect.fromLTRB(left, top, math.max(left + 1, right), math.max(top + 1, bottom));
  }

  /// Opaque HP/shield/status bar: ink track, solid fill, 1px outline.
  static void bar(
    Canvas canvas, {
    required double x,
    required double y,
    required double width,
    required double height,
    required double fillFraction,
    required Color fillColor,
    Color track = const Color(0xFF050814),
    Color outline = const Color(0xFF1A2030),
  }) {
    final trackR = snapRect(x, y, width, height);
    canvas.drawRect(trackR, fill(track));
    final t = fillFraction.clamp(0.0, 1.0);
    if (t > 0) {
      final fw = math.max(1.0, (trackR.width * t).floorToDouble());
      canvas.drawRect(
        Rect.fromLTWH(trackR.left, trackR.top, fw, trackR.height),
        fill(fillColor),
      );
    }
    canvas.drawRect(trackR, stroke(outline));
  }

  /// Axis-aligned hard bolt (caller rotates canvas). Outer shell + bright core.
  static void bolt(
    Canvas canvas, {
    required Offset center,
    required double length,
    required double thickness,
    required Color shell,
    required Color core,
    Color? tip,
  }) {
    final halfL = length / 2;
    final halfT = thickness / 2;
    final shellR = snapRect(
      center.dx - halfL,
      center.dy - halfT,
      length,
      thickness,
    );
    canvas.drawRect(shellR, fill(shell));
    final coreH = math.max(1.0, (thickness * 0.4).floorToDouble());
    final coreR = snapRect(
      center.dx - halfL + 1,
      center.dy - coreH / 2,
      math.max(1.0, length - 2),
      coreH,
    );
    canvas.drawRect(coreR, fill(core));
    if (tip != null) {
      final tipX = shellR.right - 2;
      canvas.drawRect(
        snapRect(tipX, center.dy - 1, 2, 2),
        fill(tip),
      );
    }
  }

  /// 1px aim laser with a square tip marker (sniper telegraph).
  static void laser(
    Canvas canvas, {
    required Offset from,
    required Offset to,
    required Color color,
    int thickness = 1,
  }) {
    final a = Offset(from.dx.roundToDouble(), from.dy.roundToDouble());
    final b = Offset(to.dx.roundToDouble(), to.dy.roundToDouble());
    final paint = stroke(color, width: thickness.toDouble());
    canvas.drawLine(a, b, paint);
    // Tip block — reads as a hard pixel reticle, not a soft disc.
    final tip = snapRect(b.dx - 1, b.dy - 1, 3, 3);
    canvas.drawRect(tip, fill(color));
  }

  /// Scout lunge corridor: hard dashed 1px ray + square tip (phone-fat tell).
  ///
  /// Draws [dashes] opaque segments along [from]→[to] so travel reads without
  /// soft alpha. Tip block marks the surge end.
  static void lungeCorridor(
    Canvas canvas, {
    required Offset from,
    required Offset to,
    required Color color,
    int thickness = 2,
    int dashes = 5,
  }) {
    final a = Offset(from.dx.roundToDouble(), from.dy.roundToDouble());
    final b = Offset(to.dx.roundToDouble(), to.dy.roundToDouble());
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final len2 = dx * dx + dy * dy;
    if (len2 < 1) return;
    final paint = stroke(color, width: thickness.toDouble());
    final n = math.max(2, dashes);
    for (var i = 0; i < n; i++) {
      // On / off pairs along the ray — binary segments, no fade.
      if (i.isOdd) continue;
      final t0 = i / n;
      final t1 = math.min(1.0, (i + 1) / n);
      final p0 = Offset(a.dx + dx * t0, a.dy + dy * t0);
      final p1 = Offset(a.dx + dx * t1, a.dy + dy * t1);
      canvas.drawLine(
        Offset(p0.dx.roundToDouble(), p0.dy.roundToDouble()),
        Offset(p1.dx.roundToDouble(), p1.dy.roundToDouble()),
        paint,
      );
    }
    canvas.drawRect(snapRect(b.dx - 2, b.dy - 2, 4, 4), fill(color));
  }

  /// Frontal shield arc: segmented 1px stroke + square end caps (phone-readable).
  ///
  /// [facingAngle] is radians (0 = +X). Arc spans `[facing - halfAngle, facing + halfAngle]`.
  static void shieldArc(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required double facingAngle,
    required double halfAngle,
    required Color color,
    int thickness = 1,
    int segments = 14,
  }) {
    final c = Offset(center.dx.roundToDouble(), center.dy.roundToDouble());
    final r = math.max(2.0, radius.roundToDouble());
    final start = facingAngle - halfAngle;
    final span = halfAngle * 2;
    final steps = math.max(4, segments);
    final paint = stroke(color, width: thickness.toDouble());
    Offset? prev;
    Offset? first;
    Offset? last;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final a = start + span * t;
      final p = Offset(
        (c.dx + math.cos(a) * r).roundToDouble(),
        (c.dy + math.sin(a) * r).roundToDouble(),
      );
      first ??= p;
      last = p;
      if (prev != null && (prev.dx != p.dx || prev.dy != p.dy)) {
        canvas.drawLine(prev, p, paint);
      }
      prev = p;
    }
    // End caps — thick square ticks so the cone edges read on a phone.
    if (first != null) {
      canvas.drawRect(snapRect(first.dx - 1, first.dy - 1, 3, 3), fill(color));
    }
    if (last != null) {
      canvas.drawRect(snapRect(last.dx - 1, last.dy - 1, 3, 3), fill(color));
    }
  }

  /// Hard muzzle sparks: rect core + 1px rays (opaque; shrink with [fade]).
  static void muzzle(
    Canvas canvas, {
    required double fade,
    required List<Offset> sparks,
    required double stretch,
    Color shell = const Color(0xFF22AABB),
    Color core = const Color(0xFFE8FFFF),
    Color spark = const Color(0xFF66F0FF),
  }) {
    final a = fade.clamp(0.0, 1.0);
    if (a <= 0.2) return; // binary: on or off — no soft alpha fringe
    final w = (10 * stretch * a).floorToDouble().clamp(4.0, 18.0);
    final h = math.max(2.0, (5 * a).floorToDouble());
    canvas.drawRect(snapRect(2, -h / 2, w, h), fill(shell));
    canvas.drawRect(
      snapRect(3, -1, math.max(2.0, w * 0.55), 2),
      fill(core),
    );
    canvas.drawRect(snapRect(1, -1, 2, 2), fill(const Color(0xFFFFFFFF)));
    final ray = stroke(spark);
    final scale = 0.55 + 0.45 * a;
    for (final s in sparks) {
      final end = Offset(
        (s.dx * scale).roundToDouble(),
        (s.dy * scale).roundToDouble(),
      );
      canvas.drawLine(Offset.zero, end, ray);
    }
  }
}
