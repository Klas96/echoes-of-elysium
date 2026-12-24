import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/interiors/room_services.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/components/custom_player.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/components/npc_character.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/bonds.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/day_cycle.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/interaction.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/journal_ui.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/custom_map_game.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/game_state.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/progression.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/quests.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/save_service.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/well_rested.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/ui/hud_layout.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/ui/mmo_feedback.dart';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const sizes = [Size(412, 915), Size(360, 800), Size(915, 412)];

/// Busiest HUD state: Town (STALL chip), night, companion, long objective,
/// three tracked jobs, zone banner, well rested, a hold prompt, a toast and
/// loot pops all at once.
void busyState({bool talk = false}) {
  SaveService.data = SaveData(mapId: 'world5', regionId: 'town', glimmer: 1234);
  SaveService.data.bonds['glowmoth'] = {'seen': true, 'befriended': true};
  SaveService.data.activeCompanion = 'glowmoth';
  for (final id in ['drone_nest', 'moonflower_draft', 'city_east_nest']) {
    SaveService.data.setFlag('quest:$id:accepted');
  }
  Quests.revision.value++;
  Bonds.revision.value++;
  DayCycle.time.value = 0.95;
  GameState.objective.value =
      'Mira\'s stall (trade glimmer) · job board · west road → City, then follow the lantern road south';
  MmoFeedback.zoneTitle.value = 'Lantern Town';
  MmoFeedback.zoneBlurb.value = 'Market hub · job board · Mira\'s stall';
  MmoFeedback.zoneRegion.value = 'town';
  WellRested.remaining.value = 178;
  Meals.active.value = 'night_bowl';
  Meals.remaining.value = 151;
  MmoFeedback.pops.value = const [
    HudPop(id: 1, text: '+22 XP', color: Color(0xFFFFE08A)),
    HudPop(id: 2, text: '+3 ◆', color: Color(0xFF88DDFF)),
    HudPop(id: 3, text: 'Equip · Swarm Thrusters', color: Color(0xFF66CCFF)),
  ];
  GameToast.current.value =
      const ToastMessage('NIGHTFALL', 'HP restored · Well rested (+20% DMG, regen)', Color(0xFFB8C4FF), null, 1,
          compact: true);
  if (talk) {
    NpcCharacter.showPrompt.value = true;
  } else {
    Interaction.info.value = const PromptInfo('REST UNTIL MORNING', hold: 0.6);
  }
}

void clearState() {
  NpcCharacter.showPrompt.value = false;
  Interaction.info.value = null;
  GameToast.current.value = null;
  MmoFeedback.pops.value = const [];
  MmoFeedback.zoneTitle.value = null;
  MmoFeedback.zoneBlurb.value = null;
  MmoFeedback.zoneRegion.value = null;
  WellRested.remaining.value = 0;
  Meals.active.value = null;
  Meals.remaining.value = 0;
  HudLayout.trackerCollapsed.value = false;
}

Future<void> pumpHud(
  WidgetTester tester,
  Size size, {
  bool talk = false,
  FakeViewPadding padding = FakeViewPadding.zero,
  List<DisplayFeature> displayFeatures = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  tester.view.displayFeatures = displayFeatures;
  addTearDown(tester.view.reset);
  busyState(talk: talk);
  await tester.pumpWidget(const MaterialApp(
    home: Scaffold(
      body: Stack(children: [
        SizedBox.expand(),
        GameHud(),
        TalkPrompt(),
        InteractPromptLayer(),
        ToastLayer(),
      ]),
    ),
  ));
  await tester.pump();
}

Rect? rectOf(WidgetTester tester, String key) {
  final f = find.byKey(ValueKey(key));
  if (f.evaluate().isEmpty) return null;
  return tester.getRect(f.first);
}

/// True when [p] lies inside a [size] rect whose corners are circular [radius].
bool _insideRoundedRect(Offset p, Size size, double radius) {
  if (p.dx < -0.5 || p.dy < -0.5 || p.dx > size.width + 0.5 || p.dy > size.height + 0.5) {
    return false;
  }
  final r = radius;
  Offset? center;
  if (p.dx < r && p.dy < r) {
    center = Offset(r, r);
  } else if (p.dx > size.width - r && p.dy < r) {
    center = Offset(size.width - r, r);
  } else if (p.dx < r && p.dy > size.height - r) {
    center = Offset(r, size.height - r);
  } else if (p.dx > size.width - r && p.dy > size.height - r) {
    center = Offset(size.width - r, size.height - r);
  }
  if (center == null) return true;
  final dx = p.dx - center.dx;
  final dy = p.dy - center.dy;
  return dx * dx + dy * dy <= r * r + 0.5;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(clearState);

  for (final size in sizes) {
    for (final talk in [false, true]) {
      final label = '${size.width.toInt()}x${size.height.toInt()}${talk ? ' talk' : ''}';
      testWidgets('HUD fits without overflow or overlap at $label', (tester) async {
        await pumpHud(tester, size, talk: talk);
        expect(tester.takeException(), isNull, reason: 'layout overflow at $label');

        final screen = Offset.zero & size;
        final r = {
          for (final k in ['hud-health', 'hud-tracker', 'hud-chips', 'hud-rested', 'hud-meal', 'hud-banner-card', 'hud-pops', 'hud-toast'])
            k: rectOf(tester, k),
          'prompt': rectOf(tester, talk ? 'hud-talk-prompt' : 'hud-prompt'),
        };
        for (final e in r.entries) {
          expect(e.value, isNotNull, reason: '${e.key} missing at $label');
          final v = e.value!;
          expect(screen.inflate(0.5).contains(v.topLeft) && screen.inflate(0.5).contains(v.bottomRight), isTrue,
              reason: '${e.key} $v clipped at $label');
        }
        // Every chip in the row is on screen.
        final chips = find.descendant(of: find.byKey(const ValueKey('hud-chips')), matching: find.byType(GestureDetector));
        for (final el in chips.evaluate()) {
          final cr = tester.getRect(find.byWidget(el.widget).first);
          expect(cr.right <= size.width && cr.left >= 0, isTrue, reason: 'chip clipped $cr at $label');
        }
        // No two HUD blocks overlap (on-screen joystick removed — click/WASD only).
        final names = r.keys.toList();
        for (var i = 0; i < names.length; i++) {
          for (var j = i + 1; j < names.length; j++) {
            final a = r[names[i]]!, b = r[names[j]]!;
            expect(a.overlaps(b), isFalse, reason: '${names[i]} $a overlaps ${names[j]} $b at $label');
          }
        }
      });
    }
  }

  test('compact chips below 560 px wide', () {
    // Tests default to Android (isTouch): phone HUD keeps the corner inset.
    expect(
      HudLayout.topHudPadding(),
      const EdgeInsets.fromLTRB(HudLayout.phoneCornerInset, 12, 12, 0),
    );
    expect(HudLayout.compactChips(412 - HudLayout.topHudPadding().horizontal), isTrue);
    expect(HudLayout.compactChips(915 - HudLayout.topHudPadding().horizontal), isFalse);
  });

  test('desktop keeps the 12px HUD margin', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(HudLayout.topHudPadding(), const EdgeInsets.fromLTRB(12, 12, 12, 0));
  });

  test('status bars stay compact; chip cluster stays wide', () {
    // Tests default to Android (isTouch).
    expect(HudLayout.statusBarWidth, 140);
    expect(HudLayout.statusClusterWidth(const Size(915, 412)), greaterThan(140));
    expect(HudLayout.statusClusterWidth(const Size(1440, 900)), lessThanOrEqualTo(280));
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(HudLayout.statusBarWidth, 168);
  });

  test('ability bar pins to bottom on phone / narrow', () {
    // Tests default to Android (isTouch).
    expect(HudLayout.abilityBottom(const Size(412, 915)), 0);
    expect(HudLayout.abilityBottom(const Size(360, 800)), 0);
    expect(HudLayout.abilityBottom(const Size(915, 412)), 0);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(HudLayout.abilityBottom(const Size(412, 915)), 0,
        reason: 'narrow desktop window still pins');
    expect(HudLayout.abilityBottom(const Size(1440, 900)), 26,
        reason: 'wide desktop keeps lift');
  });

  test('talk cards shrink on phone / short landscape', () {
    // Tests default to Android (isTouch); force desktop so size rules show.
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const phone = Size(915, 412);
    const desktop = Size(1440, 900);
    expect(HudLayout.dialogueCompact(phone), isTrue);
    expect(HudLayout.dialogueCompact(desktop), isFalse);
    expect(HudLayout.dialogueMaxWidth(phone), lessThanOrEqualTo(420));
    expect(HudLayout.dialogueMaxWidth(desktop), greaterThan(420));
    expect(HudLayout.dialogueMaxHeight(phone), lessThan(phone.height * 0.55));
    expect(HudLayout.dialogueBodyFont(phone), lessThan(HudLayout.dialogueBodyFont(desktop)));
    expect(HudLayout.dialogueOuter(phone).bottom, lessThan(HudLayout.dialogueOuter(desktop).bottom));
  });

  testWidgets('play HUD shows the main objective and keeps jobs off screen',
      (tester) async {
    const size = Size(412, 915);
    await pumpHud(tester, size);
    expect(find.byKey(const ValueKey('hud-objective')), findsOneWidget);
    expect(find.byKey(const ValueKey('hud-jobs')), findsNothing);
    expect(find.text('OBJECTIVE'), findsOneWidget);
    expect(find.text('JOBS'), findsNothing);
    expect(
      find.text(
          'Mira\'s stall (trade glimmer) · job board · west road → City, then follow the lantern road south'),
      findsOneWidget,
    );
    expect(find.text('· Quiet the Nest'), findsNothing);
    expect(find.textContaining('Woods · long spur south'), findsNothing);
    expect(find.textContaining('Job:'), findsNothing);
    expect(Quests.activeJobs, isNotEmpty);

    Journal.show(tab: Journal.tabQuests);
    await tester.pumpWidget(const MaterialApp(home: JournalOverlay()));
    await tester.pump();
    expect(find.text('JOBS'), findsOneWidget);
    expect(find.textContaining('Quiet the Nest'), findsOneWidget);
    expect(find.textContaining('Woods · long spur south'), findsOneWidget);
    Journal.hide();
  });

  testWidgets('mission tracker folds and expands on tap', (tester) async {
    const size = Size(412, 915);
    await pumpHud(tester, size);
    final toggle = find.byKey(const ValueKey('hud-tracker-toggle'));
    expect(toggle, findsOneWidget);
    expect(HudLayout.trackerCollapsed.value, isFalse);
    final expanded = tester.getRect(find.byKey(const ValueKey('hud-tracker')));
    await tester.tap(toggle);
    await tester.pump();
    expect(HudLayout.trackerCollapsed.value, isTrue);
    final collapsed = tester.getRect(find.byKey(const ValueKey('hud-tracker')));
    expect(collapsed.height, lessThan(expanded.height));
    await tester.tap(toggle);
    await tester.pump();
    expect(HudLayout.trackerCollapsed.value, isFalse);
    expect(
      tester.getRect(find.byKey(const ValueKey('hud-tracker'))).height,
      closeTo(expanded.height, 1),
    );
  });

  testWidgets('HP and XP status fills paint inside the track (not empty)',
      (tester) async {
    // Regression for #194: Align + FractionallySizedBox without heightFactor
    // collapsed ColoredBox fill to 0px so bars looked empty.
    await pumpHud(tester, const Size(412, 915));
    // busyState resets save — set HP/XP after pump so fill > 0.
    CustomPlayer.healthNotifier.value = CustomPlayer.maxHealth;
    SaveService.data.xp = 25;
    Progression.revision.value++;
    await tester.pump();
    expect(Progression.xpProgress, greaterThan(0));

    final health = find.byKey(const ValueKey('hud-health'));
    expect(health, findsOneWidget);

    final fills = find.descendant(of: health, matching: find.byType(ColoredBox));
    // Track is BoxDecoration (not ColoredBox); fill strips are ColoredBox.
    expect(fills.evaluate().length, greaterThanOrEqualTo(2));

    final minH = HudLayout.statusBarHeight - 2; // inner height under 1px border
    for (final el in fills.evaluate()) {
      final r = tester.getRect(find.byWidget(el.widget).first);
      expect(r.height, greaterThanOrEqualTo(minH - 0.5),
          reason: 'status fill height collapsed: $r');
      expect(r.width, greaterThan(8), reason: 'status fill width empty: $r');
    }
  });

  testWidgets('phone HUD keeps health and chips inside the rounded corner',
      (tester) async {
    // Android is landscape-locked; 915x412 is the phone play size.
    for (final size in const [Size(915, 412), Size(412, 915), Size(360, 800)]) {
      await pumpHud(tester, size);
      final health = rectOf(tester, 'hud-health')!;
      final chips = rectOf(tester, 'hud-chips')!;
      expect(health.left, closeTo(HudLayout.phoneCornerInset, 0.5),
          reason: 'health inset ${health.left} at $size');
      expect(chips.left, closeTo(HudLayout.phoneCornerInset, 0.5),
          reason: 'chips inset ${chips.left} at $size');
    }
  });

  testWidgets(
      'KAELA name stays fully visible inside a rounded-corner phone inset',
      (tester) async {
    const radius = 64.0;
    for (final size in const [Size(915, 412), Size(412, 915), Size(360, 800)]) {
      await pumpHud(tester, size);
      final name = tester.getRect(find.textContaining('KAELA'));
      expect(name.left, greaterThanOrEqualTo(HudLayout.phoneCornerInset - 0.5),
          reason: 'KAELA left ${name.left} at $size');
      expect(find.textContaining('KAELA'), findsOneWidget);
      // Extra rounded-corner mask: every corner of the name box must sit
      // inside a 64px display radius (flush x=0 clips the leading K).
      for (final p in [name.topLeft, name.topRight, name.bottomLeft, name.bottomRight]) {
        expect(_insideRoundedRect(p, size, radius), isTrue,
            reason: 'KAELA point $p clipped by r=$radius at $size');
      }
    }
  });

  testWidgets('phone HUD keeps a left cutout inset so bars are not clipped',
      (tester) async {
    const size = Size(915, 412);
    const cutout = 48.0;
    await pumpHud(
      tester,
      size,
      padding: const FakeViewPadding(left: cutout),
    );
    final health = rectOf(tester, 'hud-health')!;
    final chips = rectOf(tester, 'hud-chips')!;
    expect(health.left, closeTo(cutout, 0.5));
    expect(chips.left, closeTo(cutout, 0.5));
    expect(health.left, greaterThanOrEqualTo(cutout - 0.5));
  });

  testWidgets(
      'phone HUD ignores a mid-edge landscape cutout that misses the bars',
      (tester) async {
    const size = Size(915, 412);
    const cutout = 48.0;
    await pumpHud(
      tester,
      size,
      padding: const FakeViewPadding(left: cutout),
      displayFeatures: const [
        DisplayFeature(
          bounds: Rect.fromLTRB(0, 180, cutout, 250),
          type: DisplayFeatureType.cutout,
          state: DisplayFeatureState.unknown,
        ),
      ],
    );
    final health = rectOf(tester, 'hud-health')!;
    final chips = rectOf(tester, 'hud-chips')!;
    expect(health.left, closeTo(HudLayout.phoneCornerInset, 0.5),
        reason:
            'bars should clear the rounded corner without taking the 48px hole');
    expect(chips.left, closeTo(HudLayout.phoneCornerInset, 0.5));
    expect(health.left, lessThan(cutout - 0.5));
    expect(health.top, greaterThanOrEqualTo(0));
  });

  testWidgets('phone HUD still insets when a left cutout overlaps the bars',
      (tester) async {
    const size = Size(915, 412);
    const cutout = 48.0;
    await pumpHud(
      tester,
      size,
      padding: const FakeViewPadding(left: cutout),
      displayFeatures: const [
        DisplayFeature(
          bounds: Rect.fromLTRB(0, 0, cutout, 72),
          type: DisplayFeatureType.cutout,
          state: DisplayFeatureState.unknown,
        ),
      ],
    );
    final health = rectOf(tester, 'hud-health')!;
    final chips = rectOf(tester, 'hud-chips')!;
    expect(health.left, closeTo(cutout, 0.5));
    expect(chips.left, closeTo(cutout, 0.5));
    expect(health.left, greaterThanOrEqualTo(cutout - 0.5));
  });

  testWidgets('desktop HUD keeps the 12px left margin', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await pumpHud(tester, const Size(1440, 900));
      expect(rectOf(tester, 'hud-health')!.left, closeTo(12, 0.5));
      expect(rectOf(tester, 'hud-chips')!.left, closeTo(12, 0.5));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('HP/XP tracks stay shorter than the chip row and flush left',
      (tester) async {
    for (final size in const [Size(412, 915), Size(360, 800), Size(915, 412)]) {
      await pumpHud(tester, size);
      CustomPlayer.healthNotifier.value = CustomPlayer.maxHealth;
      SaveService.data.xp = 25;
      Progression.revision.value++;
      await tester.pump();

      final chips = tester.getRect(find.byKey(const ValueKey('hud-chips')));
      final health = find.byKey(const ValueKey('hud-health'));
      final fills = find.descendant(of: health, matching: find.byType(ColoredBox));
      expect(fills, findsWidgets);
      final hpFill = tester.getRect(find.byWidget(fills.evaluate().first.widget));
      final xpFill = tester.getRect(find.byWidget(fills.evaluate().last.widget));
      final tracks = find.descendant(of: health, matching: find.byType(Container));
      final barTracks = <Rect>[];
      for (final el in tracks.evaluate()) {
        final r = tester.getRect(find.byWidget(el.widget).first);
        if ((r.height - HudLayout.statusBarHeight).abs() < 1.5) {
          barTracks.add(r);
        }
      }
      expect(barTracks.length, 2, reason: 'HP and XP tracks at $size');
      for (final track in barTracks) {
        expect(track.width, closeTo(HudLayout.statusBarWidth, 0.5),
            reason: 'bar width ${track.width} at $size');
        expect(track.width, lessThan(chips.width - 8),
            reason: 'bars should be shorter than chips at $size');
        expect(track.left, closeTo(chips.left, 0.5),
            reason: 'bars should share the chip left edge at $size');
      }
      expect(hpFill.width, greaterThan(8), reason: 'HP fill readable at $size');
      expect(xpFill.width, greaterThan(8), reason: 'XP fill readable at $size');
      expect(hpFill.left, closeTo(chips.left, 1.0),
          reason: 'HP fill should stay flush left at $size');
    }
  });
}
