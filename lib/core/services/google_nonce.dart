import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Nonce de la connexion Google : Google reçoit son empreinte (SHA-256) et la glisse dans le jeton
/// d'identité ; Supabase reçoit la valeur d'origine et vérifie qu'elle correspond. Un jeton Google
/// intercepté ne peut donc pas être rejoué ailleurs sans cette valeur, qui ne quitte jamais l'app.
/// Tiré au hasard une fois par lancement de l'app (GoogleSignIn ne s'initialise qu'une fois).
class GoogleNonce {
  GoogleNonce._();

  static final String raw = () {
    final random = Random.secure();
    return base64UrlEncode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
  }();

  static final String hashed = sha256.convert(utf8.encode(raw)).toString();
}
