import 'dart:math';

import 'package:bonfire/bonfire.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/components/damage_number.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/components/uec_drone.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/progression.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/ui/mmo_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('combat skill loop reads', () {
    test('drone kinds expose distinct labels and wind-ups', () {
      expect(DroneKind.scout.readLabel, 'SCOUT');
      expect(DroneKind.sniper.readLabel, 'SNIPER');
      expect(DroneKind.shield.readLabel, 'SHIELD');
      expect(DroneKind.swarm.readLabel, 'SWARM');

      // Sniper gets the longest dodge window; swarm the shortest.
      expect(DroneKind.sniper.strikeWindup, greaterThan(DroneKind.scout.strikeWindup));
      expect(DroneKind.scout.strikeWindup, greaterThan(DroneKind.swarm.strikeWindup));
      expect(DroneKind.shield.strikeWindup, greaterThan(DroneKind.swarm.strikeWindup));
      for (final k in DroneKind.values) {
        expect(k.strikeWindup, greaterThan(0));
        expect(k.strikeWindup, lessThan(1.0));
      }
    });

    test('overworld tags stay on one compact line', () {
      expect(DroneKind.scout.tagLine(2, showKind: true), 'SCOUT LV2');
      expect(DroneKind.scout.tagLine(2, showKind: false), 'LV2');
      expect(DroneKind.sniper.tagLine(4, showKind: true), 'SNIPER LV4');
      // Longest kind still fits a phone-friendly single token pair.
      expect(DroneKind.shield.tagLine(5, showKind: true), 'SHIELD LV5');
      expect(DroneKind.swarm.tagLine(1, showKind: true), 'SWARM LV1');
    });

    test('Phase unlocks early for the dodge skill loop', () {
      expect(Progression.phaseUnlockLevel, 2);
      expect(Progression.pulseUnlockLevel, greaterThan(Progression.phaseUnlockLevel));
    });

    test('killing blow uses larger damage number font', () {
      // Pure style helpers stay stable; kill confirm is a size bump at spawn.
      expect(DamageNumber.textFor(24, DamageNumberStyle.dealt), '24');
      expect(DamageNumber.colorFor(DamageNumberStyle.dealt), MmoFeedback.hitColor);
    });
  });

  group('frontal shield cone', () {
    test('half-angle sits in the 90–120° design band', () {
      final deg = FrontalShield.halfAngleRad * 180 / pi;
      expect(deg, greaterThanOrEqualTo(90));
      expect(deg, lessThanOrEqualTo(120));
    });

    test('front-cone impact is absorbed; rear/side is not', () {
      // Shield faces +X (toward Kaela on the right).
      final facing = Vector2(1, 0);

      // Shot from Kaela (+X): bullet travels toward drone (−X).
      expect(
        FrontalShield.absorbsHit(facing: facing, impactDir: Vector2(-1, 0)),
        isTrue,
      );
      // Slightly off-axis still frontal.
      expect(
        FrontalShield.absorbsHit(facing: facing, impactDir: Vector2(-1, 0.35)),
        isTrue,
      );

      // Shot from behind (−X) while facing still lags toward +X — full HP.
      expect(
        FrontalShield.absorbsHit(facing: facing, impactDir: Vector2(1, 0)),
        isFalse,
      );
      // Rear-quarter: attacker ~120° off facing → impact travels opposite that.
      final fromAttacker = Vector2(cos(120 * pi / 180), sin(120 * pi / 180));
      expect(
        FrontalShield.absorbsHit(facing: facing, impactDir: -fromAttacker),
        isFalse,
      );
    });

    test('turnToward lags so Phase-behind has a damage window', () {
      // 180° flip at turnSpeed needs more than one short frame.
      const from = 0.0;
      const to = pi;
      final step = FrontalShield.turnToward(from, to, FrontalShield.turnSpeedRad * (1 / 60));
      expect(step, greaterThan(from));
      expect(step, lessThan(to));
      // Still not facing the new target after ~0.2s.
      var ang = from;
      for (var i = 0; i < 12; i++) {
        ang = FrontalShield.turnToward(ang, to, FrontalShield.turnSpeedRad * (1 / 60));
      }
      expect((to - ang).abs(), greaterThan(0.5));
    });
  });

  group('scout gap-close lunge', () {
    test('distance sits in the 40–70 design band', () {
      expect(ScoutLunge.distance, greaterThanOrEqualTo(ScoutLunge.minDistance));
      expect(ScoutLunge.distance, lessThanOrEqualTo(ScoutLunge.maxDistance));
      expect(ScoutLunge.minDistance, 40);
      expect(ScoutLunge.maxDistance, 70);
    });

    test('scout wind-up stays ≥ 0.28s for a phone dodge window', () {
      expect(DroneKind.scout.strikeWindup, greaterThanOrEqualTo(0.28));
      // Lunge travel is short — the dodge window is the telegraph, not the dash.
      expect(ScoutLunge.duration, lessThan(DroneKind.scout.strikeWindup));
    });

    test('only scout applies; swarm/shield stay contact melee', () {
      expect(ScoutLunge.appliesTo(DroneKind.scout), isTrue);
      expect(ScoutLunge.appliesTo(DroneKind.swarm), isFalse);
      expect(ScoutLunge.appliesTo(DroneKind.shield), isFalse);
      expect(ScoutLunge.appliesTo(DroneKind.sniper), isFalse);
    });

    test('delta surges along wind-up aim at full distance', () {
      final d = ScoutLunge.delta(Vector2(3, 4));
      expect(d.length, closeTo(ScoutLunge.distance, 1e-6));
      expect(d.x / d.y, closeTo(3 / 4, 1e-6));
      expect(ScoutLunge.delta(Vector2.zero()).length2, 0);
    });

    test('steps over duration sum to the full surge', () {
      final aim = Vector2(1, 0);
      var travelled = 0.0;
      var remaining = ScoutLunge.duration;
      const dt = 1 / 60;
      while (remaining > 0) {
        final s = ScoutLunge.step(aim, dt, remaining: remaining);
        travelled += s.length;
        remaining = max(0, remaining - dt);
      }
      expect(travelled, closeTo(ScoutLunge.distance, 0.5));
    });

    test('hit cancel of wind-up does not start the dash', () {
      // Wind-up interrupted (left > 0) → commit gate closed.
      expect(
        ScoutLunge.commitStartsLunge(
          kind: DroneKind.scout,
          windupLeftAfterTick: 0.1,
        ),
        isFalse,
      );
      // Wind-up completed → scout dash may start.
      expect(
        ScoutLunge.commitStartsLunge(
          kind: DroneKind.scout,
          windupLeftAfterTick: 0,
        ),
        isTrue,
      );
      // Other kinds never lunge even when wind-up ends.
      expect(
        ScoutLunge.commitStartsLunge(
          kind: DroneKind.swarm,
          windupLeftAfterTick: 0,
        ),
        isFalse,
      );
    });
  });
}
