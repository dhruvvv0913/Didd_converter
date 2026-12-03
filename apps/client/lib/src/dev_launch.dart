import 'package:game_core/game_core.dart';

import 'game_controller.dart';

/// Plays up to [steps] moves for the human seats with heuristic bots (dev tools, demos and tests).
/// Stops early at [untilPhase] in [untilRound] if given. Returns the moves made.
int autoPlayHumans(GameController c, int steps, {int? untilRound, Phase? untilPhase}) {
  final helpers = {for (final h in c.humans) h: BotKind.heuristic.create(h, c.setup.seed + 100 + h)};
  var made = 0;
  while (!c.state.isOver && made < steps) {
    if (untilRound != null && c.state.round >= untilRound && (untilPhase == null || c.state.phase == untilPhase)) break;
    made++;
    if (c.handoffPending) {
      c.acknowledgeHandoff();
      continue;
    }
    if (!c.viewerMustAct) break;
    final bot = helpers[c.viewer]!;
    final action = bot.decide(c.view);
    if (action == null) {
      if (c.state.phase != Phase.forecast) break;
      c.finishForecast();
    } else if (c.perform(action) case final error?) {
      bot.rejected(action, error);
    }
  }
  return made;
}

/// `?play=4&seed=7&round=5&phase=act` opens straight into a solo match that the bots have
/// already played up to that point. Handy for screenshots and for testing one phase.
class DevLaunch {
  DevLaunch({required this.players, required this.seed, this.round, this.phase, this.humans = 1});

  static DevLaunch? fromUri(Uri uri) {
    final q = uri.queryParameters;
    final players = int.tryParse(q['play'] ?? '');
    if (players == null || players < Rules.minPlayers || players > Rules.maxPlayers) return null;
    return DevLaunch(
      players: players,
      seed: int.tryParse(q['seed'] ?? '') ?? 1,
      round: int.tryParse(q['round'] ?? ''),
      phase: Phase.values.asNameMap()[q['phase']],
      humans: (int.tryParse(q['humans'] ?? '') ?? 1).clamp(1, players),
    );
  }

  final int players;
  final int seed;
  final int? round;
  final Phase? phase;
  final int humans;

  GameController controller() {
    final setup = humans > 1
        ? MatchSetup.passAndPlay(humans: humans, players: players, seed: seed)
        : MatchSetup.solo(players: players, seed: seed);
    final c = GameController(setup, botDelay: Duration.zero)..start();
    if (round != null) autoPlayHumans(c, 100000, untilRound: round, untilPhase: phase);
    if (c.handoffPending) c.acknowledgeHandoff();
    c.botDelay = const Duration(milliseconds: 350);
    return c;
  }
}
