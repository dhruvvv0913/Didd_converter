import 'dart:async';

import 'package:flutter/material.dart';

import 'core/app.dart';
import 'core/dev_launch.dart';
import 'core/prefs.dart';
import 'isles_ui/art.dart';
import 'isles_ui/start_screen.dart';
import 'presentation/ui/sounds.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Prefs.load();
  SoundFx.enable();
  // the board's rendered art loads in the background; the flat board shows until it is ready
  unawaited(IslesArt.instance.load());
  final q = Uri.base.queryParameters;
  runApp(StormboundApp(
    launch: DevLaunch.fromUri(Uri.base),
    isles: IslesLaunch.fromUri(Uri.base),
    joinCode: q['join']?.toUpperCase(),
    roomCode: q['room']?.toUpperCase(),
    name: q['name'],
  ));
}
