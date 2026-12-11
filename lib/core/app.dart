import 'package:flutter/material.dart';

import '../data/datasources/net_session.dart';
import '../presentation/ui/game_screen.dart';
import '../presentation/ui/online_screen.dart';
import '../isles_ui/online_play.dart';
import '../isles_ui/start_screen.dart';
import 'dev_launch.dart';
import 'prefs.dart';

class StormboundApp extends StatelessWidget {
  const StormboundApp({super.key, this.launch, this.isles, this.joinCode, this.roomCode, this.name});

  final DevLaunch? launch;
  final IslesLaunch? isles;
  final String? joinCode;

  /// A new-game online room from an invite link (`?room=CODE`).
  final String? roomCode;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF00695C), brightness: Brightness.dark);
    final launch = this.launch;
    final saved = SavedSeat.tryParse(Prefs.onlineSeat.value);
    final resume = joinCode != null && saved != null && saved.fresh && saved.code == joinCode!.trim().toUpperCase()
        ? saved
        : null;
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
          : launch != null
          ? _Launched(launch: launch)
          : roomCode != null
          ? _WithHome(child: OnlinePlayScreen(joinCode: roomCode))
          : joinCode != null
          ? OnlineScreen(
              joinCode: joinCode,
              resume: resume,
              name: name ?? Prefs.name.value.trim(),
              autoJoin: name != null || Prefs.name.value.trim().isNotEmpty,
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

class _Launched extends StatefulWidget {
  const _Launched({required this.launch});

  final DevLaunch launch;

  @override
  State<_Launched> createState() => _LaunchedState();
}

class _LaunchedState extends State<_Launched> {
  late final controller = widget.launch.controller();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GameScreen(session: controller);
}
