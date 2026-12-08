import 'package:flutter/foundation.dart';
import '../../../data/datasources/net_session.dart';

enum OnlineStatus { initial, connecting, lobby, inMatch, error }

@immutable
class OnlineState {
  final OnlineStatus status;
  final NetSession? session;
  final String? errorMessage;
  final bool creating;
  final int players;
  final String timers;

  const OnlineState({
    this.status = OnlineStatus.initial,
    this.session,
    this.errorMessage,
    this.creating = true,
    this.players = 4,
    this.timers = 'normal',
  });

  bool get inLobby => session?.inLobby ?? false;
  bool get inMatch => session?.inMatch ?? false;
  bool get isHost => session?.isHost ?? false;

  OnlineState copyWith({
    OnlineStatus? status,
    NetSession? session,
    String? errorMessage,
    bool? creating,
    int? players,
    String? timers,
  }) {
    return OnlineState(
      status: status ?? this.status,
      session: session ?? this.session,
      errorMessage: errorMessage,
      creating: creating ?? this.creating,
      players: players ?? this.players,
      timers: timers ?? this.timers,
    );
  }
}
