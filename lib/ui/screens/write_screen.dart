import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api/api_exception.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/settings.dart';
import '../widgets/book_rows.dart';
import '../widgets/media.dart';
import '../widgets/page_details.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../widgets/avatars.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';

/// Pistes d'écriture, proposées sous la question.
const _writingPrompts = [
  'Qui était là ?',
  'Quelle odeur, quel bruit te reviennent ?',
  'Qu\'as-tu ressenti à ce moment-là ?',
  'Où étais-tu exactement ? Décris le lieu.',
  'Quel âge avais-tu ?',
  'Qu\'est-ce qu\'on se disait ?',
  'Qu\'en penses-tu aujourd\'hui ?',
  'Un objet qui te rappelle ce moment ?',
  'Qu\'aimerais-tu que tes petits-enfants en retiennent ?',
  'Comment était-on habillé, que mangeait-on ?',
];

/// Écriture d'une page, en plein écran sur papier réglé.
/// Le brouillon est gardé sur le téléphone pendant qu'on écrit : rien ne se perd.
class WriteScreen extends ConsumerStatefulWidget {
  const WriteScreen({super.key, required this.questionId, this.forUserId});

  final int questionId;

  /// Livre d'un proche sans compte, écrit par un membre de sa famille (null : mon livre).
  final String? forUserId;

  @override
  ConsumerState<WriteScreen> createState() => _WriteScreenState();
}

class _WriteScreenState extends ConsumerState<WriteScreen> with TickerProviderStateMixin {
  static const _fontSize = 18.0;
  static const _lineFactor = 1.7;

  final _controller = TextEditingController();
  final _undo = UndoHistoryController();
  final _speech = SpeechToText();
  late final LocalStore _store = ref.read(localStoreProvider);

  String _initialText = '';
  bool _initialized = false;
  bool _dirty = false;
  bool _saving = false;
  bool _allowPop = false;
  bool _showPrompts = false;
  bool _showFamily = false;
  bool _restoredDraft = false;
  bool _listening = false;
  String _dictationBase = '';
  int _lastMilestone = 0;
  Timer? _draftTimer;
  PageDetails _details = const PageDetails();
  bool _showDetails = false;
  final List<PendingMedia> _pendingMedia = [];
  bool _assistantBusy = false;

  bool get _forOther => widget.forUserId != null;

  Library? _library() => _forOther
      ? ref.read(managedLibraryProvider(widget.forUserId!)).valueOrNull
      : ref.read(libraryProvider).valueOrNull;

  /// Cachet de cire qui descend sur la page à l'enregistrement.
  late final AnimationController _seal = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  /// Coup de gomme qui balaie la page quand on efface tout.
  late final AnimationController _eraser = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    if (_dirty && !_allowPop) _store.saveDraft(widget.questionId, _controller.text);
    _speech.stop();
    _controller.dispose();
    _undo.dispose();
    _seal.dispose();
    _eraser.dispose();
    super.dispose();
  }

  void _onChanged() {
    _formatLightly();
    final dirty = _controller.text.trim() != _initialText.trim();
    if (dirty != _dirty) setState(() => _dirty = dirty);
    // Brouillon automatique, quelques secondes après la dernière frappe.
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(seconds: 2), () {
      if (_dirty) {
        _store.saveDraft(widget.questionId, _controller.text);
      } else {
        _store.clearDraft(widget.questionId);
      }
      // Le brouillon part aussi sur le serveur : il suit sur un autre appareil.
      if (!_forOther) ref.read(apiProvider).saveDraft(widget.questionId, _dirty ? _controller.text : '').catchError((_) {});
    });
    _celebrateMilestones();
    setState(() {});
  }

  /// Tirets de dialogue et tirets doubles remplacés par des tirets cadratins.
  void _formatLightly() {
    final value = _controller.value;
    final text = value.text;
    final cursor = value.selection.baseOffset;
    if (cursor < 2 || cursor > text.length) return;
    String? replaced;
    var shift = 0;
    if (text.substring(cursor - 2, cursor) == '--') {
      replaced = '${text.substring(0, cursor - 2)}—${text.substring(cursor)}';
      shift = -1;
    } else if (text.substring(cursor - 2, cursor) == '- ' && (cursor == 2 || text[cursor - 3] == '\n')) {
      replaced = '${text.substring(0, cursor - 2)}— ${text.substring(cursor)}';
    }
    if (replaced == null) return;
    _controller.value = TextEditingValue(
      text: replaced,
      selection: TextSelection.collapsed(offset: cursor + shift),
    );
  }

  void _celebrateMilestones() {
    final words = wordCount(_controller.text);
    for (final milestone in const [300, 100, 50]) {
      if (words >= milestone && _lastMilestone < milestone) {
        _lastMilestone = milestone;
        BookFeedback.light();
        showBookToast(switch (milestone) {
          50 => '50 mots : le souvenir prend forme.',
          100 => '100 mots, quelle belle page !',
          _ => '300 mots : un vrai chapitre de vie.',
        });
        return;
      }
    }
  }

  void _initFrom(Library library) {
    if (_initialized) return;
    _initialized = true;
    final existing = library.myAnswerFor(widget.questionId);
    _initialText = existing?.text ?? '';
    _details = PageDetails.of(existing);
    var draft = _forOther ? null : _store.draft(widget.questionId);
    // Brouillon plus récent écrit sur un autre appareil ?
    final server = _forOther ? null : ref.read(serverDraftsProvider).valueOrNull?[widget.questionId];
    if (server != null && (draft == null || server.updatedAt.isAfter(draft.savedAt))) {
      draft = Draft(server.text, server.updatedAt);
    }
    final text = draft != null && draft.text.trim() != _initialText.trim() ? draft.text : _initialText;
    _restoredDraft = text != _initialText;
    _lastMilestone = [300, 100, 50].firstWhere((m) => wordCount(text) >= m, orElse: () => 0);
    _controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
    _dirty = _restoredDraft;
  }

  void _clearDrafts() {
    _store.clearDraft(widget.questionId);
    if (!_forOther) ref.read(apiProvider).saveDraft(widget.questionId, '').catchError((_) {});
  }

  void _leave() {
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }

  Future<void> _close() async {
    if (!_dirty && _pendingMedia.isEmpty) {
      _clearDrafts();
      _leave();
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Garder ce brouillon ?', style: BookText.heading(size: 22)),
        content: Text(
          'Ton texte n\'est pas encore dans le livre. Tu peux le garder sur le téléphone et le reprendre plus tard.',
          style: BookText.body(size: 15.5, color: BookColors.inkSoft),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'discard'), child: const Text('Jeter')),
          FilledButton(onPressed: () => Navigator.pop(context, 'keep'), child: const Text('Garder le brouillon')),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'keep') {
      _store.saveDraft(widget.questionId, _controller.text);
      if (!_forOther) ref.read(apiProvider).saveDraft(widget.questionId, _controller.text).catchError((_) {});
      showBookToast('Brouillon gardé : tu le retrouveras en revenant sur cette page, même sur un autre appareil.');
    } else {
      _clearDrafts();
    }
    _leave();
  }

  Future<void> _toggleDictation() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    final ready = await _speech.initialize(
      onStatus: (status) {
        if ((status == 'done' || status == 'notListening') && mounted) setState(() => _listening = false);
      },
      onError: (_) {
        if (mounted) setState(() => _listening = false);
      },
    );
    if (!ready) {
      showBookToast('La dictée n\'est pas disponible sur ce téléphone.', error: true);
      return;
    }
    final base = _controller.text;
    _dictationBase = base.isEmpty || base.endsWith(' ') || base.endsWith('\n') ? base : '$base ';
    setState(() => _listening = true);
    BookFeedback.tap();
    await _speech.listen(
      onResult: (result) {
        var words = result.recognizedWords;
        if (words.isEmpty) return;
        if (_dictationBase.trim().isEmpty || RegExp(r'[.!?…]\s*$').hasMatch(_dictationBase)) {
          words = words[0].toUpperCase() + words.substring(1);
        }
        final text = '$_dictationBase$words${result.finalResult ? '. ' : ''}';
        _controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
        if (result.finalResult) _dictationBase = text;
      },
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
        localeId: 'fr_FR',
        pauseFor: const Duration(seconds: 6),
        listenFor: const Duration(minutes: 3),
      ),
    );
  }

  Future<void> _eraseAll() async {
    if (_controller.text.isEmpty) return;
    final ok = await showBookConfirm(
      context,
      title: 'Tout effacer ?',
      message: 'Le texte de cette page sera effacé (tu pourras l\'annuler avec la flèche retour).',
      confirmLabel: 'Effacer',
      destructive: true,
    );
    if (!ok) return;
    if (BookMotion.full) await _eraser.forward(from: 0);
    _controller.clear();
    _eraser.value = 0;
  }

  Future<void> _save(Library library) async {
    if (_listening) await _speech.stop();
    final text = _controller.text.trim();
    final existing = library.myAnswerFor(widget.questionId);
    final actions = ref.read(bookActionsProvider);
    final detailsChanged = existing != null && !_sameDetails(PageDetails.of(existing), _details);

    if (text == _initialText.trim() && !detailsChanged && _pendingMedia.isEmpty) {
      _clearDrafts();
      _leave();
      return;
    }

    final deleting = text.isEmpty;
    if (deleting) {
      if (existing == null) {
        _clearDrafts();
        _leave();
        return;
      }
      if (!mounted) return;
      final confirmed = await showBookConfirm(
        context,
        title: 'Effacer cette page ?',
        message: 'La page est vide : ton souvenir partira à la corbeille (récupérable pendant 30 jours).',
        confirmLabel: 'Effacer',
        destructive: true,
      );
      if (!confirmed) return;
    }

    // Le brouillon reste gardé tant que le serveur n'a pas confirmé.
    _store.saveDraft(widget.questionId, _controller.text);
    setState(() => _saving = true);
    final success = await runBookAction(() async {
      if (deleting) return actions.deleteAnswer(existing!.id);
      final answerId = await actions.saveAnswer(widget.questionId, text, details: _details, forUser: widget.forUserId);
      await _uploadPending(answerId);
      if (_details.isSealedInFuture) return 'Capsule scellée jusqu\'au ${formatFrenchDate(_details.sealedUntil)}.';
      return 'Ta page a été ajoutée au livre.';
    });
    if (!mounted) return;
    if (success) {
      _clearDrafts();
      if (!deleting && !BookMotion.none) {
        BookFeedback.play(BookSound.stamp);
        _seal.forward(from: 0);
        Future.delayed(const Duration(milliseconds: 380), BookFeedback.thump);
        await Future.delayed(_seal.duration! + const Duration(milliseconds: 200));
        if (!mounted) return;
      }
      setState(() => _saving = false);
      _leave();
    } else {
      setState(() => _saving = false);
    }
  }

  static bool _sameDetails(PageDetails a, PageDetails b) =>
      a.visibility == b.visibility &&
      a.familyId == b.familyId &&
      a.sealedUntil == b.sealedUntil &&
      a.recipientId == b.recipientId &&
      a.memoryYear == b.memoryYear &&
      a.memoryPlace.trim() == b.memoryPlace.trim() &&
      a.mentions.length == b.mentions.length &&
      a.mentions.toSet().containsAll(b.mentions);

  /// Envoie les photos et enregistrements ajoutés pendant l'écriture.
  Future<void> _uploadPending(int answerId) async {
    if (_pendingMedia.isEmpty) return;
    final api = ref.read(apiProvider);
    final existing = ref.read(socialProvider).valueOrNull?.mediaOf(answerId).length ?? 0;
    for (var i = 0; i < _pendingMedia.length; i++) {
      final m = _pendingMedia[i];
      final path = await api.uploadFile(m.bytes, extension: m.extension, contentType: m.contentType, owner: widget.forUserId);
      await api.addMedia(answerId, m.kind, path, durationMs: m.durationMs, position: existing + i, owner: widget.forUserId);
    }
    _pendingMedia.clear();
    ref.invalidate(socialProvider);
  }

  Future<void> _addPhoto() async {
    final source = await showBookChoice<ImageSource>(
      context,
      title: 'Ajouter une photo',
      options: const [
        (ImageSource.camera, 'Prendre une photo', 'Une photo d\'époque, un objet, un lieu'),
        (ImageSource.gallery, 'Choisir dans la galerie', null),
      ],
    );
    if (source == null) return;
    try {
      final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 80);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() => _pendingMedia.add(PendingMedia(bytes: bytes, kind: MediaKind.photo, extension: 'jpg', contentType: 'image/jpeg')));
    } catch (e) {
      showBookToast('Impossible d\'ajouter cette photo.', error: true);
    }
  }

  Future<void> _addRecording() async {
    if (_listening) await _speech.stop();
    if (!mounted) return;
    final result = await showDialog<PendingMedia>(context: context, builder: (_) => const VoiceRecorderDialog());
    if (result != null) setState(() => _pendingMedia.add(result));
  }

  Future<bool> _assistantAllowed() async {
    if (ref.read(settingsProvider).aiConsent) return true;
    final ok = await showBookConfirm(
      context,
      title: 'Assistant d\'écriture',
      message: 'Pour t\'aider, le texte de cette page est envoyé à un service d\'intelligence artificielle, '
          'qui ne le garde pas. Tu peux retirer cet accord dans les réglages.',
      confirmLabel: 'D\'accord',
    );
    if (ok) ref.read(settingsProvider.notifier).update((s) => s.copyWith(aiConsent: true));
    return ok;
  }

  /// Questions de suivi proposées par l'assistant ; on peut les ajouter à ses questions sur mesure.
  Future<void> _followUps(Question question) async {
    if (_controller.text.trim().length < 40) {
      showBookToast('Écris d\'abord quelques lignes : l\'assistant s\'en inspire pour te relancer.');
      return;
    }
    if (!await _assistantAllowed() || !mounted) return;
    setState(() => _assistantBusy = true);
    try {
      final data = await ref.read(apiProvider).assistant('relances', question: question.fullTitle, text: _controller.text);
      final ideas = [for (final q in (data['questions'] as List? ?? const [])) q.toString()];
      if (!mounted) return;
      setState(() => _assistantBusy = false);
      if (ideas.isEmpty) {
        showBookToast('L\'assistant n\'a rien trouvé à ajouter.');
        return;
      }
      final picked = await showBookChoice<String>(
        context,
        title: 'Pour aller plus loin',
        options: [for (final i in ideas) (i, i, 'Toucher pour l\'ajouter à tes questions sur mesure')],
      );
      if (picked == null) return;
      final me = _library()?.me;
      if (me == null) return;
      await runBookAction(() async {
        await ref.read(bookActionsProvider).askQuestion(me.id, picked);
        return 'Question ajoutée au chapitre « Questions sur mesure ».';
      });
    } catch (e) {
      if (mounted) setState(() => _assistantBusy = false);
      showBookToast(describeError(e), error: true);
    }
  }

  /// Corrige l'orthographe et la ponctuation sans changer le style (annulable avec la flèche retour).
  Future<void> _tidy(Question question) async {
    if (_controller.text.trim().isEmpty) return;
    if (!await _assistantAllowed() || !mounted) return;
    setState(() => _assistantBusy = true);
    try {
      final data = await ref.read(apiProvider).assistant('propre', question: question.fullTitle, text: _controller.text);
      final text = data['text']?.toString() ?? '';
      if (!mounted) return;
      setState(() => _assistantBusy = false);
      if (text.trim().isEmpty) return;
      _controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
      showBookToast('Texte mis au propre. La flèche retour annule.');
    } catch (e) {
      if (mounted) setState(() => _assistantBusy = false);
      showBookToast(describeError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = _forOther
        ? ref.watch(managedLibraryProvider(widget.forUserId!)).valueOrNull
        : ref.watch(libraryProvider).valueOrNull;
    if (library == null) {
      return const Scaffold(body: PaperBackground(child: Center(child: PseudoTextLoader())));
    }
    _initFrom(library);

    final question = library.question(widget.questionId);
    if (question == null) {
      return const Scaffold(body: BookPage(backLabel: 'Retour', children: [EmptyNote('Cette page est introuvable.')]));
    }
    final chapter = library.chapterNumber(question.categoryId);
    final color = library.categoryOf(question)?.color ?? BookColors.chapter(chapter - 1);
    final words = wordCount(_controller.text);
    final family = library.othersAnswersFor(question.id);
    final prompts = [
      for (var i = 0; i < 3; i++) _writingPrompts[(question.id.abs() * 3 + i * 4) % _writingPrompts.length],
    ];
    final aiEnabled = ref.watch(configProvider).valueOrNull?.feature('ai') ?? false;
    final existing = library.myAnswerFor(question.id);
    final savedMedia = existing == null ? const <MediaItem>[] : ref.watch(socialProvider).valueOrNull?.mediaOf(existing.id) ?? const [];

    return PopScope(
      canPop: _allowPop || (!_dirty && !_saving),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _close();
      },
      child: Scaffold(
        backgroundColor: BookColors.paper,
        body: PaperBackground(
          child: Stack(
            children: [
              SafeArea(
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
                        padding: const EdgeInsets.fromLTRB(24, 8, 20, 30),
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(question.fullTitle, style: BookText.display(size: 28)),
                            ...[
                              const SizedBox(height: 8),
                              Text(
                                _forOther
                                    ? 'Pour ${library.me.displayName}, le ${formatFrenchDate(DateTime.now())}'
                                    : question.isCustom && question.askerId != library.me.id
                                        ? 'Question de ${library.person(question.askerId!).displayName}'
                                        : '${library.me.displayName}, le ${formatFrenchDate(DateTime.now())}',
                                style: BookText.caption(size: 14),
                              ),
                              if (_restoredDraft)
                                Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.history_edu_rounded, size: 18, color: BookColors.sage),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Brouillon retrouvé : tu reprends là où tu t\'étais arrêté.',
                                          style: BookText.caption(size: 14, color: BookColors.deepen(BookColors.sage, 0.3)),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          _controller.text = _initialText;
                                          _store.clearDraft(widget.questionId);
                                          setState(() => _restoredDraft = false);
                                        },
                                        child: const Text('Revenir à ma page'),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 8),
                              _Foldable(
                                open: _showPrompts,
                                onToggle: () => setState(() => _showPrompts = !_showPrompts),
                                icon: Icons.tips_and_updates_outlined,
                                title: 'Pistes pour écrire',
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final p in prompts)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 4),
                                        child: Text('· $p', style: BookText.hand(size: 20, color: BookColors.inkSoft)),
                                      ),
                                    if (aiEnabled)
                                      Wrap(
                                        spacing: 8,
                                        children: [
                                          TextButton.icon(
                                            onPressed: _assistantBusy ? null : () => _followUps(question),
                                            icon: const Icon(Icons.psychology_alt_outlined, size: 18),
                                            label: const Text('Me relancer'),
                                          ),
                                          TextButton.icon(
                                            onPressed: _assistantBusy ? null : () => _tidy(question),
                                            icon: const Icon(Icons.spellcheck_rounded, size: 18),
                                            label: const Text('Mettre au propre'),
                                          ),
                                          if (_assistantBusy)
                                            const Padding(
                                              padding: EdgeInsets.all(10),
                                              child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                                            ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                              if (family.isNotEmpty)
                                _Foldable(
                                  open: _showFamily,
                                  onToggle: () => setState(() => _showFamily = !_showFamily),
                                  icon: Icons.people_outline_rounded,
                                  title: 'Ce que la famille a écrit (${family.length})',
                                  child: Column(
                                    children: [
                                      for (final a in family)
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 10),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              PersonAvatar(person: library.person(a.userId), size: 24),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(a.text, style: BookText.prose(size: 14.5, color: BookColors.inkSoft)),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                            const SizedBox(height: 18),
                            AnimatedBuilder(
                              animation: _eraser,
                              builder: (context, child) => CustomPaint(
                                foregroundPainter: _EraserPainter(_eraser.value),
                                child: Opacity(opacity: 1 - _eraser.value * 0.9, child: child),
                              ),
                              child: _RuledEditor(
                                controller: _controller,
                                undoController: _undo,
                                color: color,
                                fill: (words / 250).clamp(0.0, 1.0),
                                fontSize: _fontSize,
                                lineFactor: _lineFactor,
                                enabled: !_saving,
                              ),
                            ),
                            MediaStrip(
                              saved: savedMedia,
                              pending: _pendingMedia,
                              onRemovePending: (m) => setState(() => _pendingMedia.remove(m)),
                              onRemoveSaved: (m) => runBookAction(() async {
                                await ref.read(bookActionsProvider).deleteMedia(m);
                                return m.kind == MediaKind.photo ? 'Photo retirée.' : 'Enregistrement retiré.';
                              }),
                            ),
                            const SizedBox(height: 12),
                            _Foldable(
                              open: _showDetails,
                              onToggle: () => setState(() => _showDetails = !_showDetails),
                              icon: Icons.tune_rounded,
                              title: 'Détails de la page${_details.summary.isEmpty ? '' : ' · ${_details.summary}'}',
                              child: PageDetailsEditor(
                                details: _details,
                                library: library,
                                onChanged: (d) => setState(() => _details = d),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    _BottomBar(
                      words: words,
                      listening: _listening,
                      undo: _undo,
                      onDictate: _saving ? null : _toggleDictation,
                      onErase: _saving ? null : _eraseAll,
                      onPhoto: _saving ? null : _addPhoto,
                      onRecord: _saving ? null : _addRecording,
                    ),
                  ],
                ),
              ),
              Positioned.fill(child: IgnorePointer(child: _SealStamp(animation: _seal, color: color))),
            ],
          ),
        ),
      ),
    );
  }
}

class _Foldable extends StatelessWidget {
  const _Foldable({required this.open, required this.onToggle, required this.icon, required this.title, required this.child});

  final bool open;
  final VoidCallback onToggle;
  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: BookColors.gold),
                const SizedBox(width: 8),
                Text(title, style: BookText.body(size: 15, color: BookColors.inkSoft)),
                Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: BookColors.inkFaint),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: BookMotion.scaled(const Duration(milliseconds: 220)),
          alignment: Alignment.topLeft,
          child: open ? Padding(padding: const EdgeInsets.only(left: 26, top: 2, bottom: 6), child: child) : const SizedBox(width: double.infinity),
        ),
      ],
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
          const SizedBox(width: 48),
          Expanded(
            child: Text(label, textAlign: TextAlign.center, style: BookText.label(size: 11, color: BookColors.deepen(color, 0.3))),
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

/// Barre du bas : compteur de mots, annuler / rétablir, gomme et micro de dictée.
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.words,
    required this.listening,
    required this.undo,
    required this.onDictate,
    required this.onErase,
    required this.onPhoto,
    required this.onRecord,
  });

  final int words;
  final bool listening;
  final UndoHistoryController undo;
  final VoidCallback? onDictate;
  final VoidCallback? onErase;
  final VoidCallback? onPhoto;
  final VoidCallback? onRecord;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 6),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: BookColors.line.withValues(alpha: 0.8))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              words == 0 ? 'Page blanche' : pluralize(words, 'mot'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BookText.caption(size: 13.5),
            ),
          ),
          ValueListenableBuilder<UndoHistoryValue>(
            valueListenable: undo,
            builder: (context, value, _) => Row(
              children: [
                IconButton(
                  tooltip: 'Annuler',
                  onPressed: value.canUndo ? undo.undo : null,
                  icon: const Icon(Icons.undo_rounded),
                  color: BookColors.inkSoft,
                ),
                IconButton(
                  tooltip: 'Rétablir',
                  onPressed: value.canRedo ? undo.redo : null,
                  icon: const Icon(Icons.redo_rounded),
                  color: BookColors.inkSoft,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Ajouter une photo',
            onPressed: onPhoto,
            icon: const Icon(Icons.add_a_photo_outlined),
            color: BookColors.inkSoft,
          ),
          IconButton(
            tooltip: 'Enregistrer ma voix',
            onPressed: onRecord,
            icon: const Icon(Icons.graphic_eq_rounded),
            color: BookColors.inkSoft,
          ),
          IconButton(
            tooltip: 'Tout effacer',
            onPressed: onErase,
            icon: const Icon(Icons.auto_fix_normal_outlined),
            color: BookColors.inkSoft,
          ),
          const SizedBox(width: 4),
          Material(
            color: listening ? BookColors.seal : BookColors.leather,
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: listening ? 'Arrêter la dictée' : 'Dicter',
              onPressed: onDictate,
              icon: Icon(listening ? Icons.stop_rounded : Icons.mic_rounded, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _RuledEditor extends StatelessWidget {
  const _RuledEditor({
    required this.controller,
    required this.undoController,
    required this.color,
    required this.fill,
    required this.fontSize,
    required this.lineFactor,
    required this.enabled,
  });

  final TextEditingController controller;
  final UndoHistoryController undoController;
  final Color color;

  /// La marge se colore à mesure que la page se remplit (0 à 1).
  final double fill;
  final double fontSize;
  final double lineFactor;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final lineHeight = MediaQuery.textScalerOf(context).scale(fontSize) * lineFactor;
    const topPadding = 2.0;
    return CustomPaint(
      painter: _FillingMarginPainter(lineHeight: lineHeight, topOffset: topPadding, color: color, fill: fill),
      child: TextField(
        controller: controller,
        undoController: undoController,
        enabled: enabled,
        autofocus: controller.text.isEmpty,
        maxLines: null,
        minLines: 14,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        cursorColor: BookColors.leatherDark,
        cursorWidth: 2.4,
        cursorRadius: const Radius.circular(2),
        cursorHeight: fontSize * 1.25,
        style: BookText.prose(size: fontSize).copyWith(height: lineFactor),
        strutStyle: StrutStyle(fontSize: fontSize, height: lineFactor, forceStrutHeight: true),
        decoration: InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          contentPadding: const EdgeInsets.only(left: 18, top: topPadding),
          hintText: 'Raconte ce souvenir comme tu le raconterais à voix haute… ou touche le micro pour le dicter.',
          hintMaxLines: 3,
          hintStyle: BookText.prose(size: fontSize, color: BookColors.inkFaint).copyWith(height: lineFactor),
        ),
      ),
    );
  }
}

class _FillingMarginPainter extends CustomPainter {
  _FillingMarginPainter({required this.lineHeight, required this.topOffset, required this.color, required this.fill});

  final double lineHeight;
  final double topOffset;
  final Color color;
  final double fill;

  @override
  void paint(Canvas canvas, Size size) {
    RuledLinesPainter(lineHeight: lineHeight, topOffset: topOffset, marginColor: color).paint(canvas, size);
    if (fill <= 0) return;
    canvas.drawLine(
      const Offset(6, 0),
      Offset(6, size.height * fill),
      Paint()
        ..color = color
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_FillingMarginPainter oldDelegate) =>
      oldDelegate.fill != fill || oldDelegate.lineHeight != lineHeight || oldDelegate.color != color;
}

/// Gomme qui traverse la page de gauche à droite.
class _EraserPainter extends CustomPainter {
  _EraserPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final x = size.width * t;
    final y = size.height * 0.15 + math.sin(t * math.pi * 6) * 30;
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(-0.4);
    final rect = RRect.fromRectAndRadius(const Rect.fromLTWH(-30, -14, 60, 28), const Radius.circular(5));
    canvas.drawShadow(Path()..addRRect(rect), Colors.black, 3, false);
    canvas.drawRRect(rect, Paint()..color = const Color(0xFFF0A3A8));
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(6, -14, 24, 28), const Radius.circular(5)),
      Paint()..color = const Color(0xFF8DB3D4),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EraserPainter oldDelegate) => oldDelegate.t != t;
}

/// Le cachet de cire descend, presse la page, et reste visible un instant.
class _SealStamp extends StatelessWidget {
  const _SealStamp({required this.animation, required this.color});

  final Animation<double> animation;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final v = animation.value;
        if (v == 0) return const SizedBox.shrink();
        // 0 → 0,4 : descente ; 0,4 → 0,55 : pression ; puis repos.
        final drop = Curves.easeInCubic.transform((v / 0.4).clamp(0.0, 1.0));
        final press = v < 0.4 ? 0.0 : math.sin(((v - 0.4) / 0.15).clamp(0.0, 1.0) * math.pi);
        final scale = 2.4 - 1.4 * drop - press * 0.08;
        return ColoredBox(
          color: BookColors.paper.withValues(alpha: 0.35 * drop),
          child: Center(
            child: Opacity(
              opacity: drop,
              child: Transform.scale(
                scale: scale,
                child: Transform.rotate(
                  angle: -0.18,
                  child: WaxSeal(
                    size: 96,
                    color: Color.lerp(BookColors.seal, color, 0.25)!,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.auto_stories_rounded, color: Colors.white, size: 30),
                        Text('SCELLÉ', style: BookText.label(size: 10, color: Colors.white)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
