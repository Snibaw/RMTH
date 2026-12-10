import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;

import '../../core/router/navigation.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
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
      title: 'Un nouveau volume',
      message: 'Donne un nom à ta famille. Tu pourras ensuite y inviter tes proches.',
      fields: const [BookField(label: 'Nom de la famille', hint: 'Les Dupont')],
      confirmLabel: 'Créer',
    );
    if (values == null) return;
    await runBookAction(() => ref.read(bookActionsProvider).createFamily(values.first),
        successFallback: 'Famille créée.');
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
            const SectionLabel('Familles', color: BookColors.rose),
            const SizedBox(height: 6),
            Text('Ta bibliothèque', style: BookText.display(size: 33)),
            const SizedBox(height: 6),
            Text('Chaque famille est un volume, écrit à plusieurs mains.', style: BookText.caption(size: 15)),
            if (ref.watch(isDemoProvider)) ...[
              const OrnamentDivider(padding: EdgeInsets.only(top: 22, bottom: 22)),
              const IllustratedEmpty(
                icon: Icons.lock_outline_rounded,
                text: 'En mode démo, ton livre reste privé : pas de famille ni d\'échange avec les autres. '
                    'Crée ton compte pour garder ton livre, puis créer ta famille ou te faire inviter.',
              ),
              const SizedBox(height: 14),
              Center(
                child: FilledButton.icon(
                  onPressed: () => context.push(Routes.createAccount),
                  icon: const Icon(Icons.verified_user_outlined),
                  label: const Text('Créer mon compte'),
                ),
              ),
            ] else ...[
            // L'étagère d'abord, le reste en dessous.
            const OrnamentDivider(label: 'Sur l\'étagère', padding: EdgeInsets.only(top: 22, bottom: 22)),
            if (library.families.isEmpty)
              const IllustratedEmpty(
                icon: Icons.local_fire_department_outlined,
                text: 'Ton étagère est vide, il n\'y a qu\'une bougie. Crée le premier volume de ta famille, '
                    'ou demande à un proche de t\'inviter.',
              ),
            _Bookshelf(library: library, store: store, fresh: fresh, onCreate: _createFamily),
            if (invitations.isNotEmpty) ...[
              const OrnamentDivider(label: 'Courrier', padding: EdgeInsets.only(top: 26, bottom: 16)),
              for (final invitation in invitations) _Envelope(key: ValueKey(invitation.id), invitation: invitation),
            ],
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (library.families.isNotEmpty)
                  FilledButton.icon(
                    onPressed: () => askFamilyQuestion(context, ref, library),
                    icon: const Icon(Icons.forum_outlined, size: 19),
                    label: const Text('Poser une question à la famille'),
                  ),
                FilledButton.tonal(
                  onPressed: () => context.push(Routes.familyActivity),
                  child: Text(_newCount(ref) == 0 ? 'Quoi de neuf ?' : 'Quoi de neuf ? (${_newCount(ref)})'),
                ),
                // On n'entre dans une famille que sur invitation : on montre sa carte à un membre.
                OutlinedButton.icon(
                  onPressed: () => context.push(Routes.readerCard),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 19),
                  label: const Text('Ma carte, pour être invité'),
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
