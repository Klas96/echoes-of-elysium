import 'package:flutter/material.dart';
import 'cyberpunk_space_rpg/audio/audio_settings.dart';
import 'cyberpunk_space_rpg/audio/sfx_manager.dart';
import 'cyberpunk_space_rpg/game/custom_map_game.dart';
import 'cyberpunk_space_rpg/game/game_input.dart';
import 'cyberpunk_space_rpg/game/keyboard_guard.dart';
import 'cyberpunk_space_rpg/game/save_service.dart';
import 'cyberpunk_space_rpg/game/system_ui.dart';

/// Main entry point for the Flutter game.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemUi.install();
  KeyboardGuard.install();
  GameInput.install();
  await SaveService.load();
  AudioSettings.loadFromSave();
  // Warm native SFX pool during splash/UI boot so the first phone shot is not
  // decode-on-play (Kaela onLoad still awaits init for a hard ready gate).
  SfxManager().init();
  runApp(const CustomMapGame());
}
