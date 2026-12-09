import 'dart:typed_data';

/// Hors navigateur : rien à faire (le téléphone enregistre dans ses photos).
void downloadBytes(Uint8List bytes, {required String name, required String mimeType}) {}

/// Hors navigateur : rien à faire.
void openInNewTab(String url) {}

/// Hors navigateur : rien à faire.
void reloadAt(String path) {}
