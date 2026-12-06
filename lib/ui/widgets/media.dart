import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../core/theme/book_theme.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import 'book_dialogs.dart';

/// Photo ou enregistrement ajouté pendant l'écriture, envoyé à l'enregistrement de la page.
class PendingMedia {
  PendingMedia({required this.bytes, required this.kind, required this.extension, required this.contentType, this.durationMs});

  final Uint8List bytes;
  final MediaKind kind;
  final String extension;
  final String contentType;
  final int? durationMs;
}

String formatDuration(int? ms) {
  if (ms == null) return '';
  final s = (ms / 1000).round();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Bande de vignettes sous l'éditeur : fichiers déjà enregistrés et ajouts en attente.
class MediaStrip extends ConsumerWidget {
  const MediaStrip({
    super.key,
    required this.saved,
    required this.pending,
    required this.onRemovePending,
    required this.onRemoveSaved,
  });

  final List<MediaItem> saved;
  final List<PendingMedia> pending;
  final ValueChanged<PendingMedia> onRemovePending;
  final ValueChanged<MediaItem> onRemoveSaved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (saved.isEmpty && pending.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final m in saved)
            _Thumb(
              onRemove: () => onRemoveSaved(m),
              child: m.kind == MediaKind.photo
                  ? StoredImage(path: m.path, fit: BoxFit.cover)
                  : _AudioBadge(label: formatDuration(m.durationMs)),
            ),
          for (final m in pending)
            _Thumb(
              pending: true,
              onRemove: () => onRemovePending(m),
              child: m.kind == MediaKind.photo
                  ? Image.memory(m.bytes, fit: BoxFit.cover)
                  : _AudioBadge(label: formatDuration(m.durationMs)),
            ),
        ],
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.child, required this.onRemove, this.pending = false});

  final Widget child;
  final VoidCallback onRemove;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 86,
      height: 86,
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: BookColors.paperLight,
                border: Border.all(color: pending ? BookColors.gold : BookColors.line, width: pending ? 1.6 : 1),
                boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 3, offset: Offset(1, 2))],
              ),
              padding: const EdgeInsets.all(4),
              child: ClipRect(child: child),
            ),
          ),
          Positioned(
            right: -6,
            top: -6,
            child: IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Retirer',
              onPressed: onRemove,
              icon: const CircleAvatar(
                radius: 11,
                backgroundColor: BookColors.seal,
                child: Icon(Icons.close_rounded, size: 14, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AudioBadge extends StatelessWidget {
  const _AudioBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: BookColors.leather.withValues(alpha: 0.12),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.graphic_eq_rounded, color: BookColors.leather, size: 30),
            Text(label, style: BookText.caption(size: 12)),
          ],
        ),
      ),
    );
  }
}

/// Image gardée dans le stockage Supabase (adresse temporaire demandée au serveur).
class StoredImage extends ConsumerWidget {
  const StoredImage({super.key, required this.path, this.fit = BoxFit.cover});

  final String path;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<String>(
      future: ref.read(apiProvider).fileUrl(path),
      builder: (context, snapshot) {
        final url = snapshot.data;
        if (url == null) {
          return const ColoredBox(color: BookColors.line, child: Center(child: Icon(Icons.photo_outlined, color: BookColors.inkFaint)));
        }
        return Image.network(
          url,
          fit: fit,
          errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, color: BookColors.inkFaint)),
        );
      },
    );
  }
}

/// Photos et enregistrements d'une page, à la lecture.
class PageMedia extends StatelessWidget {
  const PageMedia({super.key, required this.items});

  final List<MediaItem> items;

  @override
  Widget build(BuildContext context) {
    final photos = items.where((m) => m.kind == MediaKind.photo).toList();
    final audios = items.where((m) => m.kind == MediaKind.audio).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final a in audios) Padding(padding: const EdgeInsets.only(bottom: 8), child: VoicePlayer(item: a)),
          if (photos.isNotEmpty)
            SizedBox(
              height: 170,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, i) => GestureDetector(
                  onTap: () => _openPhoto(context, photos, i),
                  child: Transform.rotate(
                    angle: i.isEven ? -0.02 : 0.025,
                    child: Container(
                      width: 150,
                      padding: const EdgeInsets.fromLTRB(6, 6, 6, 18),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(1, 2))],
                      ),
                      child: StoredImage(path: photos[i].path),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _openPhoto(BuildContext context, List<MediaItem> photos, int index) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (context) => GestureDetector(
        onTap: () => Navigator.pop(context),
        child: PageView(
          controller: PageController(initialPage: index),
          children: [
            for (final p in photos) InteractiveViewer(child: Center(child: StoredImage(path: p.path, fit: BoxFit.contain))),
          ],
        ),
      ),
    );
  }
}

/// Lecteur d'un enregistrement de voix.
class VoicePlayer extends ConsumerStatefulWidget {
  const VoicePlayer({super.key, required this.item});

  final MediaItem item;

  @override
  ConsumerState<VoicePlayer> createState() => _VoicePlayerState();
}

class _VoicePlayerState extends ConsumerState<VoicePlayer> {
  final _player = AudioPlayer();
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration? _total;
  final _subs = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    _subs
      ..add(_player.onPositionChanged.listen((p) => mounted ? setState(() => _position = p) : null))
      ..add(_player.onDurationChanged.listen((d) => mounted ? setState(() => _total = d) : null))
      ..add(_player.onPlayerComplete.listen((_) => mounted ? setState(() {
            _playing = false;
            _position = Duration.zero;
          }) : null));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _player.pause();
      setState(() => _playing = false);
      return;
    }
    try {
      final url = await ref.read(apiProvider).fileUrl(widget.item.path);
      await _player.play(UrlSource(url), position: _position);
      setState(() => _playing = true);
    } catch (e) {
      showBookToast('Impossible de lire cet enregistrement.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _total?.inMilliseconds ?? widget.item.durationMs ?? 0;
    final progress = total == 0 ? 0.0 : (_position.inMilliseconds / total).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 14, 4),
      decoration: BoxDecoration(
        color: BookColors.paperLight,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: BookColors.line),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: _toggle,
            icon: Icon(_playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, size: 34),
            color: BookColors.leather,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sa voix', style: BookText.label(size: 11, color: BookColors.inkSoft)),
                const SizedBox(height: 4),
                LinearProgressIndicator(value: progress, color: BookColors.terracotta, backgroundColor: BookColors.line),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(formatDuration(total), style: BookText.caption(size: 12.5)),
        ],
      ),
    );
  }
}

/// Fenêtre d'enregistrement de la voix (5 minutes au plus).
class VoiceRecorderDialog extends StatefulWidget {
  const VoiceRecorderDialog({super.key});

  @override
  State<VoiceRecorderDialog> createState() => _VoiceRecorderDialogState();
}

class _VoiceRecorderDialogState extends State<VoiceRecorderDialog> {
  static const _max = Duration(minutes: 5);
  final _recorder = AudioRecorder();
  final _watch = Stopwatch();
  Timer? _ticker;
  bool _recording = false;
  String? _path;

  @override
  void dispose() {
    _ticker?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (!await _recorder.hasPermission()) {
      showBookToast('Autorise le micro pour enregistrer ta voix.', error: true);
      return;
    }
    final dir = await getTemporaryDirectory();
    _path = '${dir.path}/voix_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 48000, sampleRate: 22050, numChannels: 1), path: _path!);
    _watch
      ..reset()
      ..start();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      if (_watch.elapsed >= _max) {
        _stop();
      } else {
        setState(() {});
      }
    });
    setState(() => _recording = true);
  }

  Future<void> _stop() async {
    _ticker?.cancel();
    _watch.stop();
    final path = await _recorder.stop() ?? _path;
    if (!mounted) return;
    if (path == null) {
      Navigator.pop(context);
      return;
    }
    final bytes = await File(path).readAsBytes();
    if (!mounted) return;
    Navigator.pop(
      context,
      PendingMedia(
        bytes: bytes,
        kind: MediaKind.audio,
        extension: 'm4a',
        contentType: 'audio/mp4',
        durationMs: _watch.elapsedMilliseconds,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = _watch.elapsed;
    return AlertDialog(
      title: Text('Raconter à voix haute', style: BookText.heading(size: 22)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _recording
                ? 'Raconte ton souvenir comme si tu parlais à tes petits-enfants.'
                : 'Ta voix sera gardée avec la page : tes proches pourront l\'écouter.',
            style: BookText.caption(size: 14.5),
          ),
          const SizedBox(height: 18),
          Text(formatDuration(elapsed.inMilliseconds), style: BookText.number(size: 36, color: BookColors.leather)),
          Text('5 minutes au plus', style: BookText.caption(size: 12)),
        ],
      ),
      actions: [
        if (!_recording) TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton.icon(
          onPressed: _recording ? _stop : _start,
          icon: Icon(_recording ? Icons.stop_rounded : Icons.mic_rounded),
          label: Text(_recording ? 'Terminer' : 'Commencer'),
          style: FilledButton.styleFrom(backgroundColor: _recording ? BookColors.seal : null),
        ),
      ],
    );
  }
}
