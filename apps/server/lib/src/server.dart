import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:game_core/game_core.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_static/shelf_static.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'room.dart';

/// All rooms on this server.
class Lobby {
  Lobby({DateTime Function()? now, math.Random? random, this.maxRooms = 500, this.onMatchFinished})
      : now = now ?? DateTime.now,
        _random = random ?? math.Random.secure();

  /// Called when any match ends (the server saves the replay).
  final void Function(Room room, Replay replay)? onMatchFinished;

  final DateTime Function() now;
  final math.Random _random;
  final int maxRooms;
  final Map<String, Room> rooms = {};

  /// Rooms nobody is connected to are kept this long (so a whole table can reconnect).
  static const abandonedLifetime = Duration(minutes: 10);

  Room create({required int players, int? seed, String timers = 'normal'}) {
    if (players < Rules.minPlayers || players > Rules.maxPlayers) {
      throw RoomException('A match needs ${Rules.minPlayers} to ${Rules.maxPlayers} players.');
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
      now: now,
      random: _random,
      onFinished: onMatchFinished,
    );
    rooms[code] = room;
    return room;
  }

  Room? find(String code) => rooms[code.trim().toUpperCase()];

  void tick() {
    final t = now();
    rooms.removeWhere((_, r) => r.abandoned && t.difference(r.lastActivity) > abandonedLifetime);
    for (final r in rooms.values) {
      r.tick();
    }
  }
}

/// One WebSocket client: parses its messages and forwards them to its room.
class Connection implements ClientLink {
  Connection(this.lobby, this._send);

  final Lobby lobby;
  final void Function(String text) _send;
  Room? room;
  Member? member;

  @override
  void send(Map<String, Object?> message) => _send(jsonEncode(message));

  void error(String message) => send({'type': 'error', 'message': message});

  void onText(String text) {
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

  void _handle(Map<String, dynamic> msg) {
    final type = msg['type'];
    if (type == 'ping') {
      send({'type': 'pong'});
      return;
    }
    if (type == 'create' || type == 'join' || type == 'rejoin') {
      if (member != null) throw RoomException('You are already in a room.');
      final name = (msg['name'] as String?) ?? 'Player';
      switch (type) {
        case 'create':
          final r = lobby.create(
            players: msg['players'] as int? ?? 4,
            seed: msg['seed'] as int?,
            timers: msg['timers'] as String? ?? 'normal',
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
    final conn = Connection(lobby, (text) => channel.sink.add(text));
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
    if (statics != null) return statics(request);
    return Response.ok('Stormbound Isles server. Connect a client to /ws.');
  };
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
}) {
  var pipeline = const Pipeline();
  if (logRequests) pipeline = pipeline.addMiddleware(_logRequests());
  final handler = pipeline.addHandler(createHandler(lobby, webDir: webDir));
  return io.serve(handler, address ?? InternetAddress.anyIPv4, port);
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
