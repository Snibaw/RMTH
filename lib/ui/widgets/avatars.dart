import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import 'media.dart' show StoredImage;
import '../../core/i18n/i18n.dart';

class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, required this.person, this.size = 34, this.onTap});

  final Person person;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final avatar = Semantics(
      label: onTap == null ? person.displayName : null,
      image: person.avatarPath != null,
      excludeSemantics: true,
      child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.3, -0.4),
          colors: [Color.lerp(BookColors.person(person.id), Colors.white, 0.18)!, BookColors.person(person.id)],
        ),
        border: Border.all(color: BookColors.paperLight, width: size > 50 ? 3 : 1.8),
        boxShadow: [BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.18), blurRadius: 4, offset: const Offset(0, 1))],
      ),
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      child: person.avatarPath == null
          ? Text(
              initialOf(person.displayName),
              style: BookText.heading(size: size * 0.46, color: BookColors.paperLight),
              textScaler: TextScaler.noScaling,
            )
          // La photo est découpée en rond à l'intérieur de l'anneau : ses coins ne débordent plus dessus.
          : SizedBox.expand(
              child: ClipOval(child: StoredImage(key: ValueKey(person.avatarPath), path: person.avatarPath!)),
            ),
      ),
    );
    if (onTap == null) return avatar;
    return Semantics(
      button: true,
      label: person.displayName,
      child: GestureDetector(onTap: onTap, child: avatar),
    );
  }
}

/// Avatars superposés, avec « +N » au-delà de [max].
class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.people, this.max = 5, this.size = 30, this.badges = const {}});

  final List<Person> people;
  final int max;
  final double size;

  /// Petits badges par personne : micro en haut à gauche, appareil photo en haut à droite.
  final Map<String, ({bool photo, bool voice})> badges;

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) return const SizedBox.shrink();
    final visible = people.take(max).toList();
    final extra = people.length - visible.length;
    final count = visible.length + (extra > 0 ? 1 : 0);
    final hasBadges = visible.any((p) => badges[p.id] != null);
    // Avec des badges, les portraits s'écartent un peu pour que chaque badge reste lisible.
    final step = size * (hasBadges ? 1.12 : 0.68);
    final badge = size * 0.5;
    final lift = hasBadges ? badge * 0.45 : 0.0;
    final left = hasBadges ? badge * 0.35 : 0.0;

    Widget badgeIcon(IconData icon, String label) => Semantics(
          label: label,
          child: Container(
            width: badge,
            height: badge,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: BookColors.paperLight,
              border: Border.all(color: BookColors.inkSoft, width: 1),
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 2, offset: Offset(0, 1))],
            ),
            child: Icon(icon, size: badge * 0.66, color: BookColors.ink),
          ),
        );

    return SizedBox(
      width: left + size + step * (count - 1) + (hasBadges ? badge * 0.35 : 0),
      height: size + lift,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < visible.length; i++) ...[
            Positioned(left: left + i * step, top: lift, child: PersonAvatar(person: visible[i], size: size)),
            if (badges[visible[i].id]?.voice ?? false)
              Positioned(
                left: left + i * step - badge * 0.35,
                top: 0,
                child: badgeIcon(Icons.mic_rounded, tr('{0} a mis un vocal', [visible[i].displayName])),
              ),
            if (badges[visible[i].id]?.photo ?? false)
              Positioned(
                left: left + i * step + size - badge * 0.65,
                top: 0,
                child: badgeIcon(Icons.photo_camera_rounded, tr('{0} a mis des photos', [visible[i].displayName])),
              ),
          ],
          if (extra > 0)
            Positioned(
              left: left + visible.length * step,
              top: lift,
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: BookColors.inkSoft,
                  border: Border.all(color: BookColors.paperLight, width: 1.8),
                ),
                child: Text(
                  '+$extra',
                  style: BookText.body(size: size * 0.38, color: BookColors.paperLight).copyWith(fontWeight: FontWeight.w600),
                  textScaler: TextScaler.noScaling,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
