import 'package:flutter/material.dart';

import 'src/app.dart';
import 'src/dev_launch.dart';

void main() {
  final q = Uri.base.queryParameters;
  runApp(StormboundApp(
    launch: DevLaunch.fromUri(Uri.base),
    joinCode: q['join']?.toUpperCase(),
    name: q['name'],
  ));
}
