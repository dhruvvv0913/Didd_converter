import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/game_core.dart' hide GameEvent;
import '../../../data/datasources/session.dart';
import 'game_event.dart';
import 'game_state.dart';

class GameBloc extends Bloc<GameEvent, GameBlocState> {
  StreamSubscription<String>? _errorSubscription;

  GameBloc(MatchSession session, {bool ownsSession = false})
      : super(GameBlocState(
          session: session,
          view: session.view,
          handoffPending: session.handoffPending,
          busy: session.busy,
          banner: session.banner,
        )) {
    on<GameStarted>(_onStarted);
    on<GameSessionChanged>(_onSessionChanged);
    on<GameActionSubmitted>(_onActionSubmitted);
    on<GameForecastFinished>(_onForecastFinished);
    on<GameHandoffAcknowledged>(_onHandoffAcknowledged);
    on<GameDraftActionAdded>(_onDraftActionAdded);
    on<GameDraftActionRemoved>(_onDraftActionRemoved);
    on<GameDraftCleared>(_onDraftCleared);
    on<GameHexSelected>(_onHexSelected);
    on<GameGustModeToggled>(_onGustModeToggled);
    on<GameTabChanged>(_onTabChanged);
    on<GameChatSent>(_onChatSent);
    on<GameChatRead>(_onChatRead);
    on<GameLessonDismissed>(_onLessonDismissed);
    on<GameErrorReceived>(_onErrorReceived);
    on<GameReconnectRequested>(_onReconnect);
    on<GameLeaveRequested>(_onLeave);

    _listenToSession(session);
  }

  void _listenToSession(MatchSession session) {
    _errorSubscription?.cancel();
    _errorSubscription = session.errors.listen((err) {
      add(GameErrorReceived(err));
    });
    session.addListener(_onSessionListener);
  }

  void _onSessionListener() {
    add(GameSessionChanged(state.session));
  }

  void _onStarted(GameStarted event, Emitter<GameBlocState> emit) {
    _listenToSession(event.session);
    emit(state.copyWith(
      session: event.session,
      view: event.session.view,
      handoffPending: event.session.handoffPending,
      busy: event.session.busy,
      banner: event.session.banner,
    ));
  }

  void _onSessionChanged(GameSessionChanged event, Emitter<GameBlocState> emit) {
    final s = event.session;
    emit(state.copyWith(
      view: s.view,
      handoffPending: s.handoffPending,
      busy: s.busy,
      banner: s.banner,
    ));
  }

  void _onActionSubmitted(GameActionSubmitted event, Emitter<GameBlocState> emit) {
    final err = state.session.perform(event.action);
    if (err != null) {
      emit(state.copyWith(errorMessage: err));
    } else {
      emit(state.copyWith(clearErrorMessage: true));
    }
  }

  void _onForecastFinished(GameForecastFinished event, Emitter<GameBlocState> emit) {
    state.session.finishForecast();
  }

  void _onHandoffAcknowledged(GameHandoffAcknowledged event, Emitter<GameBlocState> emit) {
    state.session.acknowledgeHandoff();
    emit(state.copyWith(handoffPending: false));
  }

  void _onDraftActionAdded(GameDraftActionAdded event, Emitter<GameBlocState> emit) {
    final updated = List<ActOrder>.from(state.draft)..add(event.order);
    emit(state.copyWith(draft: updated));
  }

  void _onDraftActionRemoved(GameDraftActionRemoved event, Emitter<GameBlocState> emit) {
    final updated = List<ActOrder>.from(state.draft);
    if (event.index >= 0 && event.index < updated.length) {
      updated.removeAt(event.index);
    }
    emit(state.copyWith(draft: updated));
  }

  void _onDraftCleared(GameDraftCleared event, Emitter<GameBlocState> emit) {
    emit(state.copyWith(draft: const []));
  }

  void _onHexSelected(GameHexSelected event, Emitter<GameBlocState> emit) {
    if (event.hex == null) {
      emit(state.copyWith(clearSelected: true));
    } else {
      emit(state.copyWith(selected: event.hex));
    }
  }

  void _onGustModeToggled(GameGustModeToggled event, Emitter<GameBlocState> emit) {
    emit(state.copyWith(
      gustMode: event.enabled,
      gustFrom: event.from,
      clearGustFrom: event.from == null,
    ));
  }

  void _onTabChanged(GameTabChanged event, Emitter<GameBlocState> emit) {
    emit(state.copyWith(tabIndex: event.index));
    if (event.index == 5 && state.session.hasChat) {
      state.session.markChatRead();
    }
  }

  void _onChatSent(GameChatSent event, Emitter<GameBlocState> emit) {
    state.session.sendChat(event.text, to: event.to);
  }

  void _onChatRead(GameChatRead event, Emitter<GameBlocState> emit) {
    if (state.session.hasChat) {
      state.session.markChatRead();
    }
  }

  void _onLessonDismissed(GameLessonDismissed event, Emitter<GameBlocState> emit) {
    state.session.dismissLesson(event.lessonId);
  }

  void _onErrorReceived(GameErrorReceived event, Emitter<GameBlocState> emit) {
    emit(state.copyWith(errorMessage: event.error));
  }

  void _onReconnect(GameReconnectRequested event, Emitter<GameBlocState> emit) {
    if (state.session.canReconnect) {
      state.session.reconnect();
    }
  }

  void _onLeave(GameLeaveRequested event, Emitter<GameBlocState> emit) {
    state.session.leave();
  }

  @override
  Future<void> close() {
    _errorSubscription?.cancel();
    state.session.removeListener(_onSessionListener);
    return super.close();
  }
}
