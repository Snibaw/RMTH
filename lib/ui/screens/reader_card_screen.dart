import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/book_theme.dart';
import '../../core/web/download.dart';
import '../../data/models/models.dart';
import '../../data/rmth_api.dart' show RmthApi;
import '../../state/providers.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';
import '../../core/i18n/i18n.dart';

/// Contenu du QR code d'une carte de lecteur : un lien que l'appareil photo sait ouvrir
/// (l'app si elle est installée, sinon le site). Le scanner accepte aussi un code seul
/// et les anciennes cartes « rmth:lecteur:CODE ».
String readerQrData(String readerCode) => '${RmthApi.siteUrl}/lecteur/$readerCode';

/// Code lecteur lu dans un QR code (6 caractères, lettres et chiffres).
String? parseReaderQr(String? raw) {
  if (raw == null) return null;
  final match = RegExp(r'([A-Za-z0-9]{6})\s*$').firstMatch(raw.trim());
  return match?.group(1)!.toUpperCase();
}

/// La carte de lecteur : le code qui permet d'être invité dans une famille.
class ReaderCardScreen extends ConsumerStatefulWidget {
  const ReaderCardScreen({super.key});

  @override
  ConsumerState<ReaderCardScreen> createState() => _ReaderCardScreenState();
}

class _ReaderCardScreenState extends ConsumerState<ReaderCardScreen> {
  final _cardKey = GlobalKey();
  bool _busy = false;

  Future<Uint8List?> _capture() async {
    final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  Future<void> _share(Person me) async {
    setState(() => _busy = true);
    try {
      final bytes = await _capture();
      await SharePlus.instance.share(
        ShareParams(
          text: tr('Mon code lecteur dans « Raconte Moi Ton Histoire » : {0}. Invite-moi dans ta famille avec ce code, ou par ce lien : {1}', [me.readerCode, readerQrData(me.readerCode)]),
          files: bytes == null ? null : [XFile.fromData(bytes, mimeType: 'image/png', name: 'carte-lecteur-${me.readerCode}.png')],
        ),
      );
    } catch (_) {
      showBookToast(tr('Le partage n\'a pas pu s\'ouvrir.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(Person me) async {
    setState(() => _busy = true);
    try {
      final bytes = await _capture();
      if (bytes == null) throw StateError('capture');
      if (kIsWeb) {
        downloadBytes(bytes, name: 'carte-lecteur-${me.readerCode}.png', mimeType: 'image/png');
        return;
      }
      if (!await Gal.hasPermission()) await Gal.requestPermission();
      await Gal.putImageBytes(bytes, name: 'carte-lecteur-${me.id}');
      showBookToast(tr('Carte enregistrée dans tes photos.'));
    } catch (_) {
      showBookToast(tr('La carte n\'a pas pu être enregistrée.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).valueOrNull;
    return Scaffold(
      body: BookPage(
        backLabel: tr('Ma carte de lecteur'),
        children: [
          if (me == null)
            EmptyNote(tr('On cherche ta carte…'))
          else ...[
            Center(child: RepaintBoundary(key: _cardKey, child: ReaderCard(person: me))),
            const SizedBox(height: 22),
            Text(
              tr('Donne ce code à tes proches, ou fais-leur scanner le QR code (avec l\'appareil photo de leur téléphone ou depuis l\'app) : ils pourront t\'inviter dans leur famille.'),
              textAlign: TextAlign.center,
              style: BookText.caption(size: 15),
            ),
            const SizedBox(height: 22),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                // Site web : le partage du navigateur n'existe pas partout, on télécharge la carte.
                if (!kIsWeb)
                FilledButton.icon(
                  onPressed: _busy ? null : () => _share(me),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: Text(tr('Partager')),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _save(me),
                  icon: const Icon(Icons.download_rounded),
                  label: Text(kIsWeb ? tr('Télécharger la carte') : tr('Enregistrer une copie')),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: me.readerCode));
                    showBookToast(tr('Code lecteur copié.'));
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(tr('Copier le code')),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class ReaderCard extends StatelessWidget {
  const ReaderCard({super.key, required this.person, this.width = 320});

  final Person person;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BookColors.goldLight, width: 1.2),
        boxShadow: [BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.14), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: BookColors.terracotta.withValues(alpha: 0.5), width: 1),
        ),
        child: Column(
          children: [
            Text(tr('CARTE DE LECTEUR'), style: BookText.label(size: 12, color: BookColors.terracotta).copyWith(letterSpacing: 4)),
            const SizedBox(height: 4),
            Text(tr('Raconte Moi Ton Histoire'), style: BookText.caption(size: 14)),
            const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 10, horizontal: 40)),
            QrImageView(
              data: readerQrData(person.readerCode),
              size: width * 0.5,
              backgroundColor: Colors.transparent,
              eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: BookColors.leatherDark),
              dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: BookColors.ink),
            ),
            const SizedBox(height: 10),
            Text(person.readerCode, style: BookText.number(size: 44, color: BookColors.leather)),
            const SizedBox(height: 6),
            Text(person.displayName, textAlign: TextAlign.center, style: BookText.hand(size: 28, color: BookColors.ink)),
          ],
        ),
      ),
    );
  }
}
