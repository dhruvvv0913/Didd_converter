import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../core/game_core.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_static/shelf_static.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'room.dart';

export 'room.dart';

/// All rooms on this server.
class Lobby {
  Lobby({
    DateTime Function()? now,
    math.Random? random,
    this.maxRooms = 500,
    this.onMatchFinished,
    this.messagesPerSecond = Connection.refillPerSecond,
  })
      : now = now ?? DateTime.now,
        _random = random ?? math.Random.secure();

  /// Called when any match ends (the server saves the replay).
  final void Function(Room room, Replay replay)? onMatchFinished;

  final DateTime Function() now;
  final math.Random _random;
  final int maxRooms;

  /// Steady message rate each connection may keep up (tests with fast bots raise it).
  final int messagesPerSecond;
  final Map<String, Room> rooms = {};

  /// Rooms nobody is connected to are kept this long (so a whole table can reconnect).
  static const abandonedLifetime = Duration(minutes: 10);

  Room create({required int players, int? seed, String timers = 'normal', int rounds = Rules.defaultRounds}) {
    if (players < Rules.minPlayers || players > Rules.maxPlayers) {
      throw RoomException('A match needs ${Rules.minPlayers} to ${Rules.maxPlayers} players.');
    }
    if (!Rules.roundOptions.contains(rounds)) {
      throw RoomException('A match lasts ${Rules.roundOptions.join(', ')} rounds.');
    }
    if (rooms.length >= maxRooms) throw RoomException('The server is full. Try again later.');
    final preset = Protocol.timerPresets[timers] ?? Protocol.timerPresets['normal']!;
    String code;
    do {
      code = [
        for (var i = 0; i < Protocol.codeLength; i++) Protocol.codeAlphabet[_random.nextInt(Protocol.codeAlphabet.length)],
      ].join();
    } while (rooms.containsKey(code));
    final room = Room(
      code: code,
      size: players,
      seed: seed ?? _random.nextInt(1 << 31),
      timers: preset,
      rounds: rounds,
      now: now,
      random: _random,
      onFinished: onMatchFinished,
    );
    rooms[code] = room;
    return room;
  }

  Room? find(String code) => rooms[code.trim().toUpperCase()];

  /// Every room, for [restore] after a restart.
  Map<String, Object?> snapshot() => {
        'version': 1,
        'protocol': Protocol.version,
        'savedAt': now().toIso8601String(),
        'rooms': [for (final r in rooms.values) r.toSnapshot()],
      };

  /// Brings back the rooms of a [snapshot]. Returns how many came back; a room that cannot be
  /// rebuilt (from an incompatible version, say) is skipped.
  int restore(Map<String, dynamic> snapshot) {
    if (snapshot['version'] != 1 || snapshot['protocol'] != Protocol.version) return 0;
    var restored = 0;
    for (final j in (snapshot['rooms'] as List).cast<Map<String, dynamic>>()) {
      try {
        final room = Room.fromSnapshot(j, now: now, random: _random, onFinished: onMatchFinished);
        if (rooms.containsKey(room.code)) continue;
        rooms[room.code] = room;
        room.resume();
        restored++;
      } on Object catch (e) {
        stderr.writeln('Could not restore room ${j['code']}: $e');
      }
    }
    return restored;
  }

  void tick() {
    final t = now();
    rooms.removeWhere(
      (_, r) =>
          // A lobby everyone left can never fill again: nobody holds a seat to come back to.
          (!r.started && r.members.isEmpty) ||
          (r.abandoned && t.difference(r.lastActivity) > abandonedLifetime),
    );
    for (final r in rooms.values) {
      r.tick();
    }
  }
}

/// One WebSocket client: parses its messages and forwards them to its room.
///
/// Guards the server against a misbehaving client: oversized messages are refused, messages
/// beyond a steady rate are dropped (and a client that keeps flooding is disconnected), and
/// one connection can create only a few rooms.
class Connection implements ClientLink {
  Connection(this.lobby, this._send, {void Function()? close}) : _close = close {
    _lastRefill = lobby.now();
  }

  /// Longest message accepted. The biggest real one (a full set of Act orders) is far smaller.
  static const int maxMessageLength = 16 * 1024;

  /// Messages a client may send in a burst, and how many it earns back per second.
  static const int burst = 40;
  static const int refillPerSecond = 10;

  /// Dropped messages after which the connection is closed.
  static const int floodLimit = 200;

  /// Rooms one connection may create.
  static const int maxRoomsCreated = 10;

  final Lobby lobby;
  final void Function(String text) _send;
  final void Function()? _close;
  Room? room;
  Member? member;

  double _tokens = burst.toDouble();
  late DateTime _lastRefill;
  int _dropped = 0;
  int _roomsCreated = 0;
  bool closed = false;

  @override
  void send(Map<String, Object?> message) => _send(jsonEncode(message));

  void error(String message) => send({'type': 'error', 'message': message});

  void onText(String text) {
    if (closed) return;
    if (!_allow()) return;
    if (text.length > maxMessageLength) {
      error('That message is too long.');
      return;
    }
    final Map<String, dynamic> msg;
    try {
      msg = jsonDecode(text) as Map<String, dynamic>;
    } on Object {
      error('Bad message.');
      return;
    }
    try {
      _handle(msg);
    } on RoomException catch (e) {
      error(e.message);
    } on Object catch (e) {
      error('Bad message: $e');
    }
  }

  /// Token bucket: true if this message may be handled.
  bool _allow() {
    final t = lobby.now();
    final seconds = t.difference(_lastRefill).inMicroseconds / Duration.microsecondsPerSecond;
    _lastRefill = t;
    _tokens = math.min(burst.toDouble(), _tokens + seconds * lobby.messagesPerSecond);
    if (_tokens >= 1) {
      _tokens -= 1;
      return true;
    }
    if (++_dropped >= floodLimit) {
      closed = true;
      error('Too many messages. Disconnected.');
      _close?.call();
    } else if (_dropped % 20 == 1) {
      error('Slow down a little.');
    }
    return false;
  }

  void _handle(Map<String, dynamic> msg) {
    final type = msg['type'];
    if (type == 'ping') {
      send({'type': 'pong'});
      return;
    }
    if (type == 'create' || type == 'join' || type == 'rejoin') {
      if (member != null) throw RoomException('You are already in a room.');
      final version = msg['protocol'];
      if (version != null && version != Protocol.version) {
        throw RoomException('The game has been updated. Reload the page (or update the app) to play.');
      }
      final name = (msg['name'] as String?) ?? 'Player';
      switch (type) {
        case 'create':
          if (_roomsCreated >= maxRoomsCreated) throw RoomException('You have created too many rooms.');
          _roomsCreated++;
          final r = lobby.create(
            players: msg['players'] as int? ?? 4,
            seed: msg['seed'] as int?,
            timers: msg['timers'] as String? ?? 'normal',
            rounds: msg['rounds'] as int? ?? Rules.defaultRounds,
          );
          room = r;
          member = r.join(name, this);
        case 'join':
          final r = lobby.find(msg['code'] as String? ?? '');
          if (r == null) throw RoomException('No room with that code.');
          member = r.join(name, this);
          room = r;
        default:
          final r = lobby.find(msg['code'] as String? ?? '');
          final m = r?.rejoin(msg['token'] as String? ?? '', this);
          if (r == null || m == null) throw RoomException('That seat is no longer available.');
          room = r;
          member = m;
      }
      return;
    }
    final r = room;
    final m = member;
    if (r == null || m == null) throw RoomException('Join a room first.');
    switch (type) {
      case 'start':
        r.start(m);
      case 'action':
        r.action(m, (msg['action'] as Map).cast<String, dynamic>());
      case 'finishForecast':
        r.finishForecast(m);
      case 'resync':
        r.resync(m);
      case 'restart':
        r.restart(m);
      case 'chat':
        r.chat(m, msg['text'] as String? ?? '', to: msg['to'] as int?);
      case 'leave':
        r.leave(m);
        room = null;
        member = null;
      default:
        throw RoomException('Unknown message type: $type');
    }
  }

  void onClosed() {
    final r = room;
    final m = member;
    if (r != null && m != null) r.disconnect(m, this);
  }
}

/// The HTTP handler: `/ws` for the game, `/health` for monitors, and optionally the
/// Flutter web build at `/` so one process serves everything.
Handler createHandler(Lobby lobby, {String? webDir}) {
  final ws = webSocketHandler((WebSocketChannel channel, String? protocol) {
    final conn = Connection(lobby, (text) => channel.sink.add(text), close: () => unawaited(channel.sink.close()));
    channel.stream.listen(
      (data) {
        if (data is String) conn.onText(data);
      },
      onDone: conn.onClosed,
      onError: (Object _) => conn.onClosed(),
      cancelOnError: true,
    );
  }, pingInterval: const Duration(seconds: 20));

  final statics = webDir == null ? null : createStaticHandler(webDir, defaultDocument: 'index.html');

  return (Request request) {
    final path = request.url.path;
    if (path == 'ws') return ws(request);
    if (path == 'health') {
      return Response.ok(
        jsonEncode({'ok': true, 'rooms': lobby.rooms.length, 'protocol': Protocol.version}),
        headers: {'content-type': 'application/json'},
      );
    }
    if (statics != null) {
      // Revalidate on every load (a cheap 304 when unchanged) so players never run an old app.
      final gzip = request.headers['accept-encoding']?.contains('gzip') ?? false;
      return Future.sync(() => statics(request)).then((r) => r.change(headers: {
            'cache-control': 'no-cache',
            // dart:io compresses only responses without a set length (see serveLobby).
            if (gzip && r.statusCode == 200 && _compressible.hasMatch(path)) 'content-length': null,
          }));
    }
    return Response.ok('Stormbound Isles server. Connect a client to /ws.');
  };
}

/// Text-like files worth gzipping (images and woff2 fonts are compressed already).
final _compressible = RegExp(r'(\.(js|mjs|wasm|html|json|css|txt|ttf|otf|frag)|^)$');

/// Keeps the live rooms in a file, so a restarted server (closed by accident, redeployed,
/// crashed) brings them back and players' apps reconnect into the same matches.
class RoomStore {
  RoomStore(this.lobby, this.path);

  final Lobby lobby;
  final String path;
  String _saved = '';

  /// Restores the rooms saved in [path]; returns how many came back.
  int load() {
    final file = File(path);
    if (!file.existsSync()) return 0;
    try {
      final restored = lobby.restore(jsonDecode(file.readAsStringSync()) as Map<String, dynamic>);
      _saved = _roomsJson();
      return restored;
    } on Object catch (e) {
      stderr.writeln('Could not read saved rooms from $path: $e');
      return 0;
    }
  }

  String _roomsJson() => jsonEncode(lobby.snapshot()['rooms']);

  /// Writes the rooms if anything changed since the last save. The file is replaced in one
  /// step, so a crash mid-write cannot leave half a file.
  void save() {
    final rooms = _roomsJson();
    if (rooms == _saved) return;
    final file = File(path);
    file.parent.createSync(recursive: true);
    final tmp = File('$path.tmp')..writeAsStringSync(jsonEncode(lobby.snapshot()));
    tmp.renameSync(file.path);
    _saved = rooms;
  }

  /// Saves every [every] until the returned timer is cancelled.
  Timer start({Duration every = const Duration(seconds: 10)}) => Timer.periodic(every, (_) => save());
}

/// Runs [Lobby.tick] once a second until the returned timer is cancelled.
Timer startTicking(Lobby lobby) => Timer.periodic(const Duration(seconds: 1), (_) => lobby.tick());

/// Starts serving [lobby] on [port] (0 picks a free one). Log requests with [logRequests].
Future<HttpServer> serveLobby(
  Lobby lobby, {
  int port = 8080,
  Object? address,
  String? webDir,
  bool logRequests = false,
}) async {
  var pipeline = const Pipeline();
  if (logRequests) pipeline = pipeline.addMiddleware(_logRequests());
  final handler = pipeline.addHandler(createHandler(lobby, webDir: webDir));
  final server = await io.serve(handler, address ?? InternetAddress.anyIPv4, port);
  // Gzip for browsers that accept it: the web app is about 8 MB raw (engine + game code) and
  // roughly a third of that compressed, which matters for phones on mobile data.
  server.autoCompress = true;
  return server;
}

Middleware _logRequests() => logRequests();

/// Saves each finished match as `<dir>/<date>_<room>.json`, a replay the simulator can re-run.
void Function(Room, Replay) saveReplaysTo(String dir) => (room, replay) {
      try {
        final folder = Directory(dir)..createSync(recursive: true);
        final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(RegExp('[:.]'), '-');
        File('${folder.path}/${stamp}_${room.code}.json').writeAsStringSync(replay.encode());
      } on Object catch (e) {
        stderr.writeln('Could not save the replay of room ${room.code}: $e');
      }
    };
