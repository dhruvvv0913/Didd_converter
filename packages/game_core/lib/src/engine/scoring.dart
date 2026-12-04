part of 'engine.dart';

/// Ends the match and decides the winner(s) (GDD section 2).
void _endGame(_Ctx c, {required bool collapsed}) {
  final s = c.s;
  final scores = computeScores(s);
  final sal = s.salvager;
  final List<int> winners;
  final String reason;
  if (collapsed) {
    c.log('collapse', 'The island collapses into the sea!');
    if (sal != null && !sal.exposed) {
      winners = [sal.id];
      reason = 'salvager';
    } else {
      final eligible = [
        for (final p in s.players)
          if (p.loyalty != Loyalty.salvager) p.id,
      ];
      winners = _best(eligible, [
        (id) => s.players[id].honor,
        (id) => scores[id]!.total,
        (id) => buildingCount(s, id),
      ]);
      reason = 'honor';
    }
  } else {
    c.log('survive', 'The island survives the Great Tide!');
    final eligible = [
      for (final p in s.players)
        if (p.loyalty != Loyalty.salvager) p.id,
    ];
    winners = _best(eligible, [
      (id) => scores[id]!.total,
      (id) => s.players[id].honor,
      (id) => buildingCount(s, id),
      (id) => s.players[id].res.total,
    ]);
    reason = 'legacy';
  }
  s.result = GameResult(collapsed: collapsed, winners: winners, reason: reason, scores: scores);
  s.phase = Phase.gameOver;
  for (final p in s.players) {
    c.log(
      'reveal',
      '${p.name}: ${p.faction?.label}, ${p.loyalty == Loyalty.salvager ? 'the SALVAGER' : 'Islander'}, '
          'objective ${p.objective?.label} (${objectiveMet(s, p.id) ? 'met' : 'missed'}), Legacy ${scores[p.id]!.total}, Honor ${p.honor}.',
    );
  }
  final why = switch (reason) {
    'salvager' => 'the island collapsed while the Salvager was still hidden',
    'honor' => 'the most Honor when the island collapsed',
    _ => 'the most Legacy on an island that survived',
  };
  c.log('result', '${winners.map(c.name).join(' & ')} win${winners.length > 1 ? '' : 's'}: $why.');
}

/// Narrows [ids] by each key in turn (highest wins); remaining ties share the win.
List<int> _best(List<int> ids, List<int Function(int)> keys) {
  var pool = List.of(ids);
  for (final key in keys) {
    if (pool.length <= 1) break;
    final top = pool.map(key).reduce(math.max);
    pool = pool.where((id) => key(id) == top).toList();
  }
  return pool;
}
