import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../state/providers.dart';
import '../widgets/book_page.dart';
import '../widgets/memory_card.dart';
import '../widgets/ornaments.dart';

class ArchivesScreen extends ConsumerStatefulWidget {
  const ArchivesScreen({super.key});

  @override
  ConsumerState<ArchivesScreen> createState() => _ArchivesScreenState();
}

class _ArchivesScreenState extends ConsumerState<ArchivesScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      builder: (library) {
        final results = library.search(_query, limit: 40);
        final searching = _query.trim().isNotEmpty;

        return BookPage(
          onRefresh: () => refreshBook(ref),
          children: [
            const SectionLabel('Archives', color: BookColors.sage),
            const SizedBox(height: 6),
            Text('L\'index des souvenirs', style: BookText.display(size: 33)),
            const SizedBox(height: 6),
            Text('Retrouve une histoire par un mot, un lieu ou un prénom.', style: BookText.caption(size: 15)),
            const SizedBox(height: 18),
            TextField(
              controller: _controller,
              onChanged: (value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              style: BookText.body(size: 17),
              decoration: InputDecoration(
                hintText: 'Chercher dans le livre…',
                prefixIcon: const Icon(Icons.search_rounded, color: BookColors.inkFaint),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Effacer',
                        icon: const Icon(Icons.close_rounded, color: BookColors.inkFaint),
                        onPressed: () {
                          _controller.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
            OrnamentDivider(
              label: searching ? pluralize(results.length, 'page trouvée', 'pages trouvées') : 'Derniers souvenirs',
              padding: const EdgeInsets.only(top: 26, bottom: 18),
            ),
            if (results.isEmpty)
              EmptyNote(
                searching
                    ? 'Aucune page ne parle de « ${_query.trim()} ».'
                    : 'Aucun souvenir n\'a encore été écrit. La première page t\'attend !',
              ),
            for (final answer in results) MemoryCard(answer: answer, library: library),
          ],
        );
      },
    );
  }
}
