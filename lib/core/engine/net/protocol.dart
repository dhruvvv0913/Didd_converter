/// The online protocol: JSON objects with a `type`, one per WebSocket text frame.
///
/// Client → server:
///   create {name, players, seed?, timers?, rounds?, protocol}   make a room and sit in seat 0 as its host
///                                            (create, join and rejoin carry `protocol`)
///   join {code, name}                        take the next open seat in a lobby
///   rejoin {code, token}                     come back to your seat (after a disconnect)
///   start {}                                 host only: bots fill the open seats, the match begins
///   action {action}                          any player action (see GameAction.toJson)
///   finishForecast {}                        done looking at the forecast
///   resync {}                                my log is out of step: send the next view whole
///   restart {}                               after a match: the host starts another one
///   leave {}                                 give up the seat (a bot takes it in a match)
///   chat {text, to?}                         say something to everyone, or whisper to one seat
///   ping {}
///
/// Server → client:
///   joined {code, seat, token}               your seat; keep the token to rejoin
///   lobby {code, host, players, seats}       the waiting room changed
///   view {view, logFrom, log, host, seats, forecastDone, deadline?, now, botPlaying}
///                                            your PlayerView after every change, its log left
///                                            out: `log` holds the lines from index `logFrom` on
///                                            (0 = the whole log). See [ViewAssembler].
///   chat {line}                              a new chat line you may see
///   chatHistory {lines}                      everything you may see, sent when you (re)join
///   error {message}
///   pong {}
library;

import '../model/game_state.dart';
import '../view/player_view.dart';

abstract final class Protocol {
  /// Sent by the app with create/join/rejoin; the server refuses other versions, so an
  /// outdated app is told to reload instead of misreading messages.
  /// 2: views carry the log as a delta; restart.
  static const int version = 2;

  /// Room codes use letters that are hard to confuse when read aloud.
  static const String codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ';
  static const int codeLength = 4;

  /// Seconds each phase lasts before the host moves on by itself.
  static const Map<String, Map<String, int>> timerPresets = {
    'relaxed': {'setup': 60, 'forecast': 60, 'negotiate': 240, 'act': 150},
    'normal': {'setup': 40, 'forecast': 30, 'negotiate': 150, 'act': 90},
    'fast': {'setup': 25, 'forecast': 15, 'negotiate': 75, 'act': 45},
  };

  /// A player who drops out of a match gets this long to come back before a bot takes over.
  static const Duration reconnectGrace = Duration(seconds: 20);
}

/// Rebuilds full [PlayerView]s from `view` messages, which carry the log as a delta
/// (`logFrom`, `log`) to keep phones' data use down.
class ViewAssembler {
  final List<GameEvent> _log = [];

  /// The log lines received so far.
  int get logLength => _log.length;

  /// The view in [msg], or null if the log delta does not follow what came before (the client
  /// should then send `resync`).
  PlayerView? accept(Map<String, dynamic> msg) {
    final view = PlayerView.fromJson((msg['view'] as Map).cast<String, dynamic>());
    final raw = msg['log'] as List<dynamic>?;
    if (raw == null) return view; // a server that sends the whole log inside the view
    final from = msg['logFrom'] as int? ?? 0;
    if (from == 0) {
      _log.clear();
    } else if (from != _log.length) {
      return null;
    }
    _log.addAll([for (final e in raw) GameEvent.fromJson((e as Map).cast<String, dynamic>())]);
    view.state.log = List.of(_log);
    return view;
  }

  void reset() => _log.clear();
}

enum SeatStatus { open, human, bot }

/// One seat as everyone in the room sees it.
class SeatInfo {
  const SeatInfo({required this.name, required this.status, this.connected = false});

  factory SeatInfo.fromJson(Map<String, dynamic> j) => SeatInfo(
        name: j['name'] as String,
        status: SeatStatus.values.byName(j['status'] as String),
        connected: j['connected'] as bool? ?? false,
      );

  final String name;
  final SeatStatus status;

  /// For humans: their device is connected right now.
  final bool connected;

  Map<String, Object?> toJson() => {'name': name, 'status': status.name, if (connected) 'connected': true};
}

/// A chat message. [to] is a seat for a whisper (only sender and receiver see it), or null.
class ChatLine {
  const ChatLine({required this.from, required this.name, required this.text, required this.at, this.to});

  factory ChatLine.fromJson(Map<String, dynamic> j) => ChatLine(
        from: j['from'] as int,
        name: j['name'] as String,
        text: j['text'] as String,
        at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
        to: j['to'] as int?,
      );

  /// Longest message the server accepts.
  static const int maxLength = 280;

  final int from;
  final String name;
  final String text;
  final DateTime at;
  final int? to;

  bool get isWhisper => to != null;
  bool visibleFor(int seat) => to == null || to == seat || from == seat;

  Map<String, Object?> toJson() =>
      {'from': from, 'name': name, 'text': text, 'at': at.millisecondsSinceEpoch, 'to': ?to};
}
