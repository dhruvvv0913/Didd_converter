import '../model/actions.dart';
import '../view/player_view.dart';
import 'heuristic_bot.dart';
import 'random_bot.dart';

/// A computer player. Bots only ever see a [PlayerView], exactly like a human client.
///
/// The host calls [decide] repeatedly; the bot returns the next action it wants, or null to
/// pass for now. Bots are stateful for the length of one match and must be deterministic
/// for a given seed.
abstract class Bot {
  Bot(this.seat);

  final int seat;

  String get kind;

  GameAction? decide(PlayerView view);

  /// The host refused [action] (it was illegal in the real state). Don't repeat it.
  void rejected(GameAction action, String reason) {}
}

enum BotKind {
  heuristic,
  random;

  Bot create(int seat, int seed) => switch (this) {
        BotKind.heuristic => HeuristicBot(seat, seed),
        BotKind.random => RandomBot(seat, seed),
      };
}
