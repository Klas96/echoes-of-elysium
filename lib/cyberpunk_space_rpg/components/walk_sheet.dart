import 'package:bonfire/bonfire.dart';

/// Builds a [SimpleDirectionAnimation] from a 32x32 walk-cycle sheet
/// (see assets/images/sprites/*_walk.png).
///
/// Sheet layout: rows are down, up, right[, left]; cols 0-3 are the walk
/// cycle (8 fps), cols 4-5 the idle breathe (2 fps). Sheets with only three
/// rows have no left row: Bonfire mirrors the right row instead.
///
/// Diagonals (keyboard/joystick up-left etc.) use the left/right walk and
/// idle explicitly, so all eight directions animate.
class WalkSheet {
  static const double frameSize = 32;
  static const double walkStep = 1 / 8;
  static const double idleStep = 1 / 2;

  static const int _down = 0;
  static const int _up = 1;
  static const int _right = 2;
  static const int _left = 3;

  static Future<SimpleDirectionAnimation> load(String path) async {
    final image = await Flame.images.load(path);
    return build(image);
  }

  /// Builds the direction animation from a walk sheet [image]. Idle always
  /// comes from cols 4-5 of [image]. The run (moving) cycle comes from
  /// cols 0-3 of [image], or, when [runImage] is given, from the first
  /// [runFrames] cols of that sheet at [runStep] (same row order).
  /// When [runSteps] is given (length [runFrames]), each run frame uses its
  /// own hold time instead of a uniform [runStep] — useful for weighted jog
  /// contact/push-off timing without inventing soft in-between frames.
  /// The run animations it creates are added to [runs] when given (the
  /// diagonals reuse them), so a caller can retime them later.
  static SimpleDirectionAnimation build(
    Image image, {
    Image? runImage,
    int runFrames = 4,
    double runStep = walkStep,
    List<double>? runSteps,
    List<SpriteAnimation>? runs,
  }) {
    assert(
      runSteps == null || runSteps.length == runFrames,
      'runSteps length must match runFrames',
    );
    final rows = image.height ~/ frameSize;
    final hasLeft = rows > _left;

    SpriteAnimation idle(int row) => SpriteAnimation.fromFrameData(
          image,
          SpriteAnimationData.sequenced(
            amount: 2,
            stepTime: idleStep,
            textureSize: Vector2.all(frameSize),
            texturePosition: Vector2(4 * frameSize, row * frameSize),
          ),
        );
    SpriteAnimation run(int row) {
      final sheet = runImage ?? image;
      final origin = Vector2(0, row * frameSize);
      final size = Vector2.all(frameSize);
      final SpriteAnimation a;
      if (runSteps != null) {
        a = SpriteAnimation.fromFrameData(
          sheet,
          SpriteAnimationData.variable(
            amount: runFrames,
            stepTimes: runSteps,
            textureSize: size,
            texturePosition: origin,
          ),
        );
      } else {
        a = SpriteAnimation.fromFrameData(
          sheet,
          SpriteAnimationData.sequenced(
            amount: runFrames,
            stepTime: runStep,
            textureSize: size,
            texturePosition: origin,
          ),
        );
      }
      runs?.add(a);
      return a;
    }

    // Row order (down, up, right, left), so [runs] follows the sheet.
    final runDown = run(_down);
    final runUp = run(_up);
    final runRight = run(_right);
    final runLeft = hasLeft ? run(_left) : null;
    final idleRight = idle(_right);
    final idleLeft = hasLeft ? idle(_left) : null;

    return SimpleDirectionAnimation(
      idleDown: idle(_down),
      runDown: runDown,
      idleUp: idle(_up),
      runUp: runUp,
      idleRight: idleRight,
      runRight: runRight,
      idleLeft: idleLeft,
      runLeft: runLeft,
      // Without a left row, leave the left diagonals unset so Bonfire falls
      // back to the mirrored right row.
      idleUpRight: idleRight,
      idleDownRight: idleRight,
      runUpRight: runRight,
      runDownRight: runRight,
      idleUpLeft: idleLeft,
      idleDownLeft: idleLeft,
      runUpLeft: runLeft,
      runDownLeft: runLeft,
    );
  }

  /// Direction (down/up/left/right) from [from] towards [to].
  static Direction facing(Vector2 from, Vector2 to) {
    final d = to - from;
    if (d.x.abs() > d.y.abs()) {
      return d.x > 0 ? Direction.right : Direction.left;
    }
    return d.y > 0 ? Direction.down : Direction.up;
  }

  /// Cardinal facing from a unit (or any) aim vector.
  static Direction facingVector(Vector2 dir) {
    if (dir.x.abs() > dir.y.abs()) {
      return dir.x > 0 ? Direction.right : Direction.left;
    }
    return dir.y > 0 ? Direction.down : Direction.up;
  }
}

/// Kaela's jog (kaela_jog.png): same 192x128 layout and row order as the
/// walk sheet (down, up, right, left), but all six cols are one jog cycle
/// (contact R, down, push-off, contact L, down, push-off; the bounce is baked
/// in). Idle stays on the walk sheet, so standing still looks the same.
class JogSheet {
  static const int frames = 6;

  /// Full two-step cycle length at pace 1.0. ~32 px of ground at [baseSpeed]
  /// (one body length). Slightly snappier than the old uniform 0.45 s loop so
  /// the six hard frames read smoother without soft in-betweens.
  static const double cycleDuration = 0.40;

  /// Mean seconds per jog frame at base speed ([cycleDuration] / [frames]).
  static const double jogStep = cycleDuration / frames;

  /// Relative holds for contact / passing / push-off (two steps). Contacts
  /// plant longer; push-offs snap — less mechanical than equal frame times.
  /// Mean weight is 1.0 so [jogStep] stays the average.
  static const List<double> jogStepWeights = [
    1.25, // contact R
    0.95, // down / passing
    0.80, // push-off
    1.25, // contact L
    0.95, // down / passing
    0.80, // push-off
  ];

  /// Per-frame holds at pace 1.0 (sum = [cycleDuration]).
  static List<double> get baseSteps => [
        for (final w in jogStepWeights) jogStep * w,
      ];

  /// Base ground speed the cadence is tuned for (2.5 body lengths/s = 80 px/s).
  static const double baseSpeed = 32 * 2.5;

  /// How fast cadence eases toward the target speed (avoids hitchy retimes
  /// when velocity jitters against walls / path corners).
  static const double _paceLerpPerSecond = 10;

  final SimpleDirectionAnimation animation;
  final List<SpriteAnimation> _runs;
  double _pace = 1;

  JogSheet._(this.animation, this._runs);

  /// The four jog rows the animation runs on, in sheet order (down, up,
  /// right, left).
  List<SpriteAnimation> get runs => List.unmodifiable(_runs);

  static Future<JogSheet> load({
    String walkPath = 'sprites/kaela_walk.png',
    String jogPath = 'sprites/kaela_jog.png',
  }) async {
    final walk = await Flame.images.load(walkPath);
    final jog = await Flame.images.load(jogPath);
    return fromImages(walk, jog);
  }

  /// Idle from [walk] (cols 4-5), the run from all six cols of [jog].
  static JogSheet fromImages(Image walk, Image jog) {
    // Diagonals share the four row animations, so retiming [runs] covers
    // all eight directions.
    final runs = <SpriteAnimation>[];
    final anim = WalkSheet.build(
      walk,
      runImage: jog,
      runFrames: frames,
      runSteps: baseSteps,
      runs: runs,
    );
    return JogSheet._(anim, runs);
  }

  /// Mean step time across the six frames at the current pace.
  double get stepTime => jogStep / _pace;

  /// Current two-step cycle length (seconds).
  double get cycleTime => cycleDuration / _pace;

  /// Time between footfalls (two contacts per cycle) — for SFX sync.
  double get footstepInterval => cycleTime / 2;

  /// Keeps the cadence matched to the ground speed so the feet don't slide:
  /// [speed] in px/s (e.g. moss noodles' +15 %). Clamped to 0.5x-1.5x.
  /// Pass [dt] so pace eases instead of snapping on every speed blip.
  void setSpeed(double speed, [double dt = 1 / 60]) {
    if (speed <= 1) return; // standing / pushing into a wall: keep the pace
    final target = (speed / baseSpeed).clamp(0.5, 1.5);
    final t = (dt * _paceLerpPerSecond).clamp(0.0, 1.0);
    final eased = _pace + (target - _pace) * t;
    // Snap when close enough to avoid endless micro-updates.
    final next = (target - eased).abs() < 0.002 ? target : eased;
    if ((next - _pace).abs() < 1e-9) return;
    _pace = next;
    _applyPace();
  }

  void _applyPace() {
    final steps = baseSteps;
    for (final a in _runs) {
      for (var i = 0; i < a.frames.length; i++) {
        a.frames[i].stepTime = steps[i] / _pace;
      }
    }
  }
}

/// Bonfire 3.15 sets the joystick/keyboard velocity *after* Movement has
/// updated `lastDirection` for the frame, so the first moving frame plays
/// the run of the old facing (a one-frame flash of e.g. jog-left when
/// starting to move down from a left idle). Update the facing as soon as the
/// velocity is set instead.
///
/// Also snaps to a **stable cardinal** (4-dir sheet) with hysteresis so
/// diagonal pathing / WASD doesn't flicker left↔right or up↔down when both
/// axes are nearly equal. True 8-dir art is optional polish — not required.
mixin InstantFacing on Movement {
  /// Other axis must beat the current by this factor to flip facing.
  static const double _faceBias = 1.2;

  @override
  void setVelocityAxis({double? x, double? y}) {
    super.setVelocityAxis(x: x, y: y);
    if (velocity.isZero()) return;
    // Trigger Bonfire's direction refresh from the new velocity…
    velocity = velocity.clone();
    // …then replace diagonal / twitchy facing with a stable cardinal.
    final face = stableCardinal(velocity, lastDirection);
    lastDirection = face;
    if (face == Direction.left || face == Direction.right) {
      lastDirectionHorizontal = face;
    } else {
      lastDirectionVertical = face;
    }
  }

  /// 4-way facing for a velocity, sticky near diagonals.
  static Direction stableCardinal(Vector2 v, Direction prev) {
    final ax = v.x.abs();
    final ay = v.y.abs();
    if (ax < 0.01 && ay < 0.01) return _asCardinal(prev);

    if (ax > ay * _faceBias) {
      return v.x > 0 ? Direction.right : Direction.left;
    }
    if (ay > ax * _faceBias) {
      return v.y > 0 ? Direction.down : Direction.up;
    }

    // Near 45°: keep previous cardinal if it still matches a moving axis.
    final kept = _keepIfCompatible(prev, v);
    if (kept != null) return kept;
    return ax >= ay
        ? (v.x > 0 ? Direction.right : Direction.left)
        : (v.y > 0 ? Direction.down : Direction.up);
  }

  static Direction _asCardinal(Direction d) {
    switch (d) {
      case Direction.upLeft:
      case Direction.upRight:
        return Direction.up;
      case Direction.downLeft:
      case Direction.downRight:
        return Direction.down;
      default:
        return d;
    }
  }

  static Direction? _keepIfCompatible(Direction prev, Vector2 v) {
    final c = _asCardinal(prev);
    if (c == Direction.left && v.x < 0) return Direction.left;
    if (c == Direction.right && v.x > 0) return Direction.right;
    if (c == Direction.up && v.y < 0) return Direction.up;
    if (c == Direction.down && v.y > 0) return Direction.down;
    return null;
  }
}

/// One-shot shoot cycle: 4 rows (down/up/right/left) × 4 frames, cols
/// ready → aim → fire (cyan muzzle tip) → recover (kaela_shoot.png).
/// Built from [WalkSheet] pixels so palette/outline match the walk art.
class ShootSheet {
  static const double frameSize = 32;
  static const double stepTime = 1 / 12;

  static Future<Map<Direction, SpriteAnimation>> load(String path) async {
    final image = await Flame.images.load(path);
    SpriteAnimation row(int r) => SpriteAnimation.fromFrameData(
          image,
          SpriteAnimationData.sequenced(
            amount: 4,
            stepTime: stepTime,
            textureSize: Vector2.all(frameSize),
            texturePosition: Vector2(0, r * frameSize),
            loop: false,
          ),
        );
    return {
      Direction.down: row(0),
      Direction.up: row(1),
      Direction.right: row(2),
      Direction.left: row(3),
    };
  }
}
