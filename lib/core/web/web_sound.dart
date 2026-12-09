// Petits bruits du site web par Web Audio : sur iPhone, un <audio> passe pour de la musique
// (lecteur sur l'écran verrouillé, coupe la musique en cours) ; Web Audio non.
export 'web_sound_stub.dart' if (dart.library.js_interop) 'web_sound_web.dart';
