import 'dart:io';

import 'package:stormbound_server/server.dart';

/// dart run bin/server.dart [--port 8080] [--web ../client/build/web] [--save matches | --no-save]
///                           [--state FILE | --no-state]
///
/// PORT in the environment wins over --port (most hosts set it). Live rooms are kept in
/// `<save dir>/live_rooms.json` (or --state FILE) and come back after a restart.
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

  final saveDir = args.contains('--no-save') ? null : (option('save') ?? Platform.environment['SAVE_DIR'] ?? 'matches');
  final lobby = Lobby(onMatchFinished: saveDir == null ? null : saveReplaysTo(saveDir));
  final statePath = args.contains('--no-state')
      ? null
      : option('state') ?? Platform.environment['STATE_FILE'] ?? (saveDir == null ? null : '$saveDir/live_rooms.json');
  if (statePath != null) {
    final store = RoomStore(lobby, statePath);
    final restored = store.load();
    if (restored > 0) stdout.writeln('Restored $restored room${restored == 1 ? '' : 's'} from $statePath.');
    store.start();
    void saveAndExit(ProcessSignal _) {
      store.save();
      exit(0);
    }

    // Ctrl+C here; hosts and Docker stop a server with SIGTERM (which Windows cannot watch).
    ProcessSignal.sigint.watch().listen(saveAndExit);
    if (!Platform.isWindows) ProcessSignal.sigterm.watch().listen(saveAndExit);
  }
  startTicking(lobby);
  final server = await serveLobby(lobby, port: port, webDir: webDir, logRequests: true);
  stdout.writeln('Stormbound Isles server on http://${server.address.host}:${server.port}'
      '${webDir == null ? '' : ' (serving the web app)'}; game socket at /ws'
      '${saveDir == null ? '' : '; finished matches saved in $saveDir/'}');
}
