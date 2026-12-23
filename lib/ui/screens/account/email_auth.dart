import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/book_theme.dart';
import '../../../state/providers.dart';
import '../../widgets/book_dialogs.dart';
import '../../widgets/captcha.dart';
import '../../../core/i18n/i18n.dart';

/// À quoi sert le formulaire e-mail.
enum EmailAuthPurpose {
  /// Écran de bienvenue : se connecter ou créer son compte.
  welcome,

  /// Mode démo → compte e-mail (le livre démo est gardé).
  upgradeDemo,
}

enum _Step { form, signupCode, forgotEmail, resetCode, upgradeCode }

/// Connexion par e-mail + mot de passe, confirmée par un code à 6 chiffres reçu par mail
/// (aucun lien à ouvrir : marche pareil sur Android et sur le site).
class EmailAuthPanel extends ConsumerStatefulWidget {
  const EmailAuthPanel({super.key, required this.purpose, required this.onDone});

  final EmailAuthPurpose purpose;

  /// Appelé une fois le compte ouvert (ou le livre démo rattaché à l'adresse).
  final Future<void> Function() onDone;

  @override
  ConsumerState<EmailAuthPanel> createState() => _EmailAuthPanelState();
}

class _EmailAuthPanelState extends ConsumerState<EmailAuthPanel> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _password2 = TextEditingController();
  final _code = TextEditingController();
  late bool _creating = widget.purpose == EmailAuthPurpose.upgradeDemo;
  _Step _step = _Step.form;
  bool _busy = false;
  bool _hidden = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _password2.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _upgrade => widget.purpose == EmailAuthPurpose.upgradeDemo;

  Future<String?> _captcha() async {
    final config = await ref.read(configProvider.future);
    if (!mounted) return null;
    final token = await askCaptcha(context, config.turnstileSiteKey);
    if (token == null) throw const ApiException.cancelled();
    return token.isEmpty ? null : token;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await action();
    } on ApiException catch (e) {
      if (!e.isCancelled) showBookToast(e.userMessage, error: true);
    } catch (e) {
      showBookToast(describeError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _checkFields({bool password = true}) {
    final email = _email.text.trim();
    if (!email.contains('@') || !email.contains('.')) return tr('Saisis ton adresse e-mail.');
    if (!password) return null;
    if (_password.text.length < 8) return tr('Le mot de passe doit faire au moins 8 caractères.');
    if (_creating && _password.text != _password2.text) return tr('Les deux mots de passe ne sont pas pareils.');
    return null;
  }

  Future<void> _submitForm() async {
    final problem = _checkFields();
    if (problem != null) return showBookToast(problem, error: true);
    final api = ref.read(apiProvider);
    await _run(() async {
      if (_upgrade) {
        await api.upgradeDemoWithEmail(_email.text);
        _code.clear();
        setState(() => _step = _Step.upgradeCode);
      } else if (_creating) {
        final isNew = await api.signUpWithEmail(_email.text, _password.text, captcha: await _captcha());
        if (!isNew) {
          showBookToast(tr('Cette adresse a déjà un livre : connecte-toi avec elle.'), error: true);
          setState(() => _creating = false);
          return;
        }
        _code.clear();
        setState(() => _step = _Step.signupCode);
      } else {
        await api.signInWithEmail(_email.text, _password.text, captcha: await _captcha());
        await widget.onDone();
      }
    });
  }

  Future<void> _submitCode() async {
    final code = _code.text.trim();
    if (code.length < 6) return showBookToast(tr('Saisis les 6 chiffres reçus par e-mail.'), error: true);
    final api = ref.read(apiProvider);
    await _run(() async {
      switch (_step) {
        case _Step.signupCode:
          await api.confirmSignup(_email.text, code, _password.text);
        case _Step.upgradeCode:
          await api.confirmDemoEmail(_email.text, code, _password.text);
        case _Step.resetCode:
          if (_password.text.length < 8) throw ApiException.rejected(userMessage: tr('Le mot de passe doit faire au moins 8 caractères.'));
          await api.resetPassword(_email.text, code, _password.text);
        default:
          return;
      }
      await widget.onDone();
    });
  }

  Future<void> _resend() async {
    final api = ref.read(apiProvider);
    await _run(() async {
      switch (_step) {
        case _Step.signupCode:
          await api.resendSignupCode(_email.text, captcha: await _captcha());
        case _Step.upgradeCode:
          await api.upgradeDemoWithEmail(_email.text);
        case _Step.resetCode:
          await api.sendPasswordCode(_email.text, captcha: await _captcha());
        default:
          return;
      }
      showBookToast(tr('Un nouveau code est parti.'));
    });
  }

  Future<void> _sendResetCode() async {
    final problem = _checkFields(password: false);
    if (problem != null) return showBookToast(problem, error: true);
    await _run(() async {
      await ref.read(apiProvider).sendPasswordCode(_email.text, captcha: await _captcha());
      _code.clear();
      _password.clear();
      setState(() => _step = _Step.resetCode);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: switch (_step) {
          _Step.form => _form(),
          _Step.forgotEmail => _forgot(),
          _ => _codeStep(),
        },
      ),
    );
  }

  Widget _emailField({bool enabled = true}) => TextField(
        controller: _email,
        enabled: enabled,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        autocorrect: false,
        decoration: InputDecoration(labelText: tr('Adresse e-mail')),
      );

  Widget _passwordField(TextEditingController controller, String label, {VoidCallback? onSubmit}) => TextField(
        controller: controller,
        obscureText: _hidden,
        autocorrect: false,
        enableSuggestions: false,
        autofillHints: [_creating ? AutofillHints.newPassword : AutofillHints.password],
        onSubmitted: onSubmit == null ? null : (_) => onSubmit(),
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: IconButton(
            tooltip: _hidden ? tr('Afficher') : tr('Masquer'),
            icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            onPressed: () => setState(() => _hidden = !_hidden),
          ),
        ),
      );

  Widget _mainButton(String label, VoidCallback onPressed) => Center(
        child: _busy
            ? const SizedBox(height: 44, child: Center(child: CircularProgressIndicator()))
            : FilledButton(onPressed: onPressed, child: Text(label)),
      );

  List<Widget> _form() {
    return [
      if (!_upgrade)
        Center(
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(tr('Me connecter'))),
              ButtonSegment(value: true, label: Text(tr('Créer mon compte'))),
            ],
            selected: {_creating},
            onSelectionChanged: (s) => setState(() => _creating = s.first),
          ),
        ),
      const SizedBox(height: 8),
      AutofillGroup(
        child: Column(
          children: [
            _emailField(),
            const SizedBox(height: 6),
            _passwordField(_password, _creating ? tr('Choisis un mot de passe (8 caractères ou plus)') : tr('Mot de passe'),
                onSubmit: _creating ? null : _submitForm),
            if (_creating) ...[
              const SizedBox(height: 6),
              _passwordField(_password2, tr('Le même mot de passe, encore'), onSubmit: _submitForm),
            ],
          ],
        ),
      ),
      const SizedBox(height: 14),
      _mainButton(
        _upgrade ? tr('Recevoir mon code') : (_creating ? tr('Créer mon compte') : tr('Ouvrir mon livre')),
        _submitForm,
      ),
      if (_creating)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            tr('Un code à 6 chiffres va arriver par e-mail pour confirmer ton adresse.'),
            textAlign: TextAlign.center,
            style: BookText.caption(size: 13.5),
          ),
        ),
      if (!_creating && !_upgrade)
        Center(
          child: TextButton(
            onPressed: _busy ? null : () => setState(() => _step = _Step.forgotEmail),
            child: Text(tr('Mot de passe oublié ?')),
          ),
        ),
    ];
  }

  List<Widget> _forgot() {
    return [
      Text(
        tr('Saisis ton adresse : un code va arriver par e-mail pour choisir un nouveau mot de passe.'),
        textAlign: TextAlign.center,
        style: BookText.body(size: 15),
      ),
      const SizedBox(height: 8),
      _emailField(),
      const SizedBox(height: 14),
      _mainButton(tr('Recevoir mon code'), _sendResetCode),
      Center(
        child: TextButton(
          onPressed: _busy ? null : () => setState(() => _step = _Step.form),
          child: Text(tr('Retour')),
        ),
      ),
    ];
  }

  List<Widget> _codeStep() {
    final reset = _step == _Step.resetCode;
    return [
      Text(
        tr('Un code à 6 chiffres vient de partir à {0}.\nRegarde aussi dans les indésirables.', [_email.text.trim()]),
        textAlign: TextAlign.center,
        style: BookText.body(size: 15),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _code,
        keyboardType: TextInputType.number,
        maxLength: 6,
        textAlign: TextAlign.center,
        autofillHints: const [AutofillHints.oneTimeCode],
        style: BookText.number(size: 30, color: BookColors.ink),
        decoration: InputDecoration(labelText: tr('Code reçu'), counterText: ''),
        onSubmitted: reset ? null : (_) => _submitCode(),
      ),
      if (reset) ...[
        const SizedBox(height: 6),
        _passwordField(_password, tr('Nouveau mot de passe (8 caractères ou plus)'), onSubmit: _submitCode),
      ],
      const SizedBox(height: 14),
      _mainButton(reset ? tr('Changer mon mot de passe') : tr('Valider'), _submitCode),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton(onPressed: _busy ? null : _resend, child: Text(tr('Renvoyer le code'))),
          TextButton(
            onPressed: _busy ? null : () => setState(() => _step = _Step.form),
            child: Text(tr('Changer d\'adresse')),
          ),
        ],
      ),
    ];
  }
}
