import 'package:flutter/foundation.dart';
import '../../../core/game_core.dart' hide GameEvent;
import '../../../data/datasources/session.dart';

@immutable
sealed class GameEvent {
  const GameEvent();
}

final class GameStarted extends GameEvent {
  final MatchSession session;
  final bool ownsSession;
  const GameStarted({required this.session, this.ownsSession = false});
}

final class GameSessionChanged extends GameEvent {
  final MatchSession session;
  const GameSessionChanged(this.session);
}

final class GameActionSubmitted extends GameEvent {
  final GameAction action;
  const GameActionSubmitted(this.action);
}

final class GameForecastFinished extends GameEvent {
  const GameForecastFinished();
}

final class GameHandoffAcknowledged extends GameEvent {
  const GameHandoffAcknowledged();
}

final class GameDraftActionAdded extends GameEvent {
  final ActOrder order;
  const GameDraftActionAdded(this.order);
}

final class GameDraftActionRemoved extends GameEvent {
  final int index;
  const GameDraftActionRemoved(this.index);
}

final class GameDraftCleared extends GameEvent {
  const GameDraftCleared();
}

final class GameHexSelected extends GameEvent {
  final Hex? hex;
  const GameHexSelected(this.hex);
}

final class GameGustModeToggled extends GameEvent {
  final bool enabled;
  final Hex? from;
  const GameGustModeToggled({required this.enabled, this.from});
}

final class GameTabChanged extends GameEvent {
  final int index;
  const GameTabChanged(this.index);
}

final class GameChatSent extends GameEvent {
  final String text;
  final int? to;
  const GameChatSent({required this.text, this.to});
}

final class GameChatRead extends GameEvent {
  const GameChatRead();
}

final class GameLessonDismissed extends GameEvent {
  final String lessonId;
  const GameLessonDismissed(this.lessonId);
}

final class GameErrorReceived extends GameEvent {
  final String error;
  const GameErrorReceived(this.error);
}

final class GameReconnectRequested extends GameEvent {
  const GameReconnectRequested();
}

final class GameLeaveRequested extends GameEvent {
  const GameLeaveRequested();
}
