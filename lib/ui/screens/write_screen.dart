import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../state/providers.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/paper.dart';

/// Écriture d'une page, en plein écran sur papier réglé.
class WriteScreen extends ConsumerStatefulWidget {
  const WriteScreen({super.key, required this.questionId});

  final int questionId;

  @override
  ConsumerState<WriteScreen> createState() => _WriteScreenState();
}

class _WriteScreenState extends ConsumerState<WriteScreen> {
  static const _fontSize = 18.0;
  static const _lineFactor = 1.7;

  final _controller = TextEditingController();
  String _initialText = '';
  bool _initialized = false;
  bool _dirty = false;
  bool _saving = false;
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final dirty = _controller.text.trim() != _initialText.trim();
      if (dirty != _dirty) setState(() => _dirty = dirty);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _initFrom(Library library) {
    if (_initialized) return;
    _initialized = true;
    _initialText = library.myAnswerFor(widget.questionId)?.text ?? '';
    _controller.text = _initialText;
  }

  void _leave() {
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }

  Future<void> _close() async {
    if (!_dirty) {
      _leave();
      return;
    }
    final discard = await showBookConfirm(
      context,
      title: 'Abandonner ce brouillon ?',
      message: 'Ce que tu viens d\'écrire ne sera pas enregistré.',
      confirmLabel: 'Abandonner',
      destructive: true,
    );
    if (discard && mounted) _leave();
  }

  Future<void> _save(Library library) async {
    final text = _controller.text.trim();
    final existing = library.myAnswerFor(widget.questionId);
    final actions = ref.read(bookActionsProvider);

    if (text == _initialText.trim()) {
      _leave();
      return;
    }

    final Future<String?> Function() action;
    final String fallback;
    if (text.isEmpty) {
      if (existing == null) {
        _leave();
        return;
      }
      final confirmed = await showBookConfirm(
        context,
        title: 'Effacer cette page ?',
        message: 'La page est vide : ton souvenir précédent sera supprimé.',
        confirmLabel: 'Effacer',
        destructive: true,
      );
      if (!confirmed) return;
      action = () => actions.deleteAnswer(existing.id);
      fallback = 'Page effacée.';
    } else {
      action = () => actions.saveAnswer(widget.questionId, text);
      fallback = 'Ta page a été ajoutée au livre.';
    }

    setState(() => _saving = true);
    final success = await runBookAction(action, successFallback: fallback);
    if (!mounted) return;
    setState(() => _saving = false);
    if (success) _leave();
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider).valueOrNull;
    if (library == null) {
      return const Scaffold(body: PaperBackground(child: Center(child: CircularProgressIndicator())));
    }
    _initFrom(library);

    final question = library.question(widget.questionId);
    if (question == null) {
      return const Scaffold(body: BookPage(backLabel: 'Retour', children: [EmptyNote('Cette page est introuvable.')]));
    }
    final chapter = library.chapterNumber(question.categoryId);
    final color = library.categoryOf(question)?.color ?? BookColors.chapter(chapter - 1);

    return PopScope(
      canPop: _allowPop || (!_dirty && !_saving),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _close();
      },
      child: Scaffold(
        backgroundColor: BookColors.paper,
        body: PaperBackground(
          child: SafeArea(
            child: Column(
              children: [
                _TopBar(
                  label: 'CHAPITRE ${toRoman(chapter)}  ·  PAGE ${library.pageNumber(question.id)}',
                  color: color,
                  saving: _saving,
                  onClose: _saving ? null : _close,
                  onSave: _saving ? null : () => _save(library),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 20, 60),
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(question.fullTitle, style: BookText.display(size: 28)),
                        const SizedBox(height: 8),
                        Text(
                          '${library.me.displayName}, le ${formatFrenchDate(DateTime.now())}',
                          style: BookText.caption(size: 14),
                        ),
                        const SizedBox(height: 22),
                        _RuledEditor(
                          controller: _controller,
                          color: color,
                          fontSize: _fontSize,
                          lineFactor: _lineFactor,
                          enabled: !_saving,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.label,
    required this.color,
    required this.saving,
    required this.onClose,
    required this.onSave,
  });

  final String label;
  final Color color;
  final bool saving;
  final VoidCallback? onClose;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Fermer',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, color: BookColors.inkSoft),
          ),
          Expanded(
            child: Text(label, textAlign: TextAlign.center, style: BookText.label(size: 11, color: color)),
          ),
          FilledButton(
            onPressed: onSave,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
            child: saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: BookColors.paperLight),
                  )
                : const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }
}

class _RuledEditor extends StatelessWidget {
  const _RuledEditor({
    required this.controller,
    required this.color,
    required this.fontSize,
    required this.lineFactor,
    required this.enabled,
  });

  final TextEditingController controller;
  final Color color;
  final double fontSize;
  final double lineFactor;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final lineHeight = MediaQuery.textScalerOf(context).scale(fontSize) * lineFactor;
    const topPadding = 2.0;
    return CustomPaint(
      painter: RuledLinesPainter(lineHeight: lineHeight, topOffset: topPadding, marginColor: color),
      child: TextField(
        controller: controller,
        enabled: enabled,
        autofocus: controller.text.isEmpty,
        maxLines: null,
        minLines: 14,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        style: BookText.prose(size: fontSize).copyWith(height: lineFactor),
        strutStyle: StrutStyle(fontSize: fontSize, height: lineFactor, forceStrutHeight: true),
        decoration: InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          contentPadding: const EdgeInsets.only(left: 18, top: topPadding),
          hintText: 'Raconte ce souvenir comme tu le raconterais à voix haute…',
          hintMaxLines: 3,
          hintStyle: BookText.prose(size: fontSize, color: BookColors.inkFaint).copyWith(height: lineFactor),
        ),
      ),
    );
  }
}
