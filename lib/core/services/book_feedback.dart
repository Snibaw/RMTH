import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

/// [page] : une page qui tourne ; [bookOpen] : le livre qu'on ouvre ; [stamp] : le tampon posé sur
/// une page écrite ; [eraser] : la gomme ; [tear] : une page qu'on arrache ; [wax] : le sceau d'une
/// capsule qui craque ; [paper] : un petit mot ou une réaction posés ; [papy] : une syllabe du papy ;
/// [recOn] / [recOff] : début et fin d'un enregistrement de voix.
/// Sons extérieurs : uniquement Kenney (CC0), voir assets/SONS.md.
enum BookSound { page, bookOpen, stamp, envelope, chime, eraser, tear, wax, paper, papy, recOn, recOff }

/// Comment le papy parle (réglé dans le banc d'essai des sons).
enum PapyVoice {
  babble('Babillage', 'Une syllabe à chaque mouvement de bouche'),
  once('Un petit son au début', 'Un seul son quand il commence à parler'),
  none('Silencieux', 'La bulle seule, sans voix');

  const PapyVoice(this.label, this.detail);

  final String label;
  final String detail;

  static PapyVoice fromName(String? name) => values.firstWhere((v) => v.name == name, orElse: () => PapyVoice.babble);
}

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

  /// Sons choisis dans le banc d'essai (fichiers téléchargés sur le téléphone), par emplacement.
  /// Plusieurs fichiers = des variantes tirées au hasard. Un emplacement absent garde le son livré.
  static final Map<BookSound, List<String>> _remote = {};
  static final Map<BookSound, int> _lastVariant = {};

  /// Voix du papy : [PapyVoice.babble] une syllabe par mouvement de bouche, [PapyVoice.once] un
  /// seul petit son quand il commence à parler, [PapyVoice.none] rien.
  static PapyVoice papyVoice = PapyVoice.babble;

  /// Remplace les sons choisis (chemins de fichiers sur le téléphone).
  static Future<void> useRemote(Map<BookSound, List<String>> files) async {
    _remote
      ..clear()
      ..addAll({
        for (final e in files.entries)
          if (e.value.isNotEmpty) e.key: e.value,
      });
    _lastVariant.clear();
    for (final p in _players.values) {
      try {
        (await p).dispose();
      } catch (_) {}
    }
    _players.clear();
    if (sounds) await preload();
  }

  /// Fichier joué pour [sound] : `file:` + chemin sur le téléphone, ou un son livré avec l'app.
  static String _file(BookSound sound) {
    final remote = _remote[sound];
    if (remote != null) {
      var i = _random.nextInt(remote.length);
      if (remote.length > 1 && i == _lastVariant[sound]) i = (i + 1) % remote.length;
      _lastVariant[sound] = i;
      return 'file:${remote[i]}';
    }
    return bundledFile(sound);
  }

  /// Son livré avec l'app pour [sound] (chemin d'asset).
  static String bundledFile(BookSound sound) {
    switch (sound) {
      case BookSound.papy:
        var i = _random.nextInt(_papyFiles.length);
        if (i == _lastPapy) i = (i + 1) % _papyFiles.length;
        _lastPapy = i;
        return _papyFiles[i];
      case BookSound.tear:
        // Enregistrement choisi par Romain.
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
        BookSound.eraser => 0.45,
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

  /// La gomme : l'enregistrement de Romain, recoupé à 1 s pour durer autant que l'effacement.
  static void erase() => play(BookSound.eraser);

  static int _lastPapyAt = 0;

  /// Le papy parle : une petite syllabe par mouvement de bouche (pas plus de 6 par seconde).
  static void papySyllable() {
    if (papyVoice != PapyVoice.babble) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastPapyAt < 160) return;
    _lastPapyAt = now;
    play(BookSound.papy);
  }

  /// Le papy commence à parler : un seul petit son (mode [PapyVoice.once]).
  static void papyStarts() {
    if (papyVoice == PapyVoice.once) play(BookSound.papy);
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
        await player.setSource(file.startsWith('file:') ? DeviceFileSource(file.substring(5)) : AssetSource(file));
        return player;
      }();

  static Iterable<String> get _allFiles => {
        if (!_remote.containsKey(BookSound.papy)) ..._papyFiles,
        for (final sound in BookSound.values)
          if (_remote[sound] case final remote?)
            for (final f in remote) 'file:$f'
          else if (sound != BookSound.papy)
            _file(sound),
      };

  /// Charge tous les petits bruits (appelé au démarrage quand les sons sont activés).
  static Future<void> preload() async {
    // Le son de page d'abord : c'est le premier entendu, à l'ouverture du livre.
    final pages = [for (final f in _remote[BookSound.page] ?? const <String>[]) 'file:$f'];
    if (pages.isEmpty) pages.add(_file(BookSound.page));
    for (final page in pages) {
      for (var slot = 0; slot < _pageSlots; slot++) {
        try {
          await _player(page, slot);
        } catch (_) {
          _players.remove('$page#$slot');
        }
      }
    }
    for (final file in _allFiles) {
      try {
        await _player(file);
      } catch (_) {
        _players.remove('$file#0');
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
