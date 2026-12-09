// Accès au micro dans le navigateur : on le demande vraiment (fenêtre du navigateur), au lieu de
// seulement demander s'il est « déjà autorisé ».
export 'web_mic_stub.dart' if (dart.library.js_interop) 'web_mic_web.dart';
