import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/library.dart';
import '../../data/rmth_api.dart' show MediaSpace;
import '../../data/models/models.dart';
import '../widgets/book_rows.dart';
import '../widgets/media.dart';
import '../widgets/page_details.dart';
import '../../state/local_store.dart';
import '../../state/outbox.dart';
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
  late final LocalStore _store = ref.read(localStoreProvider);

  String _initialText = '';
  bool _initialized = false;
  bool _dirty = false;
  bool _saving = false;
  bool _allowPop = false;
  bool _showPrompts = false;
  bool _showFamily = false;
  bool _restoredDraft = false;
  int _lastMilestone = 0;

  /// Page racontée à voix haute plutôt qu'écrite : une page est l'un ou l'autre, jamais les deux.
  bool _voice = false;

  /// Enregistrement fait pendant cette écriture (remplace l'ancien à l'enregistrement de la page).
  PendingMedia? _newVoice;
  bool _fromOutbox = false;
  Timer? _draftTimer;
  PageDetails _details = const PageDetails();
  bool _showDetails = false;
  final List<PendingMedia> _pendingMedia = [];

  bool get _forOther => widget.forUserId != null;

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
    _controller.dispose();
    _undo.dispose();
    _seal.dispose();
    _eraser.dispose();
    super.dispose();
  }

  String _previousText = '';

  void _onChanged() {
    _formatLightly();
    _penAtSentenceStart();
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

  /// Le stylo gratte doucement quand on commence une phrase (pas à chaque lettre).
  void _penAtSentenceStart() {
    final text = _controller.text;
    final previous = _previousText;
    _previousText = text;
    if (text.length != previous.length + 1) return;
    final cursor = _controller.selection.baseOffset;
    if (cursor < 1 || cursor > text.length || text[cursor - 1].trim().isEmpty) return;
    final before = text.substring(0, cursor - 1).trimRight();
    if (before.isEmpty || RegExp(r'[.!?…:]$').hasMatch(before) || before.endsWith('—') || text[cursor - 2 < 0 ? 0 : cursor - 2] == '\n') {
      BookFeedback.penStroke();
    }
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
    _voice = existing?.toldAloud ?? false;
    // Page enregistrée sans réseau, pas encore partie : on la reprend telle quelle.
    final waiting = ref.read(outboxProvider).pendingFor(widget.questionId, forUser: widget.forUserId);
    if (waiting != null) {
      _fromOutbox = true;
      _details = waiting.details;
      _voice = waiting.toldAloud;
      for (final m in waiting.media) {
        if (m.kind == MediaKind.audio) {
          _newVoice = m;
        } else {
          _pendingMedia.add(m);
        }
      }
      if (!_voice) {
        _controller.value = TextEditingValue(text: waiting.text, selection: TextSelection.collapsed(offset: waiting.text.length));
        _previousText = waiting.text;
      }
      _dirty = true;
      return;
    }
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
    _previousText = text;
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
    if (!_dirty && _pendingMedia.isEmpty && _newVoice == null) {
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
    final voice = _voice;
    final text = voice ? '' : _controller.text.trim();
    final existing = library.myAnswerFor(widget.questionId);
    final detailsChanged = existing != null && !_sameDetails(PageDetails.of(existing), _details);
    final savedVoice = existing == null
        ? const <MediaItem>[]
        : (ref.read(socialProvider).valueOrNull?.mediaOf(existing.id) ?? const <MediaItem>[])
            .where((m) => m.kind == MediaKind.audio)
            .toList();
    final modeChanged = existing != null && existing.toldAloud != voice;

    if (voice && _newVoice == null && savedVoice.isEmpty) {
      showBookToast('Enregistre d\'abord ta voix : touche « Commencer à raconter ».', error: true);
      return;
    }

    final unchanged = !detailsChanged && _pendingMedia.isEmpty && _newVoice == null && !modeChanged && !_fromOutbox;
    if (unchanged && (voice || text == _initialText.trim())) {
      _clearDrafts();
      _leave();
      return;
    }

    final deleting = !voice && text.isEmpty;
    if (deleting) {
      if (existing == null) {
        _clearDrafts();
        _forgetOutbox();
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

    final outgoing = [..._pendingMedia, if (voice && _newVoice != null) _newVoice!];
    if (!deleting && outgoing.isNotEmpty && !await _checkMediaSpace(outgoing)) return;

    // Le brouillon reste gardé tant que le serveur n'a pas confirmé.
    if (!voice) _store.saveDraft(widget.questionId, _controller.text);
    setState(() => _saving = true);
    final page = PageToSend(
      questionId: widget.questionId,
      text: text,
      details: _details,
      toldAloud: voice,
      forUser: widget.forUserId,
      media: outgoing,
    );
    var queued = false;
    var success = false;
    try {
      if (deleting) {
        await ref.read(bookActionsProvider).deleteAnswer(existing!.id);
        showBookToast('Page mise à la corbeille : tu peux la récupérer pendant 30 jours.');
      } else {
        await ref.read(bookActionsProvider).savePage(page);
        showBookToast(_details.isSealedInFuture
            ? 'Capsule scellée jusqu\'au ${formatFrenchDate(_details.sealedUntil)}.'
            : voice
                ? 'Ta page racontée a été ajoutée au livre.'
                : 'Ta page a été ajoutée au livre.');
      }
      success = true;
    } on ApiException catch (e) {
      if (e.isNetwork && !deleting) {
        // Pas de réseau : la page attend sur le téléphone et partira toute seule.
        await ref.read(outboxProvider).add(page);
        queued = true;
        success = true;
        showBookToast('Pas de réseau : ta page est gardée et partira toute seule dès le retour de la connexion.');
      } else if (!e.isCancelled) {
        showBookToast(e.userMessage, error: true);
      }
    } catch (e) {
      showBookToast(describeError(e), error: true);
    }
    if (!mounted) return;
    if (success) {
      if (!queued) {
        _clearDrafts();
        _forgetOutbox();
      }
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

  /// Une page en attente d'envoi est remplacée par celle qu'on vient d'enregistrer (ou effacée).
  void _forgetOutbox() {
    if (_fromOutbox) ref.read(outboxProvider).remove(widget.questionId, forUser: widget.forUserId);
  }

  /// Passer de la page écrite à la page racontée (ou l'inverse).
  Future<void> _setVoice(bool voice) async {
    if (voice == _voice) return;
    final hasText = _controller.text.trim().isNotEmpty;
    final hasVoice = _newVoice != null;
    if ((voice && hasText) || (!voice && hasVoice)) {
      final ok = await showBookConfirm(
        context,
        title: voice ? 'Raconter plutôt qu\'écrire ?' : 'Écrire plutôt que raconter ?',
        message: voice
            ? 'Une page est soit écrite, soit racontée à voix haute. Si tu l\'enregistres racontée, ton texte ne sera pas gardé dans la page (il reste en brouillon).'
            : 'Une page est soit écrite, soit racontée à voix haute. Si tu l\'enregistres écrite, l\'enregistrement de ta voix sera retiré.',
        confirmLabel: voice ? 'Raconter' : 'Écrire',
      );
      if (!ok) return;
    }
    BookFeedback.tap();
    setState(() {
      _voice = voice;
      _dirty = true;
    });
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

  /// Quota photos et voix : si le livre est plein, une demande de place part toute seule et
  /// on propose d'enregistrer la page sans ses photos. Renvoie false pour ne pas enregistrer.
  Future<bool> _checkMediaSpace(List<PendingMedia> outgoing) async {
    final incoming = outgoing.fold<int>(0, (sum, m) => sum + m.bytes.length);
    final MediaSpace space;
    try {
      space = await ref.read(apiProvider).checkMediaSpace(incoming, owner: widget.forUserId);
    } catch (e) {
      debugPrint('Quota photos non vérifié : $e');
      return true; // le serveur refusera l'envoi si la limite est vraiment atteinte
    }
    if (space.ok || !mounted) return true;
    final refused = space.status == 'refused';
    final keep = await showBookConfirm(
      context,
      title: 'Plus de place pour les photos',
      message: refused
          ? 'Ce livre a atteint sa limite (${MediaSpace.mb(space.used)} sur ${MediaSpace.mb(space.limit)}) '
              'et la demande de place supplémentaire a été refusée.\n\nEnregistrer la page sans les photos et enregistrements ?'
          : 'Ce livre a atteint sa limite (${MediaSpace.mb(space.used)} sur ${MediaSpace.mb(space.limit)}). '
              'Une demande de place supplémentaire a été envoyée : tu pourras ajouter tes photos dès qu\'elle sera acceptée.\n\n'
              'Enregistrer la page sans les photos et enregistrements ?',
      confirmLabel: 'Enregistrer sans',
    );
    if (!keep) return false;
    if (_voice) return false; // une page racontée ne va pas sans sa voix
    setState(_pendingMedia.clear);
    outgoing.clear();
    return true;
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
      final photo = PendingMedia(bytes: bytes, kind: MediaKind.photo, extension: 'jpg', contentType: 'image/jpeg');
      setState(() => _pendingMedia.add(photo));
      if (!mounted) return;
      // « Qui est sur la photo ? » : la légende est proposée tout de suite (on peut passer).
      await _editPending(photo);
    } catch (e) {
      showBookToast('Impossible d\'ajouter cette photo.', error: true);
    }
  }

  Future<void> _editPending(PendingMedia photo) async {
    final result = await editPhotoCaption(context, caption: photo.caption, year: photo.takenYear);
    if (result == null || !mounted) return;
    setState(() {
      photo.caption = result.$1;
      photo.takenYear = result.$2;
    });
  }

  Future<void> _editSaved(MediaItem photo) async {
    final result = await editPhotoCaption(context, caption: photo.caption, year: photo.takenYear);
    if (result == null) return;
    await runBookAction(() async {
      await ref.read(bookActionsProvider).updateMedia(photo, caption: result.$1, takenYear: result.$2);
      return 'Légende enregistrée.';
    });
  }

  Future<void> _record() async {
    FocusScope.of(context).unfocus();
    final result = await showDialog<PendingMedia>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const VoiceRecorderDialog(),
    );
    if (result != null && mounted) {
      setState(() {
        _newVoice = result;
        _dirty = true;
      });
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
                            const SizedBox(height: 14),
                            _ModeSwitch(voice: _voice, color: color, onChanged: _saving ? null : _setVoice),
                            const SizedBox(height: 16),
                            if (_voice)
                              _VoicePanel(
                                color: color,
                                newVoice: _newVoice,
                                saved: savedMedia.where((m) => m.kind == MediaKind.audio).firstOrNull,
                                onRecord: _saving ? null : _record,
                                onDiscard: _newVoice == null ? null : () => setState(() => _newVoice = null),
                              )
                            else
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
                                return 'Photo retirée.';
                              }),
                              onEditPending: _editPending,
                              onEditSaved: _editSaved,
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
                      voice: _voice,
                      undo: _undo,
                      onErase: _saving || _voice ? null : _eraseAll,
                      onPhoto: _saving ? null : _addPhoto,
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
          // Toujours sur une seule ligne : le texte rétrécit plutôt que de passer à la ligne.
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.center,
                style: BookText.label(size: 11, color: BookColors.deepen(color, 0.3)),
              ),
            ),
          ),
          const SizedBox(width: 8),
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

/// Barre du bas : compteur de mots, annuler / rétablir, photo et gomme.
/// (Pour dicter, le micro du clavier du téléphone fait très bien l'affaire.)
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.words,
    required this.voice,
    required this.undo,
    required this.onErase,
    required this.onPhoto,
  });

  final int words;
  final bool voice;
  final UndoHistoryController undo;
  final VoidCallback? onErase;
  final VoidCallback? onPhoto;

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
              voice ? Answer.toldAloudLabel : (words == 0 ? 'Page blanche' : pluralize(words, 'mot')),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BookText.caption(size: 13.5),
            ),
          ),
          if (!voice)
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
          if (!voice)
            IconButton(
              tooltip: 'Tout effacer',
              onPressed: onErase,
              icon: const Icon(Icons.auto_fix_normal_outlined),
              color: BookColors.inkSoft,
            ),
        ],
      ),
    );
  }
}

/// « Écrire » ou « Raconter à voix haute » : deux onglets de papier, l'un ou l'autre.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.voice, required this.color, required this.onChanged});

  final bool voice;
  final Color color;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(bool isVoice, IconData icon, String label) {
      final selected = voice == isVoice;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: onChanged == null ? null : () => onChanged!(isVoice),
            child: AnimatedContainer(
              duration: BookMotion.scaled(const Duration(milliseconds: 200)),
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
              decoration: BoxDecoration(
                color: selected ? color.withValues(alpha: 0.22) : BookColors.paperLight.withValues(alpha: 0.6),
                borderRadius: BorderRadius.horizontal(
                  left: isVoice ? Radius.zero : const Radius.circular(22),
                  right: isVoice ? const Radius.circular(22) : Radius.zero,
                ),
                border: Border.all(color: selected ? BookColors.deepen(color, 0.15) : BookColors.line, width: selected ? 1.5 : 1),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: selected ? BookColors.deepen(color, 0.4) : BookColors.inkSoft),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BookText.body(size: 15, color: selected ? BookColors.ink : BookColors.inkSoft)
                          .copyWith(fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tab(false, Icons.edit_outlined, 'Écrire'),
        tab(true, Icons.mic_none_rounded, 'Raconter à voix haute'),
      ],
    );
  }
}

/// Page racontée : on enregistre sa voix (un seul enregistrement par page), on la réécoute,
/// on recommence si l'on veut.
class _VoicePanel extends StatelessWidget {
  const _VoicePanel({
    required this.color,
    required this.newVoice,
    required this.saved,
    required this.onRecord,
    required this.onDiscard,
  });

  final Color color;
  final PendingMedia? newVoice;
  final MediaItem? saved;
  final VoidCallback? onRecord;
  final VoidCallback? onDiscard;

  @override
  Widget build(BuildContext context) {
    final voice = newVoice;
    final has = voice != null || saved != null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      decoration: BoxDecoration(
        color: BookColors.paperLight.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: BookColors.line),
      ),
      child: Column(
        children: [
          if (!has) ...[
            Icon(Icons.record_voice_over_outlined, size: 46, color: BookColors.deepen(color, 0.2)),
            const SizedBox(height: 10),
            Text(
              'Raconte ce souvenir avec ta voix, comme si tu parlais à tes petits-enfants.',
              textAlign: TextAlign.center,
              style: BookText.prose(size: 17, color: BookColors.inkSoft),
            ),
            const SizedBox(height: 6),
            Text(
              'Tu peux faire une pause en cours de route. La page portera la mention « ${Answer.toldAloudLabel} ».',
              textAlign: TextAlign.center,
              style: BookText.caption(size: 14),
            ),
            const SizedBox(height: 16),
          ] else ...[
            if (voice != null)
              VoicePlayer(
                localPath: voice.localPath,
                durationMs: voice.durationMs,
                waveform: voice.waveform,
                label: 'Nouvel enregistrement',
              )
            else
              VoicePlayer(item: saved, label: Answer.toldAloudLabel),
            const SizedBox(height: 14),
          ],
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: onRecord,
                icon: Icon(has ? Icons.replay_rounded : Icons.mic_rounded),
                label: Text(has ? 'Recommencer' : 'Commencer à raconter'),
                style: FilledButton.styleFrom(
                  backgroundColor: BookColors.terracotta,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                  textStyle: BookText.body(size: 16).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (onDiscard != null)
                TextButton.icon(
                  onPressed: onDiscard,
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: Text(saved != null ? 'Garder l\'ancien' : 'Effacer'),
                ),
            ],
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
        // Correcteur du téléphone : les fautes sont soulignées et corrigées d'un toucher.
        spellCheckConfiguration: const SpellCheckConfiguration(),
        autocorrect: true,
        enableSuggestions: true,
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
