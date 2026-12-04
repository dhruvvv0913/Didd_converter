import 'dart:math' as math;

import 'package:game_core/game_core.dart';

/// Something that can receive server messages: a WebSocket in production, a list in tests.
abstract interface class ClientLink {
  void send(Map<String, Object?> message);
}

/// A person holding a seat (or who held it before a bot took over).
class Member {
  Member({required this.seat, required this.name, required this.token, this.link});

  final int seat;
  final String name;
  final String token;
  ClientLink? link;

  /// When the link dropped; null while connected.
  DateTime? disconnectedAt;

  /// Gave the seat up for good.
  bool left = false;

  /// When this member's recent chat lines were sent (for the rate limit).
  final List<DateTime> recentChat = [];

  /// How many of this member's visible log lines the current link already has. Views carry only
  /// the lines after these; 0 sends the whole log again.
  int logSent = 0;

  /// Whether the last view sent was of a finished match (the full log is revealed then).
  bool sawGameOver = false;

  bool get connected => link != null;

  /// Start the log from scratch with the next view (new link, or the client asked for it).
  void resetLog() {
    logSent = 0;
    sawGameOver = false;
  }
}

class RoomException implements Exception {
  RoomException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// One lobby, then one match. Has no sockets or timers of its own: the server feeds it
/// messages and calls [tick] about once a second, so tests can drive it with a fake clock.
class Room {
  Room({
    required this.code,
    required this.size,
    required this.seed,
    required this.timers,
    this.rounds = Rules.defaultRounds,
    required DateTime Function() now,
    math.Random? random,
    this.onFinished,
  })  : _now = now,
        _random = random ?? math.Random.secure(),
        _seats = List.filled(size, null),
        lastActivity = now();

  static const botNames = ['Kai (bot)', 'Mira (bot)', 'Tavi (bot)', 'Rua (bot)', 'Ivo (bot)'];

  /// Called once when the match ends, with its full replay (seed + every action).
  final void Function(Room room, Replay replay)? onFinished;
  bool _reported = false;

  final String code;
  final int size;
  /// The current match's seed (a new one for every rematch).
  int seed;

  /// 1 for the first match in this room, 2 after one rematch, and so on.
  int matchNumber = 1;

  /// Match length in rounds, for every match in this room.
  final int rounds;

  /// Seconds per phase group: setup, forecast, negotiate, act.
  final Map<String, int> timers;
  final DateTime Function() _now;
  final math.Random _random;
  final List<Member?> _seats;
  final List<String> _names = [];

  MatchHost? host;
  int hostSeat = 0;
  final List<ChatLine> chatLog = [];

  static const chatHistoryLimit = 200;
  static const chatBurst = 5;
  static const chatBurstWindow = Duration(seconds: 10);
  DateTime? deadline;
  DateTime lastActivity;
  String _stageKey = '';

  bool get started => host != null;
  bool get finished => host?.state.isOver ?? false;
  Iterable<Member> get members => _seats.whereType<Member>();
  int get openSeats => _seats.where((m) => m == null).length;

  /// Nobody is connected any more: the server can forget this room.
  bool get abandoned => members.every((m) => !m.connected || m.left);

  // ---- Lobby ------------------------------------------------------------------------------

  Member join(String name, ClientLink link) {
    if (started) throw RoomException('That match has already started.');
    final seat = _seats.indexOf(null);
    if (seat < 0) throw RoomException('That room is full.');
    final member = Member(seat: seat, name: _uniqueName(name), token: _token(), link: link);
    _seats[seat] = member;
    if (members.length == 1) hostSeat = seat;
    _touch();
    link.send({'type': 'joined', 'code': code, 'seat': seat, 'token': member.token});
    _sendHistory(member);
    _broadcast();
    return member;
  }

  /// A known player reconnects. Returns null if the token is unknown.
  Member? rejoin(String token, ClientLink link) {
    final member = members.where((m) => m.token == token && !m.left).firstOrNull;
    if (member == null) return null;
    member
      ..link = link
      ..disconnectedAt = null
      ..resetLog();
    final h = host;
    if (h != null && !h.isHuman(member.seat)) {
      h.setBot(member.seat, null);
    }
    _touch();
    link.send({'type': 'joined', 'code': code, 'seat': member.seat, 'token': member.token});
    _sendHistory(member);
    _afterChange();
    return member;
  }

  void disconnect(Member member, ClientLink link) {
    if (member.link != link) return; // an older socket closing after a rejoin
    member
      ..link = null
      ..disconnectedAt = _now();
    if (!started) {
      _removeFromLobby(member);
    }
    _broadcast();
  }

  void leave(Member member) {
    member
      ..left = true
      ..link = null;
    if (!started) {
      _removeFromLobby(member);
    } else {
      host!.setBot(member.seat, BotKind.heuristic.create(member.seat, seed + member.seat));
      _afterChange();
    }
    _broadcast();
  }

  void _removeFromLobby(Member member) {
    _seats[member.seat] = null;
    _names.remove(member.name);
    if (hostSeat == member.seat) {
      final next = members.firstOrNull;
      if (next != null) hostSeat = next.seat;
    }
  }

  /// The host starts the match; bots take every open seat.
  void start(Member member) {
    if (started) throw RoomException('The match has already started.');
    if (member.seat != hostSeat) throw RoomException('Only the host can start the match.');
    _begin();
  }

  /// Whoever may start the next match: the host, or if the host is gone, the first player
  /// still connected.
  int get leaderSeat {
    final h = _seats[hostSeat];
    if (h != null && h.connected && !h.left) return hostSeat;
    return members.where((m) => m.connected && !m.left).firstOrNull?.seat ?? hostSeat;
  }

  /// After a match ends: the same table plays again on a new island. Players who left are
  /// replaced by bots; everyone still here keeps their seat.
  void restart(Member member) {
    final h = host;
    if (h == null || !h.state.isOver) throw RoomException('The match is not over yet.');
    if (member.seat != leaderSeat) throw RoomException('Only the host can start another match.');
    for (var i = 0; i < size; i++) {
      final m = _seats[i];
      if (m != null && m.left) {
        _seats[i] = null;
        _names.remove(m.name);
      }
    }
    hostSeat = member.seat;
    seed = _random.nextInt(1 << 31);
    matchNumber++;
    _reported = false;
    _stageKey = '';
    for (final m in members) {
      m.resetLog();
    }
    _begin();
  }

  void _begin() {
    var botIndex = 0;
    final names = [
      for (final m in _seats) m?.name ?? botNames[botIndex++ % botNames.length],
    ];
    host = MatchHost(
      GameConfig(seed: seed, playerNames: names, rounds: rounds),
      [for (var i = 0; i < size; i++) _seats[i] == null ? BotKind.heuristic.create(i, seed + i) : null],
    );
    _touch();
    _afterChange();
  }

  /// The match so far as a replay, with who was human and how it ended.
  Replay replay() {
    final h = host!;
    final r = h.state.result;
    return Replay(h.state.config, List.of(h.actions), meta: {
      'source': 'online',
      'room': code,
      'match': matchNumber,
      'humans': [for (final m in members) m.seat],
      'savedAt': _now().toIso8601String(),
      if (r != null) 'result': {'reason': r.reason, 'winners': r.winners, 'collapsed': r.collapsed},
    });
  }

  // ---- Surviving a server restart --------------------------------------------------------------

  /// Everything needed to bring this room back after the server restarts: seats and tokens,
  /// chat, and the match as its seed plus every action (the engine replays it exactly).
  Map<String, Object?> toSnapshot() {
    final h = host;
    return {
      'code': code,
      'size': size,
      'seed': seed,
      'matchNumber': matchNumber,
      'timers': timers,
      'rounds': rounds,
      'hostSeat': hostSeat,
      'names': _names,
      'members': [
        for (final m in members) {'seat': m.seat, 'name': m.name, 'token': m.token, 'left': m.left},
      ],
      'chat': [for (final l in chatLog) l.toJson()],
      'reported': _reported,
      if (h != null)
        'match': {
          'config': h.state.config.toJson(),
          'actions': [for (final a in h.actions) a.toJson()],
          'bots': [for (var i = 0; i < size; i++) !h.isHuman(i)],
        },
    };
  }

  /// The room [toSnapshot] described. Nobody is connected yet: players come back with the
  /// tokens their apps kept (the usual grace period applies), and the current phase gets a
  /// fresh timer.
  factory Room.fromSnapshot(
    Map<String, dynamic> j, {
    required DateTime Function() now,
    math.Random? random,
    void Function(Room room, Replay replay)? onFinished,
  }) {
    final room = Room(
      code: j['code'] as String,
      size: j['size'] as int,
      seed: j['seed'] as int,
      timers: (j['timers'] as Map).cast<String, int>(),
      rounds: j['rounds'] as int? ?? Rules.defaultRounds,
      now: now,
      random: random,
      onFinished: onFinished,
    )
      ..matchNumber = j['matchNumber'] as int
      ..hostSeat = j['hostSeat'] as int
      .._reported = j['reported'] as bool? ?? false;
    room._names.addAll((j['names'] as List).cast<String>());
    for (final m in (j['members'] as List).cast<Map<String, dynamic>>()) {
      room._seats[m['seat'] as int] = Member(seat: m['seat'] as int, name: m['name'] as String, token: m['token'] as String)
        ..left = m['left'] as bool
        ..disconnectedAt = now();
    }
    room.chatLog.addAll([
      for (final l in (j['chat'] as List).cast<Map<String, dynamic>>()) ChatLine.fromJson(l),
    ]);
    if (j['match'] case final Map<String, dynamic> match) {
      final config = GameConfig.fromJson((match['config'] as Map).cast<String, dynamic>());
      final bots = (match['bots'] as List).cast<bool>();
      final h = MatchHost(config, [
        for (var i = 0; i < room.size; i++) bots[i] ? BotKind.heuristic.create(i, room.seed + i) : null,
      ]);
      for (final a in (match['actions'] as List).cast<Map<String, dynamic>>()) {
        h.apply(GameAction.fromJson(a));
      }
      room.host = h;
    }
    return room;
  }

  /// After [Room.fromSnapshot]: let bots carry on and start the phase timer.
  void resume() => _afterChange();

  // ---- Chat ---------------------------------------------------------------------------------

  /// Says [text] to everyone, or whispers it to seat [to].
  void chat(Member member, String text, {int? to}) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    if (clean.length > ChatLine.maxLength) throw RoomException('Messages are limited to ${ChatLine.maxLength} characters.');
    if (to != null) {
      if (to < 0 || to >= size || to == member.seat) throw RoomException('Choose another player to whisper to.');
      final target = _seats[to];
      if (target == null || target.left) throw RoomException('Bots do not read whispers.');
    }
    final now = _now();
    member.recentChat.removeWhere((t) => now.difference(t) > chatBurstWindow);
    if (member.recentChat.length >= chatBurst) throw RoomException('Slow down a little.');
    member.recentChat.add(now);
    final h = host;
    final line = ChatLine(
      from: member.seat,
      name: h == null ? member.name : h.state.players[member.seat].name,
      text: clean,
      at: now,
      to: to,
    );
    chatLog.add(line);
    if (chatLog.length > chatHistoryLimit) chatLog.removeAt(0);
    final json = line.toJson();
    for (final m in members) {
      if (line.visibleFor(m.seat)) m.link?.send({'type': 'chat', 'line': json});
    }
    _touch();
  }

  void _sendHistory(Member member) {
    member.link?.send({
      'type': 'chatHistory',
      'lines': [for (final l in chatLog) if (l.visibleFor(member.seat)) l.toJson()],
    });
  }

  // ---- Match --------------------------------------------------------------------------------

  void action(Member member, Map<String, dynamic> json) {
    final h = _match();
    final GameAction action;
    try {
      action = GameAction.fromJson(json);
    } on Object {
      throw RoomException('Unknown action.');
    }
    final error = h.submit(member.seat, action);
    if (error != null) throw RoomException(error);
    _touch();
    _afterChange();
  }

  void finishForecast(Member member) {
    if (_match().finishForecast(member.seat)) {
      _touch();
      _afterChange();
    }
  }

  MatchHost _match() {
    final h = host;
    if (h == null) throw RoomException('The match has not started yet.');
    if (h.state.isOver) throw RoomException('The match is over.');
    return h;
  }

  /// Timers: phase deadlines and the reconnect grace period.
  void tick() {
    final h = host;
    if (h == null || h.state.isOver) return;
    final now = _now();
    var changed = false;
    for (final m in members) {
      final since = m.disconnectedAt;
      if (!m.left && since != null && h.isHuman(m.seat) && now.difference(since) >= Protocol.reconnectGrace) {
        h.setBot(m.seat, BotKind.heuristic.create(m.seat, seed + m.seat));
        changed = true;
      }
    }
    final d = deadline;
    if (d != null && !now.isBefore(d)) {
      if (h.state.phase == Phase.forecast) {
        for (final seat in h.humans) {
          h.finishForecast(seat);
        }
      } else {
        h.forceEndPhase();
      }
      changed = true;
    }
    if (changed) _afterChange();
  }

  void _afterChange() {
    final h = host;
    if (h != null) {
      h.runAutomatic();
      final s = h.state;
      final key = '${s.round}:${s.phase.name}:${s.draftIndex}:${s.placementIndex}';
      if (key != _stageKey) {
        _stageKey = key;
        deadline = s.isOver ? null : _now().add(Duration(seconds: _secondsFor(s.phase)));
      }
      if (s.isOver && !_reported) {
        _reported = true;
        onFinished?.call(this, replay());
      }
    }
    _broadcast();
  }

  int _secondsFor(Phase p) => switch (p) {
        Phase.factionDraft || Phase.objectives || Phase.placement => timers['setup'] ?? 40,
        Phase.forecast => timers['forecast'] ?? 30,
        Phase.negotiate => timers['negotiate'] ?? 150,
        Phase.act => timers['act'] ?? 90,
        Phase.gameOver => 0,
      };

  List<SeatInfo> seatInfo() {
    final h = host;
    return [
      for (var i = 0; i < size; i++)
        if (h != null)
          SeatInfo(
            name: h.state.players[i].name,
            status: _seats[i] == null ? SeatStatus.bot : SeatStatus.human,
            connected: _seats[i]?.connected ?? false,
          )
        else if (_seats[i] case final m?)
          SeatInfo(name: m.name, status: SeatStatus.human, connected: m.connected)
        else
          const SeatInfo(name: 'Open seat', status: SeatStatus.open),
    ];
  }

  void _broadcast() {
    final seats = [for (final s in seatInfo()) s.toJson()];
    final h = host;
    if (h == null) {
      final msg = {'type': 'lobby', 'code': code, 'host': hostSeat, 'players': size, 'rounds': rounds, 'seats': seats};
      for (final m in members) {
        m.link?.send(msg);
      }
      return;
    }
    for (final m in members) {
      _sendView(m, seats);
    }
  }

  void _sendView(Member m, List<Map<String, Object?>> seats) {
    final h = host!;
    final link = m.link;
    if (link == null) return;
    link.send({
      'type': 'view',
      ...viewMessage(m),
      'host': leaderSeat,
      'seats': seats,
      'forecastDone': [for (var i = 0; i < size; i++) if (h.forecastFinished(i)) i],
      'deadline': deadline?.millisecondsSinceEpoch,
      // The server's clock, so apps on phones with a wrong clock still count down correctly.
      'now': _now().millisecondsSinceEpoch,
      'botPlaying': !h.isHuman(m.seat),
    });
  }

  /// [m]'s view without its log, plus the log lines [m] does not have yet:
  /// `{view, logFrom, log}`. The client appends `log` at index `logFrom` (0 means replace).
  Map<String, Object?> viewMessage(Member m) {
    final view = host!.viewFor(m.seat);
    final log = view.state.log;
    final over = view.state.isOver;
    // The finished match reveals everyone's private lines, so the visible log is no longer a
    // continuation of what was sent before.
    if ((over && !m.sawGameOver) || m.logSent > log.length) m.logSent = 0;
    final from = m.logSent;
    final fresh = [for (final e in log.skip(from)) e.toJson()];
    m
      ..logSent = log.length
      ..sawGameOver = over;
    view.state.log = [];
    return {'view': view.toJson(), 'logFrom': from, 'log': fresh};
  }

  /// The client's log no longer lines up with the server's: send it whole.
  void resync(Member member) {
    member.resetLog();
    if (started) _sendView(member, [for (final s in seatInfo()) s.toJson()]);
  }

  void _touch() => lastActivity = _now();

  String _uniqueName(String raw) {
    var base = raw.trim();
    if (base.isEmpty) base = 'Player';
    if (base.length > 16) base = base.substring(0, 16);
    var name = base;
    for (var n = 2; _names.contains(name) || botNames.contains(name); n++) {
      name = '$base $n';
    }
    _names.add(name);
    return name;
  }

  String _token() => [for (var i = 0; i < 16; i++) _random.nextInt(16).toRadixString(16)].join();
}
