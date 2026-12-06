import 'dart:io';

import 'package:stormbound_client/server/server.dart';

Future<void> main(List<String> args) async {
  String? option(String name) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final portText = Platform.environment['PORT'] ?? option('port') ?? '8080';
  final port = int.tryParse(portText) ?? 8080;
  final webDir = option('web');

  final bool saveState;
  if (args.contains('--no-save')) {
    saveState = false;
  } else if (args.contains('--save')) {
    saveState = true;
  } else {
    saveState = true;
  }

  String? stateFile = option('state');
  if (stateFile == null && saveState) {
    final dir = option('save') ?? 'matches';
    await Directory(dir).create(recursive: true);
    stateFile = '$dir/live_rooms.json';
  } else if (args.contains('--no-state')) {
    stateFile = null;
  }

  final lobby = Lobby();
  final store = stateFile != null ? RoomStore(lobby, stateFile) : null;

  if (store != null) {
    final count = store.load();
    if (count > 0) {
      stdout.writeln('Restored $count live rooms from $stateFile');
    }
  }

  final server = await serveLobby(lobby, port: port, webDir: webDir);
  stdout.writeln('Stormbound Isles server listening on http://localhost:${server.port}');
  if (webDir != null) stdout.writeln('Serving web client from $webDir');

  final ticker = startTicking(lobby);

  ProcessSignal.sigint.watch().listen((_) async {
    ticker.cancel();
    store?.save();
    await server.close(force: true);
    exit(0);
  });
}
