import 'package:flutter/material.dart';

import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import 'media.dart' show StoredImage;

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
  const AvatarStack({super.key, required this.people, this.max = 5, this.size = 30});

  final List<Person> people;
  final int max;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) return const SizedBox.shrink();
    final visible = people.take(max).toList();
    final extra = people.length - visible.length;
    final count = visible.length + (extra > 0 ? 1 : 0);
    final step = size * 0.68;

    return SizedBox(
      width: size + step * (count - 1),
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < visible.length; i++)
            Positioned(left: i * step, child: PersonAvatar(person: visible[i], size: size)),
          if (extra > 0)
            Positioned(
              left: visible.length * step,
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
