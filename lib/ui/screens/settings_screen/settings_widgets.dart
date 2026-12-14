part of '../settings_screen.dart';

// Petits éléments des réglages : sections, lignes, interrupteurs, taille du texte.

class _Section extends StatelessWidget {
  const _Section(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      OrnamentDivider(label: label, padding: const EdgeInsets.only(top: 26, bottom: 12));
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, this.subtitle, this.onTap, this.destructive = false});

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? BookColors.seal : BookColors.ink;
    return _Row(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: destructive ? BookColors.seal : BookColors.leather, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: BookText.body(size: 16.5, color: onTap == null ? BookColors.inkFaint : color)),
                  if (subtitle != null) Text(subtitle!, style: BookText.caption(size: 13.5)),
                ],
              ),
            ),
            if (onTap != null) const Icon(Icons.chevron_right_rounded, color: BookColors.inkFaint),
          ],
        ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({required this.title, required this.value, required this.onChanged, this.subtitle});

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return _Row(
        padding: const EdgeInsets.fromLTRB(4, 8, 0, 8),
        onTap: () => onChanged(!value),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: BookText.body(size: 16.5)),
                  if (subtitle != null) Text(subtitle!, style: BookText.caption(size: 13.5)),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: BookColors.paperLight,
              activeTrackColor: BookColors.sage,
            ),
          ],
        ),
    );
  }
}

/// Une ligne de réglage, posée directement sur la page, séparée par un trait fin.
class _Row extends StatelessWidget {
  const _Row({required this.child, required this.padding, this.onTap});

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: padding,
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: BookColors.line, width: 0.8))),
        child: child,
      ),
    );
  }
}

class _Choice<T> extends StatelessWidget {
  const _Choice({required this.title, required this.value, required this.options, required this.onChanged});

  final String title;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: BookText.body(size: 16.5)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in options.entries)
                _Pill(label: entry.value, selected: entry.key == value, onTap: () => onChanged(entry.key)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    const accent = BookColors.terracotta;
    return Material(
      color: selected ? accent.withValues(alpha: 0.85) : BookColors.paperLight,
      shape: StadiumBorder(side: BorderSide(color: selected ? accent : BookColors.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Text(
            label,
            style: BookText.label(size: 13, color: selected ? Colors.white : BookColors.inkSoft).copyWith(letterSpacing: 0.4),
          ),
        ),
      ),
    );
  }
}

/// Curseur de taille du texte, avec un aperçu de page.
class _TextSizeCard extends StatelessWidget {
  const _TextSizeCard({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(tr('Taille du texte'), style: BookText.body(size: 16.5))),
              Text('${(value * 100).round()} %', style: BookText.label(size: 13, color: BookColors.leather)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tr('Il était une fois, dans la cuisine de grand-mère, une odeur de confiture qui flottait jusqu\'au jardin…'),
            style: BookText.prose(size: 16.5),
          ),
          Row(
            children: [
              Text('A', style: BookText.body(size: 14, color: BookColors.inkSoft)),
              Expanded(
                child: Slider(
                  value: value,
                  min: 0.9,
                  max: 1.5,
                  divisions: 12,
                  activeColor: BookColors.terracotta,
                  inactiveColor: BookColors.line,
                  onChanged: onChanged,
                ),
              ),
              Text('A', style: BookText.body(size: 22, color: BookColors.inkSoft)),
            ],
          ),
        ],
      ),
    );
  }
}
