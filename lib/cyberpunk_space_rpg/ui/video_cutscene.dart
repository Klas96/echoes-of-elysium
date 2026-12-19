import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../audio/music_manager.dart';
import '../game/keyboard_guard.dart';
import 'cutscene_data.dart';
import 'cutscene_player.dart';

/// Full-screen MP4 beat: autoplay, tap/Space/Enter or SKIP/Esc ends early.
/// Calls [onFinished] once (also on init failure so callers can fall back).
class VideoCutscenePlayer extends StatefulWidget {
  const VideoCutscenePlayer({
    super.key,
    required this.asset,
    required this.onFinished,
    this.onFailed,
  });

  final String asset;
  final VoidCallback onFinished;

  /// Called instead of [onFinished] when the asset cannot play (missing codec,
  /// bad path, unsupported platform). Callers typically fall back to WebP panels.
  final VoidCallback? onFailed;

  @override
  State<VideoCutscenePlayer> createState() => _VideoCutscenePlayerState();
}

class _VideoCutscenePlayerState extends State<VideoCutscenePlayer> {
  VideoPlayerController? _controller;
  final _focus = FocusNode(debugLabel: 'video-cutscene');
  bool _finished = false;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_init());
    });
  }

  Future<void> _init() async {
    final c = VideoPlayerController.asset(widget.asset);
    _controller = c;
    try {
      await c.initialize();
      if (!mounted || _finished) {
        await c.dispose();
        return;
      }
      c.addListener(_onTick);
      await c.setLooping(false);
      MusicManager().setVolume(0.15);
      await c.play();
      if (!mounted || _finished) return;
      setState(() => _ready = true);
    } catch (e, st) {
      debugPrint('VideoCutscenePlayer: could not play ${widget.asset}: $e\n$st');
      _error = e.toString();
      await c.dispose();
      _controller = null;
      _fail();
    }
  }

  void _onTick() {
    final c = _controller;
    if (c == null || _finished || !c.value.isInitialized) return;
    final v = c.value;
    if (v.hasError) {
      debugPrint('VideoCutscenePlayer: playback error ${v.errorDescription}');
      _fail();
      return;
    }
    final d = v.duration;
    final p = v.position;
    // Near end (or completed): finish. Tolerate encoder padding.
    if (d > Duration.zero && p >= d - const Duration(milliseconds: 80)) {
      _finish();
    }
  }

  void _skip() => _finish();

  void _fail() {
    if (_finished) return;
    _finished = true;
    _teardownAudio();
    final failed = widget.onFailed;
    if (failed != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => failed());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onFinished());
    }
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    final c = _controller;
    c?.removeListener(_onTick);
    unawaited(c?.pause() ?? Future.value());
    _teardownAudio();
    _focus.unfocus();
    KeyboardGuard.releaseAll();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onFinished());
    WidgetsBinding.instance.scheduleFrame();
  }

  void _teardownAudio() {
    MusicManager().setVolume(1.0);
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    unawaited(_controller?.dispose() ?? Future.value());
    _controller = null;
    if (_focus.hasFocus) _focus.unfocus();
    _focus.dispose();
    if (!_finished) _teardownAudio();
    KeyboardGuard.releaseAll();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      _skip();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.arrowRight) {
      _skip();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final padding = MediaQuery.paddingOf(context);
    final compact = MediaQuery.sizeOf(context).shortestSide < 500;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _ready ? _skip : null,
        child: ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_ready && c != null && c.value.isInitialized)
                Center(
                  child: AspectRatio(
                    aspectRatio: c.value.aspectRatio == 0 ? 16 / 9 : c.value.aspectRatio,
                    child: VideoPlayer(c),
                  ),
                )
              else if (_error == null)
                const Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF00FFCC),
                    ),
                  ),
                ),
              if (_ready)
                Positioned(
                  top: padding.top + 10,
                  right: padding.right + 12,
                  child: _VideoSkipButton(onTap: _skip, compact: compact),
                ),
              if (kDebugMode && _error != null)
                Positioned(
                  left: 12,
                  bottom: padding.bottom + 12,
                  child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 11)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Plays [scene] in three beats when [Cutscene.videoBeat] is set: stills before
/// the video, the MP4 (or WebP fallback panels), then stills after. Without a
/// video beat this is a thin wrapper around [CutscenePlayer].
class CutsceneWithOptionalVideo extends StatefulWidget {
  const CutsceneWithOptionalVideo({
    super.key,
    required this.scene,
    required this.onFinished,
    this.forceWebpFallback = false,
  });

  final Cutscene scene;
  final VoidCallback onFinished;

  /// Test / debug switch: skip MP4 and use the replace-range WebP panels.
  final bool forceWebpFallback;

  @override
  State<CutsceneWithOptionalVideo> createState() => _CutsceneWithOptionalVideoState();
}

enum _SeqPhase { pre, video, fallback, post, done }

class _CutsceneWithOptionalVideoState extends State<CutsceneWithOptionalVideo> {
  late _SeqPhase _phase;
  CutsceneVideoBeat? _beat;

  @override
  void initState() {
    super.initState();
    _beat = widget.scene.videoBeat;
    if (_beat == null) {
      _phase = _SeqPhase.pre; // single CutscenePlayer for whole scene
    } else if (widget.forceWebpFallback) {
      _phase = _SeqPhase.pre;
    } else {
      _phase = _beat!.replaceFrom > 0 ? _SeqPhase.pre : _SeqPhase.video;
    }
  }

  void _advanceFromPre() {
    final beat = _beat;
    if (beat == null) {
      widget.onFinished();
      return;
    }
    setState(() => _phase = widget.forceWebpFallback ? _SeqPhase.fallback : _SeqPhase.video);
  }

  void _advanceFromVideoOk() {
    final beat = _beat!;
    if (beat.replaceTo >= widget.scene.panels.length) {
      widget.onFinished();
      return;
    }
    setState(() => _phase = _SeqPhase.post);
  }

  void _advanceFromVideoFail() {
    setState(() => _phase = _SeqPhase.fallback);
  }

  void _advanceFromFallback() {
    final beat = _beat!;
    if (beat.replaceTo >= widget.scene.panels.length) {
      widget.onFinished();
      return;
    }
    setState(() => _phase = _SeqPhase.post);
  }

  @override
  Widget build(BuildContext context) {
    final scene = widget.scene;
    final beat = _beat;

    if (beat == null) {
      return CutscenePlayer(scene: scene, onFinished: widget.onFinished);
    }

    switch (_phase) {
      case _SeqPhase.pre:
        if (beat.replaceFrom <= 0) {
          // No pre panels — kick to video/fallback on next frame.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _phase == _SeqPhase.pre) _advanceFromPre();
          });
          return const ColoredBox(color: Colors.black);
        }
        return CutscenePlayer(
          key: const ValueKey('cutscene-pre'),
          scene: scene.slice(0, beat.replaceFrom),
          onFinished: _advanceFromPre,
        );
      case _SeqPhase.video:
        return VideoCutscenePlayer(
          key: const ValueKey('cutscene-video'),
          asset: beat.assetForPlatform(forWeb: kIsWeb),
          onFinished: _advanceFromVideoOk,
          onFailed: _advanceFromVideoFail,
        );
      case _SeqPhase.fallback:
        return CutscenePlayer(
          key: const ValueKey('cutscene-fallback'),
          scene: scene.slice(beat.replaceFrom, beat.replaceTo),
          onFinished: _advanceFromFallback,
        );
      case _SeqPhase.post:
        return CutscenePlayer(
          key: const ValueKey('cutscene-post'),
          scene: scene.slice(beat.replaceTo, scene.panels.length),
          onFinished: widget.onFinished,
        );
      case _SeqPhase.done:
        return const ColoredBox(color: Colors.black);
    }
  }
}

class _VideoSkipButton extends StatelessWidget {
  const _VideoSkipButton({required this.onTap, required this.compact});

  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Skip video',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 64),
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 18),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF00FFCC).withValues(alpha: 0.55)),
          ),
          child: Text(
            'SKIP  ▸▸',
            style: TextStyle(
              color: const Color(0xFF00FFCC),
              fontSize: compact ? 12 : 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
        ),
      ),
    );
  }
}
