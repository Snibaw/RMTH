import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;

import '../../core/router/navigation.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/shelf_rows.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../widgets/book_dialogs.dart';
import 'package:go_router/go_router.dart';

import '../widgets/book_page.dart';
import '../widgets/family_features.dart';
import '../widgets/memory_card.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';
import '../../core/router/routes.dart';
import '../../core/i18n/i18n.dart';

part 'families_screen/envelope.dart';
part 'families_screen/bookshelf.dart';

/// Couleurs proposées pour le dos d'un volume (gardées sur le téléphone).
const spineChoices = [
  Color(0xFF6E2F2A),
  Color(0xFF2F4A3E),
  Color(0xFF2E3F5C),
  Color(0xFF5A3D5C),
  Color(0xFF7A5230),
  Color(0xFF3F3A33),
  Color(0xFF8C4A5B),
  Color(0xFF3D6470),
];

Color spineColorOf(Family family, LocalStore store) {
  final custom = store.spineColor(family.id);
  return custom == null ? BookColors.spine(family.id) : Color(custom);
}

/// Change à chaque ouverture de l'onglet Familles : les lettres qui attendent tremblent un peu.
final familiesTabOpened = ValueNotifier<int>(0);

class FamiliesScreen extends ConsumerStatefulWidget {
  const FamiliesScreen({super.key});

  @override
  ConsumerState<FamiliesScreen> createState() => _FamiliesScreenState();
}

class _FamiliesScreenState extends ConsumerState<FamiliesScreen> {
  /// Volumes déjà vus : un livre qui n'y est pas encore « tombe » à sa place sur l'étagère.
  Set<int>? _known;

  Future<void> _createFamily() async {
    final values = await showBookTextInput(
      context,
      title: tr('Un nouveau volume'),
      message: tr('Donne un nom à ta famille. Tu pourras ensuite y inviter tes proches.'),
      fields: [BookField(label: tr('Nom de la famille'), hint: tr('Les Dupont'))],
      confirmLabel: tr('Créer'),
    );
    if (values == null) return;
    await runBookAction(() => ref.read(bookActionsProvider).createFamily(values.first),
        successFallback: tr('Famille créée.'));
  }

  /// Évènements depuis la dernière visite (hors pages, déjà signalées par le ruban « nouveau »).
  int _newCount(WidgetRef ref) {
    final since = ref.read(localStoreProvider).previousVisit;
    final events = ref.watch(activityProvider).valueOrNull ?? const <ActivityEvent>[];
    return events.where((e) => e.kind != 'page' && (since == null || (e.createdAt?.isAfter(since) ?? false))).length;
  }

  @override
  Widget build(BuildContext context) {
    final invitations = ref.watch(invitationsProvider).valueOrNull ?? const <Invitation>[];
    final store = ref.watch(localStoreProvider);

    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      builder: (library) {
        final known = _known;
        final fresh = known == null ? <int>{} : library.families.map((f) => f.id).toSet().difference(known);
        _known = library.families.map((f) => f.id).toSet();

        return BookPage(
          onRefresh: () => refreshBook(ref),
          children: [
            SectionLabel(tr('Familles'), color: BookColors.rose),
            const SizedBox(height: 6),
            Text(tr('Ta bibliothèque'), style: BookText.display(size: 33)),
            const SizedBox(height: 6),
            Text(tr('Chaque famille est un volume, écrit à plusieurs mains.'), style: BookText.caption(size: 15)),
            if (ref.watch(isDemoProvider)) ...[
              const OrnamentDivider(padding: EdgeInsets.only(top: 22, bottom: 22)),
              IllustratedEmpty(
                icon: Icons.lock_outline_rounded,
                text: tr('En mode démo, ton livre reste privé : pas de famille ni d\'échange avec les autres. Crée ton compte pour garder ton livre, puis créer ta famille ou te faire inviter.'),
              ),
              const SizedBox(height: 14),
              Center(
                child: FilledButton.icon(
                  onPressed: () => context.push(Routes.createAccount),
                  icon: const Icon(Icons.verified_user_outlined),
                  label: Text(tr('Créer mon compte')),
                ),
              ),
            ] else ...[
            // Une invitation qui attend passe avant tout le reste, pour qu'on ne la rate pas.
            if (invitations.isNotEmpty) ...[
              OrnamentDivider(label: tr('Courrier'), padding: EdgeInsets.only(top: 22, bottom: 16)),
              for (final invitation in invitations) _Envelope(key: ValueKey(invitation.id), invitation: invitation),
            ],
            OrnamentDivider(label: tr('Sur l\'étagère'), padding: EdgeInsets.only(top: 22, bottom: 22)),
            if (library.families.isEmpty)
              IllustratedEmpty(
                icon: Icons.local_fire_department_outlined,
                text: tr('Ton étagère est vide, il n\'y a qu\'une bougie. Crée le premier volume de ta famille, ou demande à un proche de t\'inviter.'),
              ),
            _Bookshelf(library: library, store: store, fresh: fresh, onCreate: _createFamily),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (library.families.isNotEmpty)
                  FilledButton.icon(
                    onPressed: () => askFamilyQuestion(context, ref, library),
                    icon: const Icon(Icons.forum_outlined, size: 19),
                    label: Text(tr('Poser une question à la famille')),
                  ),
                FilledButton.tonal(
                  onPressed: () => context.push(Routes.familyActivity),
                  child: Text(_newCount(ref) == 0 ? tr('Quoi de neuf ?') : tr('Quoi de neuf ? ({0})', [_newCount(ref)])),
                ),
                // On n'entre dans une famille que sur invitation : on montre sa carte à un membre.
                OutlinedButton.icon(
                  onPressed: () => context.push(Routes.readerCard),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 19),
                  label: Text(tr('Ma carte, pour être invité')),
                ),
              ],
            ),
            BirthdaysCard(library: library),
            const SizedBox(height: 8),
            _ReaderNumberNote(me: library.me),
            ],
          ],
        );
      },
    );
  }
}
