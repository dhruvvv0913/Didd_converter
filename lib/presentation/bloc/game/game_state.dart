import 'package:flutter/foundation.dart';
import '../../../core/game_core.dart' hide GameEvent;
import '../../../data/datasources/session.dart';

@immutable
class GameBlocState {
  final MatchSession session;
  final PlayerView view;
  final Hex? selected;
  final List<ActOrder> draft;
  final bool gustMode;
  final Hex? gustFrom;
  final int tabIndex;
  final bool handoffPending;
  final bool busy;
  final String? banner;
  final String? errorMessage;
  final bool titleSaysYourMove;

  const GameBlocState({
    required this.session,
    required this.view,
    this.selected,
    this.draft = const [],
    this.gustMode = false,
    this.gustFrom,
    this.tabIndex = 0,
    this.handoffPending = false,
    this.busy = false,
    this.banner,
    this.errorMessage,
    this.titleSaysYourMove = false,
  });

  bool get isGameOver => view.state.isOver;

  GameBlocState copyWith({
    MatchSession? session,
    PlayerView? view,
    Hex? selected,
    bool clearSelected = false,
    List<ActOrder>? draft,
    bool? gustMode,
    Hex? gustFrom,
    bool clearGustFrom = false,
    int? tabIndex,
    bool? handoffPending,
    bool? busy,
    String? banner,
    String? errorMessage,
    bool clearErrorMessage = false,
    bool? titleSaysYourMove,
  }) {
    return GameBlocState(
      session: session ?? this.session,
      view: view ?? this.view,
      selected: clearSelected ? null : (selected ?? this.selected),
      draft: draft ?? this.draft,
      gustMode: gustMode ?? this.gustMode,
      gustFrom: clearGustFrom ? null : (gustFrom ?? this.gustFrom),
      tabIndex: tabIndex ?? this.tabIndex,
      handoffPending: handoffPending ?? this.handoffPending,
      busy: busy ?? this.busy,
      banner: banner ?? this.banner,
      errorMessage: clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      titleSaysYourMove: titleSaysYourMove ?? this.titleSaysYourMove,
    );
  }
}
