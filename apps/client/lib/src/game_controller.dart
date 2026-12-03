import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:game_core/game_core.dart';

enum SeatKind { human, bot }

/// Who sits where in a local match.
class MatchSetup {
  MatchSetup({required this.seed, required this.names, required this.seats})
      : assert(names.length == seats.length);

  /// One human against bots.
  factory MatchSetup.solo({required int players, required int seed, String name = 'You'}) => MatchSetup(
        seed: seed,
        names: [name, for (var i = 1; i < players; i++) _botNames[i - 1]],
        seats: [SeatKind.human, for (var i = 1; i < players; i++) SeatKind.bot],
      );

  /// Several humans sharing one device; any remaining seats are bots.
  factory MatchSetup.passAndPlay({required int humans, required int players, required int seed}) => MatchSetup(
        seed: seed,
        names: [
          for (var i = 0; i < players; i++) i < humans ? 'Player ${i + 1}' : _botNames[i - humans],
        ],
        seats: [for (var i = 0; i < players; i++) i < humans ? SeatKind.human : SeatKind.bot],
      );

  static const _botNames = ['Kai (bot)', 'Mira (bot)', 'Tavi (bot)', 'Rua (bot)'];

  final int seed;
  final List<String> names;
  final List<SeatKind> seats;
}

/// The local host for an offline match: owns the real state, runs the bots, and decides
/// which human is looking at the device. The UI only ever reads [view].
class GameController extends ChangeNotifier {
  GameController(this.setup, {this.botDelay = const Duration(milliseconds: 300)})
      : _state = Engine.newGame(GameConfig(seed: setup.seed, playerNames: setup.names)) {
    _bots = [
      for (var i = 0; i < setup.seats.length; i++)
        setup.seats[i] == SeatKind.bot ? BotKind.heuristic.create(i, setup.seed) : null,
    ];
    humans = [
      for (var i = 0; i < setup.seats.length; i++)
        if (setup.seats[i] == SeatKind.human) i,
    ];
    _viewer = _pendingHuman() ?? humans.first;
  }

  final MatchSetup setup;

  /// Pause before each visible bot action, so people can follow along.
  Duration botDelay;

  GameState _state;
  late final List<Bot?> _bots;
  late final List<int> humans;
  late int _viewer;
  final List<GameAction> actions = [];

  bool _pumping = false;
  bool _disposed = false;
  String _phaseKey = '';
  final Map<int, int> _budget = {};
  final Set<int> _forecastDone = {};
  int _forecastRound = -1;

  /// Pass-and-play: the device must be handed to [viewer] before showing their screen.
  bool handoffPending = false;

  GameState get state => _state;
  int get viewer => _viewer;
  bool get isPassAndPlay => humans.length > 1;
  PlayerView get view => PlayerView.of(_state, _viewer);
  bool isHuman(int seat) => _bots[seat] == null;
  bool get busy => _pumping;

  /// True if the current viewer still has something to do in this phase.
  bool get viewerMustAct => _needsInput(_viewer);

  void start() => unawaited(_pump());

  /// A human action from the UI. Returns an error message, or null on success.
  String? perform(GameAction action) {
    if (action is PlayerAction && action.player != _viewer) return 'It is not your seat.';
    final error = Engine.validate(_state, action);
    if (error != null) return error;
    _apply(action);
    _refreshViewer();
    notifyListeners();
    unawaited(_pump());
    return null;
  }

  /// The viewer is finished with the Forecast phase.
  void finishForecast() {
    if (_state.phase != Phase.forecast) return;
    _forecastDone.add(_viewer);
    _refreshViewer();
    notifyListeners();
    unawaited(_pump());
  }

  bool forecastFinished(int seat) => _forecastRound == _state.round && _forecastDone.contains(seat);

  void acknowledgeHandoff() {
    handoffPending = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _apply(GameAction action) {
    _state = Engine.apply(_state, action);
    actions.add(action);
    if (_state.phase == Phase.forecast && _forecastRound != _state.round) {
      _forecastRound = _state.round;
      _forecastDone.clear();
    }
  }

  Future<void> _pump() async {
    if (_pumping || _disposed) return;
    _pumping = true;
    notifyListeners();
    try {
      while (!_state.isOver && !_disposed) {
        final action = _nextBotAction() ?? (_shouldEndPhase() ? const EndPhase() : null);
        if (action == null) break;
        if (botDelay > Duration.zero && _isWorthWatching(action)) {
          await Future<void>.delayed(botDelay);
          if (_disposed) return;
          if (Engine.validate(_state, action) != null) continue; // a human acted meanwhile
        }
        _apply(action);
        _refreshViewer();
        notifyListeners();
      }
    } finally {
      _pumping = false;
    }
    if (_disposed) return;
    _refreshViewer();
    notifyListeners();
  }

  static bool _isWorthWatching(GameAction a) =>
      a is PickFaction ||
      a is PlaceStart ||
      a is ProposeTrade ||
      a is AcceptTrade ||
      a is Accuse ||
      a is Steer ||
      a is Gust ||
      a is Quarantine ||
      a is Proclaim;

  GameAction? _nextBotAction() {
    final s = _state;
    final key = '${s.round}:${s.phase.name}:${s.draftIndex}:${s.placementIndex}';
    if (key != _phaseKey) {
      _phaseKey = key;
      _budget.clear();
    }
    final n = s.playerCount;
    for (var i = 0; i < n; i++) {
      final seat = (s.round + i) % n;
      final bot = _bots[seat];
      if (bot == null || (_budget[seat] ?? 0) >= 30) continue;
      final action = bot.decide(PlayerView.of(s, seat, includeLog: false));
      if (action == null) continue;
      _budget[seat] = (_budget[seat] ?? 0) + 1;
      final error = action is PlayerAction && action.player != seat ? 'wrong seat' : Engine.validate(s, action);
      if (error != null) {
        bot.rejected(action, error);
        continue;
      }
      return action;
    }
    return null;
  }

  /// Nobody (bot) wants to act: should the host move the game on?
  bool _shouldEndPhase() {
    final s = _state;
    return switch (s.phase) {
      Phase.factionDraft => !isHuman(s.draftOrder[s.draftIndex]),
      Phase.placement => !isHuman(s.placementOrder[s.placementIndex].player),
      Phase.objectives => humans.every((h) => s.players[h].objective != null),
      Phase.forecast => humans.every(forecastFinished),
      Phase.negotiate => humans.every((h) => s.players[h].ready) &&
          (s.vote == null || humans.every((h) => !s.vote!.voters.contains(h) || s.vote!.votes.containsKey(h))),
      Phase.act => humans.every(s.submittedActs.containsKey),
      Phase.gameOver => false,
    };
  }

  bool _needsInput(int seat) {
    final s = _state;
    final p = s.players[seat];
    return switch (s.phase) {
      Phase.factionDraft => s.draftOrder[s.draftIndex] == seat,
      Phase.placement => s.placementOrder[s.placementIndex].player == seat,
      Phase.objectives => p.objective == null,
      Phase.forecast => !forecastFinished(seat),
      Phase.negotiate =>
        (s.vote != null && s.vote!.voters.contains(seat) && !s.vote!.votes.containsKey(seat)) || !p.ready,
      Phase.act => !s.submittedActs.containsKey(seat),
      Phase.gameOver => false,
    };
  }

  int? _pendingHuman() {
    final s = _state;
    if (s.phase == Phase.negotiate && s.vote != null) {
      for (final h in humans) {
        if (s.vote!.voters.contains(h) && !s.vote!.votes.containsKey(h)) return h;
      }
    }
    for (final h in humans) {
      if (_needsInput(h)) return h;
    }
    return null;
  }

  void _refreshViewer() {
    if (!isPassAndPlay) return;
    if (_needsInput(_viewer) && !(_state.phase == Phase.negotiate && _state.vote != null)) return;
    final next = _pendingHuman();
    if (next != null && next != _viewer) {
      _viewer = next;
      handoffPending = true;
    }
  }
}
