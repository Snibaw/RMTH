import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/api_exception.dart';
import '../../core/services/book_feedback.dart';
import '../../core/router/keys.dart';
import '../../core/theme/book_theme.dart';
import 'ornaments.dart';

/// Petit mot glissé en bas de l'écran (messages du serveur, confirmations).
void showBookToast(String? message, {bool error = false}) {
  if (message == null || message.trim().isEmpty) return;
  final messenger = scaffoldMessengerKey.currentState;
  if (messenger == null) return;
  if (error) BookFeedback.light();
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        margin: const EdgeInsets.fromLTRB(40, 0, 40, 18),
        content: Row(
          children: [
            Icon(
              error ? Icons.error_outline_rounded : Icons.edit_note_rounded,
              color: error ? BookColors.seal : BookColors.sage,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(message, style: BookText.body(size: 15))),
          ],
        ),
      ),
    );
}

/// Exécute une action serveur et affiche son résultat. Renvoie `true` si elle a réussi.
/// Les erreurs réseau sont gérées par la popup hors ligne globale.
Future<bool> runBookAction(Future<String?> Function() action, {String? successFallback}) async {
  try {
    final message = await action();
    showBookToast(message ?? successFallback);
    return true;
  } on ApiException catch (e) {
    if (!e.isNetwork && !e.isCancelled) showBookToast(e.userMessage, error: true);
    return false;
  } catch (e) {
    showBookToast(describeError(e), error: true);
    return false;
  }
}

class _BookDialog extends StatelessWidget {
  const _BookDialog({required this.title, required this.actions, this.message, this.content, this.icon});

  final String title;
  final String? message;
  final Widget? content;
  final IconData? icon;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    // Une fiche cartonnée posée légèrement de travers, avec sa ligne rouge en tête.
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      // Grand écran : la fiche garde sa taille au lieu de traverser l'écran.
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 520),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Transform.rotate(
        angle: BookMotion.full ? -0.012 : 0,
        child: Container(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFCF4),
          borderRadius: BorderRadius.circular(4),
          border: Border(top: BorderSide(color: BookColors.seal.withValues(alpha: 0.55), width: 3)),
          boxShadow: [BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(2, 8))],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (icon != null) ...[
                Center(child: WaxSeal(size: 46, child: Icon(icon, color: BookColors.paperLight, size: 22))),
                const SizedBox(height: 14),
              ],
              Text(title, textAlign: TextAlign.center, style: BookText.heading(size: 24)),
              const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 12, horizontal: 30)),
              if (message != null)
                Text(message!, textAlign: TextAlign.center, style: BookText.body(size: 16, color: BookColors.inkSoft)),
              if (content != null) content!,
              const SizedBox(height: 18),
              Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 4, children: actions),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

Future<bool> showBookConfirm(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'Confirmer',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => _BookDialog(
      title: title,
      message: message,
      icon: destructive ? Icons.priority_high_rounded : null,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: BookColors.seal) : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

class BookField {
  const BookField({
    required this.label,
    this.initialValue = '',
    this.hint,
    this.numeric = false,
    this.optional = false,
    this.multiline = false,
  });

  /// Grand champ sur plusieurs lignes (Entrée passe à la ligne).
  final bool multiline;

  final String label;
  final bool optional;
  final String initialValue;
  final String? hint;
  final bool numeric;
}

Future<List<String>?> showBookTextInput(
  BuildContext context, {
  required String title,
  required List<BookField> fields,
  String? message,
  String confirmLabel = 'Valider',
}) {
  return showDialog<List<String>>(
    context: context,
    builder: (context) => _TextInputDialog(title: title, fields: fields, message: message, confirmLabel: confirmLabel),
  );
}

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({required this.title, required this.fields, required this.confirmLabel, this.message});

  final String title;
  final List<BookField> fields;
  final String? message;
  final String confirmLabel;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _controllers = [for (final f in widget.fields) TextEditingController(text: f.initialValue)];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.pop(context, [for (final c in _controllers) c.text.trim()]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _BookDialog(
      title: widget.title,
      message: widget.message,
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widget.fields.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextFormField(
                  controller: _controllers[i],
                  autofocus: i == 0,
                  style: BookText.body(size: 17),
                  keyboardType: widget.fields[i].numeric
                      ? TextInputType.number
                      : (widget.fields[i].multiline ? TextInputType.multiline : TextInputType.text),
                  minLines: widget.fields[i].multiline ? 6 : 1,
                  maxLines: widget.fields[i].multiline ? 12 : 1,
                  inputFormatters: widget.fields[i].numeric ? [FilteringTextInputFormatter.digitsOnly] : null,
                  textCapitalization: widget.fields[i].numeric ? TextCapitalization.none : TextCapitalization.sentences,
                  textInputAction: widget.fields[i].multiline
                      ? TextInputAction.newline
                      : (i == widget.fields.length - 1 ? TextInputAction.done : TextInputAction.next),
                  onFieldSubmitted: i == widget.fields.length - 1 && !widget.fields[i].multiline ? (_) => _submit() : null,
                  decoration: InputDecoration(
                    labelText: widget.fields[i].label,
                    hintText: widget.fields[i].hint,
                    alignLabelWithHint: widget.fields[i].multiline,
                  ),
                  validator: (value) => (!widget.fields[i].optional && (value == null || value.trim().isEmpty))
                      ? 'Ce champ est vide'
                      : null,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}

/// Popup affichée quand l'API est injoignable. Renvoie `true` si l'utilisateur veut réessayer.
Future<bool> showOfflineDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _BookDialog(
      icon: Icons.unsubscribe_outlined,
      title: 'Le facteur n\'est pas passé',
      message: 'Impossible de joindre la bibliothèque familiale. Vérifie ta connexion internet, puis réessaie : '
          'tes pages déjà chargées restent lisibles.',
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Fermer')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Réessayer')),
      ],
    ),
  );
  return result ?? false;
}
