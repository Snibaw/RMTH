import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';

/// Ligne de réglage posée sur la page, séparée par un trait fin (icône, titre, sous-titre, chevron).
class BookTile extends StatelessWidget {
  const BookTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.destructive = false,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool destructive;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? BookColors.seal : BookColors.ink;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: BookColors.line, width: 0.8))),
        child: Row(
          children: [
            Icon(icon, color: destructive ? BookColors.seal : BookColors.leather, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: BookText.body(size: 16.5, color: onTap == null ? BookColors.inkFaint : color)),
                  if (subtitle != null) Text(subtitle!, maxLines: 3, overflow: TextOverflow.ellipsis, style: BookText.caption(size: 13.5)),
                ],
              ),
            ),
            if (trailing != null) trailing! else if (onTap != null) const Icon(Icons.chevron_right_rounded, color: BookColors.inkFaint),
          ],
        ),
      ),
    );
  }
}

/// Interrupteur sur la page, même présentation que [BookTile].
class BookSwitch extends StatelessWidget {
  const BookSwitch({super.key, required this.title, required this.value, required this.onChanged, this.subtitle});

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 8, 0, 8),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: BookColors.line, width: 0.8))),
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
      ),
    );
  }
}

/// Liste de choix en feuille du bas ; renvoie la valeur choisie.
Future<T?> showBookChoice<T>(
  BuildContext context, {
  required String title,
  required List<(T, String, String?)> options,
  T? selected,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: BookColors.paperLight,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 12),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
              child: Text(title, style: BookText.heading(size: 20)),
            ),
            for (final (value, label, subtitle) in options)
              ListTile(
                leading: Icon(
                  value == selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: value == selected ? BookColors.terracotta : BookColors.inkFaint,
                ),
                title: Text(label, style: BookText.body()),
                subtitle: subtitle == null ? null : Text(subtitle, style: BookText.caption(size: 13.5)),
                onTap: () => Navigator.pop(context, value),
              ),
          ],
        ),
      ),
    ),
  );
}
