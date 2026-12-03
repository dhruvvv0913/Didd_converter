import 'package:flutter/material.dart';

import 'src/app.dart';
import 'src/dev_launch.dart';

void main() => runApp(StormboundApp(launch: DevLaunch.fromUri(Uri.base)));
