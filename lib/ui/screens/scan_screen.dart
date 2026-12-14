import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import 'reader_card_screen.dart';
import '../../core/i18n/i18n.dart';

/// Scanne la carte de lecteur d'un proche et renvoie son code lecteur.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _done = false;

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final code in capture.barcodes) {
      final id = parseReaderQr(code.rawValue);
      if (id != null) {
        _done = true;
        BookFeedback.thump();
        context.pop(id);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(30),
                child: Text(
                  tr('L\'appareil photo n\'est pas disponible. Tu peux saisir le code à la main.'),
                  textAlign: TextAlign.center,
                  style: BookText.body(size: 17, color: Colors.white),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(color: BookColors.paperLight, width: 3),
                borderRadius: BorderRadius.circular(22),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Align(
                alignment: Alignment.topLeft,
                child: IconButton(
                  tooltip: tr('Fermer'),
                  onPressed: () => context.pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            ),
          ),
          // La consigne en bas, sous le cadre, pour ne pas cacher ce qu'on vise.
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                margin: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(22)),
                child: Text(
                  tr('Vise le QR code de sa carte de lecteur'),
                  textAlign: TextAlign.center,
                  style: BookText.body(size: 16, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
