import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/book_theme.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';

/// Contenu du QR code d'une carte de lecteur. Le scanner accepte aussi un numéro seul.
String readerQrData(int id) => 'rmth:lecteur:$id';

int? parseReaderQr(String? raw) {
  if (raw == null) return null;
  final match = RegExp(r'(\d+)\s*$').firstMatch(raw.trim());
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// La carte de lecteur : le numéro qui permet de retrouver son livre et d'être invité.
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
          text: 'Mon numéro de lecteur dans « Raconte-moi ton histoire » : ${me.id}. '
              'Invite-moi dans ta famille avec ce numéro !',
          files: bytes == null ? null : [XFile.fromData(bytes, mimeType: 'image/png', name: 'carte-lecteur-${me.id}.png')],
        ),
      );
    } catch (_) {
      showBookToast('Le partage n\'a pas pu s\'ouvrir.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(Person me) async {
    setState(() => _busy = true);
    try {
      final bytes = await _capture();
      if (bytes == null) throw StateError('capture');
      if (!await Gal.hasPermission()) await Gal.requestPermission();
      await Gal.putImageBytes(bytes, name: 'carte-lecteur-${me.id}');
      showBookToast('Carte enregistrée dans tes photos.');
    } catch (_) {
      showBookToast('La carte n\'a pas pu être enregistrée.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).valueOrNull;
    return Scaffold(
      body: BookPage(
        backLabel: 'Ma carte de lecteur',
        children: [
          if (me == null)
            const EmptyNote('On cherche ta carte…')
          else ...[
            Center(child: RepaintBoundary(key: _cardKey, child: ReaderCard(person: me))),
            const SizedBox(height: 22),
            Text(
              'Garde cette carte précieusement : avec ce numéro, tu retrouves ton livre sur un nouveau téléphone '
              '(Réglages › Retrouver mon livre). Tes proches peuvent aussi scanner le QR code pour t\'inviter.',
              textAlign: TextAlign.center,
              style: BookText.caption(size: 15),
            ),
            const SizedBox(height: 22),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : () => _share(me),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: const Text('Partager'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _save(me),
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Enregistrer une copie'),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: '${me.id}'));
                    showBookToast('Numéro de lecteur copié.');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Copier le numéro'),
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
            Text('CARTE DE LECTEUR', style: BookText.label(size: 12, color: BookColors.terracotta).copyWith(letterSpacing: 4)),
            const SizedBox(height: 4),
            Text('Raconte-moi ton histoire', style: BookText.caption(size: 14)),
            const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 10, horizontal: 40)),
            QrImageView(
              data: readerQrData(person.id),
              size: width * 0.5,
              backgroundColor: Colors.transparent,
              eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: BookColors.leatherDark),
              dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: BookColors.ink),
            ),
            const SizedBox(height: 10),
            Text('n° ${person.id}', style: BookText.number(size: 44, color: BookColors.leather)),
            const SizedBox(height: 6),
            Text(person.displayName, textAlign: TextAlign.center, style: BookText.hand(size: 28, color: BookColors.ink)),
          ],
        ),
      ),
    );
  }
}
