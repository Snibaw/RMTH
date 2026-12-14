
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../data/library.dart';
import '../../state/local_store.dart';
import '../../core/i18n/i18n.dart';
import '../../core/utils/formatters.dart';

class StampInfo {
  const StampInfo(this.id, this.icon, this.title, this.color, this.earned);

  final String id;
  final IconData icon;
  final String title;
  final Color color;
  final bool earned;
}

/// Les trois encres des timbres : sépia pour les premiers pas, bleue, puis dorée pour les plus durs.
abstract final class StampInk {
  static const sepia = Color(0xFFA9805E);
  static const blue = Color(0xFF5D84B0);
  static const gold = Color(0xFFC3936A);
  static const weekly = BookColors.seal;

  static String nameOf(Color c) => c == gold ? tr('Timbre doré !') : c == blue ? tr('Timbre à l\'encre bleue') : tr('Nouveau timbre');
}

List<StampInfo> stampsFor(Library library) {
  final me = library.me.id;
  final pages = library.myPagesCount;
  final streak = library.streakOf(me, DateTime.now());
  final chapters = library.categories.where((c) => library.isChapterComplete(c.id)).length;
  final words = library.wordsWrittenBy(me);
  return [
    // Encre sépia
    StampInfo('first', Icons.edit_rounded, tr('Premier souvenir'), StampInk.sepia, pages >= 1),
    StampInfo('ten', Icons.menu_book_rounded, tr('10 pages'), StampInk.sepia, pages >= 10),
    StampInfo('three', Icons.local_fire_department_outlined, tr('3 jours d\'affilée'), StampInk.sepia, streak >= 3),
    StampInfo('family', Icons.family_restroom_rounded, tr('Une famille'), StampInk.sepia, library.families.isNotEmpty),
    StampInfo('words', Icons.history_edu_rounded, tr('1 000 mots'), StampInk.sepia, words >= 1000),
    // Encre bleue
    StampInfo('fifty', Icons.auto_stories_outlined, tr('50 pages'), StampInk.blue, pages >= 50),
    StampInfo('week', Icons.local_fire_department_rounded, tr('7 jours d\'affilée'), StampInk.blue, streak >= 7),
    StampInfo('chapter', Icons.workspace_premium_outlined, tr('Chapitre terminé'), StampInk.blue, chapters >= 1),
    StampInfo('hundred', Icons.groups_2_outlined, tr('100 pages en famille'), StampInk.blue, library.answers.length >= 100),
    StampInfo('words5k', Icons.history_edu_rounded, tr('5 000 mots'), StampInk.blue, words >= 5000),
    // Encre dorée
    StampInfo('p150', Icons.auto_stories_rounded, tr('150 pages'), StampInk.gold, pages >= 150),
    StampInfo('month', Icons.whatshot_rounded, tr('30 jours d\'affilée'), StampInk.gold, streak >= 30),
    StampInfo('chapters3', Icons.military_tech_outlined, tr('3 chapitres terminés'), StampInk.gold, chapters >= 3),
    StampInfo('half', Icons.import_contacts_rounded, tr('La moitié du livre'), StampInk.gold, library.myProgress >= 0.5),
    StampInfo('words20k', Icons.draw_outlined, tr('20 000 mots'), StampInk.gold, words >= 20000),
    // Un timbre daté pour chaque question de la semaine à laquelle on a répondu
    for (final q in library.weeklyQuestionsAnsweredBy(me))
      StampInfo('weekly_${q.id}', Icons.event_note_rounded, tr('Semaine du {0}', [_weekLabel(q.availableFrom!)]), StampInk.weekly, true),
  ];
}

/// La question de la semaine a été posée le lundi d'avant son arrivée dans le chapitre.
String _weekLabel(DateTime availableFrom) {
  final d = DateTime(availableFrom.year, availableFrom.month, availableFrom.day - 7);
  return formatDayMonthShort(d);
}

/// Timbres gagnés mais jamais tamponnés à l'écran.
List<StampInfo> unseenStamps(Library library, Set<String> seen) =>
    stampsFor(library).where((s) => s.earned && !seen.contains('stamp_${s.id}')).toList();

/// Carnet de timbres : chaque badge gagné est un timbre postal ; les nouveaux sont tamponnés.
class StampBook extends ConsumerStatefulWidget {
  const StampBook({super.key, required this.library});

  final Library library;

  @override
  ConsumerState<StampBook> createState() => _StampBookState();
}

class _StampBookState extends ConsumerState<StampBook> {
  late final Set<String> _fresh;

  @override
  void initState() {
    super.initState();
    final store = ref.read(localStoreProvider);
    final earned = stampsFor(widget.library).where((s) => s.earned).map((s) => 'stamp_${s.id}').toSet();
    _fresh = earned.difference(store.stampsSeen);
    if (_fresh.isNotEmpty) {
      store.markStampsSeen(_fresh);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        BookFeedback.play(BookSound.stamp);
        BookFeedback.thump();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final stamps = stampsFor(widget.library);
    return Wrap(
      spacing: 12,
      runSpacing: 14,
      alignment: WrapAlignment.center,
      children: [
        for (var i = 0; i < stamps.length; i++)
          PostageStamp(info: stamps[i], fresh: _fresh.contains('stamp_${stamps[i].id}'), tilt: (i % 3 - 1) * 0.05),
      ],
    );
  }
}

/// Un timbre, avec ses dents. [scale] l'agrandit (timbre tamponné en grand).
class PostageStamp extends StatelessWidget {
  const PostageStamp({super.key, required this.info, this.fresh = false, this.tilt = 0, this.scale = 1});

  final StampInfo info;
  final bool fresh;
  final double tilt;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final stamp = Transform.rotate(
      angle: tilt,
      child: Opacity(
        opacity: info.earned ? 1 : 0.35,
        child: CustomPaint(
          painter: _PerforationPainter(),
          child: Container(
            width: 74 * scale,
            height: 88 * scale,
            padding: EdgeInsets.all(7 * scale),
            child: Container(
              decoration: BoxDecoration(
                color: info.earned ? Color.lerp(info.color, Colors.white, 0.55) : BookColors.paperShade,
                border: Border.all(color: info.earned ? info.color : BookColors.paperEdge, width: 1.2),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(info.earned ? info.icon : Icons.lock_outline_rounded, color: BookColors.deepen(info.color, 0.3), size: 24 * scale),
                  SizedBox(height: 4 * scale),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      info.title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      textScaler: TextScaler.noScaling,
                      style: BookText.label(size: 8.5 * scale, color: BookColors.deepen(info.color, 0.45)).copyWith(letterSpacing: 0.2),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!fresh || !BookMotion.full) return Semantics(label: info.title, child: stamp);
    // Le timbre vient d'être gagné : on le tamponne.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Transform.scale(
        scale: 1.8 - 0.8 * v,
        child: Opacity(opacity: v.clamp(0, 1), child: child),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          stamp,
          Transform.rotate(
            angle: -0.3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(border: Border.all(color: BookColors.seal.withValues(alpha: 0.7), width: 1.5)),
              child: Text(tr('NOUVEAU'), style: BookText.label(size: 9, color: BookColors.seal.withValues(alpha: 0.8))),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bord dentelé du timbre.
class _PerforationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paper = Paint()..color = const Color(0xFFFFFCF4);
    canvas.drawShadow(Path()..addRect(Offset.zero & size), Colors.black, 2, false);
    canvas.drawRect(Offset.zero & size, paper);
    final hole = Paint()..color = BookColors.paper;
    const r = 2.6;
    for (var x = r * 2; x < size.width - r; x += r * 3.2) {
      canvas.drawCircle(Offset(x, 0), r, hole);
      canvas.drawCircle(Offset(x, size.height), r, hole);
    }
    for (var y = r * 2; y < size.height - r; y += r * 3.2) {
      canvas.drawCircle(Offset(0, y), r, hole);
      canvas.drawCircle(Offset(size.width, y), r, hole);
    }
  }

  @override
  bool shouldRepaint(_PerforationPainter oldDelegate) => false;
}
