import '../i18n/i18n.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Android : le widget Turnstile est chargé dans une petite page web, comme s'il venait de
/// [baseUrl] (l'hôte déclaré chez Cloudflare), et renvoie son jeton par un canal JavaScript.
class TurnstileBox extends StatefulWidget {
  const TurnstileBox({
    super.key,
    required this.siteKey,
    required this.baseUrl,
    required this.onToken,
    required this.onError,
  });

  final String siteKey;
  final String baseUrl;
  final void Function(String token) onToken;
  final void Function(String error) onError;

  @override
  State<TurnstileBox> createState() => _TurnstileBoxState();
}

class _TurnstileBoxState extends State<TurnstileBox> {
  late final WebViewController _controller = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setBackgroundColor(Colors.transparent)
    ..addJavaScriptChannel('TurnstileBridge', onMessageReceived: (message) {
      final text = message.message;
      if (text.startsWith('ok:')) {
        widget.onToken(text.substring(3));
      } else {
        widget.onError(text);
      }
    })
    ..loadHtmlString(_html(widget.siteKey), baseUrl: widget.baseUrl);

  static String _html(String siteKey) => '''<!doctype html>
<html><head><meta name="viewport" content="width=device-width, initial-scale=1">
<script src="https://challenges.cloudflare.com/turnstile/v0/api.js?onload=go&render=explicit" async defer></script>
</head><body style="margin:0;background:transparent;display:flex;justify-content:center">
<div id="w"></div>
<script>
function go() {
  turnstile.render('#w', {
    sitekey: ${_jsString(siteKey)},
    language: '${I18n.code}',
    theme: 'light',
    callback: function (t) { TurnstileBridge.postMessage('ok:' + t); },
    'error-callback': function (e) { TurnstileBridge.postMessage('err:' + e); }
  });
}
</script></body></html>''';

  static String _jsString(String s) => "'${s.replaceAll(RegExp(r"[^A-Za-z0-9_\-]"), '')}'";

  @override
  Widget build(BuildContext context) => SizedBox(width: 300, height: 70, child: WebViewWidget(controller: _controller));
}
