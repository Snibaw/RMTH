import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/web/web_mic.dart';
import '../../data/models/models.dart';
import '../../state/outbox.dart';
import '../../state/providers.dart';
import 'avatars.dart';
import 'book_dialogs.dart';
import '../../core/i18n/i18n.dart';

export '../../state/outbox.dart' show PendingMedia;

String formatDuration(int? ms) {
  if (ms == null) return '';
  final s = (ms / 1000).round();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Légende et année d'une photo : « qui est sur la photo ? », « vers quelle année ? ».
Future<(String, int?)?> editPhotoCaption(BuildContext context, {String caption = '', int? year}) async {
  final values = await showBookTextInput(
    context,
    title: tr('Légende de la photo'),
    message: tr('Qui est sur la photo ? Où, à quelle occasion ?'),
    fields: [
      BookField(label: tr('Légende'), initialValue: caption, optional: true, hint: tr('Ex. Mamie et Jeanne à Étretat')),
      BookField(label: tr('Année'), initialValue: year?.toString() ?? '', optional: true, numeric: true, hint: tr('Ex. 1968')),
    ],
    confirmLabel: tr('Garder'),
  );
  if (values == null) return null;
  final parsed = int.tryParse(values[1].trim());
  final validYear = parsed != null && parsed >= 1850 && parsed <= DateTime.now().year + 1 ? parsed : null;
  return (values[0].trim(), validYear);
}

String photoLegend(String caption, int? year) => [
      if (caption.trim().isNotEmpty) caption.trim(),
      if (year != null) '$year',
    ].join(' · ');

/// Bande de photos sous l'éditeur : déjà enregistrées et ajoutées. On touche une photo pour la légender.
class MediaStrip extends ConsumerWidget {
  const MediaStrip({
    super.key,
    required this.saved,
    required this.pending,
    required this.onRemovePending,
    required this.onRemoveSaved,
    required this.onEditPending,
    required this.onEditSaved,
  });

  final List<MediaItem> saved;
  final List<PendingMedia> pending;
  final ValueChanged<PendingMedia> onRemovePending;
  final ValueChanged<MediaItem> onRemoveSaved;
  final ValueChanged<PendingMedia> onEditPending;
  final ValueChanged<MediaItem> onEditSaved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = saved.where((m) => m.kind == MediaKind.photo).toList();
    final added = pending.where((m) => m.kind == MediaKind.photo).toList();
    if (photos.isEmpty && added.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final m in photos)
            _Thumb(
              legend: photoLegend(m.caption, m.takenYear),
              onTap: () => onEditSaved(m),
              onRemove: () => onRemoveSaved(m),
              child: StoredImage(path: m.path, fit: BoxFit.cover),
            ),
          for (final m in added)
            _Thumb(
              pending: true,
              legend: photoLegend(m.caption, m.takenYear),
              onTap: () => onEditPending(m),
              onRemove: () => onRemovePending(m),
              child: Image.memory(m.bytes, fit: BoxFit.cover),
            ),
        ],
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.child, required this.onRemove, required this.onTap, required this.legend, this.pending = false});

  final Widget child;
  final VoidCallback onRemove;
  final VoidCallback onTap;
  final String legend;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 96,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Semantics(
                    button: true,
                    label: legend.isEmpty ? tr('Photo sans légende. Toucher pour la légender') : tr('Photo : {0}. Toucher pour modifier', [legend]),
                    child: GestureDetector(
                      onTap: onTap,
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
                  ),
                ),
                Positioned(
                  right: -6,
                  top: -6,
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: tr('Retirer la photo'),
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
          ),
          const SizedBox(height: 4),
          Text(
            legend.isEmpty ? tr('+ légende') : legend,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: BookText.caption(size: 12, color: legend.isEmpty ? BookColors.inkSoft : BookColors.ink),
          ),
        ],
      ),
    );
  }
}

/// Image gardée dans le stockage Supabase (adresse temporaire demandée au serveur).
class StoredImage extends ConsumerStatefulWidget {
  const StoredImage({super.key, required this.path, this.fit = BoxFit.cover});

  final String path;
  final BoxFit fit;

  @override
  ConsumerState<StoredImage> createState() => _StoredImageState();
}

/// Les photos sont gardées sur le téléphone (clé : leur chemin dans le stockage, pas l'adresse
/// signée qui change toutes les heures) : on ne les télécharge qu'une fois, et elles restent
/// visibles hors ligne.
class _StoredImageState extends ConsumerState<StoredImage> {
  late Future<ImageProvider> _image = _load();

  @override
  void didUpdateWidget(StoredImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _image = _load();
  }

  Future<ImageProvider> _load() async {
    // Site web : pas de fichiers sur l'appareil, le navigateur garde lui-même les photos.
    if (!kIsWeb) {
      final kept = await DefaultCacheManager().getFileFromCache(widget.path);
      if (kept != null) return FileImage(kept.file);
    }
    final url = await ref.read(apiProvider).fileUrl(widget.path);
    return CachedNetworkImageProvider(url, cacheKey: widget.path);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ImageProvider>(
      future: _image,
      builder: (context, snapshot) {
        final image = snapshot.data;
        if (image == null) {
          return const ColoredBox(color: BookColors.line, child: Center(child: Icon(Icons.photo_outlined, color: BookColors.inkFaint)));
        }
        // On décode la photo à la taille où elle s'affiche (vignette, avatar) et non en
        // 1600 px : beaucoup moins de mémoire et un défilement plus doux.
        return LayoutBuilder(
          builder: (context, constraints) {
            final ratio = MediaQuery.devicePixelRatioOf(context);
            // « cover » recadre la photo : on garde 1,4 fois le plus grand côté pour qu'une
            // photo 4:3 ou 3:2 reste nette une fois recadrée.
            final side = math.max(
              constraints.hasBoundedWidth ? constraints.maxWidth : 0.0,
              constraints.hasBoundedHeight ? constraints.maxHeight : 0.0,
            );
            final width = widget.fit == BoxFit.cover && side > 0 && side < 1000 ? (side * ratio * 1.4).round() : null;
            return Image(
              image: ResizeImage.resizeIfNeeded(width, null, image),
              fit: widget.fit,
              errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, color: BookColors.inkFaint)),
            );
          },
        );
      },
    );
  }
}

/// Photos et enregistrement d'une page, à la lecture.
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
          for (final a in audios) Padding(padding: const EdgeInsets.only(bottom: 10), child: VoicePlayer(item: a)),
          if (photos.isNotEmpty)
            SizedBox(
              height: 214,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (context, i) {
                  final p = photos[i];
                  final legend = photoLegend(p.caption, p.takenYear);
                  return Semantics(
                    button: true,
                    label: legend.isEmpty ? tr('Photo {0} sur {1}', [i + 1, photos.length]) : tr('Photo : {0}', [legend]),
                    child: GestureDetector(
                      onTap: () => _openPhoto(context, photos, i),
                      child: Transform.rotate(
                        angle: i.isEven ? -0.02 : 0.025,
                        child: Container(
                          width: 156,
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(1, 2))],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: StoredImage(path: p.path)),
                              SizedBox(
                                height: 36,
                                child: Center(
                                  child: Text(
                                    legend,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: BookText.hand(size: 17, color: BookColors.ink).copyWith(height: 1.0),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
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
            for (final p in photos)
              Column(
                children: [
                  Expanded(child: InteractiveViewer(child: Center(child: StoredImage(path: p.path, fit: BoxFit.contain)))),
                  if (photoLegend(p.caption, p.takenYear).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 10, 24, 36),
                      child: Text(
                        photoLegend(p.caption, p.takenYear),
                        textAlign: TextAlign.center,
                        style: BookText.hand(size: 24, color: Colors.white),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Forme d'onde par défaut (enregistrements plus anciens) : stable pour un même fichier.
List<int> _fallbackWave(String seed, int bars) {
  final random = math.Random(seed.hashCode);
  var v = 40.0;
  return [
    for (var i = 0; i < bars; i++)
      (v = (v + random.nextDouble() * 50 - 25).clamp(15, 95)).round(),
  ];
}

/// Ramène une forme d'onde à [bars] barres.
List<int> resampleWave(List<int> wave, int bars) {
  if (wave.isEmpty) return List.filled(bars, 20);
  return [
    for (var i = 0; i < bars; i++) wave[(i * wave.length / bars).floor().clamp(0, wave.length - 1)],
  ];
}

/// Lecteur d'un enregistrement de voix, façon message vocal : un bouton lecture, l'onde sonore
/// qui se colore en avançant, la durée ; on glisse le doigt sur l'onde pour reculer ou avancer.
/// [item] : enregistrement du livre ; [localPath] : enregistrement pas encore envoyé.
class VoicePlayer extends ConsumerStatefulWidget {
  const VoicePlayer({super.key, this.item, this.localPath, this.durationMs, this.waveform, this.label});

  final MediaItem? item;
  final String? localPath;
  final int? durationMs;
  final List<int>? waveform;
  final String? label;

  @override
  ConsumerState<VoicePlayer> createState() => _VoicePlayerState();
}

class _VoicePlayerState extends ConsumerState<VoicePlayer> {
  static const _bars = 42;
  final _player = AudioPlayer();
  bool _playing = false;
  bool _loaded = false;
  Duration _position = Duration.zero;
  Duration? _total;
  double _speed = 1;
  final _subs = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    _subs
      ..add(_player.onPositionChanged.listen((p) => mounted ? setState(() => _position = p) : null))
      ..add(_player.onDurationChanged.listen((d) => mounted ? setState(() => _total = d) : null))
      ..add(_player.onPlayerComplete.listen((_) => mounted
          ? setState(() {
              _playing = false;
              _position = Duration.zero;
            })
          : null));
  }

  @override
  void didUpdateWidget(VoicePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.localPath != widget.localPath || oldWidget.item?.path != widget.item?.path) {
      _player.stop();
      _loaded = false;
      _playing = false;
      _position = Duration.zero;
      _total = null;
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  int get _totalMs => _total?.inMilliseconds ?? widget.item?.durationMs ?? widget.durationMs ?? 0;

  Future<bool> _ensureLoaded() async {
    if (_loaded) return true;
    try {
      final Source source;
      if (widget.localPath != null) {
        // Site web : l'enregistrement pas encore envoyé est une adresse « blob: » du navigateur.
        source = kIsWeb ? UrlSource(widget.localPath!) : DeviceFileSource(widget.localPath!);
      } else {
        source = UrlSource(await ref.read(apiProvider).fileUrl(widget.item!.path));
      }
      await _player.setSource(source);
      await _player.setPlaybackRate(_speed);
      _loaded = true;
      return true;
    } catch (e) {
      showBookToast(tr('Impossible de lire cet enregistrement.'), error: true);
      return false;
    }
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _player.pause();
      setState(() => _playing = false);
      return;
    }
    if (!await _ensureLoaded()) return;
    await _player.seek(_position);
    await _player.resume();
    if (mounted) setState(() => _playing = true);
  }

  Future<void> _seekTo(double fraction) async {
    final target = Duration(milliseconds: (_totalMs * fraction.clamp(0.0, 1.0)).round());
    setState(() => _position = target);
    if (await _ensureLoaded()) await _player.seek(target);
  }

  Future<void> _cycleSpeed() async {
    final next = _speed == 1 ? 1.5 : (_speed == 1.5 ? 0.75 : 1.0);
    setState(() => _speed = next);
    if (_loaded) await _player.setPlaybackRate(next);
  }

  @override
  Widget build(BuildContext context) {
    final total = _totalMs;
    final progress = total == 0 ? 0.0 : (_position.inMilliseconds / total).clamp(0.0, 1.0);
    final source = widget.item?.waveform ?? widget.waveform;
    final wave = source == null || source.isEmpty
        ? _fallbackWave(widget.item?.path ?? widget.localPath ?? '', _bars)
        : resampleWave(source, _bars);
    final shown = _playing || _position > Duration.zero ? _position.inMilliseconds : total;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 6, 10, 6),
      decoration: BoxDecoration(
        color: BookColors.paperLight,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: BookColors.line),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: _playing ? tr('Mettre en pause') : tr('Écouter'),
            onPressed: _toggle,
            icon: Icon(_playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, size: 42),
            color: BookColors.terracotta,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    void seek(Offset local) => _seekTo(local.dx / constraints.maxWidth);
                    return Semantics(
                      slider: true,
                      label: widget.label ?? tr('Enregistrement'),
                      value: tr('{0} sur {1}', [formatDuration(_position.inMilliseconds), formatDuration(total)]),
                      onIncrease: () => _seekTo(progress + 0.1),
                      onDecrease: () => _seekTo(progress - 0.1),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) => seek(d.localPosition),
                        onHorizontalDragUpdate: (d) => seek(d.localPosition),
                        child: SizedBox(
                          height: 34,
                          width: double.infinity,
                          child: CustomPaint(painter: _WavePainter(wave, progress)),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(formatDuration(shown), style: BookText.caption(size: 12.5, color: BookColors.inkSoft)),
                    const Spacer(),
                    if (widget.label != null)
                      Flexible(
                        child: Text(
                          widget.label!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BookText.caption(size: 12.5, color: BookColors.inkSoft).copyWith(fontStyle: FontStyle.italic),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Semantics(
            button: true,
            label: tr('Vitesse de lecture : {0}x', [_speed]),
            excludeSemantics: true,
            child: InkWell(
              onTap: _cycleSpeed,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: BookColors.terracotta.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _speed == 1 ? '1×' : (_speed == 1.5 ? '1,5×' : '0,75×'),
                  style: BookText.body(size: 13, color: BookColors.deepen(BookColors.terracotta, 0.25)).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.wave, this.progress);

  final List<int> wave;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final n = wave.length;
    final step = size.width / n;
    final barWidth = math.max(2.0, step * 0.55);
    final played = Paint()..color = BookColors.terracotta;
    final rest = Paint()..color = BookColors.inkSoft.withValues(alpha: 0.35);
    for (var i = 0; i < n; i++) {
      final h = math.max(3.0, size.height * wave[i] / 100);
      final x = i * step + (step - barWidth) / 2;
      final rect = RRect.fromLTRBR(x, (size.height - h) / 2, x + barWidth, (size.height + h) / 2, Radius.circular(barWidth / 2));
      canvas.drawRRect(rect, (i + 0.5) / n <= progress ? played : rest);
    }
    // Le curseur : un petit point sur l'onde.
    final cx = (size.width * progress).clamp(4.0, size.width - 4);
    canvas.drawCircle(Offset(cx, size.height / 2), 5.5, Paint()..color = BookColors.terracotta);
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) => oldDelegate.progress != progress || oldDelegate.wave != wave;
}

/// Fenêtre d'enregistrement de la voix (5 minutes au plus), avec pause : une coupure
/// n'oblige plus à tout recommencer. Un petit déclic marque le début et la fin.
class VoiceRecorderDialog extends StatefulWidget {
  const VoiceRecorderDialog({super.key});

  @override
  State<VoiceRecorderDialog> createState() => _VoiceRecorderDialogState();
}

class _VoiceRecorderDialogState extends State<VoiceRecorderDialog> {
  static const _max = Duration(minutes: 5);
  final _recorder = AudioRecorder();
  final _watch = Stopwatch();
  final _levels = <int>[];
  Timer? _ticker;
  StreamSubscription<Amplitude>? _amplitude;
  bool _recording = false;
  bool _paused = false;
  String? _path;

  /// Format de l'enregistrement : M4A (AAC) sur le téléphone et Safari, WebM (Opus) sinon.
  bool _webm = false;

  @override
  void dispose() {
    _ticker?.cancel();
    _amplitude?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (kIsWeb) {
      // Site : on demande vraiment le micro au navigateur, et on dit quoi faire s'il est bloqué.
      switch (await requestWebMic()) {
        case 'refuse':
          showBookToast(tr('Le micro est bloqué pour ce site : touche le cadenas à côté de l\'adresse, puis Micro › Autoriser.'), error: true);
          return;
        case 'absent':
          showBookToast(tr('Aucun micro trouvé sur cet appareil.'), error: true);
          return;
        case 'indisponible':
          showBookToast(tr('Ce navigateur ne donne pas accès au micro. Ouvre le site dans Chrome ou Safari.'), error: true);
          return;
      }
    } else if (!await _recorder.hasPermission()) {
      showBookToast(tr('Autorise le micro pour enregistrer ta voix.'), error: true);
      return;
    }
    BookFeedback.play(BookSound.recOn);
    // Le déclic ne doit pas s'entendre dans l'enregistrement.
    await Future.delayed(const Duration(milliseconds: 220));
    if (kIsWeb) {
      // Navigateur : Opus dans un fichier WebM (l'AAC n'y est pas disponible partout).
      // Les téléphones Android savent le lire.
      _webm = await _recorder.isEncoderSupported(AudioEncoder.opus);
      _path = 'voix_${DateTime.now().millisecondsSinceEpoch}';
      await _recorder.start(
          RecordConfig(encoder: _webm ? AudioEncoder.opus : AudioEncoder.aacLc, bitRate: 48000, numChannels: 1),
          path: _path!);
    } else {
      final dir = await getTemporaryDirectory();
      _path = '${dir.path}/voix_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 48000, sampleRate: 22050, numChannels: 1), path: _path!);
    }
    _amplitude = _recorder.onAmplitudeChanged(const Duration(milliseconds: 120)).listen((a) {
      if (_paused) return;
      // dBFS (-60 silence … 0 fort) ramené entre 0 et 100.
      _levels.add((((a.current + 55) / 55).clamp(0.05, 1.0) * 100).round());
    });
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

  Future<void> _togglePause() async {
    if (_paused) {
      await _recorder.resume();
      _watch.start();
    } else {
      await _recorder.pause();
      _watch.stop();
    }
    BookFeedback.tap();
    setState(() => _paused = !_paused);
  }

  Future<void> _stop() async {
    _ticker?.cancel();
    await _amplitude?.cancel();
    _watch.stop();
    final path = await _recorder.stop() ?? _path;
    BookFeedback.play(BookSound.recOff);
    if (!mounted) return;
    if (path == null) {
      Navigator.pop(context);
      return;
    }
    // Site web : [path] est une adresse « blob: » qu'on relit dans le navigateur.
    final bytes = kIsWeb ? (await http.get(Uri.parse(path))).bodyBytes : await File(path).readAsBytes();
    if (!mounted) return;
    Navigator.pop(
      context,
      PendingMedia(
        bytes: bytes,
        kind: MediaKind.audio,
        extension: _webm ? 'webm' : 'm4a',
        contentType: _webm ? 'audio/webm' : 'audio/mp4',
        durationMs: _watch.elapsedMilliseconds,
        waveform: resampleWave(_levels, math.min(120, math.max(1, _levels.length))),
        localPath: path,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = _watch.elapsed;
    final recent = _levels.length > 28 ? _levels.sublist(_levels.length - 28) : _levels;
    return AlertDialog(
      title: Text(tr('Raconter à voix haute'), style: BookText.heading(size: 22)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            !_recording
                ? tr('Ta voix sera gardée avec la page : tes proches pourront l\'écouter.')
                : _paused
                    ? tr('En pause. Reprends quand tu veux.')
                    : tr('Raconte ton souvenir comme si tu parlais à tes petits-enfants.'),
            style: BookText.caption(size: 14.5),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 40,
            width: double.infinity,
            child: CustomPaint(painter: _WavePainter(recent.isEmpty ? List.filled(28, 6) : resampleWave(recent, 28), 1)),
          ),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(formatDuration(elapsed.inMilliseconds), style: BookText.number(size: 36, color: BookColors.leather)),
          ),
          Text(tr('5 minutes au plus'), style: BookText.caption(size: 12)),
        ],
      ),
      actions: [
        if (!_recording) TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Annuler'))),
        if (_recording)
          OutlinedButton.icon(
            onPressed: _togglePause,
            icon: Icon(_paused ? Icons.mic_rounded : Icons.pause_rounded),
            label: Text(_paused ? tr('Reprendre') : tr('Pause')),
          ),
        FilledButton.icon(
          onPressed: _recording ? _stop : _start,
          icon: Icon(_recording ? Icons.stop_rounded : Icons.mic_rounded),
          label: Text(_recording ? tr('Terminer') : tr('Commencer')),
          style: FilledButton.styleFrom(backgroundColor: _recording ? BookColors.seal : null),
        ),
      ],
    );
  }
}

/// Portraits des auteurs d'une page avec leurs badges : micro (en haut à gauche) si la personne
/// a mis un vocal, appareil photo (en haut à droite) si elle a mis des photos.
class MediaAvatarStack extends ConsumerWidget {
  const MediaAvatarStack({super.key, required this.people, required this.answers, this.size = 26});

  final List<Person> people;
  final List<Answer> answers;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final social = ref.watch(socialProvider).valueOrNull;
    final badges = <String, ({bool photo, bool voice})>{};
    if (social != null) {
      for (final answer in answers) {
        final media = social.mediaOf(answer.id);
        final photo = media.any((m) => m.kind == MediaKind.photo);
        final voice = media.any((m) => m.kind == MediaKind.audio);
        if (photo || voice) badges[answer.userId] = (photo: photo, voice: voice);
      }
    }
    return AvatarStack(people: people, size: size, badges: badges);
  }
}
