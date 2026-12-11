import '../bots/bot.dart';
import '../engine/engine.dart';
import '../engine/invariants.dart' as invariants;
import '../model/actions.dart';
import '../model/game_state.dart';
import '../view/player_view.dart';
import 'replay.dart';

/// The outcome of one simulated match.
class MatchReport {
  MatchReport({
    required this.state,
    required this.replay,
    required this.illegalActions,
    required this.violations,
    required this.steps,
    this.error,
    this.stackTrace,
  });

  final GameState state;
  final Replay replay;

  /// Actions bots tried that the host refused.
  final int illegalActions;

  /// Invariant violations (empty in a healthy engine).
  final List<String> violations;
  final int steps;

  /// An exception thrown by the engine or a bot (null in a healthy run).
  final Object? error;
  final StackTrace? stackTrace;

  bool get ok => error == null && violations.isEmpty && state.isOver;
}

/// Plays a whole match between bots, acting as the host: it asks bots for actions,
/// refuses illegal ones, and ends phases when everyone has passed.
class MatchRunner {
  MatchRunner({
    required this.config,
    required this.bots,
    this.checkInvariants = true,
    this.maxStepsPerMatch = 20000,
    this.maxActionsPerPhase = 30,
    this.onAction,
  }) : assert(bots.length == config.playerCount);

  final GameConfig config;
  final List<Bot> bots;
  final bool checkInvariants;
  final int maxStepsPerMatch;

  /// Per bot, per phase: stops a confused bot from stalling the match.
  final int maxActionsPerPhase;

  /// Called after every applied action (for --watch and the app's bot turns).
  final void Function(GameAction action, GameState state)? onAction;

  MatchReport run() {
    final n = config.playerCount;
    final actions = <GameAction>[];
    final violations = <String>[];
    var illegal = 0;
    var steps = 0;
    GameState s;
    try {
      s = Engine.newGame(config);
    } catch (e, st) {
      throw StateError('newGame failed for seed ${config.seed}: $e\n$st');
    }
    var phaseKey = '';
    final used = List<int>.filled(n, 0);
    try {
      while (!s.isOver) {
        if (++steps > maxStepsPerMatch) throw StateError('match did not finish in $maxStepsPerMatch steps');
        final key = '${s.round}:${s.phase.name}:${s.draftIndex}:${s.placementIndex}';
        if (key != phaseKey) {
          phaseKey = key;
          used.fillRange(0, n, 0);
        }
        GameAction? chosen;
        final start = s.round % n;
        for (var i = 0; i < n && chosen == null; i++) {
          final seat = (start + i) % n;
          if (used[seat] >= maxActionsPerPhase) continue;
          final action = bots[seat].decide(PlayerView.of(s, seat, includeLog: false));
          if (action == null) continue;
          used[seat]++;
          final error = action is PlayerAction && action.player != seat
              ? 'a bot may only act for its own seat'
              : (action is EndPhase ? 'bots cannot end phases' : Engine.validate(s, action));
          if (error != null) {
            illegal++;
            bots[seat].rejected(action, error);
            continue;
          }
          chosen = action;
        }
        final applied = chosen ?? const EndPhase();
        s = Engine.apply(s, applied);
        actions.add(applied);
        onAction?.call(applied, s);
        if (checkInvariants) {
          final v = invariants.checkInvariants(s);
          if (v.isNotEmpty) {
            violations.addAll(v.map((m) => 'after action ${actions.length} (${applied.type}): $m'));
            break;
          }
        }
      }
    } catch (e, st) {
      return MatchReport(
        state: s,
        replay: Replay(config, actions, meta: _meta),
        illegalActions: illegal,
        violations: violations,
        steps: steps,
        error: e,
        stackTrace: st,
      );
    }
    return MatchReport(
      state: s,
      replay: Replay(config, actions, meta: _meta),
      illegalActions: illegal,
      violations: violations,
      steps: steps,
    );
  }

  Map<String, Object?> get _meta => {
    'bots': [for (final b in bots) b.kind],
  };
}
