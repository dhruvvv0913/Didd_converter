part of 'engine.dart';

GameState _newGame(GameConfig config) {
  final n = config.playerCount;
  if (n < Rules.minPlayers || n > Rules.maxPlayers) {
    throw ArgumentError('Stormbound Isles needs ${Rules.minPlayers}-${Rules.maxPlayers} players, got $n.');
  }
  final rng = Rng(config.seed);
  final tiles = generateIsland(n, rng);
  final s = GameState(
    config: config,
    tiles: tiles,
    players: [for (var i = 0; i < n; i++) Player(i, config.playerNames[i])],
    collapseLimit: config.collapseLimit,
  );
  for (final t in ProjectType.values) {
    s.projects[t] = Project(t);
  }
  s.schedule = _buildSchedule(rng, config.rounds);
  s.draftOrder = [for (var i = 0; i < n; i++) i];
  rng.shuffle(s.draftOrder);
  s.phase = Phase.factionDraft;
  s.log.add(const GameEvent(0, 'setup', 'A new island rises from the sea. Choose your factions.'));
  s.rngState = rng.state;
  return s;
}

/// Rounds 3-12 each get a card; two random cards from rounds 4-12 are secretly Ominous.
/// With fewer than seven [types], a pile repeats them (each type once before any repeats),
/// never the same type twice in a row.
Map<int, DisasterCard> _buildSchedule(Rng rng, int rounds, [List<DisasterType> types = DisasterType.values]) {
  // Cards are drawn from the end of a pile, so later batches go in front.
  List<DisasterCard> pile(int severity) {
    final need = [
      for (var r = 1; r <= rounds; r++)
        if (Rules.severityForRound(r, rounds) == severity) r,
    ].length;
    var cards = <DisasterCard>[];
    do {
      final batch = [for (final t in types) DisasterCard(t, severity)];
      rng.shuffle(batch);
      if (cards.isNotEmpty && batch.length > 1 && batch.last.type == cards.first.type) {
        final first = batch.first;
        batch[0] = batch.last;
        batch[batch.length - 1] = first;
      }
      cards = [...batch, ...cards];
    } while (cards.length < need);
    return cards;
  }

  final calm = pile(1);
  final unrest = pile(2);
  final tide = pile(3);
  final schedule = <int, DisasterCard>{};
  for (var r = 1; r <= rounds; r++) {
    switch (Rules.severityForRound(r, rounds)) {
      case 1:
        schedule[r] = calm.removeLast();
      case 2:
        schedule[r] = unrest.removeLast();
      case 3:
        schedule[r] = tide.removeLast();
      default:
        break;
    }
    // Long matches: past the designed 12 rounds the storms keep growing (GDD 11).
    final extra = Rules.escalation(r);
    if (extra > 0) schedule[r] = DisasterCard(schedule[r]!.type, schedule[r]!.severity + extra);
  }
  final candidates = [
    for (final r in schedule.keys)
      if (schedule[r]!.severity >= 2) r,
  ];
  rng.shuffle(candidates);
  for (final r in candidates.take(Rules.ominousCards)) {
    schedule[r] = schedule[r]!.withOminous();
  }
  return schedule;
}

String? _validatePickFaction(GameState s, PickFaction a) {
  if (s.phase != Phase.factionDraft) return 'Not in the faction draft.';
  if (s.draftOrder[s.draftIndex] != a.player) return 'It is not your turn to pick.';
  if (s.players.any((p) => p.faction == a.faction)) return '${a.faction.label} is already taken.';
  return null;
}

void _pickFaction(_Ctx c, int player, Faction faction) {
  final s = c.s;
  s.players[player].faction = faction;
  c.log('draft', '${c.name(player)} leads the ${faction.label}.');
  s.draftIndex++;
  if (s.draftIndex >= s.playerCount) {
    // Only now is it known which disasters matter to the factions at the table.
    final inPlay = disastersInPlay(s);
    if (inPlay.length < DisasterType.values.length) {
      s.schedule = _buildSchedule(c.rng, s.rounds, [
        for (final t in DisasterType.values)
          if (inPlay.contains(t)) t,
      ]);
      c.log(
        'setup',
        'Disasters on this island: ${inPlay.map((t) => t.label).join(', ')}. '
            'The others cannot strike, and their defenses are not needed.',
      );
    }
    _dealObjectives(c);
  }
}

void _dealObjectives(_Ctx c) {
  final s = c.s;
  final deck = List.of(Objective.values);
  c.rng.shuffle(deck);
  var i = 0;
  for (final p in s.players) {
    p.dealtObjectives = [deck[i], deck[i + 1]];
    i += 2;
    c.log(
      'objectives',
      'Choose your secret objective: ${p.dealtObjectives.map((o) => o.label).join(' or ')}.',
      to: {p.id},
    );
  }
  s.phase = Phase.objectives;
}

String? _validateKeepObjective(GameState s, KeepObjective a) {
  if (s.phase != Phase.objectives) return 'Not choosing objectives now.';
  final p = s.players[a.player];
  if (p.objective != null) return 'You already chose an objective.';
  if (!p.dealtObjectives.contains(a.objective)) return 'That objective was not dealt to you.';
  return null;
}

void _keepObjective(_Ctx c, int player, Objective objective) {
  final s = c.s;
  s.players[player].objective = objective;
  c.log('objectives', 'You keep ${objective.label}: ${objective.description}.', to: {player});
  if (s.players.every((p) => p.objective != null)) {
    _dealLoyalty(c);
    _startPlacement(c);
  }
}

void _dealLoyalty(_Ctx c) {
  final s = c.s;
  if (c.rng.chance(Rules.salvagerChancePercent(s.playerCount))) {
    s.players[c.rng.nextInt(s.playerCount)].loyalty = Loyalty.salvager;
  }
  for (final p in s.players) {
    c.log(
      'loyalty',
      p.loyalty == Loyalty.salvager
          ? 'You are the SALVAGER. You win only if the island collapses while nobody has exposed you.'
          : 'You are an Islander. Keep the island alive.',
      to: {p.id},
    );
  }
}

void _startPlacement(_Ctx c) {
  final s = c.s;
  final order = s.draftOrder.reversed.toList();
  s.placementOrder = [
    for (final p in order) (player: p, settlement: true),
    for (final p in order.reversed) (player: p, settlement: false),
  ];
  s.placementIndex = 0;
  s.phase = Phase.placement;
  c.log('placement', 'Place your starting Settlement, then your Outpost.');
}

String? _validatePlaceStart(GameState s, PlaceStart a) {
  if (s.phase != Phase.placement) return 'Not in placement.';
  final step = s.placementOrder[s.placementIndex];
  if (step.player != a.player) return 'It is not your turn to place.';
  if (!startSites(s, a.player, settlement: step.settlement).contains(a.hex)) return 'You cannot place there.';
  return null;
}

void _placeStart(_Ctx c, int player, Hex hex) {
  final s = c.s;
  final step = s.placementOrder[s.placementIndex];
  final t = s.tiles[hex]!;
  t.owner = player;
  t.level = step.settlement ? 2 : 1;
  c.log('placement', '${c.name(player)} places a ${Rules.buildingNames[t.level]} on ${t.terrain.label} $hex.');
  s.placementIndex++;
  if (s.placementIndex >= s.placementOrder.length) _beginRounds(c);
}

void _beginRounds(_Ctx c) {
  for (final p in c.s.players) {
    p.res = Rules.startingResources()..add(Rules.factionBonus(p.faction!));
    p.cures = [for (var i = 0; i < Rules.factionStartingCures(p.faction!); i++) p.id];
  }
  c.log('start', 'The settlers are ashore.');
  _startRound(c, 1);
}

/// Timer ran out during setup: make the waiting choice automatically.
void _autoSetupStep(_Ctx c) {
  final s = c.s;
  switch (s.phase) {
    case Phase.factionDraft:
      final player = s.draftOrder[s.draftIndex];
      final free = Faction.values.where((f) => s.players.every((p) => p.faction != f)).toList();
      _pickFaction(c, player, c.rng.pick(free));
    case Phase.objectives:
      final missing = [
        for (final p in s.players)
          if (p.objective == null) p.id,
      ];
      for (final id in missing) {
        _keepObjective(c, id, s.players[id].dealtObjectives.first);
      }
    case Phase.placement:
      final step = s.placementOrder[s.placementIndex];
      final sites = startSites(s, step.player, settlement: step.settlement);
      _placeStart(c, step.player, c.rng.pick(sites));
    default:
      break;
  }
}
