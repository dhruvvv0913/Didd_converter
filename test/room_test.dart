import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:stormbound_client/core/game_core.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:stormbound_client/server/server.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Collects what the server sends, through real JSON text like the network would.
class FakeLink implements ClientLink {
  final List<Map<String, dynamic>> messages = [];

  final ViewAssembler _assembler = ViewAssembler();
  PlayerView? _view;

  /// Bytes of JSON received, to keep an eye on phones' data use.
  int bytes = 0;

  @override
  void send(Map<String, Object?> message) {
    final text = jsonEncode(message);
    bytes += text.length;
    final msg = jsonDecode(text) as Map<String, dynamic>;
    messages.add(msg);
    if (msg['type'] == 'view') {
      _view = _assembler.accept(msg) ?? (throw StateError('log delta out of step'));
    }
  }

  Map<String, dynamic>? last(String type) => messages.lastWhere((m) => m['type'] == type, orElse: () => {});

  /// The latest view, rebuilt from the log deltas like the app does.
  PlayerView get view => _view!;
}

class Clock {
  DateTime t = DateTime(2026);
  DateTime now() => t;
  void advance(Duration d) => t = t.add(d);
}

/// Plays one seat the way a client app would: only from the decoded view it was sent.
bool playStep(Room room, Member m, FakeLink link, Bot bot) {
  final last = link.last('view');
  if (last == null || last.isEmpty) return false;
  final view = link.view;
  if (view.state.isOver) return false;
  final done = (last['forecastDone'] as List).contains(m.seat);
  if (view.state.phase == Phase.forecast) {
    final a = bot.decide(view);
    if (a == null) {
      if (done) return false;
      room.finishForecast(m);
      return true;
    }
    return _try(room, m, bot, a);
  }
  final a = bot.decide(view);
  if (a == null) return false;
  return _try(room, m, bot, a);
}

bool _try(Room room, Member m, Bot bot, GameAction a) {
  try {
    room.action(m, a.toJson().cast<String, dynamic>());
    return true;
  } on RoomException catch (e) {
    bot.rejected(a, e.message);
    return false;
  }
}

void main() {
  late Clock clock;
  late Lobby lobby;

  setUp(() {
    clock = Clock();
    lobby = Lobby(now: clock.now, random: math.Random(1));
  });

  test('the host chooses the match length; it reaches the match, the lobby and a restart', () {
    expect(() => lobby.create(players: 3, rounds: 13), throwsA(isA<RoomException>()));
    final room = lobby.create(players: 3, seed: 5, rounds: 16);
    final a = FakeLink();
    final ma = room.join('Asha', a);
    expect(a.last('lobby')!['rounds'], 16);
    room.start(ma);
    expect(room.host!.state.config.rounds, 16);
    expect(room.host!.state.collapseLimit, 15);
    final rebuilt = Room.fromSnapshot(room.toSnapshot(), now: clock.now);
    expect(rebuilt.rounds, 16);
    expect(rebuilt.host!.state.config.rounds, 16);
  });

  test('lobby: join, unique names, host start, bots fill open seats', () {
    final room = lobby.create(players: 4, seed: 77);
    final a = FakeLink();
    final b = FakeLink();
    final ma = room.join('Asha', a);
    final mb = room.join('Asha', b);
    expect(mb.name, 'Asha 2');
    expect(a.last('joined')!['seat'], 0);
    expect(b.last('lobby')!['seats'], hasLength(4));
    expect(() => room.start(mb), throwsA(isA<RoomException>()));
    room.start(ma);
    expect(room.started, isTrue);
    expect(room.host!.humans, [0, 1]);
    expect(room.host!.state.players[2].name, contains('(bot)'));
    final view = a.view;
    expect(view.viewer, 0);
    expect(view.state.players[1].res.isEmpty, isTrue);
    expect(() => room.join('Late', FakeLink()), throwsA(isA<RoomException>()));
  });

  for (final players in [3, 5]) {
    test('a full $players-player match with 2 humans playing only from their JSON views', () {
      final room = lobby.create(players: players, seed: 300 + players);
      final links = [FakeLink(), FakeLink()];
      final members = [room.join('A', links[0]), room.join('B', links[1])];
      final bots = [BotKind.heuristic.create(0, 1), BotKind.heuristic.create(1, 2)];
      room.start(members[0]);
      var guard = 0;
      while (!room.finished && guard++ < 5000) {
        var progressed = false;
        for (var i = 0; i < 2; i++) {
          progressed = playStep(room, members[i], links[i], bots[i]) || progressed;
        }
        if (guard % 7 == 0) {
          // What the client rebuilt from deltas is exactly what the server would show.
          for (var i = 0; i < 2; i++) {
            expect(jsonEncode(links[i].view.toJson()), jsonEncode(room.host!.viewFor(i).toJson()));
          }
        }
        if (!progressed) {
          clock.advance(const Duration(seconds: 300)); // let a timer move things on
          room.tick();
        }
      }
      expect(room.finished, isTrue);
      expect(checkInvariants(room.host!.state), isEmpty);
      for (var i = 0; i < 2; i++) {
        final v = links[i].view;
        expect(v.state.isOver, isTrue);
        expect(v.state.result!.winners, isNotEmpty);
        // The end reveals every private line: the client must hold the whole log now.
        expect(jsonEncode(v.toJson()), jsonEncode(room.host!.viewFor(i).toJson()));
        expect(v.state.log, hasLength(room.host!.state.log.length));
      }
    });
  }

  test('after a match the host restarts the same table on a new island', () {
    final saved = <Replay>[];
    lobby = Lobby(now: clock.now, random: math.Random(2), onMatchFinished: (_, r) => saved.add(r));
    final room = lobby.create(players: 3, seed: 11);
    final a = FakeLink();
    final b = FakeLink();
    final ma = room.join('A', a);
    final mb = room.join('B', b);
    room.start(ma);
    expect(() => room.restart(ma), throwsA(isA<RoomException>())); // not over yet
    for (var guard = 0; !room.finished && guard < 400; guard++) {
      clock.advance(const Duration(seconds: 151));
      room.tick();
    }
    expect(room.finished, isTrue);
    expect(a.last('view')!['host'], 0);
    expect(() => room.restart(mb), throwsA(isA<RoomException>())); // only the host

    // B leaves: B's seat goes to a bot in the next match.
    room.leave(mb);
    final firstSeed = room.seed;
    room.restart(ma);
    expect(room.finished, isFalse);
    expect(room.seed, isNot(firstSeed));
    expect(room.matchNumber, 2);
    expect(a.view.state.isOver, isFalse);
    expect(a.view.state.round, lessThanOrEqualTo(1));
    expect(a.last('view')!['logFrom'], 0);
    expect(room.host!.isHuman(0), isTrue);
    expect(room.host!.isHuman(1), isFalse);
    expect(room.seatInfo()[1].status, SeatStatus.bot);

    for (var guard = 0; !room.finished && guard < 400; guard++) {
      clock.advance(const Duration(seconds: 151));
      room.tick();
    }
    expect(saved, hasLength(2));
    expect(saved.last.meta['match'], 2);
    expect(jsonEncode(a.view.toJson()), jsonEncode(room.host!.viewFor(0).toJson()));
  });

  test('if the host is gone, the next connected player may restart', () {
    final room = lobby.create(players: 3, seed: 12);
    final a = FakeLink();
    final b = FakeLink();
    final ma = room.join('A', a);
    final mb = room.join('B', b);
    room.start(ma);
    for (var guard = 0; !room.finished && guard < 400; guard++) {
      clock.advance(const Duration(seconds: 151));
      room.tick();
    }
    room.disconnect(ma, a);
    expect(room.leaderSeat, 1);
    room.restart(mb);
    expect(room.finished, isFalse);
    expect(room.hostSeat, 1);
  });

  test('views carry only new log lines; resync sends the whole log again', () {
    final room = lobby.create(players: 3, seed: 21);
    final a = FakeLink();
    final ma = room.join('A', a);
    room.start(ma);
    final first = a.last('view')!;
    expect(first['logFrom'], 0);
    final bot = BotKind.heuristic.create(0, 9);
    for (var i = 0; i < 40 && playStep(room, ma, a, bot); i++) {}
    final later = a.last('view')!;
    expect(later['logFrom'] as int, greaterThan(0));
    expect(((later['view'] as Map)['state'] as Map)['log'], isEmpty);

    room.resync(ma);
    expect(a.last('view')!['logFrom'], 0);
    expect(jsonEncode(a.view.toJson()), jsonEncode(room.host!.viewFor(0).toJson()));

    // A client that missed a message notices the gap.
    final assembler = ViewAssembler();
    expect(assembler.accept(later), isNull);
  });

  test('a dropped player gets a grace period, then a bot plays until they rejoin', () {
    final room = lobby.create(players: 3, seed: 5);
    final a = FakeLink();
    final b = FakeLink();
    final ma = room.join('A', a);
    final mb = room.join('B', b);
    room.start(ma);
    room.disconnect(mb, b);
    expect(room.host!.isHuman(1), isTrue);
    clock.advance(const Duration(seconds: 5));
    room.tick();
    expect(room.host!.isHuman(1), isTrue);
    clock.advance(Protocol.reconnectGrace);
    room.tick();
    expect(room.host!.isHuman(1), isFalse);
    expect(((a.last('view')!['seats'] as List)[1] as Map)['connected'], isNot(true));

    final b2 = FakeLink();
    expect(room.rejoin('wrong', b2), isNull);
    final back = room.rejoin(mb.token, b2)!;
    expect(back.seat, 1);
    expect(room.host!.isHuman(1), isTrue);
    expect(b2.view.viewer, 1);
    room.disconnect(mb, b); // the old socket closing late must not knock the new one out
    expect(mb.connected, isTrue);
  });

  test('live rooms survive a server restart: same match, same seats, same chat', () {
    final room = lobby.create(players: 4, seed: 31, timers: 'fast');
    final a = FakeLink();
    final b = FakeLink();
    final ma = room.join('Asha', a);
    final mb = room.join('Ben', b);
    room.chat(ma, 'hello');
    room.chat(ma, 'psst', to: 1);
    room.start(ma);
    final bots = [BotKind.heuristic.create(0, 1), BotKind.heuristic.create(1, 2)];
    for (var i = 0; i < 60; i++) {
      final moved = playStep(room, ma, a, bots[0]) | playStep(room, mb, b, bots[1]);
      if (!moved) {
        clock.advance(const Duration(seconds: 40));
        room.tick();
      }
    }
    expect(room.host!.state.round, greaterThanOrEqualTo(2));
    room.disconnect(mb, b);
    clock.advance(Protocol.reconnectGrace * 2);
    room.tick(); // B's seat is with a bot now
    final lobbyB = lobby.create(players: 3); // a room still in its lobby comes back too
    lobbyB.join('Cara', FakeLink());

    // Through real JSON text, like the file on disk.
    final saved = jsonDecode(jsonEncode(lobby.snapshot())) as Map<String, dynamic>;
    final before = jsonEncode(room.host!.state.toJson());

    final restarted = Lobby(now: clock.now, random: math.Random(9));
    expect(restarted.restore(saved), 2);
    expect(restarted.restore(saved), 0); // never twice
    // The match is rebuilt exactly...
    final rooms = (saved['rooms'] as List).cast<Map<String, dynamic>>();
    final rebuilt = Room.fromSnapshot(rooms.singleWhere((r) => r['code'] == room.code), now: clock.now);
    expect(jsonEncode(rebuilt.host!.state.toJson()), before);
    // ...and then carries on where it was (bots may take their turn again: they start afresh).
    final back = restarted.find(room.code)!;
    expect(back.host!.state.round, room.host!.state.round);
    expect(back.host!.state.phase, room.host!.state.phase);
    expect(back.started, isTrue);
    expect(back.hostSeat, 0);
    expect(back.host!.isHuman(1), isFalse);
    expect(restarted.find(lobbyB.code)!.started, isFalse);

    // Players reconnect with the tokens their apps kept; anything else is refused.
    expect(back.rejoin('nope', FakeLink()), isNull);
    final a2 = FakeLink();
    final b2 = FakeLink();
    final ra = back.rejoin(ma.token, a2)!;
    final rb = back.rejoin(mb.token, b2)!;
    expect([ra.seat, rb.seat], [0, 1]);
    expect(back.host!.isHuman(1), isTrue);
    expect(jsonEncode(a2.view.toJson()), jsonEncode(back.host!.viewFor(0).toJson()));
    expect(b2.view.viewer, 1);
    final history = (b2.last('chatHistory')!['lines'] as List).cast<Map<String, dynamic>>();
    expect(history.map((l) => l['text']), ['hello', 'psst']);

    // And the match plays on to the end.
    for (var guard = 0; !back.finished && guard < 400; guard++) {
      clock.advance(const Duration(seconds: 151));
      back.tick();
    }
    expect(back.finished, isTrue);
    expect(checkInvariants(back.host!.state), isEmpty);
  });

  test('the room store writes only on change and reads back what it wrote', () {
    final dir = Directory.systemTemp.createTempSync('stormbound_rooms');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/live_rooms.json';
    final room = lobby.create(players: 3, seed: 4);
    room.start(room.join('A', FakeLink()));
    final store = RoomStore(lobby, path)..save();
    final file = File(path);
    file.writeAsStringSync(file.readAsStringSync()); // unchanged content, newer time
    final touched = file.lastModifiedSync();
    store.save(); // nothing changed in the rooms: no write
    expect(file.lastModifiedSync(), touched);
    expect(File('$path.tmp').existsSync(), isFalse);

    // A change is written over the old file (a rename onto an existing file, on every OS).
    lobby.create(players: 4).join('B', FakeLink());
    store.save();
    expect(File('$path.tmp').existsSync(), isFalse);

    final other = Lobby(now: clock.now);
    expect(RoomStore(other, path).load(), 2);
    expect(jsonEncode(other.find(room.code)!.host!.state.toJson()), jsonEncode(room.host!.state.toJson()));
    expect(RoomStore(Lobby(now: clock.now), '${dir.path}/missing.json').load(), 0);
    File('${dir.path}/bad.json').writeAsStringSync('{not json');
    expect(RoomStore(Lobby(now: clock.now), '${dir.path}/bad.json').load(), 0);
  });

  test('phase timers keep a match moving when everyone is idle, and the replay is reported', () {
    final saved = <Replay>[];
    lobby = Lobby(now: clock.now, random: math.Random(1), onMatchFinished: (_, r) => saved.add(r));
    final room = lobby.create(players: 4, seed: 9, timers: 'fast');
    final a = FakeLink();
    room.start(room.join('Idle', a));
    var guard = 0;
    while (!room.finished && guard++ < 400) {
      clock.advance(const Duration(seconds: 151));
      room.tick();
    }
    expect(room.finished, isTrue);
    expect(a.view.state.isOver, isTrue);
    expect(saved, hasLength(1));
    final again = Replay.decode(saved.single.encode());
    expect(again.meta['humans'], [0]);
    expect(again.run().toJson(), room.host!.state.toJson());
  });

  test('bad input is answered with errors, not crashes', () {
    final room = lobby.create(players: 3);
    final a = FakeLink();
    final m = room.join('A', a);
    expect(() => room.action(m, {'type': 'ready', 'player': 0}), throwsA(isA<RoomException>()));
    room.start(m);
    expect(() => room.action(m, {'type': 'nonsense'}), throwsA(isA<RoomException>()));
    expect(() => room.action(m, const Ready(2).toJson().cast()), throwsA(isA<RoomException>()));
    expect(() => lobby.create(players: 6), throwsA(isA<RoomException>()));

    final sent = <String>[];
    final conn = Connection(lobby, sent.add)..onText('not json');
    conn.onText(jsonEncode({'type': 'start'}));
    conn.onText(jsonEncode({'type': 'join', 'code': 'ZZZZ', 'name': 'x'}));
    expect(sent.map((t) => (jsonDecode(t) as Map)['type']).toSet(), {'error'});
  });

  test('a flooding or oversized client is refused, then disconnected', () {
    final sent = <String>[];
    var closed = false;
    final conn = Connection(lobby, sent.add, close: () => closed = true);
    List<String> errors() => [
      for (final t in sent)
        if ((jsonDecode(t) as Map)['type'] == 'error') (jsonDecode(t) as Map)['message'] as String,
    ];

    conn.onText('x' * (Connection.maxMessageLength + 1));
    expect(errors().last, contains('too long'));

    // A burst is fine; after it, messages are dropped until time refills the bucket.
    for (var i = 0; i < Connection.burst; i++) {
      conn.onText(jsonEncode({'type': 'ping'}));
    }
    final pongs = sent.where((t) => t.contains('pong')).length;
    conn.onText(jsonEncode({'type': 'ping'}));
    expect(sent.where((t) => t.contains('pong')).length, pongs);
    expect(errors().last, contains('Slow down'));
    clock.advance(const Duration(seconds: 1));
    conn.onText(jsonEncode({'type': 'ping'}));
    expect(sent.where((t) => t.contains('pong')).length, pongs + 1);

    for (var i = 0; i < Connection.floodLimit + Connection.burst; i++) {
      conn.onText(jsonEncode({'type': 'ping'}));
    }
    expect(closed, isTrue);
    expect(conn.closed, isTrue);
  });

  test('an outdated app is told to reload', () {
    final sent = <String>[];
    Connection(lobby, sent.add).onText(jsonEncode({'type': 'create', 'name': 'A', 'players': 3, 'protocol': 1}));
    expect(sent.single, contains('Reload'));
    expect(lobby.rooms, isEmpty);
    final ok = <String>[];
    Connection(
      lobby,
      ok.add,
    ).onText(jsonEncode({'type': 'create', 'name': 'A', 'players': 3, 'protocol': Protocol.version}));
    expect((jsonDecode(ok.first) as Map)['type'], 'joined');
  });

  test('web files are served with no-cache so players always get the current app', () async {
    final dir = await Directory.systemTemp.createTemp('sb_web');
    addTearDown(() => dir.delete(recursive: true));
    File('${dir.path}/index.html').writeAsStringSync('<html>hi</html>');
    final server = await serveLobby(Lobby(), port: 0, address: InternetAddress.loopbackIPv4, webDir: dir.path);
    addTearDown(() => server.close(force: true));
    final client = HttpClient();
    addTearDown(client.close);
    final res = await (await client.get('localhost', server.port, '/')).close();
    expect(res.statusCode, 200);
    expect(res.headers.value('cache-control'), 'no-cache');
    await res.drain<void>();
  });

  test('the web app is gzipped for browsers that accept it', () async {
    final dir = await Directory.systemTemp.createTemp('sb_web');
    addTearDown(() => dir.delete(recursive: true));
    final script = 'console.log("stormbound");\n' * 2000;
    File('${dir.path}/main.dart.js').writeAsStringSync(script);
    final server = await serveLobby(Lobby(), port: 0, address: InternetAddress.loopbackIPv4, webDir: dir.path);
    addTearDown(() => server.close(force: true));
    final client = HttpClient()..autoUncompress = false;
    addTearDown(client.close);
    final req = await client.get('localhost', server.port, '/main.dart.js');
    req.headers.set('accept-encoding', 'gzip');
    final res = await req.close();
    expect(res.headers.value('content-encoding'), 'gzip');
    expect(res.headers.value('cache-control'), 'no-cache');
    final body = await res.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(body.length, lessThan(script.length ~/ 10));
    expect(utf8.decode(gzip.decode(body)), script);
  });

  test('one connection can only create a few rooms, and empty lobbies vanish', () {
    final sent = <String>[];
    final conn = Connection(lobby, sent.add);
    for (var i = 0; i < Connection.maxRoomsCreated + 2; i++) {
      conn.onText(jsonEncode({'type': 'create', 'name': 'A', 'players': 3}));
      conn.onText(jsonEncode({'type': 'leave'}));
      clock.advance(const Duration(seconds: 1));
    }
    expect(sent.where((t) => t.contains('too many rooms')), hasLength(2));
    lobby.tick();
    expect(lobby.rooms, isEmpty); // everyone left each lobby before it started
  });

  test('abandoned rooms are cleaned up after a while', () {
    final room = lobby.create(players: 3);
    final a = FakeLink();
    final m = room.join('A', a);
    room.start(m);
    room.disconnect(m, a);
    lobby.tick();
    expect(lobby.rooms, contains(room.code));
    clock.advance(const Duration(minutes: 11));
    lobby.tick();
    expect(lobby.rooms, isEmpty);
  });

  test('over a real WebSocket: create, join, start and receive views', () async {
    final server = await io.serve(createHandler(Lobby()), InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final url = Uri.parse('ws://localhost:${server.port}/ws');
    final host = WebSocketChannel.connect(url);
    final guest = WebSocketChannel.connect(url);
    final hostMsgs = host.stream.map((e) => jsonDecode(e as String) as Map<String, dynamic>).asBroadcastStream();
    final guestMsgs = guest.stream.map((e) => jsonDecode(e as String) as Map<String, dynamic>).asBroadcastStream();

    host.sink.add(jsonEncode({'type': 'create', 'name': 'Host', 'players': 3, 'seed': 4}));
    final joined = await hostMsgs.firstWhere((m) => m['type'] == 'joined');
    guest.sink.add(jsonEncode({'type': 'join', 'code': joined['code'], 'name': 'Guest'}));
    expect((await guestMsgs.firstWhere((m) => m['type'] == 'joined'))['seat'], 1);
    host.sink.add(jsonEncode({'type': 'start'}));
    final view = await guestMsgs.firstWhere((m) => m['type'] == 'view');
    final pv = ViewAssembler().accept(view)!;
    expect(pv.viewer, 1);
    expect(pv.state.players, hasLength(3));
    guest.sink.add(jsonEncode({'type': 'ping'}));
    expect((await guestMsgs.firstWhere((m) => m['type'] == 'pong'))['type'], 'pong');
    await host.sink.close();
    await guest.sink.close();
  });

  test('chat: everyone, whispers, history on rejoin, limits', () {
    final room = lobby.create(players: 4, seed: 3);
    final a = FakeLink();
    final b = FakeLink();
    final c = FakeLink();
    final ma = room.join('A', a);
    final mb = room.join('B', b);
    room.join('C', c);
    room.chat(ma, '  hello all  ');
    room.chat(ma, 'psst B', to: 1);
    List<String> texts(FakeLink l) => [
      for (final m in l.messages)
        if (m['type'] == 'chat') (m['line'] as Map)['text'] as String,
    ];
    expect(texts(a), ['hello all', 'psst B']);
    expect(texts(b), ['hello all', 'psst B']);
    expect(texts(c), ['hello all']);
    expect(() => room.chat(ma, 'x', to: 0), throwsA(isA<RoomException>()));
    expect(() => room.chat(ma, 'x', to: 3), throwsA(isA<RoomException>())); // open seat / bot
    expect(() => room.chat(ma, 'x' * 300), throwsA(isA<RoomException>()));
    for (var i = 0; i < 3; i++) {
      room.chat(ma, 'spam $i');
    }
    expect(() => room.chat(ma, 'one too many'), throwsA(isA<RoomException>()));
    clock.advance(const Duration(seconds: 11));
    room.chat(ma, 'calm again');

    room.start(ma);
    room.disconnect(mb, b);
    final b2 = FakeLink();
    room.rejoin(mb.token, b2);
    final history = b2.last('chatHistory')!['lines'] as List;
    expect(history.map((l) => (l as Map)['text']), contains('psst B'));
    final c2 = c.messages.where((m) => m['type'] == 'chat').length;
    expect(c2, 5); // never saw the whisper
  });
}
