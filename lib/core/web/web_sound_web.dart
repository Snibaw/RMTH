import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

web.AudioContext? _context;
final _buffers = <String, Future<web.AudioBuffer?>>{};

web.AudioContext _ctx() {
  final existing = _context;
  if (existing != null) return existing;
  // Safari 17+ : session « ambiante », comme un bruit d'interface (respecte le mode silencieux,
  // ne coupe pas la musique, pas de lecteur affiché).
  try {
    final session = web.window.navigator.getProperty<JSObject?>('audioSession'.toJS);
    session?.setProperty('type'.toJS, 'ambient'.toJS);
  } catch (_) {}
  return _context = web.AudioContext();
}

Future<web.AudioBuffer?> _load(String asset) => _buffers[asset] ??= () async {
      try {
        // « sounds/x.wav » (chemin audioplayers) = asset « assets/sounds/x.wav », servi sous assets/assets/…
        final response = await web.window.fetch('assets/assets/$asset'.toJS).toDart;
        if (!response.ok) return null;
        final bytes = await response.arrayBuffer().toDart;
        return await _ctx().decodeAudioData(bytes).toDart;
      } catch (_) {
        return null;
      }
    }();

/// Charge un son à l'avance (le premier bruit part sans attendre le réseau).
Future<void> webSoundPreload(String asset) async {
  await _load(asset);
}

/// Joue un son, par-dessus les autres s'il le faut.
void webSoundPlay(String asset, double volume) {
  () async {
    final buffer = await _load(asset);
    if (buffer == null) return;
    final ctx = _ctx();
    // Le navigateur ne démarre l'audio qu'après un geste : on le réveille à chaque fois.
    if (ctx.state != 'running') {
      try {
        await ctx.resume().toDart;
      } catch (_) {}
    }
    final gain = ctx.createGain()..gain.value = volume;
    gain.connect(ctx.destination);
    final source = ctx.createBufferSource()..buffer = buffer;
    source.connect(gain);
    source.start();
  }();
}
