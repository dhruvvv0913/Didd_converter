part of 'engine.dart';

// ---- Forecast-phase actions ---------------------------------------------------

String? _validateSteer(GameState s, Steer a) {
  if (s.phase != Phase.forecast) return 'Cyclones can only be steered during the Forecast.';
  final p = s.players[a.player];
  if (p.faction != Faction.stormcallers) return 'Only the Stormcallers can steer cyclones.';
  if (s.current?.card.type != DisasterType.cyclone) return 'There is no cyclone to steer.';
  if (p.steeredRound == s.round) return 'You already steered this cyclone.';
  final max = p.improvements.containsKey(Improvement.weatherTower)
      ? Rules.weatherTowerSteerLanes
      : Rules.stormcallerSteerLanes;
  if (a.shift == 0 || a.shift.abs() > max) return 'You can shift the path by 1 to $max lane(s).';
  return null;
}

void _steer(_Ctx c, Steer a) {
  final s = c.s;
  final cur = s.current!;
  cur.cycloneLane += a.shift;
  cur.targets = cyclonePath(s, cur.cycloneDirection, cur.cycloneLane);
  s.players[a.player].steeredRound = s.round;
  c.log('steer', 'The Stormcallers bend the cyclone\'s path ${a.shift > 0 ? 'one way' : 'the other way'}.');
}

bool _isEligibleTarget(GameState s, DisasterType type, Hex h) {
  final t = s.tiles[h];
  if (t == null || !t.isLand || t.terrain == Terrain.volcano) return false;
  return switch (type) {
    DisasterType.flood => isCoastal(s, h),
    DisasterType.wildfire => (t.terrain == Terrain.forest && !t.fireproof) || t.terrain == Terrain.fields,
    DisasterType.earthquake => true,
    _ => false,
  };
}

String? _validateGust(GameState s, Gust a) {
  if (s.phase != Phase.forecast) return 'Gust can only be used during the Forecast.';
  final p = s.players[a.player];
  if (p.faction != Faction.stormcallers) return 'Only the Stormcallers can call a Gust.';
  if (!abilityAvailable(s, a.player)) return 'You already used your ability this era.';
  final cur = s.current;
  if (cur == null || !{DisasterType.flood, DisasterType.wildfire, DisasterType.earthquake}.contains(cur.card.type)) {
    return 'Gust only works on a Flood, Wildfire or Earthquake.';
  }
  if (!cur.targets.contains(a.from)) return 'That tile is not on the target list.';
  if (cur.targets.contains(a.to)) return 'The new tile is already on the target list.';
  if (!a.from.isAdjacentTo(a.to)) return 'The new tile must be next to the old one.';
  if (!_isEligibleTarget(s, cur.card.type, a.to)) return 'That tile cannot be hit by this disaster.';
  return null;
}

void _gust(_Ctx c, Gust a) {
  final s = c.s;
  final cur = s.current!;
  cur.targets[cur.targets.indexOf(a.from)] = a.to;
  s.players[a.player].abilityEra = s.era;
  c.log('gust', 'A Gust shifts the ${cur.card.type.label} from ${a.from} to ${a.to}.');
}

String? _validateQuarantine(GameState s, Quarantine a) {
  if (s.phase != Phase.forecast) return 'Quarantine is declared during the Forecast.';
  if (s.players[a.player].faction != Faction.healers) return 'Only the Healers can quarantine.';
  if (!abilityAvailable(s, a.player)) return 'You already used your ability this era.';
  if (a.target == a.player || a.target < 0 || a.target >= s.playerCount) return 'Choose another player.';
  if (s.quarantined != null) return 'Someone is already quarantined this round.';
  return null;
}

void _quarantine(_Ctx c, Quarantine a) {
  c.s.quarantined = a.target;
  c.s.players[a.player].abilityEra = c.s.era;
  c.log('quarantine', 'The Healers quarantine ${c.name(a.target)}: they cannot trade this round.');
}

String? _validateProclaim(GameState s, Proclaim a) {
  if (s.phase != Phase.forecast && s.phase != Phase.negotiate) return 'You can proclaim during Forecast or Negotiate.';
  if (s.observatoryOwner != a.player) return 'Only the Observatory owner can proclaim a forecast.';
  if (upcomingCards(s).isEmpty) return 'There is nothing left to forecast.';
  return null;
}

void _proclaim(_Ctx c, int player) {
  final s = c.s;
  final upcoming = upcomingCards(s);
  for (final p in s.players) {
    p.knownForecastRounds.addAll(upcoming.keys);
  }
  c.log(
    'proclaim',
    'Verified forecast from ${c.name(player)}\'s Observatory: ${upcoming.entries.map((e) => 'round ${e.key}: ${e.value}').join('; ')}.',
  );
}

// ---- Trading ----------------------------------------------------------------------

TradeOffer? _findOffer(GameState s, int id) {
  for (final o in s.offers) {
    if (o.id == id) return o;
  }
  return null;
}

String _describe(ResourceBag b, int cures, {bool forecast = false}) {
  final parts = <String>[
    if (b.isNotEmpty) b.toString(),
    if (cures > 0) '$cures Cure(s)',
    if (forecast) 'the Observatory forecast',
  ];
  return parts.isEmpty ? 'nothing' : parts.join(' + ');
}

String? _validatePropose(GameState s, ProposeTrade a) {
  if (s.phase != Phase.negotiate) return 'Trading is only possible during negotiation.';
  if (a.to < 0 || a.to >= s.playerCount || a.to == a.player) return 'Choose another player to trade with.';
  if (a.give.hasNegative || a.get.hasNegative || a.giveCures < 0 || a.getCures < 0) {
    return 'Amounts cannot be negative.';
  }
  if (a.give.isEmpty && a.get.isEmpty && a.giveCures == 0 && a.getCures == 0 && !a.forecast) {
    return 'The offer is empty.';
  }
  final p = s.players[a.player];
  if (!p.res.covers(a.give) || p.cures.length < a.giveCures) return 'You do not have what you are offering.';
  if (a.forecast && (s.observatoryOwner != a.player || upcomingCards(s).isEmpty)) {
    return 'Only the Observatory owner can sell a forecast.';
  }
  if (a.smuggle && (p.faction != Faction.mariners || !abilityAvailable(s, a.player))) {
    return 'Smuggle is not available.';
  }
  if (!a.smuggle && (isTradeBlocked(s, a.player) || isTradeBlocked(s, a.to))) {
    return 'One of you cannot trade this round.';
  }
  if (s.offers.where((o) => o.from == a.player).length >= Rules.maxOpenOffersPerPlayer) {
    return 'You have too many open offers.';
  }
  return null;
}

void _propose(_Ctx c, ProposeTrade a) {
  final s = c.s;
  final offer = TradeOffer(
    id: s.nextOfferId++,
    from: a.player,
    to: a.to,
    give: a.give.copy(),
    get: a.get.copy(),
    giveCures: a.giveCures,
    getCures: a.getCures,
    smuggle: a.smuggle,
    forecast: a.forecast,
  );
  s.offers.add(offer);
  c.log(
    'offer',
    '${c.name(a.player)} offers ${c.name(a.to)} ${_describe(a.give, a.giveCures, forecast: a.forecast)} '
        'for ${_describe(a.get, a.getCures)} (offer #${offer.id}).',
    to: {a.player, a.to},
  );
}

String? _validateAccept(GameState s, AcceptTrade a) {
  if (s.phase != Phase.negotiate) return 'Trading is only possible during negotiation.';
  final o = _findOffer(s, a.offerId);
  if (o == null) return 'That offer no longer exists.';
  if (o.to != a.player) return 'That offer is not addressed to you.';
  final from = s.players[o.from];
  final to = s.players[o.to];
  if (!from.res.covers(o.give) || from.cures.length < o.giveCures) {
    return 'The proposer can no longer afford this trade.';
  }
  if (!to.res.covers(o.get) || to.cures.length < o.getCures) return 'You cannot afford this trade.';
  if (o.smuggle) {
    if (!abilityAvailable(s, o.from)) return 'Smuggle was already used this era.';
  } else if (isTradeBlocked(s, o.from) || isTradeBlocked(s, o.to)) {
    return 'One of you cannot trade this round.';
  }
  if (o.forecast && s.observatoryOwner != o.from) return 'The proposer no longer owns the Observatory.';
  return null;
}

void _moveCures(Player from, Player to, int n) {
  for (var i = 0; i < n; i++) {
    to.cures.add(from.cures.removeLast());
  }
}

void _accept(_Ctx c, int offerId) {
  final s = c.s;
  final o = _findOffer(s, offerId)!;
  s.offers.remove(o);
  final from = s.players[o.from];
  final to = s.players[o.to];
  from.res.subtract(o.give);
  to.res.add(o.give);
  to.res.subtract(o.get);
  from.res.add(o.get);
  _moveCures(from, to, o.giveCures);
  _moveCures(to, from, o.getCures);
  if (o.forecast) {
    final upcoming = upcomingCards(s);
    to.knownForecastRounds.addAll(upcoming.keys);
    c.log(
      'forecast',
      'Forecast bought from the Observatory: ${upcoming.entries.map((e) => 'round ${e.key}: ${e.value}').join('; ')}.',
      to: {o.to},
    );
  }
  if (o.smuggle) from.abilityEra = s.era;
  for (final p in [from, to]) {
    p.tradesCompleted++;
    p.tradesByRound[s.round] = (p.tradesByRound[s.round] ?? 0) + 1;
  }
  c.log(
    'trade',
    '${from.name} gave ${to.name} ${_describe(o.give, o.giveCures, forecast: o.forecast)} '
        'for ${_describe(o.get, o.getCures)}${o.smuggle ? ' (smuggled)' : ''}.',
  );
  if (!o.smuggle) _spreadPlague(c, from, to);
  if (o.isGift && to.hitRound == s.round - 1) _grantAid(c, from, o.give.total + o.giveCures);
}

void _spreadPlague(_Ctx c, Player a, Player b) {
  if (a.infected == b.infected) return;
  final healthy = a.infected ? b : a;
  if (healthy.faction == Faction.healers) return;
  healthy.infected = true;
  healthy.everInfected = true;
  c.log('plague', '${healthy.name} caught the Plague through trade!');
}

void _grantAid(_Ctx c, Player giver, int amount) {
  final s = c.s;
  if (giver.aidHonorRound != s.round) {
    giver.aidHonorRound = s.round;
    giver.aidHonorThisRound = 0;
  }
  final grant = math.min(amount, Rules.aidHonorCapPerRound - giver.aidHonorThisRound);
  if (grant <= 0) return;
  giver.honor += grant;
  giver.honorEarned += grant;
  giver.aidHonorThisRound += grant;
  c.log('aid', '${giver.name} earns $grant Honor for sending aid.');
}

String? _validateCancel(GameState s, CancelTrade a) {
  if (s.phase != Phase.negotiate) return 'Not negotiating.';
  final o = _findOffer(s, a.offerId);
  if (o == null) return 'That offer no longer exists.';
  if (o.from != a.player && o.to != a.player) return 'That offer does not involve you.';
  return null;
}

void _cancel(_Ctx c, CancelTrade a) {
  final o = _findOffer(c.s, a.offerId)!;
  c.s.offers.remove(o);
  c.log('offer', 'Offer #${o.id} was ${o.from == a.player ? 'withdrawn' : 'declined'}.', to: {o.from, o.to});
}

String? _validateMarket(GameState s, MarketTrade a) {
  if (s.phase != Phase.negotiate) return 'The Market is open during negotiation.';
  if (!a.give.isBasic || !a.get.isBasic) return 'The Market only trades basic resources.';
  if (a.give == a.get) return 'Pick two different resources.';
  final rate = marketRateFor(s, a.player, a.give);
  if (s.players[a.player].res[a.give] < rate) return 'You need $rate ${a.give.label}.';
  if (isTradeBlocked(s, a.player)) return 'You cannot trade this round.';
  return null;
}

void _market(_Ctx c, MarketTrade a) {
  final p = c.s.players[a.player];
  final rate = marketRateFor(c.s, a.player, a.give);
  p.res[a.give] -= rate;
  p.res[a.get] += 1;
  c.log('market', 'Market: $rate ${a.give.label} for 1 ${a.get.label}.', to: {a.player});
}

String? _validateSellObsidian(GameState s, SellObsidian a) {
  if (s.phase != Phase.negotiate) return 'The Market is open during negotiation.';
  if (a.get.hasNegative || a.get[Resource.obsidian] != 0 || a.get.total != Rules.obsidianSellValue) {
    return 'Choose exactly ${Rules.obsidianSellValue} basic resources.';
  }
  if (s.players[a.player].res[Resource.obsidian] < 1) return 'You have no Obsidian.';
  if (isTradeBlocked(s, a.player)) return 'You cannot trade this round.';
  return null;
}

void _sellObsidian(_Ctx c, SellObsidian a) {
  final p = c.s.players[a.player];
  p.res[Resource.obsidian] -= 1;
  p.res.add(a.get);
  c.log('market', 'Market: 1 Obsidian for ${a.get}.', to: {a.player});
}

// ---- Accusations ---------------------------------------------------------------------

String? _validateAccuse(GameState s, Accuse a) {
  if (s.phase != Phase.negotiate) return 'Accusations happen during negotiation.';
  if (s.vote != null) return 'A vote is already in progress.';
  if (s.accusationThisRound) return 'There has already been an accusation this round.';
  final accuser = s.players[a.player];
  if (accuser.hasAccused) return 'You already made your one accusation.';
  if (accuser.exposed) return 'An exposed Salvager cannot accuse.';
  if (a.target == a.player || a.target < 0 || a.target >= s.playerCount) return 'Choose another player.';
  if (s.players[a.target].exposed) return 'That player is already exposed.';
  return null;
}

void _accuse(_Ctx c, Accuse a) {
  final s = c.s;
  s.players[a.player].hasAccused = true;
  s.accusationThisRound = true;
  s.vote = Vote(
    accuser: a.player,
    accused: a.target,
    voters: [
      for (final p in s.players)
        if (p.id != a.target) p.id,
    ],
  )..votes[a.player] = true;
  c.log('accuse', '${c.name(a.player)} accuses ${c.name(a.target)} of being the Salvager! Vote now.');
  if (s.vote!.votes.length == s.vote!.voters.length) _resolveVote(c);
}

String? _validateVote(GameState s, CastVote a) {
  final v = s.vote;
  if (v == null) return 'There is no vote in progress.';
  if (!v.voters.contains(a.player)) return 'You cannot vote on your own accusation.';
  if (v.votes.containsKey(a.player)) return 'You already voted.';
  return null;
}

void _vote(_Ctx c, CastVote a) {
  final v = c.s.vote!;
  v.votes[a.player] = a.yes;
  if (v.votes.length == v.voters.length) {
    _resolveVote(c);
    _maybeEndNegotiation(c);
  }
}

void _resolveVote(_Ctx c) {
  final s = c.s;
  final v = s.vote!;
  s.vote = null;
  final yes = v.votes.values.where((x) => x).length;
  final accuser = s.players[v.accuser];
  final accused = s.players[v.accused];
  final tally = '$yes of ${v.voters.length} voted yes';
  if (yes * 2 <= v.voters.length) {
    accuser.honor = math.max(0, accuser.honor - Rules.failedAccusationPenalty);
    c.log('vote', 'The accusation against ${accused.name} fails ($tally). ${accuser.name} loses Honor.');
    return;
  }
  if (accused.loyalty == Loyalty.salvager) {
    accused.exposed = true;
    accused.honor = 0;
    c.log('vote', '$tally. ${accused.name} is EXPOSED as the Salvager! They can no longer win.');
  } else {
    accuser.honor = math.max(0, accuser.honor - Rules.wrongAccusationPenalty);
    accused.cleared = true;
    accused.honor += Rules.wronglyAccusedBonus;
    accused.honorEarned += Rules.wronglyAccusedBonus;
    c.log('vote', '$tally. ${accused.name} is revealed as a loyal Islander. ${accuser.name} loses Honor.');
  }
}
