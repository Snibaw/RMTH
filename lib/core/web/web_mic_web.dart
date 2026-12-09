import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Demande le micro au navigateur. Renvoie « ok », « refuse » (bloqué pour ce site),
/// « absent » (aucun micro) ou « indisponible » (navigateur intégré d'une autre app, page non sécurisée).
Future<String> requestWebMic() async {
  final navigator = web.window.navigator as JSObject;
  if (!navigator.has('mediaDevices')) return 'indisponible';
  try {
    final stream = await web.window.navigator.mediaDevices
        .getUserMedia(web.MediaStreamConstraints(audio: true.toJS))
        .toDart;
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
    return 'ok';
  } catch (e) {
    final text = e.toString();
    if (text.contains('NotFound') || text.contains('NotReadable')) return 'absent';
    if (text.contains('NotAllowed') || text.contains('Permission') || text.contains('Security')) return 'refuse';
    return 'indisponible';
  }
}
