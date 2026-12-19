import 'dart:math';
import 'package:bonfire/bonfire.dart';
import 'package:flutter/material.dart';
import 'custom_player.dart';
import 'damage_number.dart';
import 'soft_aura.dart';
import 'drone_bounds.dart';
import 'enemy_bullet.dart';
import 'explosion_effect.dart';
import 'pixel_combat_draw.dart';
import '../game/game_debug.dart';
import '../game/game_state.dart';
import '../game/progression.dart';
import '../game/quests.dart';
import '../game/save_service.dart';

enum DroneKind {
  /// Balanced melee chase — the original UEC drone.
  scout,

  /// Keeps distance and fires pulses.
  sniper,

  /// Slow tank with a regenerating frontal shield.
  shield,

  /// Small, fast, fragile pack hunter.
  swarm,
}

extension DroneKindParse on DroneKind {
  static DroneKind from(String? raw) {
    switch ((raw ?? 'scout').toLowerCase().trim()) {
      case 'sniper':
        return DroneKind.sniper;
      case 'shield':
        return DroneKind.shield;
      case 'swarm':
        return DroneKind.swarm;
      default:
        return DroneKind.scout;
    }
  }

  /// Danger rank before map tier (swarm weakest → shield toughest).
  int get baseLevel => switch (this) {
        DroneKind.swarm => 1,
        DroneKind.scout => 2,
        DroneKind.sniper => 3,
        DroneKind.shield => 4,
      };

  /// Short combat read label (HUD / aggro tag / kill confirm).
  String get readLabel => switch (this) {
        DroneKind.scout => 'SCOUT',
        DroneKind.sniper => 'SNIPER',
        DroneKind.shield => 'SHIELD',
        DroneKind.swarm => 'SWARM',
      };

  /// Compact overworld name/level line — one tight row for phone screens.
  /// Aggro shows kind + level (`SCOUT LV2`); idle is level only (`LV2`).
  String tagLine(int level, {required bool showKind}) {
    final lv = 'LV$level';
    return showKind ? '$readLabel $lv' : lv;
  }

  /// Visible wind-up before the strike lands — dodge window for the skill loop.
  double get strikeWindup => switch (this) {
        DroneKind.sniper => 0.55,
        DroneKind.scout => 0.28,
        DroneKind.shield => 0.35,
        DroneKind.swarm => 0.18,
      };
}

/// Frontal shield cone for [DroneKind.shield] — testable without Flame.
///
/// The arc faces Kaela with turn-rate lag so Phase/strafe behind still lands
/// HP damage before the shield reorients.
class FrontalShield {
  FrontalShield._();

  /// Half-angle from facing to cone edge (~100° → ~200° frontal coverage).
  static const double halfAngleRad = 100 * pi / 180;

  /// How fast the shield turns toward Kaela while aggro'd (rad/s).
  static const double turnSpeedRad = 3.2;

  /// True when a hit travelling along [impactDir] strikes within the frontal cone.
  ///
  /// [impactDir] is bullet velocity / knockaway from the attacker (toward the
  /// drone). [facing] points from the drone toward its shield front (Kaela).
  static bool absorbsHit({
    required Vector2 facing,
    required Vector2 impactDir,
  }) {
    if (facing.length2 < 1e-8 || impactDir.length2 < 1e-8) return true;
    // Direction from drone toward the attacker.
    final fromAttacker = -impactDir.normalized();
    final face = facing.normalized();
    final cosA = face.dot(fromAttacker).clamp(-1.0, 1.0);
    return acos(cosA) <= halfAngleRad;
  }

  /// Rotate [current] toward [target] by at most [maxDelta] radians.
  static double turnToward(double current, double target, double maxDelta) {
    var delta = target - current;
    while (delta > pi) {
      delta -= 2 * pi;
    }
    while (delta < -pi) {
      delta += 2 * pi;
    }
    if (delta.abs() <= maxDelta) return target;
    return current + maxDelta * delta.sign;
  }
}

/// Scout gap-close lunge — testable without Flame.
///
/// On strike commit the scout surges along the locked wind-up aim so mid-range
/// backpedal during the telegraph still gets clipped. Swarm/shield stay melee
/// contact only until a later pass.
class ScoutLunge {
  ScoutLunge._();

  /// Surge distance (px) — mid of the 40–70 design band.
  static const double distance = 55;

  /// Design band (inclusive) for tests / tuning notes.
  static const double minDistance = 40;
  static const double maxDistance = 70;

  /// Visible travel after commit (seconds). Short so phone deaths stay fair;
  /// the real dodge window is the ≥0.28s wind-up.
  static const double duration = 0.12;

  /// Only scouts gap-close; swarm/shield keep contact melee for now.
  static bool appliesTo(DroneKind kind) => kind == DroneKind.scout;

  /// Displacement along [aim] for one full lunge (zero if aim is degenerate).
  static Vector2 delta(Vector2 aim, {double px = distance}) {
    if (aim.length2 < 1e-8 || px <= 0) return Vector2.zero();
    return aim.normalized() * px;
  }

  /// Per-frame step while [remaining] of [total] duration is left.
  static Vector2 step(Vector2 aim, double dt,
      {required double remaining, double total = duration, double px = distance}) {
    if (total <= 0 || remaining <= 0 || dt <= 0) return Vector2.zero();
    final slice = min(dt, remaining) / total;
    return delta(aim, px: px * slice);
  }

  /// Hit-cancel during wind-up never starts a dash: commit only when wind-up
  /// reaches zero with [appliesTo] kind. Pure gate for tests.
  static bool commitStartsLunge({
    required DroneKind kind,
    required double windupLeftAfterTick,
  }) =>
      appliesTo(kind) && windupLeftAfterTick <= 0;
}

/// Enemy levels: kind danger + map tier (woods soft → core hard).
class EnemyLevels {
  EnemyLevels._();

  static int mapBonus([int? gameLevel]) {
    final g = gameLevel ?? GameState.level;
    return switch (g) {
      1 => 0, // woods
      2 => 1, // city
      5 => 1, // lantern town
      3 => 2, // ruins
      4 => 3, // core
      _ => 0,
    };
  }

  static int forDrone(DroneKind kind, {int? overrideLevel, int? gameLevel}) =>
      overrideLevel ?? (kind.baseLevel + mapBonus(gameLevel));

  /// Sentinel is the city apex threat.
  static int forSentinel({int? gameLevel}) => 7 + mapBonus(gameLevel);

  /// Stat multiplier so base-level drones keep today's numbers.
  static double scale(int level, int baseLevel) =>
      (1.0 + 0.1 * (level - baseLevel)).clamp(0.7, 2.2);
}

enum _DroneState { patrol, chase, attack, retreat }

class _DroneStats {
  final double detectionRadius;
  final double attackRadius;
  final double preferMin;
  final double preferMax;
  final double speed;
  final int damage;
  final double attackCooldown;
  final int maxHealth;
  final int shieldMax;
  final double size;
  final Color idleColor;
  final Color aggroColor;
  /// Static 32x32 art (`sprites/uec_<kind>.png`). A 2-frame hover sheet
  /// `<name>_hover.png` next to it is preferred when present.
  final String spritePath;

  /// Drawn size of the sprite (centred); can exceed the hitbox [size] so
  /// small, fast kinds stay readable.
  final double spriteSize;

  const _DroneStats({
    required this.detectionRadius,
    required this.attackRadius,
    required this.preferMin,
    required this.preferMax,
    required this.speed,
    required this.damage,
    required this.attackCooldown,
    required this.maxHealth,
    required this.shieldMax,
    required this.size,
    required this.idleColor,
    required this.aggroColor,
    required this.spritePath,
    required this.spriteSize,
  });

  String get hoverPath => spritePath.replaceFirst(RegExp(r'\.png$'), '_hover.png');

  static _DroneStats forKind(DroneKind kind) => switch (kind) {
        DroneKind.scout => const _DroneStats(
            detectionRadius: 220,
            attackRadius: 36,
            preferMin: 0,
            preferMax: 0,
            speed: 64,
            damage: 12,
            attackCooldown: 1.0,
            maxHealth: 85,
            shieldMax: 0,
            size: 24,
            idleColor: Color(0xFF6688AA),
            aggroColor: Color(0xFFFF4444),
            spritePath: 'sprites/uec_scout.png',
            spriteSize: 28,
          ),
        DroneKind.sniper => const _DroneStats(
            detectionRadius: 300,
            attackRadius: 260,
            preferMin: 140,
            preferMax: 240,
            speed: 44,
            damage: 11,
            attackCooldown: 1.5,
            maxHealth: 60,
            shieldMax: 0,
            size: 22,
            idleColor: Color(0xFF8866AA),
            aggroColor: Color(0xFFFF6622),
            spritePath: 'sprites/uec_sniper.png',
            spriteSize: 28,
          ),
        DroneKind.shield => const _DroneStats(
            detectionRadius: 190,
            attackRadius: 42,
            preferMin: 0,
            preferMax: 0,
            speed: 38,
            damage: 15,
            attackCooldown: 1.2,
            maxHealth: 140,
            shieldMax: 65,
            size: 30,
            idleColor: Color(0xFF4488CC),
            aggroColor: Color(0xFF33AAFF),
            spritePath: 'sprites/uec_shield.png',
            spriteSize: 32,
          ),
        DroneKind.swarm => const _DroneStats(
            detectionRadius: 240,
            attackRadius: 30,
            preferMin: 0,
            preferMax: 0,
            speed: 90,
            damage: 8,
            attackCooldown: 0.65,
            maxHealth: 35,
            shieldMax: 0,
            size: 16,
            idleColor: Color(0xFF88AA66),
            aggroColor: Color(0xFFFFCC33),
            spritePath: 'sprites/uec_swarm.png',
            // 64px source from uec_swarm_v2; draw a bit larger for readability.
            spriteSize: 32,
          ),
      };
}

class UECDrone extends GameDecoration {
  static final List<UECDrone> active = [];

  final DroneKind kind;
  /// Combat level shown above the HP bar (kind danger + map tier).
  final int enemyLevel;
  /// When set, death counts toward that job board nest quest.
  final String? nestQuestId;
  final _DroneStats _stats;
  final Vector2 _origin;
  final int _maxHp;
  final int _maxShield;
  final int _damage;
  _DroneState _state = _DroneState.patrol;
  double _patrolAngle;
  double _attackTimer = 0;
  double _pulse = 0;
  late int _health;
  late int _shield;
  double _shieldRegen = 0;
  double _shieldRegenAcc = 0;
  bool _rewarded = false;
  /// Residual shove from player shots (px/s), decays each frame.
  Vector2 _knockback = Vector2.zero();
  /// Puffcap HUSH: seconds left calmed (no chase / attack).
  double _hushed = 0;
  /// Pulse-shot / Anchor slow: seconds left at reduced move speed.
  double _slowT = 0;
  double _slowFactor = 0.45;
  /// White hit flash (seconds left).
  double _hitFlash = 0;
  /// Attack telegraph: seconds left before the strike commits.
  double _windupLeft = 0;
  /// Aim vector while winding (updated toward the player).
  Vector2 _windupAim = Vector2.zero();
  /// Scout lunge: seconds of surge travel left after wind-up commits.
  double _lungeLeft = 0;
  /// Locked aim for the scout surge (unit-ish; length ignored by [ScoutLunge]).
  Vector2 _lungeAim = Vector2.zero();
  /// Shield facing angle (radians, 0 = +X). Tracks Kaela with turn-rate lag.
  double _shieldFacing = 0;
  bool get isDead => _health <= 0;
  int get maxHealth => _maxHp;
  bool get isHushed => _hushed > 0;
  bool get isWindingUp => _windupLeft > 0;
  bool get isLunging => _lungeLeft > 0;
  double get _speedMult => _slowT > 0 ? _slowFactor : 1.0;
  /// Current frontal-shield facing (unit vector). Exposed for tests / debug.
  Vector2 get shieldFacingDir =>
      Vector2(cos(_shieldFacing), sin(_shieldFacing));

  void applyHush(double seconds) {
    if (isDead) return;
    _hushed = max(_hushed, seconds);
    _state = _DroneState.patrol;
  }

  void applySlow(double seconds, {double factor = 0.45}) {
    if (isDead || seconds <= 0) return;
    _slowT = max(_slowT, seconds);
    _slowFactor = min(_slowFactor, factor.clamp(0.1, 1.0));
  }

  factory UECDrone(
    Vector2 position, {
    double startAngle = 0,
    DroneKind kind = DroneKind.scout,
    String? nestQuestId,
    int? level,
  }) {
    final stats = _DroneStats.forKind(kind);
    final lv = EnemyLevels.forDrone(kind, overrideLevel: level);
    final s = EnemyLevels.scale(lv, kind.baseLevel);
    return UECDrone._(
      position,
      startAngle: startAngle,
      kind: kind,
      nestQuestId: nestQuestId,
      enemyLevel: lv,
      stats: stats,
      maxHp: max(1, (stats.maxHealth * s).round()),
      maxShield: (stats.shieldMax * s).round(),
      damage: max(1, (stats.damage * s).round()),
    );
  }

  UECDrone._(
    Vector2 position, {
    double startAngle = 0,
    required this.kind,
    required this.nestQuestId,
    required this.enemyLevel,
    required _DroneStats stats,
    required int maxHp,
    required int maxShield,
    required int damage,
  })  : _stats = stats,
        _origin = position.clone(),
        _patrolAngle = startAngle,
        _maxHp = maxHp,
        _maxShield = maxShield,
        _damage = damage,
        super(position: position, size: Vector2.all(stats.size)) {
    _health = _maxHp;
    _shield = _maxShield;
    _shieldFacing = startAngle;
  }

  Sprite? _sprite;
  SpriteAnimationTicker? _hover;
  final _auraPaint = Paint();
  final _spritePaint = Paint()..filterQuality = FilterQuality.none;
  /// Cached compact name/level tag (`SCOUT LV2` / `LV2`).
  TextPainter? _tagTp;
  String? _tagTpKey;
  final _telePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.square
    ..isAntiAlias = false
    ..filterQuality = FilterQuality.none;
  final _teleFill = Paint()
    ..isAntiAlias = false
    ..filterQuality = FilterQuality.none;

  @override
  Future<void> onLoad() async {
    _sprite = await Sprite.load(_stats.spritePath);
    try {
      // Frame 2 bobs up 1px and brightens the eye (uec_*_hover.json).
      // Frame size = sheet height (square cells); swarm can be 64px, others 32.
      final img = await Flame.images.load(_stats.hoverPath);
      final frame = max(1, img.height);
      _hover = SpriteAnimation.fromFrameData(
        img,
        SpriteAnimationData.sequenced(
          amount: max(1, img.width ~/ frame),
          stepTime: kind == DroneKind.swarm ? 0.2 : 0.3,
          textureSize: Vector2.all(frame.toDouble()),
        ),
      ).createTicker();
    } catch (_) {
      _hover = null;
    }
    active.add(this);
    add(CircleHitbox(
      radius: size.x * 0.5,
      isSolid: true,
      collisionType: CollisionType.passive,
    ));
    return super.onLoad();
  }

  @override
  void onRemove() {
    active.remove(this);
    super.onRemove();
  }

  void takeDamage(int amount,
      {Vector2? knockbackDir, double knockbackScale = 1.0}) {
    if (isDead || amount <= 0) return;
    _shieldRegen = 0;
    _shieldRegenAcc = 0;
    _hitFlash = max(_hitFlash, 0.12);
    // Interrupt wind-up + scout lunge so Phase/hit cancel clears the dash.
    _clearStrikeTelegraph();
    if (knockbackDir != null) {
      _applyKnockback(knockbackDir, scale: knockbackScale);
    }
    final top = position + Vector2(size.x / 2, 0);
    // Frontal cone only — rear/side shots skip the regenerating barrier.
    final frontal = _shield > 0 &&
        (knockbackDir == null ||
            FrontalShield.absorbsHit(
              facing: shieldFacingDir,
              impactDir: knockbackDir,
            ));
    if (frontal) {
      final absorbed = min(_shield, amount);
      _shield -= absorbed;
      amount -= absorbed;
      if (amount <= 0) {
        DamageNumber.spawn(this, top, absorbed, DamageNumberStyle.shield);
        return;
      }
    }
    _health -= amount;
    final killing = _health <= 0;
    DamageNumber.spawn(
      this,
      top,
      amount,
      DamageNumberStyle.dealt,
      killingBlow: killing,
    );
  }

  /// Debug / tests: force shield facing (radians) without waiting on turn lag.
  void debugSetShieldFacing(double radians) {
    _shieldFacing = radians;
  }

  void _tickShieldFacing(double dt, Vector2 toPlayer) {
    if (kind != DroneKind.shield || _maxShield <= 0) return;
    // Face Kaela while aggro'd; idle keeps last facing.
    if (isHushed || _state == _DroneState.patrol) return;
    if (toPlayer.length2 < 1e-6) return;
    final target = atan2(toPlayer.y, toPlayer.x);
    _shieldFacing = FrontalShield.turnToward(
      _shieldFacing,
      target,
      FrontalShield.turnSpeedRad * dt,
    );
  }

  void _applyKnockback(Vector2 dir, {double scale = 1.0}) {
    if (dir.length2 < 1e-8) return;
    final mult = switch (kind) {
      DroneKind.swarm => 1.25,
      DroneKind.scout => 1.0,
      DroneKind.sniper => 0.9,
      DroneKind.shield => 0.4,
    };
    // Replace rather than stack so rapid fire feels snappy, not rocket-launch.
    _knockback = dir.normalized() * (140 * mult * scale);
  }

  /// Patrol stays near spawn; once aggro'd, allow a longer chase so they don't
  /// freeze on the leash while still glowing red at the player.
  double get _leash {
    final base = max(120.0, _stats.detectionRadius * 0.75);
    return _state == _DroneState.patrol ? base : base * 1.85;
  }

  void _move(Vector2 delta, {bool checkSolids = true}) {
    final beforeX = position.x;
    final beforeY = position.y;
    final ok = DroneBounds.chaseStep(this, delta,
        origin: _origin, leash: _leash, checkSolids: checkSolids);
    if (!ok) {
      _knockback.setZero();
      return;
    }
    // Partial slide into a wall/leash — stop the shove.
    final intendedX = beforeX + delta.x;
    final intendedY = beforeY + delta.y;
    final dx = position.x - intendedX;
    final dy = position.y - intendedY;
    if (dx * dx + dy * dy > 1) {
      _knockback.setZero();
    }
  }

  @override
  void update(double dt) {
    if (isDead) {
      if (!_rewarded) {
        _rewarded = true;
        Progression.onDroneKilled(kind, enemyLevel: enemyLevel);
        final nest = nestQuestId;
        if (nest != null && nest.isNotEmpty) Quests.onNestDroneKilled(nest);
        Quests.onDroneKilled(SaveService.data.regionId);
      }
      gameRef.add(ExplosionEffect(position.clone()));
      removeFromParent();
      return;
    }
    super.update(dt);
    _pulse += dt * (kind == DroneKind.swarm ? 5.0 : 3.5);
    _attackTimer = max(0, _attackTimer - dt);
    _hitFlash = max(0, _hitFlash - dt);
    _hushed = max(0, _hushed - dt);
    _slowT = max(0, _slowT - dt);
    if (_slowT <= 0) _slowFactor = 0.45;

    if (_maxShield > 0 && _shield < _maxShield) {
      _shieldRegen += dt;
      if (_shieldRegen >= 3.0) {
        _shieldRegenAcc += 25 * dt;
        final add = _shieldRegenAcc.floor();
        if (add > 0) {
          _shield = (_shield + add).clamp(0, _maxShield);
          _shieldRegenAcc -= add;
        }
      }
    }

    final player = gameRef.player;
    if (player == null) return;

    final toPlayer =
        (player.position + player.size / 2) - (position + size / 2);
    final dist = toPlayer.length;

    // Far idle: skip solid scans + hover ticker. Aggro range unchanged.
    final farIdle = !isHushed &&
        _state == _DroneState.patrol &&
        _knockback.length2 < 1 &&
        dist > _stats.detectionRadius + 120;
    if (farIdle) {
      DroneBounds.rescue(this,
          origin: _origin, leash: _leash, checkSolids: false);
      _patrolAngle += dt * (kind == DroneKind.swarm ? 1.2 : 0.7);
      final radius = kind == DroneKind.swarm ? 40.0 : 70.0;
      final target = _origin +
          Vector2(cos(_patrolAngle) * radius, sin(_patrolAngle) * radius);
      final step = target - position;
      if (step.length > 1) {
        _move(
            step.normalized() *
                min(_stats.speed * _speedMult * dt, step.length),
            checkSolids: false);
      }
      return;
    }

    _hover?.update(dt);
    DroneBounds.rescue(this, origin: _origin, leash: _leash);

    if (isHushed) {
      _state = _DroneState.patrol;
      _clearStrikeTelegraph();
      if (_knockback.length < 50) _act(dt, toPlayer, dist);
    } else {
      _updateState(dist);
      // Strong shove briefly overrides chase so hits read clearly.
      // Scout lunge owns movement until the surge finishes.
      if (_knockback.length < 50 && !isLunging) {
        _act(dt, toPlayer, dist);
      }
    }
    _tickShieldFacing(dt, toPlayer);
    _tickWindup(dt, toPlayer);
    _tickLunge(dt);
    if (_knockback.length2 > 0.25) {
      _move(_knockback * dt);
      _knockback.scale(exp(-14 * dt));
      if (_knockback.length2 < 4) _knockback.setZero();
    }
  }

  void _clearStrikeTelegraph() {
    _windupLeft = 0;
    _lungeLeft = 0;
    _lungeAim.setZero();
  }

  void _updateState(double dist) {
    switch (kind) {
      case DroneKind.sniper:
        if (dist > _stats.detectionRadius) {
          _state = _DroneState.patrol;
        } else if (dist < _stats.preferMin) {
          _state = _DroneState.retreat;
        } else if (dist > _stats.preferMax) {
          _state = _DroneState.chase;
        } else {
          _state = _DroneState.attack;
        }
      case DroneKind.scout:
      case DroneKind.shield:
      case DroneKind.swarm:
        if (dist < _stats.attackRadius) {
          _state = _DroneState.attack;
        } else if (dist < _stats.detectionRadius) {
          _state = _DroneState.chase;
        } else {
          _state = _DroneState.patrol;
        }
    }
  }

  void _act(double dt, Vector2 toPlayer, double dist) {
    switch (_state) {
      case _DroneState.patrol:
        _patrolAngle += dt * (kind == DroneKind.swarm ? 1.2 : 0.7);
        final radius = kind == DroneKind.swarm ? 40.0 : 70.0;
        final target = _origin +
            Vector2(cos(_patrolAngle) * radius, sin(_patrolAngle) * radius);
        final step = target - position;
        if (step.length > 1) {
          _move(step.normalized() *
              min(_stats.speed * _speedMult * dt, step.length));
        }
      case _DroneState.chase:
        if (toPlayer.length > 1) {
          _move(toPlayer.normalized() * _stats.speed * _speedMult * dt);
        }
      case _DroneState.retreat:
        if (toPlayer.length > 1) {
          _move(-toPlayer.normalized() * _stats.speed * _speedMult * 1.1 * dt);
        }
        if (_attackTimer <= 0 &&
            !isWindingUp &&
            dist <= _stats.attackRadius) {
          _beginStrike(toPlayer);
        }
      case _DroneState.attack:
        if (kind == DroneKind.sniper) {
          // Hold position; telegraph then fire.
          if (_attackTimer <= 0 && !isWindingUp && !isLunging) {
            _beginStrike(toPlayer);
          }
        } else {
          // Keep closing during cooldown — standing still at attackRadius looks
          // like the AI stalled mid-charge. Freeze while winding / lunging so
          // the tell and surge read clearly.
          const strikeRange = 20.0;
          if (!isWindingUp &&
              !isLunging &&
              dist > strikeRange &&
              toPlayer.length > 1) {
            _move(toPlayer.normalized() * _stats.speed * _speedMult * dt);
          }
          if (_attackTimer <= 0 && !isWindingUp && !isLunging) {
            _beginStrike(toPlayer);
          }
        }
    }
  }

  void _beginStrike(Vector2 toPlayer) {
    if (toPlayer.length < 1) return;
    _windupAim = toPlayer.clone();
    _windupLeft = kind.strikeWindup;
  }

  void _tickWindup(double dt, Vector2 toPlayer) {
    if (_windupLeft <= 0) return;
    // Scout locks aim at wind-up start so Phase sideways beats the corridor.
    // Other kinds keep tracking Kaela through the telegraph.
    if (kind != DroneKind.scout && toPlayer.length > 1) {
      _windupAim = toPlayer.clone();
    }
    _windupLeft = max(0, _windupLeft - dt);
    if (_windupLeft > 0) return;
    _commitStrike(_windupAim);
  }

  void _tickLunge(double dt) {
    if (_lungeLeft <= 0) return;
    final step = ScoutLunge.step(_lungeAim, dt, remaining: _lungeLeft);
    if (step.length2 > 0) _move(step);
    _lungeLeft = max(0, _lungeLeft - dt);
    if (_lungeLeft <= 0) _lungeAim.setZero();
  }

  void _commitStrike(Vector2 toPlayer) {
    if (kind == DroneKind.sniper) {
      if (toPlayer.length < 1) {
        _attackTimer = _stats.attackCooldown;
        return;
      }
      final origin =
          position + size / 2 - Vector2.all(EnemyBullet.bulletSize / 2);
      gameRef.add(EnemyBullet(origin, toPlayer, damage: _damage));
      _attackTimer = _stats.attackCooldown;
      return;
    }
    // Scout: surge along locked aim, then land the melee hit.
    if (ScoutLunge.commitStartsLunge(kind: kind, windupLeftAfterTick: 0) &&
        toPlayer.length2 >= 1e-8) {
      _lungeAim = toPlayer.clone();
      _lungeLeft = ScoutLunge.duration;
    }
    CustomPlayer.applyDamage(_damage);
    _attackTimer = _stats.attackCooldown;
  }

  @override
  void render(Canvas canvas) {
    if (isDead) return;
    final cx = size.x / 2;
    final cy = size.y / 2;
    final r = size.x / 2;
    final aggro = !isHushed && _state != _DroneState.patrol;
    final col = isHushed
        ? const Color(0xFF88CC88)
        : (aggro ? _stats.aggroColor : _stats.idleColor);

    if (isWindingUp || isLunging) {
      _paintTelegraph(canvas, Offset(cx, cy), r, col);
    }

    // Kind-coloured aura (soft green while HUSHed) — radial glow, no blur.
    final auraR = r + (kind == DroneKind.shield && _shield > 0 ? 14 : 11);
    final windBoost = (isWindingUp || isLunging) ? 0.18 : 0.0;
    paintSoftAura(
      canvas,
      Offset(cx, cy),
      auraR,
      col,
      coreAlpha: 0.22 + sin(_pulse) * 0.08 + windBoost,
      paint: _auraPaint,
    );

    // Frontal shield arc (hard 1px) — phone-readable cone edges, not a full ring.
    if (_shield > 0) {
      final pulseBright = 0.55 + sin(_pulse) * 0.2;
      final arcCol = Color.lerp(
        const Color(0xFF33AAFF),
        const Color(0xFFAAEEFF),
        pulseBright.clamp(0.0, 1.0),
      )!;
      PixelCombatDraw.shieldArc(
        canvas,
        center: Offset(cx, cy),
        radius: r + 4,
        facingAngle: _shieldFacing,
        halfAngle: FrontalShield.halfAngleRad,
        color: arcCol,
        thickness: 1,
      );
    }

    final sprite = _hover?.getSprite() ?? _sprite;
    if (sprite != null) {
      final s = _stats.spriteSize;
      final flash = _hitFlash > 0;
      final tint = flash
          ? Colors.white
          : Color.lerp(Colors.white, col, aggro ? 0.25 : 0.0)!;
      _spritePaint.colorFilter = ColorFilter.mode(
        tint,
        flash ? BlendMode.srcATop : BlendMode.modulate,
      );
      sprite.render(
        canvas,
        position: Vector2(cx - s / 2, cy - s / 2),
        size: Vector2.all(s),
        overridePaint: _spritePaint,
      );
    }

    // Level + HP bar (hard pixels, 1px ink outline)
    const barW = 22.0;
    const barH = 3.0;
    final barX = cx - barW / 2;
    final barY = cy - max(r, _stats.spriteSize / 2) - 6;
    PixelCombatDraw.bar(
      canvas,
      x: barX,
      y: barY,
      width: barW,
      height: barH,
      fillFraction: _health / _maxHp,
      fillColor: _stats.aggroColor,
    );

    // Shield bar (above HP)
    if (_maxShield > 0) {
      PixelCombatDraw.bar(
        canvas,
        x: barX,
        y: barY - 4,
        width: barW,
        height: 2,
        fillFraction: _shield / _maxShield,
        fillColor: const Color(0xFF66CCFF),
      );
    }

    // Single tight name/level row (was stacked SCOUT + LV2 — too tall on phone).
    final tagText = kind.tagLine(enemyLevel, showKind: aggro);
    final tagColor = aggro
        ? _stats.aggroColor
        : Colors.white.withValues(alpha: 0.9);
    // Key on text + aggro so color flips without a second TextPainter.
    final tagKey = aggro ? 'a:$tagText' : 'i:$tagText';
    if (_tagTp == null || _tagTpKey != tagKey) {
      _tagTpKey = tagKey;
      _tagTp = TextPainter(
        text: TextSpan(
          text: tagText,
          style: TextStyle(
            color: tagColor,
            fontSize: 7,
            fontWeight: FontWeight.w800,
            height: 1.0,
            letterSpacing: 0.2,
            shadows: const [
              // Hard 1px ink — matches pixel combat FX, not soft blur.
              Shadow(color: Colors.black87, blurRadius: 0, offset: Offset(1, 1)),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    }
    final tagTp = _tagTp!;
    final tagTop = _maxShield > 0 ? barY - 4 : barY;
    tagTp.paint(
      canvas,
      Offset(cx - tagTp.width / 2, tagTop - tagTp.height - 1),
    );

    if (GameDebug.isOn) {
      final tileX = (absolutePosition.x / 32).toStringAsFixed(0);
      final tileY = (absolutePosition.y / 32).toStringAsFixed(0);
      GameDebug.paintLabel(
        canvas,
        '${kind.name} @$tileX,$tileY',
        Offset(cx, tagTop - tagTp.height - 12),
      );
    }
  }

  void _paintTelegraph(Canvas canvas, Offset center, double r, Color col) {
    final progress = isLunging
        ? 1.0
        : (1.0 - (_windupLeft / kind.strikeWindup)).clamp(0.0, 1.0);
    if (kind == DroneKind.sniper) {
      // Aim laser toward the player — hard 1px beam + square tip.
      final aim = _windupAim;
      if (aim.length2 < 1) return;
      final dir = aim.normalized();
      final end = Offset(
        center.dx + dir.x * min(aim.length, _stats.attackRadius),
        center.dy + dir.y * min(aim.length, _stats.attackRadius),
      );
      // Charge reads as thickness, not soft alpha.
      final thick = progress > 0.55 ? 2 : 1;
      PixelCombatDraw.laser(
        canvas,
        from: center,
        to: end,
        color: col,
        thickness: thick,
      );
      return;
    }
    // Scout: fat dashed corridor along locked aim + expanding hazard disc.
    if (kind == DroneKind.scout) {
      final aim = isLunging ? _lungeAim : _windupAim;
      if (aim.length2 >= 1) {
        final dir = aim.normalized();
        final end = Offset(
          center.dx + dir.x * ScoutLunge.distance,
          center.dy + dir.y * ScoutLunge.distance,
        );
        PixelCombatDraw.lungeCorridor(
          canvas,
          from: center,
          to: end,
          color: col,
          thickness: progress > 0.4 ? 2 : 1,
        );
      }
    }
    // Melee: expanding hazard ring (hard stroke, no soft fill wash).
    // Scout tele thickens late so the surge window stays phone-readable.
    final teleR = (r + 6 + progress * 10).roundToDouble();
    final ringW = (kind == DroneKind.scout && progress > 0.45) ? 2.0 : 1.0;
    _telePaint
      ..color = col
      ..strokeWidth = ringW;
    canvas.drawCircle(center, teleR, _telePaint);
    // Cardinal ticks so the tell reads as pixel FX.
    _teleFill.color = col;
    final t = kind == DroneKind.scout ? 3.0 : 2.0;
    canvas.drawRect(
      PixelCombatDraw.snapRect(center.dx - t / 2, center.dy - teleR, t, t),
      _teleFill,
    );
    canvas.drawRect(
      PixelCombatDraw.snapRect(center.dx - t / 2, center.dy + teleR - t, t, t),
      _teleFill,
    );
    canvas.drawRect(
      PixelCombatDraw.snapRect(center.dx - teleR, center.dy - t / 2, t, t),
      _teleFill,
    );
    canvas.drawRect(
      PixelCombatDraw.snapRect(center.dx + teleR - t, center.dy - t / 2, t, t),
      _teleFill,
    );
  }
}
