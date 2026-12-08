import 'package:flutter/foundation.dart';

enum HomeMode { solo, passAndPlay }

@immutable
sealed class HomeEvent {
  const HomeEvent();
}

final class HomeStarted extends HomeEvent {
  const HomeStarted();
}

final class HomeModeChanged extends HomeEvent {
  final HomeMode mode;
  const HomeModeChanged(this.mode);
}

final class HomePlayersCountChanged extends HomeEvent {
  final int players;
  const HomePlayersCountChanged(this.players);
}

final class HomeHumansCountChanged extends HomeEvent {
  final int humans;
  const HomeHumansCountChanged(this.humans);
}

final class HomeNameChanged extends HomeEvent {
  final String name;
  const HomeNameChanged(this.name);
}

final class HomeRoundsChanged extends HomeEvent {
  final int rounds;
  const HomeRoundsChanged(this.rounds);
}

final class HomeSeedChanged extends HomeEvent {
  final String seed;
  const HomeSeedChanged(this.seed);
}

final class HomeHumanNameChanged extends HomeEvent {
  final int index;
  final String name;
  const HomeHumanNameChanged(this.index, this.name);
}

final class HomeClearSavedMatchRequested extends HomeEvent {
  const HomeClearSavedMatchRequested();
}

final class HomeClearOnlineSeatRequested extends HomeEvent {
  const HomeClearOnlineSeatRequested();
}
