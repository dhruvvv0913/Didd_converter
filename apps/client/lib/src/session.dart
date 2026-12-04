import 'package:flutter/foundation.dart';
import 'package:game_core/game_core.dart';

import 'game_controller.dart';

/// What the game screen needs from a match, offline ([GameController]) or online ([NetSession]).
abstract class MatchSession extends ChangeNotifier {
  /// What the person holding the device may see. Never the full state.
  PlayerView get view;
  int get viewer => view.viewer;

  /// False only online in the lobby, before the first [view] arrives.
  bool get hasView => true;

  /// Bots or the server are working; the UI shows a small spinner.
  bool get busy;

  /// Pass-and-play only: hide the screen until the next person holds the device.
  bool get handoffPending => false;
  void acknowledgeHandoff() {}

  /// Sends a player action. Returns an error right away if it is clearly illegal; online, the
  /// server may still refuse it later through [errors].
  String? perform(GameAction action);

  void finishForecast();
  bool forecastFinished(int seat);

  /// When the current phase ends by itself (online timers), if it does.
  DateTime? get deadline => null;

  /// A notice to show above the game (connection trouble, a bot covering for you), or null.
  String? get banner => null;

  /// Problems reported after [perform] returned (server rejections, lost connection).
  Stream<String> get errors => const Stream.empty();

  /// The same table again with a new island, if this session can do that.
  MatchSetup? get rematch => null;

  bool get isOnline => false;

  /// Online, after a match: this player may start another one at the same table.
  bool get canRestart => false;
  void restart() {}

  /// Online: this device no longer holds a seat in the match (it left, or the room closed).
  bool get seatLost => false;

  /// Online: the connection is down and [reconnect] may bring it back.
  bool get canReconnect => false;
  void reconnect() {}

  /// Give up the seat (online, a bot takes over).
  void leave() {}

  /// Online chat. Offline sessions have none (everyone is at the same table).
  bool get hasChat => false;
  List<ChatLine> get chat => const [];
  int get unreadChat => 0;
  void markChatRead() {}
  void sendChat(String text, {int? to}) {}

  /// Who sits where, for online sessions (names, bots, connection status).
  List<SeatInfo> get seatInfo => const [];

  /// A guided first game: the screen shows walkthrough lessons as situations come up.
  bool get tutorial => false;

  /// Walkthrough lessons already dismissed in this match.
  final Set<String> lessonsSeen = {};

  void dismissLesson(String id) {
    if (lessonsSeen.add(id)) notifyListeners();
  }
}
