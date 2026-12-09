import 'package:flutter/widgets.dart';

/// Hors navigateur, l'app utilise la fenêtre Google d'Android (voir account.dart).
class GoogleWebButton extends StatelessWidget {
  const GoogleWebButton({super.key, required this.clientId, required this.onToken, required this.onError});

  final String clientId;
  final void Function(String idToken) onToken;
  final void Function(Object error) onError;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
