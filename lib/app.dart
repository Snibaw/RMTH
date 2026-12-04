import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/router/keys.dart';
import 'core/theme/book_theme.dart';
import 'state/providers.dart';
import 'ui/widgets/book_dialogs.dart';

class RmthApp extends ConsumerStatefulWidget {
  const RmthApp({super.key});

  @override
  ConsumerState<RmthApp> createState() => _RmthAppState();
}

class _RmthAppState extends ConsumerState<RmthApp> {
  bool _offlineDialogOpen = false;

  Future<void> _showOfflineDialog() async {
    if (_offlineDialogOpen) return;
    final context = rootNavigatorKey.currentContext;
    if (context == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showOfflineDialog());
      return;
    }
    _offlineDialogOpen = true;
    final retry = await showOfflineDialog(context);
    _offlineDialogOpen = false;
    if (retry && mounted) retryEverything(ref);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(networkErrorProvider, (previous, next) => _showOfflineDialog());

    return MaterialApp.router(
      title: 'Raconte-moi ton histoire',
      debugShowCheckedModeBanner: false,
      theme: BookTheme.light(),
      routerConfig: appRouter,
      scaffoldMessengerKey: scaffoldMessengerKey,
    );
  }
}
