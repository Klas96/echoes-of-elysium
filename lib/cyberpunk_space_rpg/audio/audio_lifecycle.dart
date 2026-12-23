import 'package:flutter/widgets.dart';

/// Whether game BGM/SFX should pause for this [AppLifecycleState].
///
/// Android immersive sticky and brief system overlays often flash
/// [AppLifecycleState.inactive] while the game is still on screen. Pausing
/// audio there caused missing/choppy SFX and BGM gaps (EOE-151). Only pause
/// when the app is actually backgrounded / not visible.
bool shouldPauseGameAudio(AppLifecycleState state) {
  switch (state) {
    case AppLifecycleState.paused:
    case AppLifecycleState.hidden:
    case AppLifecycleState.detached:
      return true;
    case AppLifecycleState.inactive:
    case AppLifecycleState.resumed:
      return false;
  }
}
