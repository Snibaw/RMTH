import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Fait télécharger [bytes] par le navigateur, sous le nom [name].
void downloadBytes(Uint8List bytes, {required String name, required String mimeType}) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body?.append(link);
  link.click();
  link.remove();
  web.URL.revokeObjectURL(url);
}

/// Ouvre [url] dans un nouvel onglet du navigateur.
void openInNewTab(String url) {
  web.window.open(url, '_blank', 'noopener');
}

/// Recharge le site sur [path] (après une déconnexion : tout repart de zéro).
void reloadAt(String path) {
  web.window.location.assign(path);
}
