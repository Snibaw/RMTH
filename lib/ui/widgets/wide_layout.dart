import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

/// Site web sur un grand écran (ordinateur) : les marque-pages passent sur le côté
/// et les pages gardent une largeur de lecture. Le téléphone et la tablette ne changent pas.
const wideLayoutMinWidth = 900.0;

bool isWideLayout(BuildContext context) => kIsWeb && MediaQuery.sizeOf(context).width >= wideLayoutMinWidth;

/// Garde [child] à une largeur de page de livre, centrée, sur un grand écran du site web.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child, this.maxWidth = 820});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    if (!isWideLayout(context)) return child;
    return Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child));
  }
}
