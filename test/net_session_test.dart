@Timeout(Duration(minutes: 5))
library;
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
    lobby = Lobby(messagesPerSecond: 100000);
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
      var moved = false;
      for (final p in players) {
        if (p.step()) moved = true;
      }

      if (!dropped && a.view.state.round == 3) {
        dropped = true;
        b.leave();
        await waitFor(() => a.seats[1].status == SeatStatus.bot || a.seats[1].status == SeatStatus.open);

        final seat = SavedSeat.tryParse(SavedSeat(url: url, code: a.code!, token: b.token!).encode())!;
        b.resume(code: seat.code, token: seat.token);
        await waitFor(() => b.inMatch && b.status == NetStatus.connected);
      }

      if (!moved) await Future<void>.delayed(const Duration(milliseconds: 5));
    }

    expect(a.view.state.isOver, isTrue);
    expect(b.view.state.isOver, isTrue);
  });
}
