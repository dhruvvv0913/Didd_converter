import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stormbound_client/core/game_core.dart';
import 'package:stormbound_client/data/datasources/net_session.dart';
import 'package:stormbound_client/server/server.dart';

Future<void> waitFor(bool Function() ok, {Duration timeout = const Duration(seconds: 20)}) async {
  final end = DateTime.now().add(timeout);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('condition not met');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Plays one online seat the way the app would, from the views the server sends.
class Player {
  Player(this.session, int seed) : bot = BotKind.heuristic.create(0, seed) {
    session.errors.listen((e) {
      errors.add(e);
      final last = lastAction;
      if (last != null) bot.rejected(last, e);
    });
  }

  final NetSession session;
  Bot bot;
  GameAction? lastAction;
  final List<String> errors = [];

  /// Makes one move if there is one to make. Returns true if it did.
  bool step() {
    final s = session;
    if (!s.inMatch || s.busy || s.view.state.isOver) return false;
    if (bot.seat != s.viewer) bot = BotKind.heuristic.create(s.viewer, s.viewer);
    final view = s.view;
    final action = bot.decide(view);
    if (action == null) {
      if (view.state.phase == Phase.forecast && !s.forecastFinished(s.viewer)) {
        s.finishForecast();
        return true;
      }
      return false;
    }
    lastAction = action;
    final error = s.perform(action);
    if (error != null) {
      bot.rejected(action, error);
      return false;
    }
    return true;
  }
}

void main() {
  late HttpServer server;
  late Lobby lobby;
  late Timer ticker;
  late Uri url;

  setUp(() async {
    lobby = Lobby(messagesPerSecond: 100000); // the test's bots act far faster than people
    server = await serveLobby(lobby, port: 0, address: InternetAddress.loopbackIPv4);
    ticker = startTicking(lobby);
    url = Uri.parse('ws://localhost:${server.port}/ws');
  });

  tearDown(() async {
    ticker.cancel();
    await server.close(force: true);
  });

  test('two players create, join and finish a match over real WebSockets, surviving a dropped link', () async {
    final a = NetSession(url);
    final b = NetSession(url);
    addTearDown(a.dispose);
    addTearDown(b.dispose);

    a.create(name: 'Asha', players: 3, timers: 'fast', seed: 21);
    await waitFor(() => a.inLobby);
    expect(a.code, hasLength(Protocol.codeLength));
    expect(a.isHost, isTrue);

    b.join(code: a.code!.toLowerCase(), name: 'Ben');
    await waitFor(() => b.inLobby && a.seats.where((s) => s.status == SeatStatus.human).length == 2);
    expect(b.seat, 1);
    expect(b.isHost, isFalse);

    a.start();
    await waitFor(() => a.inMatch && b.inMatch);
    expect(a.view.viewer, 0);
    expect(b.view.viewer, 1);
    expect(a.view.state.players[2].name, contains('(bot)'));

    final players = [Player(a, 1), Player(b, 2)];
    var dropped = false;
    final end = DateTime.now().add(const Duration(seconds: 150));
    while (!(a.inMatch && a.view.state.isOver && b.view.state.isOver)) {
      if (DateTime.now().isAfter(end)) fail('match did not finish: ${a.view.state.phase} round ${a.view.state.round}');
      for (final p in players) {
        p.step();
      }
      if (!dropped && a.view.state.round == 4) {
        dropped = true;
        b.debugDropConnection();
        await waitFor(() => b.status == NetStatus.reconnecting);
        await waitFor(() => b.status == NetStatus.connected && !b.busy, timeout: const Duration(seconds: 10));
      }
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(dropped, isTrue);
    expect(a.view.state.result, isNotNull);
    expect(b.view.state.result!.winners, a.view.state.result!.winners);
    // Each player only ever saw their own hand while it mattered; at the end all is revealed.
    expect(b.view.state.players[0].res, a.view.state.players[0].res);

    // The host starts another match for the same table; the guest is pulled in too.
    expect(a.canRestart, isTrue);
    expect(b.canRestart, isFalse);
    final oldLog = a.view.state.log.length;
    a.restart();
    await waitFor(() => !a.view.state.isOver && !b.view.state.isOver);
    expect(a.view.state.log.length, lessThan(oldLog));
    expect(b.view.viewer, 1);
    expect(a.view.state.players[1].name, 'Ben');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('chat and whispers reach the right people, with unread counts', () async {
    final a = NetSession(url);
    final b = NetSession(url);
    final c = NetSession(url);
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    addTearDown(c.dispose);
    a.create(name: 'A', players: 4);
    await waitFor(() => a.inLobby);
    b.join(code: a.code!, name: 'B');
    c.join(code: a.code!, name: 'C');
    await waitFor(() => b.inLobby && c.inLobby && a.seats.where((s) => s.status == SeatStatus.human).length == 3);
    a.sendChat('hello table');
    a.sendChat('B, trade me stone?', to: 1);
    await waitFor(() => b.chat.length == 2 && c.chat.length == 1 && a.chat.length == 2);
    expect(b.unreadChat, 2);
    expect(a.unreadChat, 0);
    expect(c.chat.single.text, 'hello table');
    b.markChatRead();
    expect(b.unreadChat, 0);
    expect(b.chat.last.isWhisper, isTrue);
  });

  test('keeps trying to reconnect past the delay list, and comes back when the server does', () async {
    final s = NetSession(url, reconnectDelays: const [0], maxReconnectAttempts: 100000);
    addTearDown(s.dispose);
    s.create(name: 'Sleepy', players: 3);
    await waitFor(() => s.inLobby);
    expect(s.canReconnect, isFalse);

    // The server goes away (a phone asleep, Wi-Fi gone): many attempts fail, none give up.
    final port = server.port;
    await server.close(force: true); // upgraded sockets survive this, so drop ours too
    s.debugDropConnection();
    await waitFor(() => s.status == NetStatus.reconnecting);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(s.status, NetStatus.reconnecting);
    expect(s.canReconnect, isTrue);

    server = await serveLobby(lobby, port: port, address: InternetAddress.loopbackIPv4);
    s.reconnect(); // what the app does when it comes back to the screen
    await waitFor(() => s.status == NetStatus.connected && s.inLobby, timeout: const Duration(seconds: 10));
    expect(s.canReconnect, isFalse);
    expect(s.seat, 0);
  });

  test('a reloaded page takes its seat back from the saved token', () async {
    final a = NetSession(url);
    var b = NetSession(url);
    addTearDown(a.dispose);
    a.create(name: 'Asha', players: 3);
    await waitFor(() => a.inLobby);
    b.join(code: a.code!, name: 'Ben');
    await waitFor(() => b.inLobby && b.token != null);
    a.start();
    await waitFor(() => a.inMatch && b.inMatch);

    // What the app keeps on the device, then the tab is reloaded.
    final saved = SavedSeat.tryParse(SavedSeat(url: url, code: b.code!, token: b.token!).encode())!;
    expect(saved.fresh, isTrue);
    b.dispose();

    b = NetSession(saved.url)..resume(code: saved.code, token: saved.token);
    addTearDown(b.dispose);
    await waitFor(() => b.inMatch);
    expect(b.seat, 1);
    expect(b.view.viewer, 1);
    expect(b.view.state.players[1].name, 'Ben');

    // A seat that is no longer ours is refused cleanly, and the session says so.
    final stale = NetSession(url)..resume(code: saved.code, token: 'nope');
    addTearDown(stale.dispose);
    await waitFor(() => stale.joinError != null);
    expect(stale.seatLost, isTrue);
    expect(stale.inMatch, isFalse);
  });

  test('a restarted server brings the match back and the app reconnects into it', () async {
    final s = NetSession(url, reconnectDelays: const [0], maxReconnectAttempts: 100000);
    addTearDown(s.dispose);
    s.create(name: 'Asha', players: 3, timers: 'normal', seed: 5);
    await waitFor(() => s.inLobby);
    s.start();
    await waitFor(() => s.inMatch);
    final p = Player(s, 3);
    final end = DateTime.now().add(const Duration(seconds: 30));
    while (s.view.state.round < 2 && DateTime.now().isBefore(end)) {
      p.step();
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    await waitFor(() => !s.busy);

    // The server process ends: its rooms are on disk, then a new process starts on the same port.
    final dir = Directory.systemTemp.createTempSync('stormbound_restart');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/live_rooms.json';
    RoomStore(lobby, path).save();
    final before = s.view.state.log.length;
    final port = server.port;
    ticker.cancel();
    await server.close(force: true);
    s.debugDropConnection();
    await waitFor(() => s.status == NetStatus.reconnecting);

    lobby = Lobby(messagesPerSecond: 100000);
    expect(RoomStore(lobby, path).load(), 1);
    server = await serveLobby(lobby, port: port, address: InternetAddress.loopbackIPv4);
    ticker = startTicking(lobby);
    await waitFor(() => s.status == NetStatus.connected && s.inMatch && !s.busy, timeout: const Duration(seconds: 10));
    expect(s.seat, 0);
    expect(s.view.viewer, 0);
    expect(s.view.state.log.length, greaterThanOrEqualTo(before));
    expect(s.view.state.players[0].name, 'Asha');
    expect(s.deadline, isNotNull);
  });

  test('the countdown follows the server, even when the clocks disagree', () async {
    // A server whose clock runs an hour ahead of this device.
    final skewed = Lobby(now: () => DateTime.now().add(const Duration(hours: 1)), messagesPerSecond: 100000);
    final other = await serveLobby(skewed, port: 0, address: InternetAddress.loopbackIPv4);
    addTearDown(() => other.close(force: true));
    final s = NetSession(Uri.parse('ws://localhost:${other.port}/ws'));
    addTearDown(s.dispose);
    s.create(name: 'Asha', players: 3, timers: 'normal');
    await waitFor(() => s.inLobby);
    s.start();
    await waitFor(() => s.inMatch && s.deadline != null);
    final left = s.deadline!.difference(DateTime.now());
    expect(left.inSeconds, inInclusiveRange(30, 41)); // the setup timer, not an hour and 40 seconds
  });

  test('joining a missing room reports an error', () async {
    final s = NetSession(url);
    addTearDown(s.dispose);
    s.join(code: 'QQQQ', name: 'X');
    await waitFor(() => s.joinError != null);
    expect(s.joinError, contains('No room'));
    expect(s.inLobby, isFalse);
  });

  test('an unreachable server reports an error instead of hanging', () async {
    final s = NetSession(Uri.parse('ws://localhost:1/ws'));
    addTearDown(s.dispose);
    s.create(name: 'X', players: 3);
    await waitFor(() => s.joinError != null);
    expect(s.status, NetStatus.closed);
  });
}
