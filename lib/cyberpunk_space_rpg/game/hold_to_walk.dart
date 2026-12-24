import 'package:flutter/gestures.dart';

/// Touch hold-to-walk: while a finger stays down, Kaela keeps walking toward it.
///
/// A short tap still issues one click-path on pointer down. After [holdDelay]
/// the hold is treated as continuous follow. Mouse / trackpad stay click-once
/// so desktop click-to-move is unchanged.
class HoldToWalk {
  HoldToWalk._();

  /// Shorter than this is a tap (path once). Longer starts continuous follow.
  static const holdDelay = Duration(milliseconds: 160);

  /// Screen-pixel drag that leaves a tap-attack / tap-use for ground follow.
  static const dragSlop = 18.0;

  /// World-pixel dead zone so a finger on Kaela does not jitter her in place.
  static const deadZone = 28.0;

  /// Test seam — defaults to wall clock.
  static DateTime Function() now = DateTime.now;

  static int? pointer;
  static Offset? global;
  static Offset? local;
  static Offset? downGlobal;
  static DateTime? downAt;
  static bool _followReleased = false;

  static bool isHoldKind(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.touch || kind == PointerDeviceKind.stylus;

  static bool get isDown => pointer != null;

  /// True once the finger has been held past [holdDelay].
  static bool get isFollowing {
    final start = downAt;
    if (pointer == null || start == null) return false;
    return now().difference(start) >= holdDelay;
  }

  /// Finger moved far enough that a foe/NPC tap should become a walk.
  static bool get draggedBeyondSlop {
    final a = downGlobal;
    final b = global;
    if (a == null || b == null) return false;
    return (b - a).distance > dragSlop;
  }

  static void begin({
    required int pointer,
    required Offset global,
    required Offset local,
  }) {
    HoldToWalk.pointer = pointer;
    HoldToWalk.global = global;
    HoldToWalk.local = local;
    downGlobal = global;
    downAt = now();
    _followReleased = false;
  }

  static void move({
    required int pointer,
    required Offset global,
    required Offset local,
  }) {
    if (HoldToWalk.pointer != pointer) return;
    HoldToWalk.global = global;
    HoldToWalk.local = local;
  }

  /// Ends tracking for [pointer]. Returns true when this was a hold (stop walk).
  static bool end(int pointer) {
    if (HoldToWalk.pointer != pointer) return false;
    final follow = isFollowing;
    _clearPointer();
    if (follow) _followReleased = true;
    return follow;
  }

  /// Drop the hold without treating it as a release (menus, map change).
  static void cancel() {
    _clearPointer();
    _followReleased = false;
  }

  /// Player tick: true once after a hold lifts, so Kaela can stop.
  static bool consumeFollowRelease() {
    if (!_followReleased) return false;
    _followReleased = false;
    return true;
  }

  static void resetForTest() {
    now = DateTime.now;
    cancel();
  }

  static void _clearPointer() {
    pointer = null;
    global = null;
    local = null;
    downGlobal = null;
    downAt = null;
  }
}
