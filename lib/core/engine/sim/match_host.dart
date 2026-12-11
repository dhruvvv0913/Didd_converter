import '../bots/bot.dart';
import '../content/enums.dart';
import '../engine/engine.dart';
import '../model/actions.dart';
import '../model/game_state.dart';
import '../view/player_view.dart';

/// Runs one match with a mix of human and bot seats. Shared by the offline app and the
/// online server: it owns the real state, lets bots act and decides when a phase may end.
///
/// Humans act through [submit] and [finishForecast]. The caller repeatedly asks
/// [nextAutomatic] for the next bot move (or [EndPhase]) and [apply]s it, pacing as it likes.
class MatchHost {
  MatchHost(GameConfig config, List<Bot?> bots)
    : state = Engine.newGame(config),
      _bots = List.of(bots),
      assert(bots.length == config.playerCount);

  GameState state;
  final List<Bot?> _bots;
  final List<GameAction> actions = [];

  /// How many actions one bot may take in one phase step (stops a confused bot from looping).
  static const int botBudgetPerStep = 30;

  String _stepKey = '';
  final Map<int, int> _budget = {};
  final Set<int> _forecastDone = {};
  int _forecastRound = -1;

  int get playerCount => state.playerCount;
  bool isHuman(int seat) => _bots[seat] == null;
  List<int> get humans => [
    for (var i = 0; i < _bots.length; i++)
      if (_bots[i] == null) i,
  ];
  Bot? botAt(int seat) => _bots[seat];

  /// Hand [seat] to a bot (a player left) or back to a human (null).
  void setBot(int seat, Bot? bot) => _bots[seat] = bot;

  PlayerView viewFor(int seat, {bool includeLog = true}) => PlayerView.of(state, seat, includeLog: includeLog);

  /// A human's action. Returns an error message, or null once it is applied.
  String? submit(int seat, GameAction action) {
    if (action is EndPhase) return 'Players cannot end the phase.';
    if (action is PlayerAction && action.player != seat) return 'It is not your seat.';
    final error = Engine.validate(state, action);
    if (error != null) return error;
    apply(action);
    return null;
  }

  void apply(GameAction action) {
    state = Engine.apply(state, action);
    actions.add(action);
    if (state.phase == Phase.forecast && _forecastRound != state.round) {
      _forecastRound = state.round;
      _forecastDone.clear();
    }
  }

  /// [seat] is done looking at the forecast.
  bool finishForecast(int seat) {
    if (state.phase != Phase.forecast) return false;
    _syncForecast();
    return _forecastDone.add(seat);
  }

  bool forecastFinished(int seat) => _forecastRound == state.round && _forecastDone.contains(seat);

  void _syncForecast() {
    if (_forecastRound != state.round) {
      _forecastRound = state.round;
      _forecastDone.clear();
    }
  }

  /// The next move the host should make by itself: a bot action, or [EndPhase] once every
  /// human is done. Null while waiting for a human (or when the game is over).
  GameAction? nextAutomatic() {
    if (state.isOver) return null;
    return _nextBotAction() ?? (_humansDone() ? const EndPhase() : null);
  }

  /// Plays every automatic move until a human is needed. Returns how many were made.
  int runAutomatic({int limit = 100000}) {
    var n = 0;
    while (n < limit) {
      final a = nextAutomatic();
      if (a == null) break;
      apply(a);
      n++;
    }
    return n;
  }

  /// Ends the current phase whatever the humans are doing (a timer ran out).
  void forceEndPhase() {
    if (state.isOver) return;
    apply(const EndPhase());
  }

  /// True if [seat] still has something to do in this phase.
  bool needsInput(int seat) {
    final s = state;
    if (s.isOver) return false;
    final p = s.players[seat];
    return switch (s.phase) {
      Phase.factionDraft => s.draftOrder[s.draftIndex] == seat,
      Phase.placement => s.placementOrder[s.placementIndex].player == seat,
      Phase.objectives => p.objective == null,
      Phase.forecast => !forecastFinished(seat),
      Phase.negotiate => mustVote(seat) || !p.ready,
      Phase.act => !s.submittedActs.containsKey(seat),
      Phase.gameOver => false,
    };
  }

  bool mustVote(int seat) {
    final v = state.vote;
    return v != null && v.voters.contains(seat) && !v.votes.containsKey(seat);
  }

  GameAction? _nextBotAction() {
    final s = state;
    final key = '${s.round}:${s.phase.name}:${s.draftIndex}:${s.placementIndex}';
    if (key != _stepKey) {
      _stepKey = key;
      _budget.clear();
    }
    final n = s.playerCount;
    for (var i = 0; i < n; i++) {
      final seat = (s.round + i) % n;
      final bot = _bots[seat];
      if (bot == null || (_budget[seat] ?? 0) >= botBudgetPerStep) continue;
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

  bool _humansDone() {
    final s = state;
    final h = humans;
    return switch (s.phase) {
      Phase.factionDraft => !isHuman(s.draftOrder[s.draftIndex]),
      Phase.placement => !isHuman(s.placementOrder[s.placementIndex].player),
      Phase.objectives => h.every((x) => s.players[x].objective != null),
      Phase.forecast => h.every(forecastFinished),
      Phase.negotiate => h.every((x) => s.players[x].ready && !mustVote(x)),
      Phase.act => h.every(s.submittedActs.containsKey),
      Phase.gameOver => false,
    };
  }
}
