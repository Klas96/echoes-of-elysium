import 'dart:math';

import 'package:bonfire/bonfire.dart';
import 'package:flutter/material.dart';

import '../creatures/interaction.dart';
import 'soft_aura.dart';
import '../game/game_debug.dart';
import '../game/game_state.dart';
import '../game/progression.dart';
import 'custom_player.dart';
import 'damage_number.dart';
import 'drone_bounds.dart';
import 'enemy_bullet.dart';
import 'explosion_effect.dart';
import 'player_bullet.dart';
import 'sentinel_arena.dart';
import 'uec_drone.dart';

enum _SState { idle, fight }

enum _Atk { none, slamTele, ringTele, ring, sweepTele }

/// City apex boss: sealed plaza arena + three HP phases with telegraphs/adds.
class SentinelDrone extends GameDecoration {
  static SentinelDrone? instance;
  static const int baseMaxHealth = 360;
  static const int baseLevel = 7;
  static const double spriteSize = 64;
  static const double _detectR = 280;
  static const double _meleeR = 44;
  static const double _speed = 62;
  static const double _rageSpeed = 96;
  static const double _meleeCd = 1.15;
  static const double _rageMeleeCd = 0.7;
  static const int _baseDamage = 16;
  static const int _baseRageDamage = 24;
  static const double _slamR = 78;
  static const double _slamTele = 0.75;
  static const double _sweepTele = 0.65;
  static const double _sweepRange = 110;
  static const double _sweepHalfRad = pi / 3; // 60° half-angle

  final int enemyLevel;
  final int maxHealth;
  final int _damage;
  final int _rageDamage;
  late int _health;
  bool get isDead => _health <= 0;
  _SState _state = _SState.idle;
  double _meleeTimer = 0;
  double _patternTimer = 1.2;
  double _pulse = 0;
  bool _deathFired = false;
  Vector2 _knockback = Vector2.zero();
  double _hushed = 0;
  double _stuckFor = 0;
  late final Vector2 _origin;
  late final Vector2 _arenaCenter;
  final VoidCallback onDefeated;
  final Random _rng = Random();

  _Atk _atk = _Atk.none;
  double _atkT = 0;
  double _sweepFacing = 0;
  int _phase = 1;
  bool _spawnedP2 = false;
  bool _spawnedP3 = false;
  bool _arenaReady = false;
  /// After a death reset, stay idle until Kaela leaves detect range (then
  /// walking back in / landing the boss starts a fresh fight). Stops the
  /// fight from instantly re-sealing when her checkpoint is still inside
  /// [_detectR] — the common City-south / Place-Jump landing.
  bool _awaitingReentry = false;
  final List<UECDrone> _adds = [];

  bool get isHushed => _hushed > 0;
  double _slowT = 0;
  double _slowFactor = 0.45;
  double _hitFlash = 0;
  double get _speedMult => _slowT > 0 ? _slowFactor : 1.0;
  final _auraPaint = Paint();
  final _spritePaint = Paint()..filterQuality = FilterQuality.none;

  void applyHush(double seconds) {
    if (isDead || combatSuppressed) return;
    _hushed = max(_hushed, seconds);
    _atk = _Atk.none;
    _atkT = 0;
  }

  void applySlow(double seconds, {double factor = 0.45}) {
    if (isDead || combatSuppressed || seconds <= 0) return;
    _slowT = max(_slowT, seconds);
    _slowFactor = min(_slowFactor, factor.clamp(0.1, 1.0));
  }

  factory SentinelDrone(Vector2 position,
      {required VoidCallback onDefeated, int? level}) {
    final lv = level ?? EnemyLevels.forSentinel();
    final s = EnemyLevels.scale(lv, baseLevel);
    return SentinelDrone._(
      position,
      onDefeated: onDefeated,
      enemyLevel: lv,
      maxHealth: max(1, (baseMaxHealth * s).round()),
      damage: max(1, (_baseDamage * s).round()),
      rageDamage: max(1, (_baseRageDamage * s).round()),
    );
  }

  SentinelDrone._(
    Vector2 position, {
    required this.onDefeated,
    required this.enemyLevel,
    required this.maxHealth,
    required int damage,
    required int rageDamage,
  })  : _damage = damage,
        _rageDamage = rageDamage,
        _origin = position.clone(),
        _arenaCenter = position + Vector2.all(24),
        super(position: position, size: Vector2.all(48)) {
    _health = maxHealth;
  }

  /// HP ratio → phase (1 above 60%, 2 above 30%, else 3).
  static int phaseForHpRatio(double ratio) {
    if (ratio > 0.6) return 1;
    if (ratio > 0.3) return 2;
    return 3;
  }

  Sprite? _sprite;
  Sprite? _slamTeleArt;
  Sprite? _sweepTeleArt;
  Sprite? _ringTellArt;
  double _phaseFlash = 0;

  Vector2 get _centre => position + size / 2;

  @override
  Future<void> onLoad() async {
    _sprite = await Sprite.load('sprites/sentinel_boss.png');
    try {
      _slamTeleArt = await Sprite.load('sprites/fx/sentinel_slam_tele.png');
      _sweepTeleArt = await Sprite.load('sprites/fx/sentinel_sweep_tele.png');
      _ringTellArt = await Sprite.load('sprites/fx/sentinel_ring_tell.png');
    } catch (_) {
      // Procedural telegraphs remain as fallback.
    }
    instance = this;
    add(CircleHitbox(
        radius: 24, isSolid: true, collisionType: CollisionType.passive));
    // Arena lives under the boss; sealed on first engage.
    if (SentinelArena.instance == null) {
      gameRef.add(SentinelArena(_arenaCenter.clone()));
    }
    return super.onLoad();
  }

  @override
  void onRemove() {
    if (instance == this) instance = null;
    _clearAdds();
    SentinelArena.instance?.open();
    super.onRemove();
  }

  Vector2 get _leashOrigin =>
      _state == _SState.fight ? _arenaCenter : _origin;

  double get _leash {
    if (_state == _SState.idle) return 260;
    // Stay inside the arena while fighting.
    return SentinelArena.halfExtent - 24;
  }

  void _engage({bool fromDamage = false}) {
    if (_arenaReady) return;
    // Pending PlayerBullets used to call takeDamage → _engage during the
    // death fade (Kaela still in the plaza), re-sealing a fight that
    // resetEncounter had just cleared. Refuse while she is respawning.
    if (combatSuppressed) return;
    // Proximity must not restart the fight until she has left the plaza
    // after a death reset. Shooting still counts as choosing to re-enter.
    if (_awaitingReentry && !fromDamage) return;
    _awaitingReentry = false;
    _arenaReady = true;
    _state = _SState.fight;
    GameState.onSentinelEngaged();
    _trySeal();
  }

  /// True once the lockdown fight has started (seal may still be pending).
  bool get isEngaged => _arenaReady;

  /// True after [resetEncounter] until Kaela leaves detect range.
  bool get awaitingReentry => _awaitingReentry;

  /// HP left — exposed for tests / debug.
  int get health => _health;

  /// Current phase band (1–3).
  int get phase => _phase;

  /// True while Kaela's death/respawn fade runs — combat must not restart.
  /// Tests may force this with [debugCombatSuppressedOverride].
  bool get combatSuppressed {
    final override = debugCombatSuppressedOverride;
    if (override != null) return override;
    final p = CustomPlayer.current;
    return p != null && p.isRespawning;
  }

  /// Test-only override for [combatSuppressed] (null = use live Kaela).
  @visibleForTesting
  static bool? debugCombatSuppressedOverride;

  /// Kaela died mid-fight: drop the fence, despawn adds/shots, and restore
  /// the Sentinel to its pre-engage idle so she can walk back in cleanly.
  void resetEncounter() {
    final arena = SentinelArena.instance;
    final engaged = _arenaReady ||
        _state == _SState.fight ||
        (arena?.sealed ?? false);
    // Always scrub projectiles / adds even if engagement flags raced; a
    // late bullet must not leave live combat props after Kaela dies.
    _clearAdds();
    _clearVolleyBullets();
    _clearPlayerBullets();
    if ((!engaged && _atk == _Atk.none) || isDead) {
      // Still cancel any leftover telegraph so the plaza reads idle.
      _atk = _Atk.none;
      _atkT = 0;
      return;
    }

    _health = maxHealth;
    _state = _SState.idle;
    _arenaReady = false;
    _awaitingReentry = true;
    _phase = 1;
    _spawnedP2 = false;
    _spawnedP3 = false;
    _atk = _Atk.none;
    _atkT = 0;
    _meleeTimer = 0;
    _patternTimer = 1.2;
    _knockback.setZero();
    _hushed = 0;
    _stuckFor = 0;
    _slowT = 0;
    _slowFactor = 0.45;
    _phaseFlash = 0;
    position = _origin.clone();
    arena?.open();
  }

  /// Test helper: mark the fight as started without a live game / GameState.
  @visibleForTesting
  void debugMarkEngaged({int? health}) {
    _arenaReady = true;
    _state = _SState.fight;
    _awaitingReentry = false;
    if (health != null) {
      _health = health.clamp(1, maxHealth);
      _phase = phaseForHpRatio(_health / maxHealth);
      _spawnedP2 = _phase >= 2;
      _spawnedP3 = _phase >= 3;
    }
  }

  /// Test helper: clear the post-death reentry gate.
  @visibleForTesting
  void debugClearReentryGate() => _awaitingReentry = false;

  void _clearVolleyBullets() {
    if (!hasGameRef) return;
    for (final b in gameRef.query<EnemyBullet>(onlyVisible: false).toList()) {
      if (b.isMounted) b.removeFromParent();
    }
  }

  void _clearPlayerBullets() {
    if (!hasGameRef) return;
    for (final b in gameRef.query<PlayerBullet>(onlyVisible: false).toList()) {
      if (b.isMounted) b.removeFromParent();
    }
  }

  /// Fence only when Kaela is inside — ranged openers must not lock her out.
  void _trySeal() {
    final arena = SentinelArena.instance;
    if (arena == null || arena.sealed || !hasGameRef) return;
    final player = gameRef.player;
    if (player == null) return;
    final p = player.position + player.size / 2;
    if (!arena.containsWorld(p)) return;
    arena.seal();
    GameToast.show('SENTINEL LOCKDOWN',
        body: 'Plaza sealed · watch the ground',
        color: const Color(0xFFFF6622),
        compact: true);
  }

  void _setPhase(int p) {
    if (p == _phase) return;
    _phase = p;
    _phaseFlash = 0.28;
    GameToast.show('PHASE $p',
        color: const Color(0xFFFF8844), compact: true, seconds: 1.6);
    if (p == 2 && !_spawnedP2) {
      _spawnedP2 = true;
      _spawnAdds(DroneKind.swarm, 2);
    } else if (p == 3 && !_spawnedP3) {
      _spawnedP3 = true;
      _spawnAdds(DroneKind.sniper, 1);
    }
  }

  void _spawnAdds(DroneKind kind, int count) {
    if (!hasGameRef) return;
    final c = _arenaCenter;
    for (var i = 0; i < count; i++) {
      final ang = (i / max(1, count)) * pi * 2 + _pulse;
      final pos = c + Vector2(cos(ang), sin(ang)) * 90 - Vector2.all(16);
      final d = UECDrone(pos, kind: kind, startAngle: ang, level: 3);
      _adds.add(d);
      gameRef.add(d);
    }
  }

  void _clearAdds() {
    for (final d in _adds) {
      if (d.isMounted && !d.isDead) d.removeFromParent();
    }
    _adds.clear();
  }

  void _move(Vector2 delta) {
    final before = position.clone();
    final ok = DroneBounds.chaseStep(
      this,
      delta,
      origin: _leashOrigin,
      leash: _leash,
      pad: 28,
    );
    if (!ok) {
      _knockback.setZero();
      return;
    }
    if ((position - (before + delta)).length2 > 1) {
      _knockback.setZero();
    }
  }

  void _unstuckToward(Vector2 toPlayer) {
    if (toPlayer.length2 < 1e-6) return;
    final dir = toPlayer.normalized();
    final centre = _centre;
    for (final dist in [48.0, 80.0, 120.0]) {
      for (final angle in [0.0, 0.55, -0.55, 1.1, -1.1]) {
        final c = cos(angle);
        final s = sin(angle);
        final step =
            Vector2(dir.x * c - dir.y * s, dir.x * s + dir.y * c) * dist;
        final next = centre + step - size / 2;
        if (DroneBounds.moveBy(
          this,
          next - position,
          origin: _leashOrigin,
          leash: _leash,
          pad: 28,
        )) {
          _stuckFor = 0;
          return;
        }
      }
    }
  }

  void takeDamage(int amount,
      {Vector2? knockbackDir, double knockbackScale = 1.0}) {
    if (isDead) return;
    // In-flight Kaela shots after her death must not restart the encounter.
    if (combatSuppressed) return;
    _engage(fromDamage: true);
    if (knockbackDir != null && knockbackDir.length2 > 1e-8) {
      _knockback = knockbackDir.normalized() * (70 * knockbackScale);
    }
    _hitFlash = max(_hitFlash, 0.14);
    _health = (_health - amount).clamp(0, maxHealth);
    final killing = _health <= 0;
    DamageNumber.spawn(
      this,
      position + Vector2(size.x / 2, 0),
      amount,
      DamageNumberStyle.dealt,
      killingBlow: killing,
    );
    _setPhase(phaseForHpRatio(_health / maxHealth));
    if (killing && !_deathFired) {
      _deathFired = true;
      _clearAdds();
      SentinelArena.instance?.open();
      Progression.onSentinelKilled(enemyLevel: enemyLevel);
      gameRef.add(ExplosionEffect(
        position.clone(),
        kindColor: const Color(0xFFFF6622),
      ));
      Future.microtask(onDefeated);
      removeFromParent();
    }
  }

  void _startSlam() {
    _atk = _Atk.slamTele;
    _atkT = _slamTele;
  }

  void _startRing() {
    // Short hard-pixel ring tell, then the 8-way pulse volley.
    _atk = _Atk.ringTele;
    _atkT = 0.38;
  }

  void _startSweep(Vector2 toPlayer) {
    _atk = _Atk.sweepTele;
    _atkT = _sweepTele;
    _sweepFacing = atan2(toPlayer.y, toPlayer.x);
  }

  void _resolveSlam() {
    final player = gameRef.player;
    if (player == null) return;
    final to = (player.position + player.size / 2) - _centre;
    if (to.length <= _slamR) {
      CustomPlayer.applyDamage(_phase >= 3 ? _rageDamage : _damage + 4);
    }
  }

  void _resolveRing() {
    if (!hasGameRef) return;
    final dmg = max(8, (_damage * 0.7).round());
    for (var i = 0; i < 8; i++) {
      final a = i * pi / 4 + _pulse * 0.2;
      final dir = Vector2(cos(a), sin(a));
      gameRef.add(EnemyBullet(
        _centre - Vector2.all(EnemyBullet.bulletSize / 2),
        dir,
        damage: dmg,
      ));
    }
  }

  void _resolveSweep() {
    final player = gameRef.player;
    if (player == null) return;
    final to = (player.position + player.size / 2) - _centre;
    if (to.length > _sweepRange || to.length2 < 1e-6) return;
    final ang = atan2(to.y, to.x);
    var d = (ang - _sweepFacing);
    while (d > pi) {
      d -= 2 * pi;
    }
    while (d < -pi) {
      d += 2 * pi;
    }
    if (d.abs() <= _sweepHalfRad) {
      CustomPlayer.applyDamage(_rageDamage);
    }
  }

  void _tickPatterns(double dt, Vector2 toPlayer, double dist) {
    if (isHushed) {
      _atk = _Atk.none;
      return;
    }
    if (_atk != _Atk.none) {
      _atkT -= dt;
      if (_atkT > 0) return;
      switch (_atk) {
        case _Atk.slamTele:
          _resolveSlam();
          _atk = _Atk.none;
          _patternTimer = _phase == 1 ? 2.4 : (_phase == 2 ? 2.0 : 1.55);
          break;
        case _Atk.ringTele:
          _atk = _Atk.ring;
          _atkT = 0.05;
          break;
        case _Atk.ring:
          _resolveRing();
          _atk = _Atk.none;
          _patternTimer = _phase == 1 ? 2.4 : (_phase == 2 ? 2.0 : 1.55);
          break;
        case _Atk.sweepTele:
          _resolveSweep();
          _atk = _Atk.none;
          _patternTimer = _phase == 1 ? 2.4 : (_phase == 2 ? 2.0 : 1.55);
          break;
        case _Atk.none:
          break;
      }
      return;
    }

    _patternTimer -= dt;
    if (_patternTimer > 0) return;

    // Pick next attack by phase.
    if (_phase == 1) {
      _startSlam();
    } else if (_phase == 2) {
      if (_rng.nextBool()) {
        _startRing();
      } else {
        _startSlam();
      }
    } else {
      final r = _rng.nextDouble();
      if (r < 0.4) {
        _startSweep(toPlayer);
      } else if (r < 0.7) {
        _startRing();
      } else {
        _startSlam();
      }
    }
  }

  @override
  void update(double dt) {
    if (isDead) return;
    super.update(dt);
    _pulse += dt * 4.5;
    _meleeTimer = max(0, _meleeTimer - dt);
    _hitFlash = max(0, _hitFlash - dt);
    _hushed = max(0, _hushed - dt);
    _slowT = max(0, _slowT - dt);
    _phaseFlash = max(0, _phaseFlash - dt);
    if (_slowT <= 0) _slowFactor = 0.45;

    final player = gameRef.player;
    if (player == null) return;
    // During the death fade Kaela is still inside the plaza — do not
    // re-engage / re-seal before the checkpoint teleport lands.
    if (player is CustomPlayer && player.isRespawning) return;
    final toPlayer = (player.position + player.size / 2) - _centre;
    final dist = toPlayer.length;

    // Post-death: stay idle until she leaves the detect bubble, then a
    // fresh walk-in (or a shot) can start the fight again.
    if (_awaitingReentry && dist >= _detectR) {
      _awaitingReentry = false;
    }

    if (dist < _detectR || _arenaReady) {
      _engage();
    }
    if (_state == _SState.idle) return;
    if (_arenaReady) _trySeal();

    _setPhase(phaseForHpRatio(_health / maxHealth));
    final rage = _phase >= 3;
    final spd = (rage ? _rageSpeed : _speed) * _speedMult;

    DroneBounds.rescue(this, origin: _leashOrigin, leash: _leash, pad: 28);
    _tickPatterns(dt, toPlayer, dist);

    // Movement: orbit / chase between telegraphs (freeze during slam/sweep tele).
    final freezing = _atk == _Atk.slamTele || _atk == _Atk.sweepTele;
    if (!isHushed &&
        !freezing &&
        _knockback.length < 40 &&
        dist > _meleeR * 0.85) {
      Vector2 desire;
      if (_phase == 1 && dist < 120) {
        // Orbit clockwise.
        final n = toPlayer.normalized();
        desire = Vector2(-n.y, n.x) * spd * dt;
      } else {
        desire = toPlayer.normalized() * spd * dt;
      }
      final before = position.clone();
      _move(desire);
      if ((position - before).length2 < 0.25) {
        _stuckFor += dt;
        if (_stuckFor > 0.35) _unstuckToward(toPlayer);
      } else {
        _stuckFor = 0;
      }
    } else {
      _stuckFor = 0;
    }

    if (_knockback.length2 > 0.25) {
      _move(_knockback * dt);
      _knockback.scale(exp(-12 * dt));
      if (_knockback.length2 < 4) _knockback.setZero();
    }

    // Backup melee if Kaela hugs the body.
    if (!isHushed &&
        !freezing &&
        dist < _meleeR * 1.35 &&
        _meleeTimer <= 0) {
      CustomPlayer.applyDamage(rage ? _rageDamage : _damage);
      _meleeTimer = rage ? _rageMeleeCd : _meleeCd;
    }
  }

  @override
  void render(Canvas canvas) {
    if (isDead) return;
    final cx = size.x / 2;
    final cy = size.y / 2;
    final r = size.x / 2;
    final rage = _phase >= 3;
    final col = rage ? const Color(0xFFFF2200) : const Color(0xFFFF6600);
    final p = sin(_pulse);

    // Outer pulsing aura — soft radial falloff (no MaskFilter).
    paintSoftAura(
      canvas,
      Offset(cx, cy),
      r + 18 + p * 6,
      col,
      coreAlpha: 0.20 + p * 0.08,
      paint: _auraPaint,
    );

    // Slam telegraph is a cracked plaza ground disc — paint under the boss.
    if (_atk == _Atk.slamTele) {
      _paintSlamTelegraph(canvas, cx, cy);
    }

    if (_sprite != null) {
      const s = spriteSize;
      if (_hitFlash > 0) {
        _spritePaint.colorFilter =
            const ColorFilter.mode(Colors.white, BlendMode.srcATop);
      } else {
        _spritePaint.colorFilter = null;
      }
      _sprite!.render(
        canvas,
        position: Vector2(cx - s / 2, cy - s / 2),
        size: Vector2.all(s),
        overridePaint: _spritePaint,
      );
    }

    if (rage) {
      canvas.drawCircle(Offset(cx, cy), r * 0.1,
          Paint()..color = Colors.white.withValues(alpha: 0.5 + p * 0.3));
    }

    _paintTelegraphs(canvas, cx, cy, col);

    // Level + HP bar
    const barW = 52.0, barH = 5.0;
    final barX = cx - barW / 2;
    final barY = cy - spriteSize / 2 - 8;
    canvas.drawRect(
        Rect.fromLTWH(barX, barY, barW, barH), Paint()..color = Colors.black54);
    canvas.drawRect(
        Rect.fromLTWH(
            barX, barY, barW * (_health / maxHealth).clamp(0, 1), barH),
        Paint()..color = col);
    canvas.drawRect(
        Rect.fromLTWH(barX, barY, barW, barH),
        Paint()
          ..color = col.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0);

    final lvTp = TextPainter(
      text: TextSpan(
        text: 'LV$enemyLevel  P$_phase',
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.95),
          fontSize: 9,
          fontWeight: FontWeight.w700,
          shadows: const [
            Shadow(
                color: Colors.black87,
                blurRadius: 2,
                offset: Offset(0, 1)),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    lvTp.paint(canvas, Offset(cx - lvTp.width / 2, barY - lvTp.height - 2));

    if (GameDebug.isOn) {
      final tileX = (absolutePosition.x / 32).toStringAsFixed(0);
      final tileY = (absolutePosition.y / 32).toStringAsFixed(0);
      GameDebug.paintLabel(
        canvas,
        'sentinel @$tileX,$tileY p$_phase',
        Offset(cx, barY - lvTp.height - 13),
      );
    }
  }

  /// Ground slam tell — drawn before the boss sprite so the disc sits under it.
  void _paintSlamTelegraph(Canvas canvas, double cx, double cy) {
    final t = (1 - _atkT / _slamTele).clamp(0.0, 1.0);
    final slam = _slamTeleArt;
    if (slam != null) {
      final diam = _slamR * 2;
      final paint = Paint()
        ..filterQuality = FilterQuality.none
        ..color = Color.fromRGBO(255, 255, 255, 0.45 + t * 0.5);
      slam.render(
        canvas,
        position: Vector2(cx - _slamR, cy - _slamR),
        size: Vector2.all(diam),
        overridePaint: paint,
      );
      // Expanding charge ring (same sheet, scaled by t).
      final pulse = Paint()
        ..filterQuality = FilterQuality.none
        ..color = Color.fromRGBO(255, 230, 120, 0.35 + t * 0.4);
      final pr = _slamR * (0.25 + t * 0.75);
      slam.render(
        canvas,
        position: Vector2(cx - pr, cy - pr),
        size: Vector2.all(pr * 2),
        overridePaint: pulse,
      );
    } else {
      canvas.drawCircle(
        Offset(cx, cy),
        _slamR,
        Paint()
          ..color = Color.fromRGBO(255, 200, 40, 0.15 + t * 0.25)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        Offset(cx, cy),
        _slamR,
        Paint()
          ..color = Color.fromRGBO(255, 180, 20, 0.55 + t * 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      canvas.drawCircle(
        Offset(cx, cy),
        _slamR * t,
        Paint()
          ..color = const Color(0x88FFEE66)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  void _paintTelegraphs(Canvas canvas, double cx, double cy, Color col) {
    // Slam is painted under the boss in [render]; only overlay tells here.
    if (_atk == _Atk.sweepTele) {
      final t = (1 - _atkT / _sweepTele).clamp(0.0, 1.0);
      final sweep = _sweepTeleArt;
      if (sweep != null) {
        final paint = Paint()
          ..filterQuality = FilterQuality.none
          ..color = Color.fromRGBO(255, 255, 255, 0.4 + t * 0.55);
        canvas.save();
        canvas.translate(cx, cy);
        canvas.rotate(_sweepFacing);
        // Sprite apex is on the left; length ≈ sweep range.
        final len = _sweepRange;
        final halfW = len * 0.95; // covers ~120° cone read
        sweep.render(
          canvas,
          position: Vector2(0, -halfW / 2),
          size: Vector2(len, halfW),
          overridePaint: paint,
        );
        canvas.restore();
      } else {
        final path = Path()
          ..moveTo(cx, cy)
          ..arcTo(
            Rect.fromCircle(center: Offset(cx, cy), radius: _sweepRange),
            _sweepFacing - _sweepHalfRad,
            _sweepHalfRad * 2,
            false,
          )
          ..close();
        canvas.drawPath(
          path,
          Paint()..color = Color.fromRGBO(255, 60, 40, 0.18 + t * 0.28),
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = Color.fromRGBO(255, 80, 40, 0.7)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    } else if (_atk == _Atk.ringTele) {
      final t = (1 - _atkT / 0.38).clamp(0.0, 1.0);
      final ring = _ringTellArt;
      if (ring != null) {
        final r = 28.0 + t * 52.0;
        final paint = Paint()
          ..filterQuality = FilterQuality.none
          ..color = Color.fromRGBO(255, 255, 255, 0.55 + t * 0.35);
        ring.render(
          canvas,
          position: Vector2(cx - r, cy - r),
          size: Vector2.all(r * 2),
          overridePaint: paint,
        );
      } else {
        canvas.drawCircle(
          Offset(cx, cy),
          28 + t * 52,
          Paint()
            ..color = Color.fromRGBO(255, 140, 60, 0.55 + t * 0.35)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }

    if (_phaseFlash > 0) {
      final a = (_phaseFlash / 0.28).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(cx, cy),
        spriteSize * 0.55,
        Paint()..color = Color.fromRGBO(255, 220, 180, 0.35 * a),
      );
    }
  }
}
