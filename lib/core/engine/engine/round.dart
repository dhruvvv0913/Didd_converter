part of 'engine.dart';

void _startRound(_Ctx c, int round) {
  final s = c.s;
  s.round = round;
  s.offers.clear();
  s.vote = null;
  s.accusationThisRound = false;
  s.quarantined = null;
  s.submittedActs.clear();
  for (final p in s.players) {
    p.ready = false;
  }
  final era = Rules.eraNames[s.era];
  final card = s.schedule[round];
  if (card == null) {
    s.current = null;
    c.log('forecast', 'Round $round ($era): calm skies, no disaster this round.');
  } else {
    s.current = _makeActiveDisaster(c, card);
    c.log('forecast', 'Round $round ($era): forecast ${card.type.label}, severity ${card.severity}.');
  }
  if (Rules.isTideRound(round)) {
    c.log('tide', 'The Great Tide is rising: Collapse +1 at the end of this round unless the Sea Wall is at level 2.');
  }
  _sendPrivateForecasts(c);
  s.phase = Phase.forecast;
}

void _sendPrivateForecasts(_Ctx c) {
  final s = c.s;
  final upcoming = upcomingCards(s);
  if (upcoming.isEmpty) return;
  final owner = s.observatoryOwner;
  if (owner != null) {
    s.players[owner].knownForecastRounds.addAll(upcoming.keys);
    c.log('observatory',
        'Observatory forecast: ${upcoming.entries.map((e) => 'round ${e.key}: ${e.value}').join('; ')}.',
        to: {owner});
  }
  final storm = s.playerWithFaction(Faction.stormcallers);
  if (storm != null) {
    final cyclones = [
      for (final e in upcoming.entries)
        if (e.value.type == DisasterType.cyclone) e.key,
    ];
    if (cyclones.isNotEmpty) {
      c.log('stormsight', 'Storm Sight: a Cyclone is coming in round ${cyclones.join(' and ')}.', to: {storm.id});
    }
  }
}

void _endPhase(_Ctx c) {
  final s = c.s;
  switch (s.phase) {
    case Phase.factionDraft || Phase.objectives || Phase.placement:
      _autoSetupStep(c);
    case Phase.forecast:
      _produce(c);
      s.phase = Phase.negotiate;
      c.log('phase', 'Negotiation opens.');
    case Phase.negotiate:
      if (s.vote != null) _resolveVote(c);
      s.offers.clear();
      s.phase = Phase.act;
      c.log('phase', 'Act: choose your orders in secret.');
    case Phase.act:
      _finishRound(c);
    case Phase.gameOver:
      break;
  }
}

void _finishRound(_Ctx c) {
  final s = c.s;
  _resolveAct(c);
  _strike(c);
  if (s.isOver) return;
  _upkeep(c);
  if (s.round >= Rules.totalRounds) {
    _endGame(c, collapsed: false);
  } else {
    _startRound(c, s.round + 1);
  }
}

String? _validateReady(GameState s, Ready a) {
  if (s.phase != Phase.negotiate) return 'You can only be ready during negotiation.';
  if (s.players[a.player].ready) return 'You are already ready.';
  return null;
}

void _ready(_Ctx c, int player) {
  c.s.players[player].ready = true;
  _maybeEndNegotiation(c);
}

void _maybeEndNegotiation(_Ctx c) {
  final s = c.s;
  if (s.phase == Phase.negotiate && s.vote == null && s.players.every((p) => p.ready)) _endPhase(c);
}

void _produce(_Ctx c) {
  final s = c.s;
  for (final p in s.players) {
    final gained = productionFor(s, p.id);
    p.res.add(gained);
    c.log('produce', 'You produced $gained.', to: {p.id});
  }
  if (s.droughtRemaining > 0) {
    s.droughtRemaining--;
    c.log('drought', 'The drought halved the harvest (${s.droughtRemaining} more round(s)).');
  }
}

void _upkeep(_Ctx c) {
  final s = c.s;
  if (Rules.isEraEnd(s.round)) {
    for (final p in s.players) {
      _feed(c, p);
    }
    var cleared = false;
    for (final p in s.players) {
      if (p.infected) {
        p.infected = false;
        cleared = true;
      }
    }
    if (cleared) c.log('plague', 'The era ends and the Plague burns out.');
  }
  for (final p in s.players) {
    final discarded = ResourceBag();
    while (p.res.basicTotal > p.storageLimit) {
      final r = p.res.mostPlentifulBasic()!;
      p.res[r]--;
      discarded[r]++;
    }
    if (discarded.isNotEmpty) c.log('storage', 'Your storehouses overflow: you discard $discarded.', to: {p.id});
  }
}

/// End-of-era Feeding: 1 Food per Settlement, 2 per Citadel; unfed buildings are downgraded.
void _feed(_Ctx c, Player p) {
  final tiles = ownedTiles(c.s, p.id).where((t) => Rules.foodUpkeep[t.level] > 0).toList()
    ..sort((a, b) {
      final byLevel = b.level.compareTo(a.level);
      return byLevel != 0 ? byLevel : a.hex.compareTo(b.hex);
    });
  var fed = 0;
  var starved = 0;
  for (final t in tiles) {
    final need = Rules.foodUpkeep[t.level];
    if (p.res.food >= need) {
      for (var i = 0; i < need; i++) {
        final r = p.res[Resource.grain] >= p.res[Resource.fish] ? Resource.grain : Resource.fish;
        p.res[r]--;
      }
      fed++;
    } else {
      t.level -= 1;
      starved++;
    }
  }
  if (starved > 0) {
    c.log('feeding', '${p.name} could not feed $starved building(s); they were downgraded.');
  } else if (fed > 0) {
    c.log('feeding', 'You fed $fed building(s).', to: {p.id});
  }
}
