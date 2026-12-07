import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

/// [page] : une page qui tourne (papier frôlé, feutré, tiré au hasard parmi quatre) ;
/// [bookOpen] : la couverture qu'on ouvre ; [stamp] : le tampon posé sur une page écrite ;
/// [pen] : le stylo qui gratte au début d'une phrase ; [tear] : une page qu'on arrache ;
/// [wax] : le sceau d'une capsule qui craque ; [paper] : un petit mot ou une réaction posés ;
/// [recOn] / [recOff] : début et fin d'un enregistrement de voix.
enum BookSound { page, bookOpen, stamp, envelope, chime, pen, tear, wax, paper, recOn, recOff }

/// Petits bruits (page, cachet, enveloppe…) et vibrations légères, selon les réglages.
abstract final class BookFeedback {
  static bool sounds = false;
  static bool haptics = true;

  static const _pageFiles = ['sounds/page1.wav', 'sounds/page2.wav', 'sounds/page3.wav', 'sounds/page4.wav'];
  static final _random = math.Random();
  static int _lastPage = -1;

  /// Plusieurs lecteurs par son : quand plusieurs pages tournent d'affilée, les bruits se chevauchent.
  static final _pools = <BookSound, List<AudioPlayer>>{};
  static final _next = <BookSound, int>{};

  static String _file(BookSound sound) {
    switch (sound) {
      case BookSound.page:
        var i = _random.nextInt(_pageFiles.length);
        if (i == _lastPage) i = (i + 1) % _pageFiles.length;
        _lastPage = i;
        return _pageFiles[i];
      case BookSound.bookOpen:
        return 'sounds/book_open.ogg';
      case BookSound.stamp:
        return 'sounds/stamp.ogg';
      case BookSound.recOn:
        return 'sounds/rec_on.wav';
      case BookSound.recOff:
        return 'sounds/rec_off.wav';
      default:
        return 'sounds/${sound.name}.wav';
    }
  }

  static double _volume(BookSound sound) => switch (sound) {
        BookSound.pen => 0.22,
        BookSound.page => 0.45,
        BookSound.paper => 0.55,
        _ => 0.7,
      };

  /// Les petits bruits du livre passent par le flux « jeu » (comme le son d'un jeu ou d'une vidéo) :
  /// ils suivent le volume multimédia et sortent dans le casque ou les écouteurs, au lieu du flux
  /// des notifications qu'Android joue aussi sur le haut-parleur. Ils ne coupent pas la musique.
  static final _context = AudioContext(
    android: const AudioContextAndroid(
      usageType: AndroidUsageType.game,
      contentType: AndroidContentType.sonification,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  static int _lastPen = 0;

  /// Le stylo gratte au début d'une phrase, pas à chaque lettre (une fois toutes les 2 secondes au plus).
  static void penStroke() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastPen < 2000) return;
    _lastPen = now;
    play(BookSound.pen);
  }

  static Future<void> play(BookSound sound) async {
    if (!sounds) return;
    try {
      final pool = _pools[sound] ??= [
        for (var i = 0; i < (sound == BookSound.page ? 4 : 1); i++)
          AudioPlayer()
            ..setPlayerMode(PlayerMode.lowLatency)
            ..setAudioContext(_context),
      ];
      final index = (_next[sound] ?? 0) % pool.length;
      _next[sound] = index + 1;
      final player = pool[index];
      await player.stop();
      await player.play(AssetSource(_file(sound)), volume: _volume(sound));
    } catch (_) {
      // Un son raté ne doit jamais gêner la lecture.
    }
  }

  /// Une page tourne : un bruit de page par page tournée.
  static void pageTurn() => play(BookSound.page);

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
