import 'package:flutter/material.dart';

import 'dev_launch.dart';
import 'ui/game_screen.dart';
import 'ui/home_screen.dart';

class StormboundApp extends StatelessWidget {
  const StormboundApp({super.key, this.launch});

  /// Opens straight into a prepared match instead of the home screen.
  final DevLaunch? launch;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF00695C), brightness: Brightness.dark);
    final launch = this.launch;
    return MaterialApp(
      title: 'Stormbound Isles',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF0A1A24),
        cardTheme: const CardThemeData(margin: EdgeInsets.symmetric(vertical: 4)),
      ),
      home: launch == null ? const HomeScreen() : _Launched(launch: launch),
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
  Widget build(BuildContext context) => GameScreen(setup: controller.setup, controller: controller);
}
