import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/prefs.dart';
import '../../../data/datasources/net_session.dart';
import 'online_event.dart';
import 'online_state.dart';

class OnlineBloc extends Bloc<OnlineEvent, OnlineState> {
  Connector? _connector;

  OnlineBloc() : super(const OnlineState()) {
    on<OnlineInitRequested>(_onInit);
    on<OnlineCreateRoomRequested>(_onCreateRoom);
    on<OnlineJoinRoomRequested>(_onJoinRoom);
    on<OnlineResumeRoomRequested>(_onResumeRoom);
    on<OnlineSessionUpdated>(_onSessionUpdated);
    on<OnlineStartMatchRequested>(_onStartMatch);
    on<OnlineLeaveRequested>(_onLeave);
  }

  void _onInit(OnlineInitRequested event, Emitter<OnlineState> emit) {
    _connector = event.connector;
    if (event.resume case final seat?) {
      add(OnlineResumeRoomRequested(seat));
    } else if (event.joinCode != null && event.joinCode!.length == 4 && event.autoJoin) {
      final defaultUri = Uri.parse(NetSession.defaultUrl());
      add(OnlineJoinRoomRequested(url: defaultUri, name: event.name, code: event.joinCode!));
    }
  }

  void _onCreateRoom(OnlineCreateRoomRequested event, Emitter<OnlineState> emit) {
    emit(state.copyWith(status: OnlineStatus.connecting, creating: true, players: event.players, timers: event.timers));
    final session = _newSession(event.url);
    session.create(name: event.name, players: event.players, timers: event.timers, rounds: event.rounds, seed: event.seed);
    emit(state.copyWith(session: session, status: OnlineStatus.lobby));
  }

  void _onJoinRoom(OnlineJoinRoomRequested event, Emitter<OnlineState> emit) {
    emit(state.copyWith(status: OnlineStatus.connecting, creating: false));
    final session = _newSession(event.url);
    session.join(code: event.code, name: event.name);
    emit(state.copyWith(session: session, status: OnlineStatus.lobby));
  }

  void _onResumeRoom(OnlineResumeRoomRequested event, Emitter<OnlineState> emit) {
    emit(state.copyWith(status: OnlineStatus.connecting, creating: false));
    final session = _newSession(event.seat.url);
    session.resume(code: event.seat.code, token: event.seat.token);
    emit(state.copyWith(session: session, status: OnlineStatus.lobby));
  }

  void _onSessionUpdated(OnlineSessionUpdated event, Emitter<OnlineState> emit) {
    final session = event.netSession;
    _remember(session);
    if (session.inMatch) {
      emit(state.copyWith(status: OnlineStatus.inMatch, session: session));
    } else if (session.inLobby) {
      emit(state.copyWith(status: OnlineStatus.lobby, session: session));
    } else {
      emit(state.copyWith(session: session));
    }
  }

  void _onStartMatch(OnlineStartMatchRequested event, Emitter<OnlineState> emit) {
    state.session?.start();
  }

  void _onLeave(OnlineLeaveRequested event, Emitter<OnlineState> emit) {
    state.session?.leave();
    emit(state.copyWith(status: OnlineStatus.initial, session: null));
  }

  NetSession _newSession(Uri url) {
    state.session?.dispose();
    final session = NetSession(url, connector: _connector);
    session.addListener(() {
      add(OnlineSessionUpdated(session));
    });
    return session;
  }

  void _remember(NetSession s) {
    if (s.seatLost) {
      Prefs.onlineSeat.value = '';
    } else if (s.code != null && s.token != null) {
      Prefs.onlineSeat.value = SavedSeat(url: s.url, code: s.code!, token: s.token!).encode();
    }
  }

  @override
  Future<void> close() {
    state.session?.dispose();
    return super.close();
  }
}
