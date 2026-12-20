import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/audio/audio_lifecycle.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shouldPauseGameAudio skips inactive (EOE-151 immersive flash)', () {
    expect(shouldPauseGameAudio(AppLifecycleState.inactive), isFalse);
    expect(shouldPauseGameAudio(AppLifecycleState.resumed), isFalse);
    expect(shouldPauseGameAudio(AppLifecycleState.paused), isTrue);
    expect(shouldPauseGameAudio(AppLifecycleState.hidden), isTrue);
    expect(shouldPauseGameAudio(AppLifecycleState.detached), isTrue);
  });
}
