import 'package:flutter/foundation.dart';
import '../../../core/game_core.dart';
import '../../../data/datasources/net_session.dart';

@immutable
sealed class OnlineEvent {
  const OnlineEvent();
}

final class OnlineInitRequested extends OnlineEvent {
  final SavedSeat? resume;
  final String? joinCode;
  final bool autoJoin;
  final String name;
  final Connector? connector;

  const OnlineInitRequested({
    this.resume,
    this.joinCode,
    this.autoJoin = true,
    required this.name,
    this.connector,
  });
}

final class OnlineCreateRoomRequested extends OnlineEvent {
  final Uri url;
  final String name;
  final int players;
  final String timers;
  final int rounds;
  final int? seed;

  const OnlineCreateRoomRequested({
    required this.url,
    required this.name,
    required this.players,
    required this.timers,
    this.rounds = Rules.defaultRounds,
    this.seed,
  });
}

final class OnlineJoinRoomRequested extends OnlineEvent {
  final Uri url;
  final String name;
  final String code;

  const OnlineJoinRoomRequested({
    required this.url,
    required this.name,
    required this.code,
  });
}

final class OnlineResumeRoomRequested extends OnlineEvent {
  final SavedSeat seat;
  const OnlineResumeRoomRequested(this.seat);
}

final class OnlineSessionUpdated extends OnlineEvent {
  final NetSession netSession;
  const OnlineSessionUpdated(this.netSession);
}

final class OnlineStartMatchRequested extends OnlineEvent {
  const OnlineStartMatchRequested();
}

final class OnlineLeaveRequested extends OnlineEvent {
  const OnlineLeaveRequested();
}
