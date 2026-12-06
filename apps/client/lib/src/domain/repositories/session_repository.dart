import '../../game_controller.dart';

/// Clean Architecture Repository interface for Match Session management.
abstract class SessionRepository {
  GameController createOfflineMatch(MatchSetup setup, {Duration botDelay});
  GameController? restoreOfflineMatch(String text, {Duration botDelay});
  void saveMatch(String text, String label);
  void clearSavedMatch();
  void clearOnlineSeat();
}
