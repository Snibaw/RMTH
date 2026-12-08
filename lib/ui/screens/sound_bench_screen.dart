import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/book_feedback.dart';
import '../../core/services/sound_bank.dart';
import '../../core/theme/book_theme.dart';
import '../../state/providers.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';

/// Banc d'essai des sons (administrateur) : écouter les sons rangés dans Supabase, cocher ceux
/// que toute la famille entendra, en ajouter depuis le téléphone. Aucune nouvelle version de
/// l'app n'est nécessaire : chaque téléphone télécharge le choix au prochain démarrage.
class SoundBenchScreen extends ConsumerStatefulWidget {
  const SoundBenchScreen({super.key});

  @override
  ConsumerState<SoundBenchScreen> createState() => _SoundBenchScreenState();
}

class _SoundBenchScreenState extends ConsumerState<SoundBenchScreen> {
  final _player = AudioPlayer();
  final Map<BookSound, List<String>> _available = {};
  final Map<BookSound, List<String>> _chosen = {};
  PapyVoice _papyVoice = PapyVoice.babble;
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String? _playing;
  Timer? _sequence;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = null);
    });
    _load();
  }

  @override
  void dispose() {
    _sequence?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final config = await ref.read(configProvider.future);
    final api = ref.read(apiProvider);
    _papyVoice = PapyVoice.fromName(config.sounds['papy_mode']?.toString());
    for (final sound in SoundBank.slots.keys) {
      final saved = config.sounds[sound.name];
      _chosen[sound] = [if (saved is List) for (final p in saved) p.toString()];
      try {
        _available[sound] = await api.listSounds(sound.name);
      } catch (_) {
        _available[sound] = const [];
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _play(String? path, BookSound sound) async {
    _sequence?.cancel();
    final id = path ?? 'bundled:${sound.name}';
    await _player.stop();
    if (_playing == id) {
      setState(() => _playing = null);
      return;
    }
    setState(() => _playing = id);
    try {
      await _player.play(path == null ? AssetSource(BookFeedback.bundledFile(sound)) : UrlSource(SoundBank.publicUrl(path)));
    } catch (_) {
      showBookToast('Impossible de jouer ce son.', error: true);
      if (mounted) setState(() => _playing = null);
    }
  }

  /// Cinq pages tournées d'affilée avec les sons cochés (tirés au hasard), comme dans le livre.
  void _playPages() {
    _sequence?.cancel();
    final chosen = _chosen[BookSound.page] ?? const [];
    var n = 0;
    Future<void> turn() async {
      final path = chosen.isEmpty ? null : (chosen.toList()..shuffle()).first;
      final player = AudioPlayer();
      await player.play(path == null ? AssetSource(BookFeedback.bundledFile(BookSound.page)) : UrlSource(SoundBank.publicUrl(path)),
          volume: 0.6);
      player.onPlayerComplete.first.then((_) => player.dispose());
    }

    turn();
    _sequence = Timer.periodic(const Duration(milliseconds: 650), (t) {
      if (++n >= 5) {
        t.cancel();
        return;
      }
      turn();
    });
  }

  Future<void> _upload(BookSound sound) async {
    final picked = await FilePicker.pickFiles(type: FileType.audio);
    final file = picked.firstOrNull;
    if (file == null) return;
    final bytes = await file.xFile.readAsBytes();
    if (bytes.length > 3 * 1024 * 1024) {
      showBookToast('Ce son est trop lourd (3 Mo au plus).', error: true);
      return;
    }
    await runBookAction(() async {
      final path = await ref.read(apiProvider).uploadSound(sound.name, file.name, bytes);
      setState(() {
        _available[sound] = [...?_available[sound], path]..sort();
        _chosen[sound] = [...?_chosen[sound], path];
        _dirty = true;
      });
      return 'Son ajouté et coché. Pense à enregistrer.';
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final choice = <String, dynamic>{
      'papy_mode': _papyVoice.name,
      for (final e in _chosen.entries)
        if (e.value.isNotEmpty) e.key.name: e.value,
    };
    final ok = await runBookAction(() async {
      await ref.read(apiProvider).setSounds(choice);
      await SoundBank.apply(choice);
      return 'Sons enregistrés : chaque téléphone les prendra à son prochain démarrage.';
    });
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _dirty = false;
    });
    if (ok) ref.invalidate(configProvider);
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(isAppAdminProvider).valueOrNull ?? false;
    if (!isAdmin) {
      return const Scaffold(
        body: BookPage(backLabel: 'Sons', children: [EmptyNote('Cette page est réservée à l\'administrateur.')]),
      );
    }
    return Scaffold(
      body: BookPage(
        backLabel: 'Sons',
        children: [
          Text('Banc d\'essai des sons', textAlign: TextAlign.center, style: BookText.display(size: 34)),
          const SizedBox(height: 8),
          Text(
            'Écoute, coche, enregistre : toute la famille entend ton choix au prochain démarrage, sans nouvelle version. '
            'Plusieurs sons cochés sont tirés au hasard ; aucun coché, c\'est le son livré avec l\'app.',
            textAlign: TextAlign.center,
            style: BookText.caption(size: 14.5),
          ),
          if (_loading) const Padding(padding: EdgeInsets.only(top: 24), child: PseudoTextLoader(lines: 6)),
          if (!_loading) ...[
            const OrnamentDivider(label: 'Comment parle le papy', padding: EdgeInsets.only(top: 22, bottom: 10)),
            for (final v in PapyVoice.values)
              RadioListTile<PapyVoice>(
                contentPadding: EdgeInsets.zero,
                value: v,
                groupValue: _papyVoice, // ignore: deprecated_member_use
                onChanged: (x) => setState(() { // ignore: deprecated_member_use
                  _papyVoice = x!;
                  _dirty = true;
                }),
                title: Text(v.label, style: BookText.body(size: 16)),
                subtitle: Text(v.detail, style: BookText.caption(size: 13)),
              ),
            for (final entry in SoundBank.slots.entries) ..._slot(entry.key, entry.value),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _playPages,
              icon: const Icon(Icons.auto_stories_outlined),
              label: const Text('Écouter 5 pages tournées d\'affilée'),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _saving || !_dirty ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(_dirty ? 'Enregistrer pour toute la famille' : 'Choix enregistré'),
            ),
            const SizedBox(height: 30),
          ],
        ],
      ),
    );
  }

  List<Widget> _slot(BookSound sound, String title) {
    final available = _available[sound] ?? const <String>[];
    final chosen = _chosen[sound] ?? const <String>[];
    Widget row({required String label, required String? path, required bool checked, ValueChanged<bool>? onCheck}) {
      final id = path ?? 'bundled:${sound.name}';
      return Row(
        children: [
          IconButton(
            tooltip: 'Écouter',
            onPressed: () => _play(path, sound),
            icon: Icon(_playing == id ? Icons.stop_circle_outlined : Icons.play_circle_outline_rounded),
            color: BookColors.leather,
          ),
          Expanded(child: Text(label, style: BookText.body(size: 15))),
          if (onCheck != null)
            Checkbox(value: checked, onChanged: (v) => onCheck(v ?? false))
          else
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Icon(checked ? Icons.check_rounded : null, color: BookColors.sage, size: 20),
            ),
        ],
      );
    }

    return [
      OrnamentDivider(label: title, padding: const EdgeInsets.only(top: 22, bottom: 6)),
      row(label: 'Son livré avec l\'app', path: null, checked: chosen.isEmpty),
      for (final path in available)
        row(
          label: path.substring(path.indexOf('/') + 1),
          path: path,
          checked: chosen.contains(path),
          onCheck: (on) => setState(() {
            _chosen[sound] = on ? [...chosen, path] : chosen.where((p) => p != path).toList();
            _dirty = true;
          }),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _upload(sound),
          icon: const Icon(Icons.upload_file_rounded, size: 18),
          label: const Text('Ajouter un son du téléphone'),
        ),
      ),
    ];
  }
}
