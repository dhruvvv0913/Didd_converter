import 'package:flutter/material.dart';

import 'core/app.dart';
import 'core/prefs.dart';
import 'isles_ui/start_screen.dart';
import 'presentation/ui/sounds.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Prefs.load();
  SoundFx.enable();
  runApp(StormboundApp(
    isles: IslesLaunch.fromUri(Uri.base),
    roomCode: Uri.base.queryParameters['room']?.toUpperCase(),
  ));
}
