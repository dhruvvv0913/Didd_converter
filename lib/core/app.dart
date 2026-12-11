import 'package:flutter/material.dart';

import '../isles_ui/online_play.dart';
import '../isles_ui/start_screen.dart';

class StormboundApp extends StatelessWidget {
  const StormboundApp({super.key, this.isles, this.roomCode});

  final IslesLaunch? isles;

  /// A new-game online room from an invite link (`?room=CODE`).
  final String? roomCode;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF00695C), brightness: Brightness.dark);
    return MaterialApp(
      title: 'Stormbound Isles',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Roboto',
        colorScheme: scheme,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF0A1A24),
        cardTheme: const CardThemeData(margin: EdgeInsets.symmetric(vertical: 4)),
      ),
      home: isles != null
          ? isles!.screen()
          : roomCode != null
          ? _WithHome(
              child: OnlinePlayScreen(go: OnlineGo.join, code: roomCode),
            )
          : const IslesHomeScreen(),
    );
  }
}

/// Opens [child] on top of the home screen, so its back button leads home.
class _WithHome extends StatefulWidget {
  const _WithHome({required this.child});
  final Widget child;

  @override
  State<_WithHome> createState() => _WithHomeState();
}

class _WithHomeState extends State<_WithHome> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => widget.child));
    });
  }

  @override
  Widget build(BuildContext context) => const IslesHomeScreen();
}
