import 'package:flutter/material.dart';

import 'src/app.dart';
import 'src/dev_launch.dart';
import 'src/prefs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Prefs.load();
  final q = Uri.base.queryParameters;
  runApp(StormboundApp(
    launch: DevLaunch.fromUri(Uri.base),
    joinCode: q['join']?.toUpperCase(),
    name: q['name'],
  ));
}
