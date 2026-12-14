import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/mentions.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/library.dart';
import '../../data/rmth_api.dart' show MediaSpace;
import '../../data/models/models.dart';
import '../widgets/book_rows.dart';
import '../widgets/gamification.dart';
import '../widgets/stamps.dart';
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
import '../widgets/wide_layout.dart';
import 'account/create_account_screen.dart' show requireAccount;
import '../../core/utils/app_log.dart';
import '../../core/limits.dart';
import '../../core/i18n/i18n.dart';

part 'write_screen/write_widgets.dart';

/// Pistes d'écriture, proposées sous la question.
List<String> get _writingPrompts => [
  tr('Qui était là ?'),
  tr('Quelle odeur, quel bruit te reviennent ?'),
  tr('Qu\'as-tu ressenti à ce moment-là ?'),
  tr('Où étais-tu exactement ? Décris le lieu.'),
  tr('Quel âge avais-tu ?'),
  tr('Qu\'est-ce qu\'on se disait ?'),
  tr('Qu\'en penses-tu aujourd\'hui ?'),
  tr('Un objet qui te rappelle ce moment ?'),
  tr('Qu\'aimerais-tu que tes petits-enfants en retiennent ?'),
  tr('Comment était-on habillé, que mangeait-on ?'),
];

/// Écriture d'une page, en plein écran sur papier réglé.
/// Le brouillon est gardé sur le téléphone pendant qu'on écrit : rien ne se perd.
class WriteScreen extends ConsumerStatefulWidget {
  const WriteScreen({super.key, required this.questionId});

  final int questionId;

  /// Vrai quand on quitte l'écriture depuis le bilan : la page s'enroule vers le haut
  /// (lu par la transition de la route, voir app_router.dart).
  static bool rollOut = false;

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

  /// Page enregistrée : plus aucun brouillon ne doit être gardé pour elle.
  bool _cleared = false;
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

  /// Le bilan (puis la bougie, à la première page du jour) tourne par-dessus la page d'écriture ;
  /// on quitte ensuite l'écriture d'une seule page tournée.
  SaveSummaryData? _summary;
  Completer<void>? _summaryDone;
  (int, StreakInfo)? _candle;
  Completer<void>? _candleDone;
  late final AnimationController _summaryIn =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 650));

  /// Le bilan s'enroule vers le haut pour découvrir la bougie (1 → 0).
  late final AnimationController _summaryOut =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 450), value: 1);

  /// Cachet de cire qui descend sur la page à l'enregistrement.
  late final AnimationController _seal = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  /// Coup de gomme qui balaie la page quand on efface tout.
  late final AnimationController _eraser =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));

  /// La page qu'on arrache se déchire en haut et tombe hors de l'écran.
  late final AnimationController _tear = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));

  @override
  void initState() {
    super.initState();
    WriteScreen.rollOut = false;
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    if (_dirty && !_allowPop && !_cleared) _store.saveDraft(widget.questionId, _controller.text);
    _controller.dispose();
    _undo.dispose();
    _seal.dispose();
    _eraser.dispose();
    _tear.dispose();
    _summaryIn.dispose();
    _summaryOut.dispose();
    super.dispose();
  }

  void _onChanged() {
    _formatLightly();
    final dirty = _controller.text.trim() != _initialText.trim();
    if (dirty != _dirty) setState(() => _dirty = dirty);
    // Brouillon automatique, quelques secondes après la dernière frappe.
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(seconds: 2), () {
      if (_saving || _cleared) return;
      if (_dirty) {
        _store.saveDraft(widget.questionId, _controller.text);
      } else {
        _store.clearDraft(widget.questionId);
      }
      // Le brouillon part aussi sur le serveur : il suit sur un autre appareil.
      ref.read(apiProvider).saveDraft(widget.questionId, _dirty ? _controller.text : '').catchError((_) {});
    });
    _celebrateMilestones();
    setState(() {});
  }

  /// Les proches qu'on peut citer avec « @ » (tout le monde sauf soi).
  List<Person> _mentionable(Library library) =>
      library.knownPeople.where((p) => p.id != library.me.id).toList()
        ..sort((a, b) => a.displayName.compareTo(b.displayName));

  /// Un proche choisi dans la liste : « @Mar » devient « @Marie ».
  void _insertMention(Person person) {
    final query = mentionQueryAt(_controller.value);
    if (query == null) return;
    final text = _controller.text;
    final end = _controller.selection.baseOffset;
    final inserted = '@${person.displayName} ';
    final next = '${text.substring(0, query.start)}$inserted${text.substring(end)}';
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: query.start + inserted.length),
    );
    BookFeedback.tap();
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
    // Les paliers du marque-page : un sceau de cire se pose à 50 et 100 mots, le ruban est doré à 150.
    for (final milestone in const [WordRibbon.goal, 100, 50]) {
      if (words >= milestone && _lastMilestone < milestone) {
        _lastMilestone = milestone;
        BookFeedback.light();
        BookFeedback.play(milestone == WordRibbon.goal ? BookSound.chime : BookSound.wax);
        showBookToast(switch (milestone) {
          50 => tr('50 mots : le souvenir prend forme.'),
          100 => tr('100 mots, quelle belle page !'),
          _ => tr('150 mots : ta page est complète, bravo !'),
        });
        return;
      }
    }
    if (words < 50) _lastMilestone = 0;
  }

  void _initFrom(Library library) {
    if (_initialized) return;
    _initialized = true;
    final existing = library.myAnswerFor(widget.questionId);
    _initialText = existing?.text ?? '';
    _details = PageDetails.of(existing);
    _voice = existing?.toldAloud ?? false;
    // Page enregistrée sans réseau, pas encore partie : on la reprend telle quelle.
    final waiting = ref.read(outboxProvider).pendingFor(widget.questionId);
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
        _controller.value =
            TextEditingValue(text: waiting.text, selection: TextSelection.collapsed(offset: waiting.text.length));
      }
      _dirty = true;
      return;
    }
    var draft = _store.draft(widget.questionId);
    // Brouillon plus récent écrit sur un autre appareil ?
    final server = ref.read(serverDraftsProvider).valueOrNull?[widget.questionId];
    if (server != null && (draft == null || server.updatedAt.isAfter(draft.savedAt))) {
      draft = Draft(server.text, server.updatedAt);
    }
    final text = draft != null && draft.text.trim() != _initialText.trim() ? draft.text : _initialText;
    _restoredDraft = text != _initialText;
    _lastMilestone = [WordRibbon.goal, 100, 50].firstWhere((m) => wordCount(text) >= m, orElse: () => 0);
    _controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
    _dirty = _restoredDraft;
  }

  void _clearDrafts() {
    _draftTimer?.cancel();
    _cleared = true;
    _store.clearDraft(widget.questionId);
    ref.read(apiProvider).saveDraft(widget.questionId, '').catchError((_) {});
  }

  void _leave() {
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }

  /// Arracher sa page (depuis la page d'écriture : plus de bouton sous la page dans le livre).
  Future<void> _tearOut(Answer existing) async {
    final confirmed = await showBookConfirm(
      context,
      title: tr('Arracher cette page ?'),
      message: tr('Ton souvenir sera définitivement effacé du livre.'),
      confirmLabel: tr('Arracher'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    // Le bruit de déchirure et la page qui tombe d'abord ; la page ne tourne (et ne fait son bruit)
    // qu'une fois la déchirure finie.
    BookFeedback.play(BookSound.tear);
    BookFeedback.thump();
    final falling = BookMotion.full ? _tear.forward(from: 0) : Future<void>.delayed(const Duration(milliseconds: 750));
    final ok = await runBookAction(
      () => ref.read(bookActionsProvider).deleteAnswer(existing.id),
      successFallback: tr('Page arrachée.'),
    );
    await falling;
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;
      _clearDrafts();
      _leave();
    } else {
      _tear.value = 0;
    }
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
        title: Text(tr('Garder ce brouillon ?'), style: BookText.heading(size: 22)),
        content: Text(
          tr('Ton texte n\'est pas encore dans le livre. Tu peux le garder sur le téléphone et le reprendre plus tard.'),
          style: BookText.body(size: 15.5, color: BookColors.inkSoft),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'discard'), child: Text(tr('Jeter'))),
          FilledButton(onPressed: () => Navigator.pop(context, 'keep'), child: Text(tr('Garder le brouillon'))),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'keep') {
      _store.saveDraft(widget.questionId, _controller.text);
      ref.read(apiProvider).saveDraft(widget.questionId, _controller.text).catchError((_) {});
      showBookToast(tr('Brouillon gardé : tu le retrouveras en revenant sur cette page, même sur un autre appareil.'));
    } else {
      _clearDrafts();
    }
    _leave();
  }

  Future<void> _eraseAll() async {
    if (_controller.text.isEmpty) return;
    final ok = await showBookConfirm(
      context,
      title: tr('Tout effacer ?'),
      message: tr('Le texte de cette page sera effacé (tu pourras l\'annuler avec la flèche retour).'),
      confirmLabel: tr('Effacer'),
      destructive: true,
    );
    if (!ok) return;
    // La gomme frotte pendant que le texte s'efface.
    BookFeedback.erase();
    if (BookMotion.full) await _eraser.forward(from: 0);
    _controller.clear();
    _eraser.value = 0;
  }

  Future<void> _save(Library library) async {
    // Le brouillon automatique en attente ne doit pas revenir après l'enregistrement.
    _draftTimer?.cancel();
    final voice = _voice;
    final text = voice ? '' : _controller.text.trim();
    final existing = library.myAnswerFor(widget.questionId);
    // Les personnes citées avec « @ » dans le texte sont les mentions de la page.
    _details = _details.copyWith(mentions: mentionsIn(text, _mentionable(library)));
    final detailsChanged = existing != null && !_sameDetails(PageDetails.of(existing), _details);
    final savedVoice = existing == null
        ? const <MediaItem>[]
        : (ref.read(socialProvider).valueOrNull?.mediaOf(existing.id) ?? const <MediaItem>[])
            .where((m) => m.kind == MediaKind.audio)
            .toList();
    final modeChanged = existing != null && existing.toldAloud != voice;

    if (voice && _newVoice == null && savedVoice.isEmpty) {
      showBookToast(tr('Enregistre d\'abord ta voix : touche « Commencer à raconter ».'), error: true);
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
        title: tr('Effacer cette page ?'),
        message: tr('La page est vide : ton souvenir partira à la corbeille (récupérable pendant 30 jours).'),
        confirmLabel: tr('Effacer'),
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
      media: outgoing,
    );
    var queued = false;
    var success = false;
    try {
      if (deleting) {
        await ref.read(bookActionsProvider).deleteAnswer(existing!.id);
        showBookToast(tr('Page mise à la corbeille : tu peux la récupérer pendant 30 jours.'));
      } else {
        await ref.read(bookActionsProvider).savePage(page);
        // Pas de popup « page ajoutée » : le bilan le dit déjà (« Page enregistrée »), et la popup
        // cachait le bouton « Continuer » en bas de l'écran.
      }
      success = true;
    } on ApiException catch (e) {
      if (e.isNetwork && !deleting) {
        // Pas de réseau : la page attend sur le téléphone et partira toute seule.
        await ref.read(outboxProvider).add(page);
        queued = true;
        success = true;
        showBookToast(tr('Pas de réseau : ta page est gardée et partira toute seule dès le retour de la connexion.'));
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
      if (!deleting && !queued) {
        // Le bilan de la page : cachet de la poste, chapitre, rang d'écrivain, nouveau timbre.
        final after = ref.read(libraryProvider).valueOrNull ?? library;
        _candle = _candleGrowth(library, after);
        if (_candle != null) ref.read(localStoreProvider).candleShown = _candle!.$2.days;
        FocusScope.of(context).unfocus();
        // Aucune popup ne doit rester par-dessus le bouton « Continuer » du bilan.
        ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
        _summaryDone = Completer<void>();
        setState(() => _summary = _summaryOf(library, after, text, voice, existing == null));
        BookFeedback.play(BookSound.paper);
        await _summaryIn.forward(from: 0);
        await _summaryDone!.future;
        if (!mounted) return;
        if (_candle != null) {
          // Le bilan s'enroule et découvre la bougie, déjà posée dessous.
          _candleDone = Completer<void>();
          setState(() {});
          BookFeedback.play(BookSound.paper);
          await _summaryOut.reverse(from: 1);
          await _candleDone!.future;
          if (!mounted) return;
        }
        // Et on quitte l'écriture : tout s'enroule vers le haut d'un seul geste.
        WriteScreen.rollOut = true;
        BookFeedback.play(BookSound.paper);
      } else if (!deleting && !BookMotion.none) {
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

  /// Première page du jour : la série a grandi. Renvoie (jours avant, série après), sinon null.
  (int, StreakInfo)? _candleGrowth(Library before, Library after) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final was = before.streakInfoOf(before.me.id, now);
    if (was.written.contains(today)) return null;
    var info = after.streakInfoOf(after.me.id, now);
    // Bibliothèque pas encore rechargée : on ajoute nous-mêmes la page d'aujourd'hui.
    if (!info.written.contains(today)) info = StreakInfo(was.days + 1, was.saved, {...was.written, today});
    return info.days > was.days ? (was.days, info) : null;
  }

  SaveSummaryData _summaryOf(Library before, Library after, String text, bool voice, bool newPage) {
    final question = before.question(widget.questionId)!;
    final categoryId = question.categoryId;
    final total = before.questionsOf(categoryId).length;
    final doneBefore = before.myPagesIn(categoryId);
    // La bibliothèque rechargée compte déjà la page ; sinon on l'ajoute nous-mêmes.
    final doneAfter = math.max(after.myPagesIn(categoryId), before.isDoneByMe(question.id) ? doneBefore : doneBefore + 1);
    final pagesBefore = before.myPagesCount;
    final pagesAfter = math.max(after.myPagesCount, newPage ? pagesBefore + 1 : pagesBefore);
    final words = wordCount(text);
    final others = [
      for (final a in before.answersBy(before.me.id))
        if (a.questionId != question.id) wordCount(a.text),
    ];
    final store = ref.read(localStoreProvider);
    final stamps = unseenStamps(after, store.stampsSeen);
    store.markStampsSeen(stamps.map((s) => 'stamp_${s.id}'));
    final chapter = before.chapterNumber(categoryId);
    return SaveSummaryData(
      words: words,
      toldAloud: voice,
      chapterTitle: before.categoryOf(question)?.title ?? tr('en cours'),
      pageLabel: question.isCustom ? tr('Page {0}', [before.pageNumber(question.id)]) : tr('Chapitre {0} · page {1}', [toRoman(chapter), before.pageNumber(question.id)]),
      color: before.categoryOf(question)?.color ?? BookColors.chapter(chapter - 1),
      chapterBefore: total == 0 ? 0 : doneBefore / total,
      chapterAfter: total == 0 ? 0 : (doneAfter / total).clamp(0.0, 1.0),
      chapterLeft: math.max(0, total - doneAfter),
      pagesBefore: pagesBefore,
      pagesAfter: pagesAfter,
      lengthRank: voice || words == 0 || others.length < 2 ? 0 : 1 + others.where((w) => w > words).length,
      newPage: newPage,
      newStamps: stamps,
    );
  }

  static void _complete(Completer<void>? c) {
    if (c != null && !c.isCompleted) c.complete();
  }

  /// Une page en attente d'envoi est remplacée par celle qu'on vient d'enregistrer (ou effacée).
  void _forgetOutbox() {
    if (_fromOutbox) ref.read(outboxProvider).remove(widget.questionId);
  }

  /// Passer de la page écrite à la page racontée (ou l'inverse).
  Future<void> _setVoice(bool voice) async {
    if (voice == _voice) return;
    final hasText = _controller.text.trim().isNotEmpty;
    final hasVoice = _newVoice != null;
    if ((voice && hasText) || (!voice && hasVoice)) {
      final ok = await showBookConfirm(
        context,
        title: voice ? tr('Raconter plutôt qu\'écrire ?') : tr('Écrire plutôt que raconter ?'),
        message: voice
            ? tr('Une page est soit écrite, soit racontée à voix haute. Si tu l\'enregistres racontée, ton texte ne sera pas gardé dans la page (il reste en brouillon).')
            : tr('Une page est soit écrite, soit racontée à voix haute. Si tu l\'enregistres écrite, l\'enregistrement de ta voix sera retiré.'),
        confirmLabel: voice ? tr('Raconter') : tr('Écrire'),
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
      a.memoryPrecision == b.memoryPrecision &&
      a.memorySeason == b.memorySeason &&
      a.memoryPlace.trim() == b.memoryPlace.trim() &&
      a.mentions.length == b.mentions.length &&
      a.mentions.toSet().containsAll(b.mentions);

  /// Limite de photos et de voix (10 Mo par compte) : au-delà, on propose d'enregistrer sans.
  /// Compte suspendu : rien ne part. Renvoie false pour ne pas enregistrer.
  Future<bool> _checkMediaSpace(List<PendingMedia> outgoing) async {
    final incoming = outgoing.fold<int>(0, (sum, m) => sum + m.bytes.length);
    final MediaSpace space;
    try {
      space = await ref.read(apiProvider).checkMediaSpace(incoming);
    } catch (e) {
      AppLog.warn('Quota photos non vérifié', e);
      return true; // le serveur refusera l'envoi si la limite est vraiment atteinte
    }
    if (space.ok || !mounted) return true;
    if (space.status == 'blocked') {
      await showBookConfirm(
        context,
        title: tr('Compte suspendu'),
        message: tr('Ton compte est suspendu pour 24 heures. Pour prévenir l\'administrateur, passe par Réglages › « Une idée, un souci ? ».'),
        confirmLabel: tr('Compris'),
      );
      return false;
    }
    final keep = await showBookConfirm(
      context,
      title: tr('Limite dépassée'),
      message: tr('Tu as atteint la limite de photos et de voix ({0} sur {1}).\n\nEnregistrer la page sans ses photos et enregistrements ?', [MediaSpace.mb(space.used), MediaSpace.mb(space.limit)]),
      confirmLabel: tr('Enregistrer sans'),
    );
    if (!keep || _voice) return false; // une page racontée ne va pas sans sa voix
    setState(_pendingMedia.clear);
    outgoing.clear();
    return true;
  }

  Future<void> _addPhoto() async {
    if (!await requireAccount(context, ref, tr('Ajouter une photo'))) return;
    if (!mounted) return;
    final source = await showBookChoice<ImageSource>(
      context,
      title: tr('Ajouter une photo'),
      options: [
        (ImageSource.camera, tr('Prendre une photo'), tr('Une photo d\'époque, un objet, un lieu')),
        (ImageSource.gallery, tr('Choisir dans la galerie'), null),
      ],
    );
    if (source == null) return;
    try {
      final file = await ImagePicker().pickImage(
          source: source,
          maxWidth: Limits.photoMaxSide,
          maxHeight: Limits.photoMaxSide,
          imageQuality: Limits.photoQuality);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final photo = PendingMedia(bytes: bytes, kind: MediaKind.photo, extension: 'jpg', contentType: 'image/jpeg');
      setState(() => _pendingMedia.add(photo));
      if (!mounted) return;
      // « Qui est sur la photo ? » : la légende est proposée tout de suite (on peut passer).
      await _editPending(photo);
    } catch (e) {
      showBookToast(tr('Impossible d\'ajouter cette photo.'), error: true);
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
      return tr('Légende enregistrée.');
    });
  }

  Future<void> _record() async {
    FocusScope.of(context).unfocus();
    if (!await requireAccount(context, ref, tr('Enregistrer ta voix'))) return;
    if (!mounted) return;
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
    final library = ref.watch(libraryProvider).valueOrNull;
    if (library == null) {
      return const Scaffold(body: PaperBackground(child: Center(child: PseudoTextLoader())));
    }
    _initFrom(library);

    final question = library.question(widget.questionId);
    if (question == null) {
      return Scaffold(body: BookPage(backLabel: tr('Retour'), children: [EmptyNote(tr('Cette page est introuvable.'))]));
    }
    final chapter = library.chapterNumber(question.categoryId);
    final color = library.categoryOf(question)?.color ?? BookColors.chapter(chapter - 1);
    final words = wordCount(_controller.text);
    final family = library.othersAnswersFor(question.id);
    final prompts = [
      for (var i = 0; i < 3; i++) _writingPrompts[(question.id.abs() * 3 + i * 4) % _writingPrompts.length],
    ];
    final existing = library.myAnswerFor(question.id);
    final savedMedia = existing == null ? const <MediaItem>[] : ref.watch(pageExtrasProvider(existing.id)).media;

    return PopScope(
      canPop: _allowPop || (!_dirty && !_saving),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Retour pendant le bilan ou la bougie : comme « Continuer ».
        if (_candleDone != null && !_candleDone!.isCompleted) return _complete(_candleDone);
        if (_summaryDone != null && !_summaryDone!.isCompleted) return _complete(_summaryDone);
        if (!_saving) _close();
      },
      child: Scaffold(
        backgroundColor: BookColors.paper,
        body: AnimatedBuilder(
          animation: _tear,
          builder: (context, child) {
            final t = Curves.easeIn.transform(_tear.value);
            if (t == 0) return child!;
            return ClipPath(
              clipper: _TornEdgeClipper(t),
              child: Transform(
                alignment: Alignment.topLeft,
                transform: Matrix4.identity()
                  ..translateByDouble(t * 40, t * 700, 0, 1)
                  ..rotateZ(t * 0.25),
                child: Opacity(opacity: (1 - t * 0.8).clamp(0, 1), child: child),
              ),
            );
          },
          child: PaperBackground(
          child: Stack(
            children: [
              SafeArea(
                child: ReadableWidth(
                  child: Column(
                    children: [
                      _TopBar(
                        label: tr('CHAPITRE {0}  ·  PAGE {1}', [toRoman(chapter), library.pageNumber(question.id)]),
                        color: color,
                        saving: _saving,
                        onClose: _saving ? null : _close,
                        onSave: _saving ? null : () => _save(library),
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(24, 8, _voice ? 20 : 46, 30),
                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(question.fullTitle, style: BookText.display(size: 28)),
                              ...[
                                const SizedBox(height: 8),
                                Text(
                                  question.isCustom && question.askerId != library.me.id
                                      ? tr('Question de {0}', [library.person(question.askerId!).displayName])
                                      : tr('{0}, le {1}', [library.me.displayName, formatFrenchDate(DateTime.now())]),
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
                                            tr('Brouillon retrouvé : tu reprends là où tu t\'étais arrêté.'),
                                            style: BookText.caption(
                                                size: 14, color: BookColors.deepen(BookColors.sage, 0.3)),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () {
                                            _controller.text = _initialText;
                                            _store.clearDraft(widget.questionId);
                                            setState(() => _restoredDraft = false);
                                          },
                                          child: Text(tr('Revenir à ma page')),
                                        ),
                                      ],
                                    ),
                                  ),
                                const SizedBox(height: 8),
                                _Foldable(
                                  open: _showPrompts,
                                  onToggle: () => setState(() => _showPrompts = !_showPrompts),
                                  icon: Icons.tips_and_updates_outlined,
                                  title: tr('Pistes pour écrire'),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      for (final p in prompts)
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 4),
                                          child:
                                              Text('· $p', style: BookText.hand(size: 20, color: BookColors.inkSoft)),
                                        ),
                                    ],
                                  ),
                                ),
                                if (family.isNotEmpty)
                                  _Foldable(
                                    open: _showFamily,
                                    onToggle: () => setState(() => _showFamily = !_showFamily),
                                    icon: Icons.people_outline_rounded,
                                    title: tr('Ce que la famille a écrit ({0})', [family.length]),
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
                                                  child: Text(a.text,
                                                      style: BookText.prose(size: 14.5, color: BookColors.inkSoft)),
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
                                    fill: (words / WordRibbon.goal).clamp(0.0, 1.0),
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
                                  return tr('Photo retirée.');
                                }),
                                onEditPending: _editPending,
                                onEditSaved: _editSaved,
                              ),
                              const SizedBox(height: 12),
                              _Foldable(
                                open: _showDetails,
                                onToggle: () => setState(() => _showDetails = !_showDetails),
                                icon: Icons.tune_rounded,
                                title: tr('Détails de la page{0}', [_details.summary.isEmpty ? '' : ' · ${_details.summary}']),
                                child: PageDetailsEditor(
                                  details: _details,
                                  library: library,
                                  onChanged: (d) => setState(() => _details = d),
                                ),
                              ),
                              if (existing != null) ...[
                                const SizedBox(height: 18),
                                Center(
                                  child: TextButton.icon(
                                    onPressed: _saving ? null : () => _tearOut(existing),
                                    style: TextButton.styleFrom(foregroundColor: BookColors.terracotta),
                                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                                    label: Text(tr('Arracher cette page')),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                            ),
                            // Le marque-page qui se remplit d'encre au fil des mots.
                            if (!_voice)
                              Positioned(
                                top: 0,
                                right: 4,
                                child: IgnorePointer(child: WordRibbon(words: words, color: color)),
                              ),
                          ],
                        ),
                      ),
                      if (!_voice && !_saving)
                        _MentionSuggestions(
                          people: mentionCandidates(_mentionable(library), mentionQueryAt(_controller.value)),
                          onPick: _insertMention,
                        ),
                      _BottomBar(
                        words: words,
                        voice: _voice,
                        undo: _undo,
                        onErase: _saving || _voice ? null : _eraseAll,
                        // Une seule photo par page : le bouton s'éteint dès qu'elle est posée.
                        onPhoto: _saving ||
                                savedMedia.any((m) => m.kind == MediaKind.photo) ||
                                _pendingMedia.any((m) => m.kind == MediaKind.photo)
                            ? null
                            : _addPhoto,
                      ),
                    ],
                  ),
                ),
              ),
              Positioned.fill(child: IgnorePointer(child: _SealStamp(animation: _seal, color: color))),
              if (_candle != null && _candleDone != null)
                Positioned.fill(
                  child: CandleGrowthView(from: _candle!.$1, info: _candle!.$2, onDone: () => _complete(_candleDone)),
                ),
              if (_summary != null)
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_summaryIn, _summaryOut]),
                    builder: (context, child) => Offstage(
                      offstage: _summaryOut.value <= 0.001,
                      child: ScrollRoll(
                            progress: BookMotion.none
                                ? 1
                                : Curves.easeOutCubic.transform(_summaryIn.value) *
                                    Curves.easeInOut.transform(_summaryOut.value),
                            child: child!,
                          ),
                    ),
                    child: SaveSummaryView(data: _summary!, onDone: () => _complete(_summaryDone)),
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
