import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/book_tabs.dart';

class ShellScreen extends StatelessWidget {
  const ShellScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BookTabs.background,
      body: navigationShell,
      bottomNavigationBar: BookTabs(
        currentIndex: navigationShell.currentIndex,
        // Toucher l'onglet actif revient au début de la section.
        onSelected: (index) => navigationShell.goBranch(index, initialLocation: index == navigationShell.currentIndex),
      ),
    );
  }
}
