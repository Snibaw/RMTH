part of '../write_screen.dart';

// Morceaux de l'écran d'écriture : barres, choix écrit/voix, papier réglé, cachet.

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
            tooltip: tr('Fermer'),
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
                : Text(tr('Enregistrer')),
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
              voice ? Answer.toldAloudLabel : (words == 0 ? tr('Page blanche') : pluralize(words, 'mot')),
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
                    tooltip: tr('Annuler'),
                    onPressed: value.canUndo ? undo.undo : null,
                    icon: const Icon(Icons.undo_rounded),
                    color: BookColors.inkSoft,
                  ),
                  IconButton(
                    tooltip: tr('Rétablir'),
                    onPressed: value.canRedo ? undo.redo : null,
                    icon: const Icon(Icons.redo_rounded),
                    color: BookColors.inkSoft,
                  ),
                ],
              ),
            ),
          IconButton(
            tooltip: tr('Ajouter une photo'),
            onPressed: onPhoto,
            icon: const Icon(Icons.add_a_photo_outlined),
            color: BookColors.inkSoft,
          ),
          if (!voice)
            IconButton(
              tooltip: tr('Tout effacer'),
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
        tab(false, Icons.edit_outlined, tr('Écrire')),
        tab(true, Icons.mic_none_rounded, tr('Raconter à voix haute')),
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
              tr('Raconte ce souvenir avec ta voix, comme si tu parlais à tes petits-enfants.'),
              textAlign: TextAlign.center,
              style: BookText.prose(size: 17, color: BookColors.inkSoft),
            ),
            const SizedBox(height: 6),
            Text(
              tr('Tu peux faire une pause en cours de route. La page portera la mention « {0} ».', [Answer.toldAloudLabel]),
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
                label: tr('Nouvel enregistrement'),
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
                label: Text(has ? tr('Recommencer') : tr('Commencer à raconter')),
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
                  label: Text(saved != null ? tr('Garder l\'ancien') : tr('Effacer')),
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
          hintText: tr('Raconte ce souvenir comme tu le raconterais à voix haute…'),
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
                        Text(tr('SCELLÉ'), style: BookText.label(size: 10, color: Colors.white)),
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

/// Bord dentelé de la page qu'on arrache : les dents se creusent à mesure qu'elle se déchire.
class _TornEdgeClipper extends CustomClipper<Path> {
  _TornEdgeClipper(this.t);

  final double t;

  @override
  Path getClip(Size size) {
    final path = Path()..moveTo(0, 0);
    const teeth = 22;
    for (var i = 0; i <= teeth; i++) {
      path.lineTo(size.width * i / teeth, (i.isEven ? 0 : 14) * t);
    }
    path
      ..lineTo(size.width, size.height * 2)
      ..lineTo(0, size.height * 2)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(_TornEdgeClipper oldClipper) => oldClipper.t != t;
}

/// Liste des proches qui s'ouvre au-dessus du clavier quand on tape « @ » dans la page.
class _MentionSuggestions extends StatelessWidget {
  const _MentionSuggestions({required this.people, required this.onPick});

  final List<Person> people;
  final ValueChanged<Person> onPick;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 160),
      alignment: Alignment.bottomCenter,
      child: people.isEmpty
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              decoration: BoxDecoration(
                color: BookColors.paperLight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: BookColors.inkSoft.withValues(alpha: 0.25)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8, offset: const Offset(0, -2))],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final p in people)
                    InkWell(
                      onTap: () => onPick(p),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            PersonAvatar(person: p, size: 28),
                            const SizedBox(width: 10),
                            Expanded(child: Text(p.displayName, style: BookText.body(size: 16))),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
