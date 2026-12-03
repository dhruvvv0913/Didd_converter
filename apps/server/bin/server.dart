import 'dart:io';

import 'package:stormbound_server/server.dart';

/// dart run bin/server.dart [--port 8080] [--web ../client/build/web]
///
/// PORT in the environment wins over --port (most hosts set it).
Future<void> main(List<String> args) async {
  String? option(String name) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? int.tryParse(option('port') ?? '') ?? 8080;
  final webDir = option('web') ?? Platform.environment['WEB_DIR'];
  if (webDir != null && !Directory(webDir).existsSync()) {
    stderr.writeln('No web build at $webDir (run flutter build web in apps/client first).');
    exit(64);
  }

  final lobby = Lobby();
  startTicking(lobby);
  final server = await serveLobby(lobby, port: port, webDir: webDir, logRequests: true);
  stdout.writeln('Stormbound Isles server on http://${server.address.host}:${server.port}'
      '${webDir == null ? '' : ' (serving the web app)'}; game socket at /ws');
}
