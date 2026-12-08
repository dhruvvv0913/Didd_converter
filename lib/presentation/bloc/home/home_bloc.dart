import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/prefs.dart';
import 'home_event.dart';
import 'home_state.dart';

class HomeBloc extends Bloc<HomeEvent, HomeState> {
  HomeBloc() : super(HomeState.initial()) {
    on<HomeStarted>(_onStarted);
    on<HomeModeChanged>(_onModeChanged);
    on<HomePlayersCountChanged>(_onPlayersCountChanged);
    on<HomeHumansCountChanged>(_onHumansCountChanged);
    on<HomeNameChanged>(_onNameChanged);
    on<HomeRoundsChanged>((e, emit) => emit(state.copyWith(rounds: e.rounds)));
    on<HomeSeedChanged>(_onSeedChanged);
    on<HomeHumanNameChanged>(_onHumanNameChanged);
    on<HomeClearSavedMatchRequested>(_onClearSavedMatch);
    on<HomeClearOnlineSeatRequested>(_onClearOnlineSeat);
  }

  void _onStarted(HomeStarted event, Emitter<HomeState> emit) {
    emit(state.copyWith(
      name: Prefs.name.value.trim(),
      savedMatch: Prefs.savedMatch.value,
      savedMatchLabel: Prefs.savedMatchLabel.value,
      onlineSeat: Prefs.onlineSeat.value,
      tutorialDone: Prefs.tutorialDone.value,
    ));
  }

  void _onModeChanged(HomeModeChanged event, Emitter<HomeState> emit) {
    emit(state.copyWith(mode: event.mode));
  }

  void _onPlayersCountChanged(HomePlayersCountChanged event, Emitter<HomeState> emit) {
    final newHumans = state.humans > event.players ? event.players : state.humans;
    emit(state.copyWith(players: event.players, humans: newHumans));
  }

  void _onHumansCountChanged(HomeHumansCountChanged event, Emitter<HomeState> emit) {
    emit(state.copyWith(humans: event.humans.clamp(2, state.players)));
  }

  void _onNameChanged(HomeNameChanged event, Emitter<HomeState> emit) {
    Prefs.name.value = event.name.trim();
    emit(state.copyWith(name: event.name));
  }

  void _onSeedChanged(HomeSeedChanged event, Emitter<HomeState> emit) {
    emit(state.copyWith(seed: event.seed));
  }

  void _onHumanNameChanged(HomeHumanNameChanged event, Emitter<HomeState> emit) {
    final updated = List<String>.from(state.humanNames);
    if (event.index < updated.length) {
      updated[event.index] = event.name;
    }
    emit(state.copyWith(humanNames: updated));
  }

  void _onClearSavedMatch(HomeClearSavedMatchRequested event, Emitter<HomeState> emit) {
    Prefs.savedMatch.value = '';
    Prefs.savedMatchLabel.value = '';
    emit(state.copyWith(savedMatch: '', savedMatchLabel: ''));
  }

  void _onClearOnlineSeat(HomeClearOnlineSeatRequested event, Emitter<HomeState> emit) {
    Prefs.onlineSeat.value = '';
    emit(state.copyWith(onlineSeat: ''));
  }
}
