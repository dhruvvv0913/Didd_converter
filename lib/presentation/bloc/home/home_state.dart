import 'package:flutter/foundation.dart';
import '../../../core/game_core.dart';
import '../../../core/prefs.dart';
import 'home_event.dart';

@immutable
class HomeState {
  final HomeMode mode;
  final int players;
  final int rounds;
  final int humans;
  final String name;
  final String seed;
  final List<String> humanNames;
  final String savedMatch;
  final String savedMatchLabel;
  final String onlineSeat;
  final bool tutorialDone;

  const HomeState({
    this.mode = HomeMode.solo,
    this.players = 4,
    this.rounds = Rules.defaultRounds,
    this.humans = 2,
    this.name = '',
    this.seed = '',
    this.humanNames = const ['', '', '', '', ''],
    this.savedMatch = '',
    this.savedMatchLabel = '',
    this.onlineSeat = '',
    this.tutorialDone = false,
  });

  factory HomeState.initial() {
    return HomeState(
      name: Prefs.name.value.trim(),
      savedMatch: Prefs.savedMatch.value,
      savedMatchLabel: Prefs.savedMatchLabel.value,
      onlineSeat: Prefs.onlineSeat.value,
      tutorialDone: Prefs.tutorialDone.value,
    );
  }

  HomeState copyWith({
    HomeMode? mode,
    int? players,
    int? rounds,
    int? humans,
    String? name,
    String? seed,
    List<String>? humanNames,
    String? savedMatch,
    String? savedMatchLabel,
    String? onlineSeat,
    bool? tutorialDone,
  }) {
    return HomeState(
      mode: mode ?? this.mode,
      players: players ?? this.players,
      rounds: rounds ?? this.rounds,
      humans: humans ?? this.humans,
      name: name ?? this.name,
      seed: seed ?? this.seed,
      humanNames: humanNames ?? this.humanNames,
      savedMatch: savedMatch ?? this.savedMatch,
      savedMatchLabel: savedMatchLabel ?? this.savedMatchLabel,
      onlineSeat: onlineSeat ?? this.onlineSeat,
      tutorialDone: tutorialDone ?? this.tutorialDone,
    );
  }
}
