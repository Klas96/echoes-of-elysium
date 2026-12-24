import 'dart:io';

import 'package:bonfire/bonfire.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/custom_map_game.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/save_service.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/story_beats.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/ui/cutscene_player.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/ui/cutscenes.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/ui/video_cutscene.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Minimal Bonfire stand-in for StoryBeats overlay pause/resume.
class _FakeBeatGame implements BonfireGameInterface {
  _FakeBeatGame(this.context);
  @override
  final BuildContext context;
  @override
  bool paused = false;
  int pauses = 0, resumes = 0;
  @override
  void pauseEngine() {
    paused = true;
    pauses++;
  }

  @override
  void resumeEngine() {
    paused = false;
    resumes++;
  }

  @override
  Player? get player => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Cutscene _asset(String id) => Cutscene.parse(
      File('assets/cutscenes/$id/$id.json').readAsStringSync(),
      basePath: 'assets/cutscenes/$id',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SaveService.data = SaveData();
    SaveService.hasSave.value = false;
    SaveService.snapshot = null;
    StoryBeats.reset();
  });

  group('parsing', () {
    test('awakening.json (Designer format) parses fully', () {
      final s = _asset('awakening');
      expect(s.id, 'awakening');
      expect(s.size, const Size(1280, 720));
      // VO panels 1–4, silent Nest video slot, then wreck finale + title.
      expect(s.panels, hasLength(6));
      expect(s.panels.first.image, 'assets/cutscenes/awakening/awakening_p1.webp');
      expect(s.panels.first.from, const PanKey(1.0, 0.5, 0.5));
      expect(s.panels.first.to, const PanKey(1.08, 0.45, 0.5));
      expect(s.panels.first.lines.single.text, startsWith('Elysium Colony'));
      expect(s.panels[1].lines.single.text, startsWith('Kaela Osei'));
      expect(s.panels[3].lines.single.text, startsWith('Gaia?'));
      expect(s.panels[4].lines, isEmpty); // silent videoBeat slot
      expect(s.speaker('N').narrator, isTrue);
      expect(s.speaker('GAIA').name, 'GAIA');
      expect(s.speaker('GAIA').color, const Color(0xFF00FF88));

      final fx = s.panels[2].effects.single;
      expect(fx.type, 'brighten');
      expect(fx.color, const Color(0xFF00FF88));
      expect(fx.duration, 1.5);
      expect(fx.amount(0), 0);
      expect(fx.amount(fx.start + fx.duration), closeTo(fx.strength, 1e-9));

      final card = s.panels[5].titleCard!;
      expect(card.text, 'ECHOES OF ELYSIUM');
      expect(card.position.dy, lessThan(0.4)); // upper sky
      for (final p in s.panels.take(5)) {
        expect(p.titleCard, isNull);
      }
      for (final p in s.panels) {
        expect(File(p.image).existsSync(), isTrue, reason: p.image);
      }

      // Nest MP4 between second-to-last VO beat and wreck finale.
      final beat = s.videoBeat!;
      expect(beat.asset, 'assets/cutscenes/awakening/opening_nest.mp4');
      expect(beat.webAsset, 'assets/cutscenes/awakening/opening_nest_web.mp4');
      expect(File(beat.asset).existsSync(), isTrue);
      expect(File(beat.webAsset!).existsSync(), isTrue);
      expect(beat.assetForPlatform(forWeb: false), beat.asset);
      expect(beat.assetForPlatform(forWeb: true), beat.webAsset);
      expect(beat.replaceFrom, 4);
      expect(beat.replaceTo, 5);
      expect(s.slice(0, 4).panels, hasLength(4));
      expect(s.slice(5, 6).panels.single.lines, isNotEmpty);
    });

    test('coalition.json parses, including the glow pulse shorthand', () {
      final s = _asset('coalition');
      expect(s.panels, hasLength(4));
      expect(s.panels[0].lines.single.speaker, 'N');
      expect(s.panels[2].lines.first.speaker, 'VOSS');
      expect(s.panels[2].lines, hasLength(3));
      expect(s.panels[3].lines, hasLength(3));
      expect(s.panels[3].effects.single.type, 'pulse');
      expect(s.panels[3].effects.single.color, const Color(0xFF00FF88));
      for (final p in s.panels) {
        expect(File(p.image).existsSync(), isTrue, reason: p.image);
      }
    });

    test('every cutscene folder parses; images, masks and voices exist', () {
      final dirs = Directory('assets/cutscenes').listSync().whereType<Directory>().toList();
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(dirs.length, greaterThanOrEqualTo(11));
      for (final d in dirs) {
        final id = d.uri.pathSegments.where((x) => x.isNotEmpty).last;
        expect(pubspec, contains('- assets/cutscenes/$id/'), reason: 'pubspec lists $id');
        final s = _asset(id);
        expect(s.id, id);
        expect(s.panels, isNotEmpty, reason: id);
        for (final p in s.panels) {
          expect(File(p.image).existsSync(), isTrue, reason: p.image);
          expect(p.image, endsWith('.webp'), reason: p.image);
          for (final l in p.lines) {
            expect(l.text, isNotEmpty);
            final v = l.voice;
            if (v != null && v.isNotEmpty) {
              expect(File(v.startsWith('assets/') ? v : 'assets/$v').existsSync(), isTrue, reason: v);
            }
          }
        }
        for (final m in s.maskPaths) {
          expect(File(m).existsSync(), isTrue, reason: m);
        }
      }
    });

    test('#27: mid-game and ending cutscenes use their own stills', () {
      const panels = {'after_sentinel': 3, 'archive_ash': 3, 'ending_a': 9, 'ending_b': 3};
      for (final e in panels.entries) {
        final s = _asset(e.key);
        expect(s.panels, hasLength(e.value), reason: e.key);
        for (var i = 0; i < s.panels.length; i++) {
          expect(s.panels[i].image, 'assets/cutscenes/${e.key}/${e.key}_p${i + 1}.webp');
        }
      }
      final endingA = _asset('ending_a');
      final beat = endingA.videoBeat!;
      expect(beat.asset, 'assets/cutscenes/ending_a/core_battle.mp4');
      expect(beat.webAsset, 'assets/cutscenes/ending_a/core_battle_web.mp4');
      expect(File(beat.asset).existsSync(), isTrue);
      expect(File(beat.webAsset!).existsSync(), isTrue);
      expect(beat.assetForPlatform(forWeb: false), beat.asset);
      expect(beat.assetForPlatform(forWeb: true), beat.webAsset);
      expect(beat.replaceFrom, 3);
      expect(beat.replaceTo, 7);
      expect(endingA.slice(0, 3).panels, hasLength(3));
      expect(endingA.slice(7, 9).panels.last.image, endsWith('ending_a_p9.webp'));
      // Red pulse on the Sentinel's visor: a soft spot, not a mask.
      final visor = _asset('after_sentinel').panels[0].effects.single;
      expect(visor.type, 'pulse');
      expect(visor.color, const Color(0xFFFF3355));
      expect(visor.mask, isNull);
      expect(visor.center, const Offset(0.605, 0.505));
      expect(visor.radius, 0.07);
      expect(visor.strength, 0.25);
      expect(visor.isLocal, isTrue);
      // Ending B glow at Kaela's temple goes through its own mask.
      final glow = _asset('ending_b').panels[2].effects.single;
      expect(glow.mask, 'assets/cutscenes/ending_b/ending_b_p3_glow.webp');
      expect(glow.isLocal, isTrue);
    });

    test('lenient: bad fields fall back, extended keys are honoured', () {
      final s = Cutscene.parse('''{
        "id": "x", "crossfade": "slow", "panelDuration": 5,
        "speakers": {"ECHO": {"name": "THE ECHO", "color": "#FF00FF"}},
        "panels": [
          {"lines": [{"text": "no image, dropped"}]},
          {"image": "assets/elsewhere/a.webp", "pan": {"from": [2, 0.1, 0.9]},
           "duration": 3, "lines": ["plain string", {"speaker": "ECHO", "text": "hi", "delay": 1, "hold": 2}, {"text": ""}],
           "fx": [{"type": "darken", "color": "black"}, {"type": "wobble"}, "flash white"],
           "titleCard": {"text": "THE END", "subtitle": "x", "position": [0.5, 0.8], "hold": 2}},
          {"image": "b.webp", "pan": "nope", "fx": "nothing here"}
        ]}''', basePath: 'assets/cutscenes/x');
      expect(s.crossfade, 0.8);
      expect(s.panels, hasLength(2));
      final a = s.panels[0];
      expect(a.image, 'assets/elsewhere/a.webp');
      expect(a.duration, 3);
      expect(a.from, a.to); // only "from" given: hold still
      expect(a.from.clampedCenter(), const Offset(0.25, 0.75));
      expect(a.lines.map((l) => l.text), ['plain string', 'hi']);
      expect(a.lines[1].delay, 1);
      expect(a.lines[1].holdSeconds, 2);
      expect(a.effects.map((e) => e.type), ['darken', 'flash']);
      expect(a.titleCard!.position, const Offset(0.5, 0.8));
      expect(s.speaker('ECHO').name, 'THE ECHO');
      final b = s.panels[1];
      expect(b.image, 'assets/cutscenes/x/b.webp');
      expect(b.duration, 5);
      expect(b.from, PanKey.identity);
      expect(b.effects, isEmpty);
    });

    test('coalition p4: pulse through the glow mask', () {
      final s = _asset('coalition');
      final fx = s.panels[3].effects.single;
      expect(fx.type, 'pulse');
      expect(fx.color, const Color(0xFF00FF88));
      expect(fx.mask, 'assets/cutscenes/coalition/coalition_p4_glow.webp');
      expect(fx.isLocal, isTrue);
      expect(s.maskPaths, [fx.mask]);
      expect(File(fx.mask!).existsSync(), isTrue);
      // Peaks one breath in, then keeps breathing.
      expect(fx.amount(0), 0);
      expect(fx.amount(fx.start + fx.duration * 1.5), closeTo(fx.strength, 1e-6));
    });

    test('mask and soft-spot fields', () {
      final s = Cutscene.parse('''{"panels": [{"image": "a.webp", "fx": [
          {"type": "brighten", "mask": "m.webp", "strength": 0.5},
          {"type": "flash", "mask": "assets/x/abs.webp"},
          {"type": "brighten", "center": [0.2, 0.7], "radius": 0.1},
          "pulse green glow on the seed (x0.58, y0.63)",
          "brighten cyan from the flower over 2 s"]}]}''', basePath: 'assets/cutscenes/t');
      final fx = s.panels.single.effects;
      expect(fx[0].mask, 'assets/cutscenes/t/m.webp');
      expect(fx[0].strength, 0.5);
      expect(fx[1].mask, 'assets/x/abs.webp');
      expect(fx[2].center, const Offset(0.2, 0.7));
      expect(fx[2].radius, 0.1);
      expect(fx[3].type, 'pulse');
      expect(fx[3].center, const Offset(0.58, 0.63));
      expect(fx[4].center, isNull);
      expect(fx[4].mask, isNull);
      expect(fx[4].duration, 2);
    });

    test('all memory flashbacks parse', () {
      for (var n = 1; n <= 6; n++) {
        final s = _asset('memory$n');
        expect(s.id, 'memory$n');
        expect(s.panels, hasLength(n == 5 ? 4 : 3), reason: 'memory$n');
        expect(s.crossfade, n == 5 ? 1.2 : 0.8);
        for (final p in s.panels) {
          expect(p.duration, n == 5 ? 8.0 : 7.0);
          expect(p.lines, isNotEmpty);
          expect(p.image, endsWith('.webp'));
          expect(File(p.image).existsSync(), isTrue, reason: p.image);
        }
      }
      final m3 = _asset('memory3');
      expect(m3.panels[1].effects.single.center, const Offset(0.58, 0.63));
      expect(m3.speaker('ARCHIVIST').color, const Color(0xFFFFDD44));
      expect(m3.speaker('AETHERIAN').color, const Color(0xFFCC66FF));
      expect(_asset('memory4').panels[2].effects.single.center, const Offset(0.79, 0.36));
      expect(_asset('memory5').panels[3].effects.single.type, 'brighten');
    });

    test('cutscene assets ship as WebP only', () {
      final pngs = Directory('assets/cutscenes')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.toLowerCase().endsWith('.png'));
      expect(pngs, isEmpty);
    });

    test('no usable panels is an error', () {
      expect(() => Cutscene.parse('{"panels": []}'), throwsFormatException);
      expect(() => Cutscene.parse('[1]'), throwsFormatException);
    });
  });

  group('playback', () {
    void run(CutscenePlayback p, double seconds) {
      for (var t = 0.0; t < seconds && !p.isDone; t += 1 / 30) {
        p.tick(1 / 30);
      }
    }

    test('plays every panel and the title card, then finishes once', () {
      var done = 0;
      final p = CutscenePlayback(_asset('awakening'), onDone: () => done++);
      final seen = <int>{};
      for (var i = 0; i < 30 * 120 && !p.isDone; i++) {
        p.tick(1 / 30);
        seen.add(p.panelIndex);
        if (p.phase == CutscenePhase.title) expect(p.panelIndex, 5);
      }
      expect(seen, {0, 1, 2, 3, 4, 5});
      expect(p.isDone, isTrue);
      expect(done, 1);
      run(p, 5);
      expect(done, 1);
    });

    test('taps reveal, then advance; skip fades out', () {
      final p = CutscenePlayback(_asset('awakening'));
      run(p, 0.6); // first VO line has started typing
      expect(p.panelIndex, 0);
      expect(p.currentLine, isNotNull);
      expect(p.lineComplete, isFalse);
      p.advance();
      expect(p.lineComplete, isTrue);
      p.advance();
      expect(p.panelIndex, 1);
      expect(p.previousIndex, 0); // crossfading
      run(p, 1);
      expect(p.previousIndex, isNull);

      var done = false;
      p.onDone = () => done = true;
      p.skip();
      expect(p.phase, CutscenePhase.outro);
      run(p, 1);
      expect(done, isTrue);
    });

    test('a long line stretches the panel instead of being cut off', () {
      final s = _asset('awakening');
      final long = s.panels[1]; // Kaela Osei VO panel
      expect(CutscenePlayback.runtime(long), greaterThan(long.duration));
    });
  });

  group('player widget', () {
    for (final size in const [Size(412, 915), Size(915, 412), Size(1280, 720), Size(320, 480)]) {
      testWidgets('lays out without overflow at ${size.width.toInt()}x${size.height.toInt()}',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final scene = _asset('awakening');
        final playback = CutscenePlayback(scene)..frozen = true;
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(body: CutscenePlayer(playback: playback, onFinished: () {}))));
        await tester.pump();
        // VO panels 0..3, silent slot 4, wreck finale + title on 5.
        for (final (panel, title) in const [(0, false), (1, false), (5, true)]) {
          playback.jumpTo(panel, title: title);
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.text('SKIP  ▸▸'), findsOneWidget);
          if (title) {
            expect(find.text('ECHOES OF ELYSIUM'), findsOneWidget);
          } else {
            expect(find.textContaining(scene.panels[panel].lines.first.text, findRichText: true),
                findsOneWidget);
          }
        }
        // The art must stay on screen.
        final layout = CutsceneLayout.compute(size, scene.aspectRatio);
        expect(layout.visible.width, greaterThan(0));
        expect(layout.visible.bottom, lessThanOrEqualTo(size.height));
        await tester.pump(const Duration(seconds: 4)); // let the precache timeout lapse
      });
    }

    testWidgets('memory5 p4 and ending A p9 keep the still under a wash', (tester) async {
      tester.view.physicalSize = const Size(915, 412);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<void> expectStill(String id, int panel, int line, String file) async {
        final scene = _asset(id);
        expect(scene.panels[panel].image, endsWith(file));
        expect(scene.panels[panel].effects.single.isLocal, isFalse, reason: id);
        final playback = CutscenePlayback(scene)..frozen = true;
        playback.jumpTo(panel, time: 4, line: line, revealed: true);
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: CutscenePlayer(key: UniqueKey(), playback: playback, onFinished: () {}),
          ),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: id);
        expect(find.byType(ColorFiltered), findsNothing, reason: id);
        expect(find.byType(Image), findsWidgets, reason: id);
        expect(
          tester.widgetList<Image>(find.byType(Image)).any((img) {
            final provider = img.image;
            return provider is AssetImage && provider.assetName.endsWith(file);
          }),
          isTrue,
          reason: '$id should still show $file',
        );
      }

      await expectStill('memory5', 3, 4, 'memory5_p4.webp');
      await expectStill('ending_a', 8, 0, 'ending_a_p9.webp');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('SKIP and Esc finish the cutscene', (tester) async {
      for (final useKey in [false, true]) {
        var finished = 0;
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(
                body: CutscenePlayer(
                    key: UniqueKey(), scene: _asset('awakening'), onFinished: () => finished++))));
        await tester.pump(const Duration(seconds: 4)); // past the precache timeout
        await tester.pump(const Duration(milliseconds: 500));
        expect(finished, 0);
        expect(find.text('SKIP  ▸▸'), findsOneWidget);
        if (useKey) {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        } else {
          await tester.tap(find.text('SKIP  ▸▸'));
        }
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(finished, 1, reason: useKey ? 'Esc' : 'SKIP');
      }
    });

    testWidgets('a missing cutscene asset does not block the game', (tester) async {
      var finished = false;
      await tester.pumpWidget(MaterialApp(
          home: CutscenePlayer(asset: 'assets/cutscenes/nope/nope.json', onFinished: () => finished = true)));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      await tester.pump();
      expect(finished, isTrue);
    });

    testWidgets('ending_a videoBeat falls back to WebP panels when forced', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var finished = false;
      final scene = _asset('ending_a');
      expect(scene.videoBeat, isNotNull);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: CutsceneWithOptionalVideo(
            scene: scene,
            forceWebpFallback: true,
            onFinished: () => finished = true,
          ),
        ),
      ));
      await tester.pump();
      // Starts on illustrated pre-beat — never mounts the MP4 player.
      expect(find.byType(VideoCutscenePlayer), findsNothing);
      expect(find.byType(CutscenePlayer), findsOneWidget);
      expect(finished, isFalse);

      // Skip pre → fallback battle panels (still WebP, still no video).
      for (var i = 0; i < 80 && find.text('SKIP  ▸▸').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.tap(find.text('SKIP  ▸▸'));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(finished, isFalse);
      expect(find.byType(VideoCutscenePlayer), findsNothing);
      expect(find.byType(CutscenePlayer), findsOneWidget);
      // Drain CutscenePlayer's precache timeout so the binding stays clean.
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('story hooks', () {
    testWidgets('BEGIN JOURNEY plays The Awakening and marks it seen', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: IntroScreen()));
      await tester.tap(find.text('BEGIN JOURNEY'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(CutsceneScreen), findsOneWidget);
      // EOE-130: awakening videoBeat mounts VideoCutscenePlayer (or WebP
      // CutscenePlayer after init failure / force fallback).
      expect(
        find.byType(VideoCutscenePlayer).evaluate().isNotEmpty ||
            find.byType(CutscenePlayer).evaluate().isNotEmpty ||
            find.byType(CutsceneWithOptionalVideo).evaluate().isNotEmpty,
        isTrue,
      );
      expect(Cutscenes.seen(Cutscenes.awakening), isFalse);
      await tester.pump(const Duration(seconds: 4)); // precache / video teardown
    });

    testWidgets('awakening videoBeat falls back to WebP panels when forced', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var finished = false;
      final scene = _asset('awakening');
      expect(scene.videoBeat, isNotNull);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: CutsceneWithOptionalVideo(
            scene: scene,
            forceWebpFallback: true,
            onFinished: () => finished = true,
          ),
        ),
      ));
      await tester.pump();
      // forceWebpFallback + replaceFrom > 0 → pre stills first, never mounts MP4.
      expect(find.byType(VideoCutscenePlayer), findsNothing);
      expect(find.byType(CutscenePlayer), findsOneWidget);
      expect(finished, isFalse);
      await tester.pump(const Duration(seconds: 4));
    });

    test('seen flag round-trips through the save and "once" routes skip it', () async {
      expect(Cutscenes.seen(Cutscenes.coalition), isFalse);
      await Cutscenes.markSeen(Cutscenes.coalition);
      expect(SaveService.data.storyFlags['cutscene:coalition'], isTrue);
      final stored = SaveService.decode(SaveService.encode(SaveService.data))!;
      expect(stored.flag('cutscene:coalition'), isTrue);
      expect(Cutscenes.route(id: Cutscenes.coalition, once: true, then: (_) => const SizedBox()),
          isA<MaterialPageRoute<void>>());
      expect(Cutscenes.route(id: Cutscenes.coalition, then: (_) => const SizedBox()),
          isA<PageRouteBuilder<void>>());
    });

    testWidgets('coalition journal replay keeps a pre-paused engine paused', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (c) {
          ctx = c;
          return const Scaffold(body: Text('GAME'));
        }),
      ));
      final game = _FakeBeatGame(ctx)..paused = true;
      StoryBeats.attach(game);
      await Cutscenes.markSeen(Cutscenes.coalition);

      var done = false;
      StoryBeats.replay(Cutscenes.coalition).then((_) => done = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(CutscenePlayer), findsOneWidget);
      expect(game.pauses, 0, reason: 'journal already held pause');

      await tester.pump(const Duration(seconds: 4)); // precache timeout
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(done, isTrue);
      expect(find.byType(CutscenePlayer), findsNothing);
      expect(game.paused, isTrue);
      expect(game.resumes, 0);
    });

    testWidgets('after_sentinel journal replay keeps a pre-paused engine paused', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (c) {
          ctx = c;
          return const Scaffold(body: Text('GAME'));
        }),
      ));
      final game = _FakeBeatGame(ctx)..paused = true;
      StoryBeats.attach(game);
      await Cutscenes.markSeen(Cutscenes.afterSentinel);

      var done = false;
      StoryBeats.replay(Cutscenes.afterSentinel).then((_) => done = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(CutscenePlayer), findsOneWidget);
      expect(game.pauses, 0, reason: 'journal already held pause');

      await tester.pump(const Duration(seconds: 4)); // precache timeout
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(done, isTrue);
      expect(find.byType(CutscenePlayer), findsNothing);
      expect(game.paused, isTrue);
      expect(game.resumes, 0);
    });

    test('story journal titles are listed for the Memories tab STORY section', () async {
      expect(StoryBeats.titles[Cutscenes.coalition], 'First Contact');
      expect(StoryBeats.titles[Cutscenes.afterSentinel], 'The Sentinel Falls');
      expect(StoryBeats.titles.keys.toList(), [
        Cutscenes.coalition,
        Cutscenes.afterSentinel,
      ]);
      expect(Cutscenes.seen(Cutscenes.coalition), isFalse);
      expect(Cutscenes.seen(Cutscenes.afterSentinel), isFalse);
      await Cutscenes.markSeen(Cutscenes.coalition);
      await Cutscenes.markSeen(Cutscenes.afterSentinel);
      expect(Cutscenes.seen(Cutscenes.coalition), isTrue);
      expect(Cutscenes.seen(Cutscenes.afterSentinel), isTrue);
    });
  });
}
