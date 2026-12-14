import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_web/web_only.dart' as gsi;

import '../services/google_nonce.dart';
import '../../core/i18n/i18n.dart';

/// Bouton officiel de Google (le navigateur n'a pas de fenêtre de connexion comme Android).
/// Une fois la personne connectée, [onToken] reçoit le jeton d'identité à passer à Supabase.
class GoogleWebButton extends StatefulWidget {
  const GoogleWebButton({super.key, required this.clientId, required this.onToken, required this.onError});

  final String clientId;
  final void Function(String idToken) onToken;
  final void Function(Object error) onError;

  @override
  State<GoogleWebButton> createState() => _GoogleWebButtonState();
}

class _GoogleWebButtonState extends State<GoogleWebButton> {
  static Future<void>? _init;
  late final Future<void> _ready = _init ??= GoogleSignIn.instance.initialize(clientId: widget.clientId, nonce: GoogleNonce.hashed);
  StreamSubscription<GoogleSignInAuthenticationEvent>? _events;

  @override
  void initState() {
    super.initState();
    _ready.then((_) {
      if (!mounted) return;
      _events = GoogleSignIn.instance.authenticationEvents.listen(
        (event) {
          if (event is! GoogleSignInAuthenticationEventSignIn) return;
          final token = event.user.authentication.idToken;
          if (token == null) {
            widget.onError(StateError(tr('Google n\'a pas renvoyé d\'identité.')));
          } else {
            widget.onToken(token);
          }
        },
        onError: widget.onError,
      );
    }, onError: (Object e) => widget.onError(e));
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Le bouton officiel de Google vit dans une fenêtre HTML posée au-dessus de la page : seul, il
    // arrive en retard, change de taille en se chargeant et glisse quand la page défile.
    // On dessine donc notre propre bouton, aux couleurs du livre, et le bouton de Google, transparent,
    // est posé exactement dessus pour recevoir le clic.
    final looks = IgnorePointer(
      child: FilledButton.icon(
        onPressed: () {},
        style: FilledButton.styleFrom(minimumSize: const Size(_width, _height), maximumSize: const Size(_width, _height)),
        icon: const Icon(Icons.login_rounded),
        label: Text(tr('Continuer avec Google')),
      ),
    );
    return SizedBox(
      width: _width,
      height: _height,
      child: FutureBuilder<void>(
        future: _ready,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(tr('La connexion Google est indisponible pour le moment.'), textAlign: TextAlign.center));
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              looks,
              if (snapshot.connectionState == ConnectionState.done)
                Opacity(
                  opacity: 0.01,
                  child: Center(
                    child: gsi.renderButton(
                      configuration: gsi.GSIButtonConfiguration(
                        type: gsi.GSIButtonType.standard,
                        theme: gsi.GSIButtonTheme.filledBlue,
                        size: gsi.GSIButtonSize.large,
                        text: gsi.GSIButtonText.continueWith,
                        shape: gsi.GSIButtonShape.pill,
                        locale: 'fr',
                        minimumWidth: _width,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  static const double _width = 280;
  static const double _height = 44;
}
