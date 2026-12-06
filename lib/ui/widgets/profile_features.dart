import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import 'book_dialogs.dart';
import 'family_features.dart';
import 'media.dart';
import 'memory_card.dart';
import 'ornaments.dart';

/// Couverture du livre (C8) : une photo et un titre, choisis par l'auteur.
class BookCover extends ConsumerWidget {
  const BookCover({super.key, required this.person, required this.editable});

  final Person person;
  final bool editable;

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: BookColors.paperLight,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir une photo de couverture'),
              onTap: () => Navigator.pop(context, 'photo'),
            ),
            ListTile(
              leading: const Icon(Icons.title_rounded),
              title: const Text('Titre du livre'),
              onTap: () => Navigator.pop(context, 'title'),
            ),
            if (person.coverPath != null)
              ListTile(
                leading: const Icon(Icons.hide_image_outlined),
                title: const Text('Retirer la photo'),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    final forUser = person.isManaged ? person.id : null;
    switch (choice) {
      case 'photo':
        final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1400, imageQuality: 80);
        if (file == null) return;
        final bytes = await file.readAsBytes();
        await runBookAction(() async {
          final path = await ref.read(apiProvider).uploadFile(bytes, extension: 'jpg', contentType: 'image/jpeg', owner: forUser);
          await ref.read(bookActionsProvider).updateProfile({'cover_path': path}, forUser: forUser);
          return 'Nouvelle couverture !';
        });
      case 'title':
        final values = await showBookTextInput(
          context,
          title: 'Titre du livre',
          fields: [BookField(label: 'Titre', initialValue: person.coverTitle, hint: 'Une vie au bord de la Loire', optional: true)],
          confirmLabel: 'Enregistrer',
        );
        if (values == null) return;
        await runBookAction(() async {
          await ref.read(bookActionsProvider).updateProfile({'cover_title': values.first.trim()}, forUser: forUser);
          return 'Titre enregistré.';
        });
      case 'remove':
        await runBookAction(() async {
          await ref.read(bookActionsProvider).updateProfile({'cover_path': null}, forUser: forUser);
          return 'Photo retirée.';
        });
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (person.coverPath == null && person.coverTitle.isEmpty) {
      if (!editable) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.center,
        child: TextButton.icon(
          onPressed: () => _edit(context, ref),
          icon: const Icon(Icons.auto_awesome_outlined, size: 18),
          label: const Text('Habiller la couverture de mon livre'),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: GestureDetector(
        onTap: editable ? () => _edit(context, ref) : null,
        child: AspectRatio(
          aspectRatio: 3 / 2,
          child: Container(
            decoration: BoxDecoration(
              color: BookColors.leather,
              borderRadius: BorderRadius.circular(4),
              boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 8, offset: Offset(2, 4))],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (person.coverPath != null) StoredImage(path: person.coverPath!),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black.withValues(alpha: 0.55)],
                    ),
                  ),
                ),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 14,
                  child: Text(
                    person.coverTitle.isEmpty ? 'Le livre de ${person.displayName}' : person.coverTitle,
                    style: BookText.display(size: 24, color: Colors.white),
                  ),
                ),
                if (editable)
                  const Positioned(top: 8, right: 8, child: Icon(Icons.edit_outlined, color: Colors.white70, size: 20)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Boutons sous le profil d'un proche : lui poser une question, notre lien de parenté.
class ProfileActions extends ConsumerWidget {
  const ProfileActions({super.key, required this.person, required this.library});

  final Person person;
  final Library library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final relation = ref.watch(socialProvider).valueOrNull?.relationOf(library.me.id, person.id);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          FilledButton.icon(
            onPressed: () => askQuestionTo(context, ref, person, self: false),
            icon: const Icon(Icons.forum_outlined, size: 19),
            label: const Text('Lui poser une question'),
          ),
          if (person.isManaged)
            OutlinedButton.icon(
              onPressed: () => context.push('/livre-de/${person.id}'),
              icon: const Icon(Icons.history_edu_rounded, size: 19),
              label: const Text('Écrire dans son livre'),
            ),
          if (!person.isManaged)
            OutlinedButton.icon(
              onPressed: () => editRelation(context, ref, person, relation),
              icon: const Icon(Icons.family_restroom_rounded, size: 19),
              label: Text(relation ?? 'Notre lien'),
            ),
        ],
      ),
    );
  }
}

/// Sections ajoutées au profil : questions en attente, ce qu'on raconte sur moi, frise et lieux.
class ProfileExtras extends ConsumerWidget {
  const ProfileExtras({super.key, required this.person, required this.library, required this.isMe});

  final Person person;
  final Library library;
  final bool isMe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mentions = library.pagesMentioning(person.id);
    final timeline = library.timelineOf(person.id);
    final places = library.placesOf(person.id);
    final asked = isMe ? library.questionsAskedBy(person.id).where((q) => q.targetId != person.id).toList() : const <Question>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isMe) ...[
          const SizedBox(height: 14),
          Center(
            child: TextButton.icon(
              onPressed: () => askQuestionTo(context, ref, person, self: true),
              icon: const Icon(Icons.add_comment_outlined, size: 19),
              label: const Text('Me poser ma propre question'),
            ),
          ),
        ],
        if (asked.isNotEmpty) ...[
          const OrnamentDivider(label: 'Mes questions aux proches', padding: EdgeInsets.only(top: 24, bottom: 10)),
          for (final q in asked)
            _Line(
              icon: library.answersFor(q.id).any((a) => a.userId == q.targetId) ? Icons.mark_chat_read_outlined : Icons.schedule_rounded,
              text: '${library.person(q.targetId!).displayName} : « ${q.fullTitle} »',
              trailing: library.answersFor(q.id).any((a) => a.userId == q.targetId) ? 'Lire' : 'En attente',
              onTap: () => context.openQuestion(q.id),
            ),
        ],
        if (mentions.isNotEmpty) ...[
          OrnamentDivider(
            label: isMe ? 'Ce qu\'on raconte sur moi' : 'Ce qu\'on raconte sur ${person.firstname.isEmpty ? person.displayName : person.firstname}',
            padding: const EdgeInsets.only(top: 26, bottom: 14),
          ),
          for (final a in mentions.take(5)) MemoryCard(answer: a, library: library),
        ],
        if (timeline.isNotEmpty) ...[
          OrnamentDivider(label: isMe ? 'Ma vie en dates' : 'Sa vie en dates', padding: const EdgeInsets.only(top: 26, bottom: 12)),
          for (final a in timeline)
            _Line(
              icon: Icons.circle,
              iconSize: 10,
              lead: '${a.memoryYear}',
              text: library.question(a.questionId)?.shortTitle ?? '',
              trailing: a.memoryPlace,
              onTap: () => context.openQuestion(a.questionId),
            ),
        ],
        if (places.isNotEmpty) ...[
          OrnamentDivider(label: isMe ? 'Mes lieux' : 'Ses lieux', padding: const EdgeInsets.only(top: 26, bottom: 12)),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in places.entries)
                ActionChip(
                  avatar: const Icon(Icons.place_outlined, size: 16, color: BookColors.leather),
                  label: Text('${entry.key} (${entry.value.length})'),
                  backgroundColor: BookColors.paperLight,
                  side: const BorderSide(color: BookColors.line),
                  onPressed: () => entry.value.length == 1
                      ? context.openQuestion(entry.value.single.questionId)
                      : showModalBottomSheet<void>(
                          context: context,
                          backgroundColor: BookColors.paperLight,
                          builder: (sheet) => SafeArea(
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                for (final a in entry.value)
                                  ListTile(
                                    title: Text(library.question(a.questionId)?.fullTitle ?? ''),
                                    onTap: () {
                                      Navigator.pop(sheet);
                                      context.openQuestion(a.questionId);
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, this.lead, this.trailing, this.onTap, this.iconSize = 18});

  final IconData icon;
  final double iconSize;
  final String? lead;
  final String text;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: iconSize, color: BookColors.gold),
            const SizedBox(width: 10),
            if (lead != null) SizedBox(width: 50, child: Text(lead!, style: BookText.number(size: 17, color: BookColors.leather))),
            Expanded(child: Text(text, style: BookText.body(size: 15))),
            if (trailing != null && trailing!.isNotEmpty) Text(trailing!, style: BookText.caption(size: 13)),
          ],
        ),
      ),
    );
  }
}
