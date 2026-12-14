import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../core/theme/book_theme.dart';
import '../../state/providers.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';
import '../../core/i18n/i18n.dart';

/// Ouvert par le QR code d'une carte de lecteur (https://rmth.pages.dev/lecteur/CODE),
/// scanné avec l'appareil photo : on choisit la famille où inviter ce lecteur.
class InviteReaderScreen extends ConsumerStatefulWidget {
  const InviteReaderScreen({super.key, required this.code});

  final String code;

  @override
  ConsumerState<InviteReaderScreen> createState() => _InviteReaderScreenState();
}

class _InviteReaderScreenState extends ConsumerState<InviteReaderScreen> {
  bool _busy = false;
  final _invited = <int>{};

  Future<void> _invite(int familyId) async {
    setState(() => _busy = true);
    final ok = await runBookAction(
      () => ref.read(bookActionsProvider).inviteToFamily(familyId, widget.code),
      successFallback: tr('Invitation envoyée.'),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _invited.add(familyId);
    });
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.families);
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.code.toUpperCase();
    final me = ref.watch(sessionProvider).valueOrNull;
    final families = ref.watch(familiesProvider);
    return Scaffold(
      body: BookPage(
        backLabel: tr('Inviter un lecteur'),
        children: [
          Text(tr('Carte de lecteur'), textAlign: TextAlign.center, style: BookText.caption(size: 15)),
          const SizedBox(height: 4),
          Text(code, textAlign: TextAlign.center, style: BookText.number(size: 44, color: BookColors.leather)),
          const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 14, horizontal: 60)),
          if (me != null && me.readerCode.toUpperCase() == code)
            EmptyNote(tr('C\'est ta propre carte ! Fais-la scanner par un proche pour qu\'il t\'invite dans sa famille.'))
          else
            families.when(
              loading: () => const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
              error: (e, s) => EmptyNote(tr('Tes familles n\'ont pas pu être chargées. Réessaie dans un instant.')),
              data: (list) => list.isEmpty
                  ? Column(
                      children: [
                        EmptyNote(tr('Tu n\'as pas encore de famille. Crée-la, puis invite ce lecteur.')),
                        FilledButton(onPressed: () => context.go(Routes.families), child: Text(tr('Mes familles'))),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(tr('Dans quelle famille l\'inviter ?'), textAlign: TextAlign.center, style: BookText.heading(size: 21)),
                        const SizedBox(height: 12),
                        for (final f in list)
                          Card(
                            color: BookColors.paperLight,
                            child: ListTile(
                              leading: const Icon(Icons.family_restroom_rounded, color: BookColors.leather),
                              title: Text(f.name, style: BookText.body()),
                              subtitle: Text((f.members.length > 1 ? tr('{0} lecteurs', [f.members.length]) : tr('1 lecteur')), style: BookText.caption(size: 13)),
                              trailing: _invited.contains(f.id)
                                  ? const Icon(Icons.check_circle_rounded, color: BookColors.sage)
                                  : FilledButton(
                                      onPressed: _busy ? null : () => _invite(f.id),
                                      child: Text(tr('Inviter')),
                                    ),
                            ),
                          ),
                        const SizedBox(height: 16),
                        Center(child: TextButton(onPressed: _close, child: Text(_invited.isEmpty ? tr('Annuler') : tr('Terminé')))),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}
