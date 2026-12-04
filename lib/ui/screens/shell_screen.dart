import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/book_theme.dart';
import '../widgets/bookmark_ribbons.dart';

class ShellScreen extends StatelessWidget {
  const ShellScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BookColors.leather,
      body: navigationShell,
      bottomNavigationBar: BookmarkRibbons(
        currentIndex: navigationShell.currentIndex,
        // Toucher le marque-page actif revient au début de la section.
        onSelected: (index) => navigationShell.goBranch(index, initialLocation: index == navigationShell.currentIndex),
      ),
    );
  }
}
