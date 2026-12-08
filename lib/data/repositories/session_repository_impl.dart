import '../../core/prefs.dart';
import '../../domain/repositories/session_repository.dart';
import '../datasources/game_controller.dart';

class SessionRepositoryImpl implements SessionRepository {
  const SessionRepositoryImpl();

  @override
  GameController createOfflineMatch(MatchSetup setup, {Duration botDelay = const Duration(milliseconds: 300)}) {
    return GameController(setup, botDelay: botDelay);
  }

  @override
  GameController? restoreOfflineMatch(String text, {Duration botDelay = const Duration(milliseconds: 300)}) {
    return GameController.restore(text, botDelay: botDelay);
  }

  @override
  void saveMatch(String text, String label) {
    Prefs.savedMatch.value = text;
    Prefs.savedMatchLabel.value = label;
  }

  @override
  void clearSavedMatch() {
    Prefs.savedMatch.value = '';
    Prefs.savedMatchLabel.value = '';
  }

  @override
  void clearOnlineSeat() {
    Prefs.onlineSeat.value = '';
  }
}
