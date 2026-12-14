import '../i18n/i18n.dart';
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

/// Site web : le widget Turnstile est dessiné directement dans la page.
class TurnstileBox extends StatefulWidget {
  const TurnstileBox({
    super.key,
    required this.siteKey,
    required this.baseUrl,
    required this.onToken,
    required this.onError,
  });

  final String siteKey;

  /// Inutile sur le site (la page est déjà sur l'hôte déclaré) ; gardé pour Android.
  final String baseUrl;
  final void Function(String token) onToken;
  final void Function(String error) onError;

  @override
  State<TurnstileBox> createState() => _TurnstileBoxState();
}

Future<void>? _script;

Future<void> _loadScript() => _script ??= () {
      final done = Completer<void>();
      final script = web.HTMLScriptElement()
        ..src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit'
        ..async = true;
      script.onload = ((web.Event _) => done.complete()).toJS;
      script.onerror = ((web.Event _) {
        _script = null;
        if (!done.isCompleted) done.completeError(StateError('Turnstile indisponible'));
      }).toJS;
      web.document.head!.append(script);
      return done.future;
    }();

int _next = 0;

class _TurnstileBoxState extends State<TurnstileBox> {
  late final String _viewType = 'rmth-turnstile-${_next++}';
  final web.HTMLDivElement _div = web.HTMLDivElement();

  @override
  void initState() {
    super.initState();
    _div.style
      ..width = '100%'
      ..height = '100%'
      ..display = 'flex'
      ..justifyContent = 'center';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) => _div);
    _render();
  }

  Future<void> _render() async {
    try {
      await _loadScript();
      // Le bloc doit être posé dans la page avant que Turnstile ne s'y dessine.
      for (var i = 0; i < 50 && !_div.isConnected; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      if (!mounted) return;
      final options = JSObject()
        ..['sitekey'] = widget.siteKey.toJS
        ..['language'] = I18n.code.toJS
        ..['theme'] = 'light'.toJS
        ..['callback'] = ((JSString token) => widget.onToken(token.toDart)).toJS
        ..['error-callback'] = ((JSAny? code) => widget.onError('$code')).toJS;
      (globalContext['turnstile'] as JSObject).callMethod('render'.toJS, _div, options);
    } catch (e) {
      widget.onError('$e');
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(width: 300, height: 70, child: HtmlElementView(viewType: _viewType));
}
