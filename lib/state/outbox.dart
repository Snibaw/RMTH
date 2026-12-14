import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api/api_exception.dart';
import '../data/models/models.dart';
import 'local_store.dart';
import 'providers.dart';
import '../core/utils/app_log.dart';
import '../core/limits.dart';

/// Photo ou enregistrement ajouté pendant l'écriture, envoyé avec la page.
class PendingMedia {
  PendingMedia({
    required this.bytes,
    required this.kind,
    required this.extension,
    required this.contentType,
    this.durationMs,
    this.caption = '',
    this.takenYear,
    this.waveform,
    this.localPath,
  });

  final Uint8List bytes;
  final MediaKind kind;
  final String extension;
  final String contentType;
  final int? durationMs;
  String caption;
  int? takenYear;

  /// Forme de l'onde mesurée pendant l'enregistrement (0 à 100).
  final List<int>? waveform;

  /// Fichier sur le téléphone (pour réécouter un enregistrement avant de l'envoyer).
  final String? localPath;

  Map<String, Object?> toJson(String file) => {
        'file': file,
        'kind': kind.name,
        'ext': extension,
        'type': contentType,
        'ms': durationMs,
        'caption': caption,
        'year': takenYear,
        'wave': waveform,
      };

  static Future<PendingMedia?> fromJson(Map<String, dynamic> json) async {
    final file = File(json['file'] as String);
    if (!await file.exists()) return null;
    return PendingMedia(
      bytes: await file.readAsBytes(),
      kind: json['kind'] == 'audio' ? MediaKind.audio : MediaKind.photo,
      extension: json['ext'] as String? ?? 'bin',
      contentType: json['type'] as String? ?? 'application/octet-stream',
      durationMs: json['ms'] as int?,
      caption: json['caption'] as String? ?? '',
      takenYear: json['year'] as int?,
      waveform: (json['wave'] as List?)?.map((v) => v as int).toList(),
      localPath: file.path,
    );
  }
}

/// Une page prête à partir dans le livre : texte (ou voix), détails, photos.
class PageToSend {
  PageToSend({
    required this.questionId,
    required this.text,
    required this.details,
    required this.toldAloud,
    required this.media,
    DateTime? createdAt,
    this.owner,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Compte qui a écrit la page : sur un téléphone partagé, elle ne part jamais dans un autre livre.
  String? owner;

  final int questionId;
  final String text;
  final PageDetails details;
  final bool toldAloud;

  /// Ce qui reste à envoyer : chaque fichier envoyé est retiré de la liste.
  final List<PendingMedia> media;
  final DateTime createdAt;

  String get key => '$questionId';
}

/// Pages enregistrées sans réseau : elles attendent sur le téléphone et partent toutes seules
/// dès que la connexion revient (au retour dans l'app, toutes les 45 secondes, ou en tirant la page).
class Outbox extends ChangeNotifier {
  Outbox(this._prefs, this._ref) {
    _load();
  }

  final SharedPreferences _prefs;
  final Ref _ref;
  static const _key = 'outbox';

  final List<PageToSend> _pages = [];
  bool _loaded = false;
  bool _flushing = false;
  Timer? _timer;

  /// Compte connecté (null sans connexion).
  String? get _me {
    final api = _ref.read(apiProvider);
    return api.isSignedIn ? api.myId : null;
  }

  /// Les pages en attente du compte connecté seulement.
  List<PageToSend> get _mine {
    final me = _me;
    if (me == null) return const [];
    // Une très vieille page sans propriétaire (enregistrée avant le 8 décembre) n'est attribuée à
    // personne : sur un téléphone partagé, elle pourrait partir avec le mauvais compte.
    return [for (final p in _pages) if (p.owner == me) p];
  }

  List<PageToSend> get pages => List.unmodifiable(_mine);

  bool get isEmpty => _mine.isEmpty;

  /// Page en attente pour cette question.
  PageToSend? pendingFor(int questionId) {
    for (final p in _mine) {
      if (p.questionId == questionId) return p;
    }
    return null;
  }

  Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/outbox');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> _load() async {
    final raw = _prefs.getString(_key);
    if (raw != null) {
      try {
        for (final e in jsonDecode(raw) as List) {
          final m = Map<String, dynamic>.from(e as Map);
          // Ancienne page pour le livre d'un proche : cette fonction n'existe plus.
          if (m['for'] != null) continue;
          final media = <PendingMedia>[];
          for (final f in (m['media'] as List? ?? const [])) {
            final item = await PendingMedia.fromJson(Map<String, dynamic>.from(f as Map));
            if (item != null) media.add(item);
          }
          _pages.add(PageToSend(
            questionId: m['q'] as int,
            text: m['text'] as String? ?? '',
            details: PageDetails.fromJson(Map<String, dynamic>.from(m['details'] as Map? ?? const {})),
            toldAloud: m['voice'] == true,
            media: media,
            createdAt: DateTime.tryParse(m['at'] as String? ?? ''),
            owner: m['owner'] as String?,
          ));
        }
      } catch (e) {
        AppLog.warn('File d\'attente illisible', e);
      }
    }
    _loaded = true;
    _arm();
    notifyListeners();
  }

  Future<void> _save() async {
    // Site web : pas de fichiers sur l'appareil. Seul le texte des pages en attente est gardé
    // (les photos et la voix restent en mémoire tant que l'onglet est ouvert).
    if (kIsWeb) {
      await _prefs.setString(_key, jsonEncode([for (final p in _pages) _pageJson(p, const [])]));
      return;
    }
    final dir = await _dir();
    final list = <Map<String, Object?>>[];
    final keep = <String>{};
    for (final p in _pages) {
      final media = <Map<String, Object?>>[];
      for (final m in p.media) {
        var path = m.localPath;
        if (path == null || !path.startsWith(dir.path)) {
          path = '${dir.path}/${DateTime.now().microsecondsSinceEpoch}_${media.length}.${m.extension}';
          await File(path).writeAsBytes(m.bytes, flush: true);
        }
        keep.add(path);
        media.add(m.toJson(path));
      }
      list.add(_pageJson(p, media));
    }
    await _prefs.setString(_key, jsonEncode(list));
    // Les fichiers déjà partis sont effacés du téléphone.
    await for (final f in dir.list()) {
      if (f is File && !keep.contains(f.path)) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
  }

  static Map<String, Object?> _pageJson(PageToSend p, List<Map<String, Object?>> media) => {
        'q': p.questionId,
        'text': p.text,
        'details': p.details.toJson(),
        'voice': p.toldAloud,
        'media': media,
        'at': p.createdAt.toIso8601String(),
        if (p.owner != null) 'owner': p.owner,
      };

  /// Met la page de côté (elle remplace une page en attente pour la même question).
  Future<void> add(PageToSend page) async {
    page.owner ??= _me;
    _pages.removeWhere((p) => p.key == page.key && p.owner == page.owner);
    _pages.add(page);
    await _save();
    _arm();
    notifyListeners();
  }

  /// Retire la page en attente pour cette question (remplacée par une page enregistrée, ou effacée).
  Future<void> remove(int questionId) async {
    final before = _pages.length;
    final me = _me;
    _pages.removeWhere((p) => p.questionId == questionId && p.owner == me);
    if (_pages.length == before) return;
    await _save();
    _arm();
    notifyListeners();
  }

  void _arm() {
    _timer?.cancel();
    if (_pages.isEmpty) return;
    _timer = Timer.periodic(Limits.outboxRetry, (_) => flush());
  }

  /// Essaie d'envoyer les pages en attente ; renvoie le nombre de pages parties.
  Future<int> flush() async {
    if (!_loaded || _flushing || _pages.isEmpty) return 0;
    if (!_ref.read(apiProvider).isSignedIn) return 0;
    _flushing = true;
    var sent = 0;
    try {
      for (final page in List.of(_mine)) {
        try {
          await _ref.read(bookActionsProvider).savePage(page);
          _pages.remove(page);
          sent++;
          _ref.read(localStoreProvider).clearDraft(page.questionId);
          _ref.read(apiProvider).saveDraft(page.questionId, '').catchError((_) {});
        } on ApiException catch (e) {
          // Pas de réseau, ou panne passagère du serveur : la page est gardée, on réessaiera plus tard.
          if (e.kind != ApiErrorKind.rejected) break;
          // Compte suspendu 24 h ou trop d'envois d'un coup : refus passager, la page est gardée.
          if (e.userMessage.contains('suspendu') || e.userMessage.startsWith('Trop d')) break;
          // Refus définitif du serveur (page trop longue, droits…) : on ne la renverra pas en boucle.
          AppLog.warn('Page en attente refusée', e);
          _pages.remove(page);
        }
      }
    } finally {
      _flushing = false;
      await _save();
      _arm();
      notifyListeners();
    }
    return sent;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final outboxProvider = ChangeNotifierProvider<Outbox>((ref) => Outbox(ref.watch(sharedPrefsProvider), ref));
