import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/hold_to_walk.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime t;

  setUp(() {
    t = DateTime.utc(2026, 12, 24, 12);
    HoldToWalk.resetForTest();
    HoldToWalk.now = () => t;
  });

  tearDown(HoldToWalk.resetForTest);

  test('mouse and trackpad are not hold-to-walk', () {
    expect(HoldToWalk.isHoldKind(PointerDeviceKind.mouse), isFalse);
    expect(HoldToWalk.isHoldKind(PointerDeviceKind.trackpad), isFalse);
    expect(HoldToWalk.isHoldKind(PointerDeviceKind.touch), isTrue);
    expect(HoldToWalk.isHoldKind(PointerDeviceKind.stylus), isTrue);
  });

  test('a short tap is not a follow, and release does not stop the path', () {
    HoldToWalk.begin(
      pointer: 1,
      global: const Offset(10, 10),
      local: const Offset(10, 10),
    );
    t = t.add(const Duration(milliseconds: 80));
    expect(HoldToWalk.isFollowing, isFalse);
    expect(HoldToWalk.end(1), isFalse);
    expect(HoldToWalk.consumeFollowRelease(), isFalse);
    expect(HoldToWalk.isDown, isFalse);
  });

  test('holding past the delay follows, and release asks Kaela to stop', () {
    HoldToWalk.begin(
      pointer: 2,
      global: const Offset(40, 80),
      local: const Offset(40, 80),
    );
    t = t.add(HoldToWalk.holdDelay);
    expect(HoldToWalk.isFollowing, isTrue);

    HoldToWalk.move(
      pointer: 2,
      global: const Offset(90, 80),
      local: const Offset(90, 80),
    );
    expect(HoldToWalk.global, const Offset(90, 80));
    expect(HoldToWalk.draggedBeyondSlop, isTrue);

    expect(HoldToWalk.end(2), isTrue);
    expect(HoldToWalk.isFollowing, isFalse);
    expect(HoldToWalk.consumeFollowRelease(), isTrue);
    expect(HoldToWalk.consumeFollowRelease(), isFalse);
  });

  test('a second finger is ignored while the first is held', () {
    HoldToWalk.begin(
      pointer: 1,
      global: Offset.zero,
      local: Offset.zero,
    );
    HoldToWalk.move(
      pointer: 9,
      global: const Offset(50, 50),
      local: const Offset(50, 50),
    );
    expect(HoldToWalk.global, Offset.zero);
    expect(HoldToWalk.end(9), isFalse);
    expect(HoldToWalk.isDown, isTrue);
  });

  test('cancel drops a hold without a follow-release stop', () {
    HoldToWalk.begin(
      pointer: 3,
      global: const Offset(4, 4),
      local: const Offset(4, 4),
    );
    t = t.add(HoldToWalk.holdDelay);
    HoldToWalk.cancel();
    expect(HoldToWalk.isDown, isFalse);
    expect(HoldToWalk.consumeFollowRelease(), isFalse);
  });
}
