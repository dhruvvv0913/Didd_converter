/// The online protocol: JSON objects with a `type`, one per WebSocket text frame.
///
/// Client → server:
///   create {name, players, seed?, timers?}   make a room and sit in seat 0 as its host
///   join {code, name}                        take the next open seat in a lobby
///   rejoin {code, token}                     come back to your seat (after a disconnect)
///   start {}                                 host only: bots fill the open seats, the match begins
///   action {action}                          any player action (see GameAction.toJson)
///   finishForecast {}                        done looking at the forecast
///   leave {}                                 give up the seat (a bot takes it in a match)
///   ping {}
///
/// Server → client:
///   joined {code, seat, token}               your seat; keep the token to rejoin
///   lobby {code, host, players, seats}       the waiting room changed
///   view {view, seats, forecastDone, deadline?}   your PlayerView after every change
///   error {message}
///   pong {}
abstract final class Protocol {
  static const int version = 1;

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
