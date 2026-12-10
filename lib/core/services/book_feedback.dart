import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

import '../web/web_sound.dart';
import 'package:flutter/services.dart';

/// [page] : une page qui tourne ; [bookOpen] : le livre qu'on ouvre ; [stamp] : le tampon posé sur
/// une page écrite ; [eraser] : la gomme ; [tear] : une page qu'on arrache ; [wax] : le sceau d'une
/// capsule qui craque ; [paper] : un petit mot ou une réaction posés ; [papy] : une syllabe du papy ;
/// [recOn] / [recOff] : début et fin d'un enregistrement de voix.
/// Sons extérieurs : uniquement Kenney (CC0), voir assets/SONS.md.
enum BookSound { page, bookOpen, stamp, envelope, chime, eraser, tear, wax, paper, papy, recOn, recOff }

/// Petits bruits (page, cachet, enveloppe…) et vibrations légères, selon les réglages.
abstract final class BookFeedback {
  static bool sounds = false;
  static bool haptics = true;

  static const _papyFiles = [
    'sounds/papy1.wav', 'sounds/papy2.wav', 'sounds/papy3.wav', //
    'sounds/papy4.wav', 'sounds/papy5.wav', 'sounds/papy6.wav',
  ];
  static final _random = math.Random();
  static int _lastPapy = -1;

  /// Son de page : « séries réels 1 » et cinq variantes très proches, tirées au hasard pour que
  /// l'oreille ne repère pas la répétition (jamais deux fois la même d'affilée).
  static const _pageFiles = [
    'sounds/page1.wav', 'sounds/page2.wav', 'sounds/page3.wav', //
    'sounds/page4.wav', 'sounds/page5.wav', 'sounds/page6.wav',
  ];
  static int _lastPage = -1;

  static String _pick(List<String> files, int last, void Function(int) remember) {
    var i = _random.nextInt(files.length);
    if (i == last) i = (i + 1) % files.length;
    remember(i);
    return files[i];
  }

  /// Son joué pour [sound] (chemin d'asset).
  static String _file(BookSound sound) {
    switch (sound) {
      case BookSound.papy:
        return _pick(_papyFiles, _lastPapy, (i) => _lastPapy = i);
      case BookSound.page:
        return _pick(_pageFiles, _lastPage, (i) => _lastPage = i);
      case BookSound.tear:
        // Enregistrement choisi par Snibaw.
        return 'sounds/tear.mp3';
      case BookSound.bookOpen:
      case BookSound.stamp:
      case BookSound.paper:
        return 'sounds/${_snake(sound.name)}.ogg';
      case BookSound.recOn:
        return 'sounds/rec_on.wav';
      case BookSound.recOff:
        return 'sounds/rec_off.wav';
      default:
        return 'sounds/${sound.name}.wav';
    }
  }

  static String _snake(String name) => name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

  static double _volume(BookSound sound) => switch (sound) {
        BookSound.page => 0.45,
        BookSound.papy => 0.35,
        BookSound.eraser => 1.0,
        BookSound.paper => 0.55,
        BookSound.tear => 0.9,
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

  /// La gomme : l'enregistrement de Snibaw, recoupé à 1 s pour durer autant que l'effacement.
  static void erase() => play(BookSound.eraser);

  static int _lastPapyAt = 0;

  /// Le papy parle : une petite syllabe par mouvement de bouche (pas plus de 6 par seconde).
  static void papySyllable() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastPapyAt < 160) return;
    _lastPapyAt = now;
    play(BookSound.papy);
  }

  /// Un lecteur par fichier, chargé à l'avance : en mode « faible latence », Android charge le
  /// fichier au premier play et ce premier play reste muet. On précharge donc tout au démarrage,
  /// pour que la toute première page tournée fasse déjà son bruit.
  static final _players = <String, Future<AudioPlayer>>{};

  /// Le son de page a trois lecteurs utilisés à tour de rôle : quand deux pages tournent d'affilée,
  /// le second bruit se superpose au premier au lieu de le couper net (une page coupée au milieu
  /// sonnait comme un feutre qui gratte, alors qu'à l'ouverture du livre on l'entend en entier).
  static const _pageSlots = 3;
  static int _pageSlot = 0;

  static Future<AudioPlayer> _player(String file, [int slot = 0]) => _players['$file#$slot'] ??= () async {
        final player = AudioPlayer();
        await player.setPlayerMode(PlayerMode.lowLatency);
        await player.setAudioContext(_context);
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(AssetSource(file));
        return player;
      }();

  /// Charge tous les petits bruits (appelé au démarrage quand les sons sont activés).
  static Future<void> preload() async {
    // Le son de page d'abord : c'est le premier entendu, à l'ouverture du livre.
    final files = [
      for (final page in _pageFiles)
        for (var slot = 0; slot < _pageSlots; slot++) (page, slot),
      for (final papy in _papyFiles) (papy, 0),
      for (final sound in BookSound.values)
        if (sound != BookSound.page && sound != BookSound.papy) (_file(sound), 0),
    ];
    if (kIsWeb) {
      // Site web : Web Audio (voir web_sound.dart), un tampon par fichier suffit.
      for (final (file, _) in files.toSet()) {
        await webSoundPreload(file);
      }
      return;
    }
    for (final (file, slot) in files) {
      try {
        await _player(file, slot);
      } catch (_) {
        _players.remove('$file#$slot');
      }
    }
  }

  /// Pour les tests : appelé à chaque son demandé, même quand les sons sont coupés.
  @visibleForTesting
  static void Function(BookSound sound)? debugOnPlay;

  static Future<void> play(BookSound sound) async {
    debugOnPlay?.call(sound);
    if (!sounds) return;
    final file = _file(sound);
    if (kIsWeb) {
      webSoundPlay(file, _volume(sound));
      return;
    }
    final slot = sound == BookSound.page ? (_pageSlot++ % _pageSlots) : 0;
    try {
      final player = await _player(file, slot);
      await player.stop();
      await player.setVolume(_volume(sound));
      await player.resume();
    } catch (_) {
      // Un son raté ne doit jamais gêner la lecture.
      _players.remove('$file#$slot');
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
