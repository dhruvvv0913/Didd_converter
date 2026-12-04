import 'package:flutter/material.dart';

import 'dev_launch.dart';
import 'net_session.dart';
import 'prefs.dart';
import 'ui/game_screen.dart';
import 'ui/home_screen.dart';
import 'ui/online_screen.dart';

class StormboundApp extends StatelessWidget {
  const StormboundApp({super.key, this.launch, this.joinCode, this.name});

  /// Opens straight into a prepared match instead of the home screen.
  final DevLaunch? launch;

  /// Opened from a join link (`?join=ABCD&name=...`).
  final String? joinCode;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF00695C), brightness: Brightness.dark);
    final launch = this.launch;
    // A reloaded join link (mobile browsers reload tabs left in the background): take back the
    // seat this device already holds in that room instead of joining as somebody new.
    final saved = SavedSeat.tryParse(Prefs.onlineSeat.value);
    final resume = joinCode != null && saved != null && saved.fresh && saved.code == joinCode!.trim().toUpperCase() ? saved : null;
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
      home: launch != null
          ? _Launched(launch: launch)
          : joinCode != null
              ? OnlineScreen(
                  joinCode: joinCode,
                  resume: resume,
                  name: name ?? Prefs.name.value.trim(),
                  // Join at once only if we know who this is; otherwise ask for a name first.
                  autoJoin: name != null || Prefs.name.value.trim().isNotEmpty,
                )
              : const HomeScreen(),
    );
  }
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
