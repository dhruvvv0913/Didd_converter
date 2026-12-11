import '../model/game_state.dart';

/// One line of the end-of-match story: who stood out, and the round that hurt most.
class Highlight {
  const Highlight(this.title, this.text, {this.players = const []});

  final String title;
  final String text;

  /// The players it is about (for colour dots), if any.
  final List<int> players;

  @override
  String toString() => '$title: $text';
}

final _collapseRise = RegExp(r'Collapse \+(\d+)');

/// Collapse added in each round (disasters and the Great Tide), read from the public log.
Map<int, int> collapseByRound(GameState s) {
  final out = <int, int>{};
  for (final e in s.log) {
    if ((e.kind != 'collapse' && e.kind != 'tide') || e.visibleTo != null) continue;
    final m = _collapseRise.firstMatch(e.text);
    if (m != null) out[e.round] = (out[e.round] ?? 0) + int.parse(m.group(1)!);
  }
  return out;
}

/// A few talking points for the end of a match. Uses only what is public once the match is
/// over, so every seat sees the same list.
List<Highlight> matchHighlights(GameState s) {
  final out = <Highlight>[];
  String names(List<int> ids) => ids.map((i) => s.players[i].name).join(' & ');

  /// The players with the highest positive [value], or none.
  List<int> top(int Function(Player p) value) {
    var best = 0;
    var ids = <int>[];
    for (final p in s.players) {
      final v = value(p);
      if (v > best) {
        best = v;
        ids = [p.id];
      } else if (v == best && v > 0) {
        ids.add(p.id);
      }
    }
    return ids;
  }

  final byRound = collapseByRound(s);
  if (byRound.isNotEmpty) {
    final worst = byRound.entries.reduce((a, b) => b.value > a.value ? b : a);
    final card = s.schedule[worst.key];
    out.add(
      Highlight(
        'Darkest hour',
        card == null
            ? 'Round ${worst.key}: Collapse rose by ${worst.value}.'
            : 'Round ${worst.key}, the ${card.type.label} (severity ${card.severity}): Collapse rose by ${worst.value}.',
      ),
    );
  } else if (!(s.result?.collapsed ?? false)) {
    out.add(const Highlight('Untouched', 'No disaster ever added Collapse. The defenses held all game.'));
  }

  int pledged(Player p) => s.projects.values.fold(0, (sum, pr) => sum + (pr.pledgedBy[p.id] ?? 0));
  final defenders = top(pledged);
  if (defenders.isNotEmpty) {
    out.add(
      Highlight(
        'Island defender',
        "${names(defenders)} pledged the most to shared defenses: ${pledged(s.players[defenders.first])} Honor's worth.",
        players: defenders,
      ),
    );
  }

  final traders = top((p) => p.tradesCompleted);
  if (traders.isNotEmpty) {
    final n = s.players[traders.first].tradesCompleted;
    out.add(Highlight('Busiest trader', '${names(traders)} completed $n trade${n == 1 ? '' : 's'}.', players: traders));
  }

  final honorable = top((p) => p.honorEarned);
  if (honorable.isNotEmpty) {
    out.add(
      Highlight(
        'Most honorable',
        '${names(honorable)} earned ${s.players[honorable.first].honorEarned} Honor.',
        players: honorable,
      ),
    );
  }

  final unlucky = top((p) => p.buildingsLost);
  if (unlucky.isNotEmpty) {
    final n = s.players[unlucky.first].buildingsLost;
    out.add(
      Highlight(
        'Hardest hit',
        '${names(unlucky)} lost $n building${n == 1 ? '' : 's'} to disasters.',
        players: unlucky,
      ),
    );
  }
  return out;
}
