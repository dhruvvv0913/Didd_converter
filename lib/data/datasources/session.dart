import 'package:flutter/foundation.dart';
import '../../core/game_core.dart';
import 'game_controller.dart';

abstract class MatchSession extends ChangeNotifier {
  PlayerView get view;
  int get viewer => view.viewer;

  /// False only online in the lobby, before the first [view] arrives.
  bool get hasView => true;
  bool get busy;
  bool get handoffPending => false;
  void acknowledgeHandoff() {}

  String? perform(GameAction action);

  void finishForecast();
  bool forecastFinished(int seat);

  DateTime? get deadline => null;
  String? get banner => null;
  Stream<String> get errors => const Stream.empty();
  MatchSetup? get rematch => null;

  bool get isOnline => false;
  bool get canRestart => false;
  void restart() {}

  bool get seatLost => false;
  bool get canReconnect => false;
  void reconnect() {}

  void leave() {}

  bool get hasChat => false;
  List<ChatLine> get chat => const [];
  int get unreadChat => 0;
  void markChatRead() {}
  void sendChat(String text, {int? to}) {}

  List<SeatInfo> get seatInfo => const [];

  bool get tutorial => false;
  final Set<String> lessonsSeen = {};

  void dismissLesson(String id) {
    if (lessonsSeen.add(id)) notifyListeners();
  }
}
