import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

enum BookSound { page, stamp, envelope, chime, pen }

/// Petits bruits (page, cachet, enveloppe…) et vibrations légères, selon les réglages.
/// Les sons sont coupés par défaut ; les vibrations sont actives.
abstract final class BookFeedback {
  static bool sounds = false;
  static bool haptics = true;

  static final _players = <BookSound, AudioPlayer>{};

  static Future<void> play(BookSound sound) async {
    if (!sounds) return;
    try {
      final player = _players[sound] ??= AudioPlayer()..setPlayerMode(PlayerMode.lowLatency);
      await player.stop();
      await player.play(AssetSource('sounds/${sound.name}.wav'), volume: sound == BookSound.pen ? 0.25 : 0.6);
    } catch (_) {
      // Un son raté ne doit jamais gêner la lecture.
    }
  }

  static void tap() {
    if (haptics) HapticFeedback.selectionClick();
  }

  static void thump() {
    if (haptics) HapticFeedback.mediumImpact();
  }

  static void light() {
    if (haptics) HapticFeedback.lightImpact();
  }
}
