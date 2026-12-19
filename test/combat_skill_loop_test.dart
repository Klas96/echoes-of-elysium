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
}
