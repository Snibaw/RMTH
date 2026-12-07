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

  /// Un lecteur par fichier, chargé à l'avance : en mode « faible latence », Android charge le
  /// fichier au premier play et ce premier play reste muet. On précharge donc tout au démarrage,
  /// pour que la toute première page tournée fasse déjà son bruit.
  static final _players = <String, Future<AudioPlayer>>{};

  static Future<AudioPlayer> _player(String file) => _players[file] ??= () async {
        final player = AudioPlayer();
        await player.setPlayerMode(PlayerMode.lowLatency);
        await player.setAudioContext(_context);
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(AssetSource(file));
        return player;
      }();

  static Iterable<String> get _allFiles => {
        ..._pageFiles,
        for (final sound in BookSound.values)
          if (sound != BookSound.page) _file(sound),
      };

  /// Charge tous les petits bruits (appelé au démarrage quand les sons sont activés).
  static Future<void> preload() async {
    for (final file in _allFiles) {
      try {
        await _player(file);
      } catch (_) {
        _players.remove(file);
      }
    }
  }

  static Future<void> play(BookSound sound) async {
    if (!sounds) return;
    final file = _file(sound);
    try {
      final player = await _player(file);
      await player.stop();
      await player.setVolume(_volume(sound));
      await player.resume();
    } catch (_) {
      // Un son raté ne doit jamais gêner la lecture.
      _players.remove(file);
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
