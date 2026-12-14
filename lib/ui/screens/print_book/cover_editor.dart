import 'package:flutter/material.dart';

import '../../../core/theme/book_theme.dart';
import '../../../data/models/book_layout.dart';
import '../../widgets/media.dart' show StoredImage;
import '../../../core/i18n/i18n.dart';

/// Réglages de la couverture, ouverts en touchant la couverture : modèle, couleur de la toile,
/// titre, sous-titre, prénoms, photo. Chaque changement se voit aussitôt sur la page.
Future<void> showCoverEditor(
  BuildContext context, {
  required BookLayout layout,
  required BookContent content,
  required VoidCallback onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: BookColors.paperLight,
    showDragHandle: true,
    builder: (context) => _CoverEditor(layout: layout, content: content, onChanged: onChanged),
  );
}

class _CoverEditor extends StatefulWidget {
  const _CoverEditor({required this.layout, required this.content, required this.onChanged});

  final BookLayout layout;
  final BookContent content;
  final VoidCallback onChanged;

  @override
  State<_CoverEditor> createState() => _CoverEditorState();
}

class _CoverEditorState extends State<_CoverEditor> {
  late final _title = TextEditingController(text: widget.content.titleOf(widget.layout));
  late final _subtitle = TextEditingController(text: widget.layout.subtitle);
  late final _names = TextEditingController(text: widget.content.namesOf(widget.layout));

  BookLayout get _l => widget.layout;

  void _set(void Function() edit) {
    setState(edit);
    widget.onChanged();
  }

  @override
  void dispose() {
    _title.dispose();
    _subtitle.dispose();
    _names.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.content.allPhotos;
    final needsPhoto = _l.coverModel == CoverModel.framed || _l.coverModel == CoverModel.full;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr('La couverture'), style: BookText.heading(size: 20)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in CoverModel.values)
                    ChoiceChip(
                      label: Text(m.label),
                      selected: _l.coverModel == m,
                      selectedColor: BookColors.goldLight,
                      onSelected: (_) => _set(() => _l.coverModel = m),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(tr('Couleur de la toile'), style: BookText.caption()),
              const SizedBox(height: 6),
              Wrap(
                spacing: 10,
                children: [
                  for (var i = 0; i < BookSpec.coverColors.length; i++)
                    Semantics(
                      button: true,
                      selected: _l.coverColor == i,
                      label: BookSpec.coverColorNames[i],
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => _set(() => _l.coverColor = i),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: BookSpec.coverColors[i],
                            border: Border.all(
                              color: _l.coverColor == i ? BookColors.terracotta : BookColors.paperEdge,
                              width: _l.coverColor == i ? 3 : 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _title,
                decoration: InputDecoration(labelText: tr('Titre')),
                onChanged: (v) => _set(() => _l.title = v),
              ),
              TextField(
                controller: _subtitle,
                decoration: InputDecoration(labelText: tr('Sous-titre (facultatif)'), hintText: tr('Souvenirs racontés de 1948 à aujourd\'hui')),
                onChanged: (v) => _set(() => _l.subtitle = v),
              ),
              TextField(
                controller: _names,
                decoration: InputDecoration(labelText: tr('Prénoms (sous l\'arbre et sur la page de titre)')),
                onChanged: (v) => _set(() => _l.names = v),
              ),
              if (needsPhoto) ...[
                const SizedBox(height: 14),
                Text(photos.isEmpty ? tr('Aucune photo dans le livre pour l\'instant.') : tr('Photo de couverture'), style: BookText.caption()),
                const SizedBox(height: 6),
                if (photos.isNotEmpty)
                  SizedBox(
                    height: 84,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: photos.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, i) {
                        final p = photos[i];
                        final on = _l.coverPhoto == p.path;
                        return Semantics(
                          button: true,
                          selected: on,
                          label: tr('Photo {0}', [i + 1]),
                          child: GestureDetector(
                            onTap: () => _set(() => _l.coverPhoto = p.path),
                            child: Container(
                              width: 100,
                              decoration: BoxDecoration(
                                border: Border.all(color: on ? BookColors.terracotta : Colors.transparent, width: 3),
                              ),
                              child: StoredImage(path: p.path),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
