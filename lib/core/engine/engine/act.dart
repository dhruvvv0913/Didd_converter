part of 'engine.dart';

const _oncePerRound = {
  'restore',
  'useCure',
  'hospitalCure',
  'brew',
  'omen',
  'rottenPledge',
  'buildObservatory',
  'controlledBurn',
  'tunnel',
  'refugeeOutpost',
};

String? _validateSubmitAct(GameState s, SubmitAct a) {
  if (s.phase != Phase.act) return 'Orders can only be given during the Act phase.';
  if (s.submittedActs.containsKey(a.player)) return 'You already submitted your orders.';
  final p = s.players[a.player];
  final cost = ResourceBag();
  var curesNeeded = 0;
  final claimed = <Hex>{};
  final upgraded = <Hex>{};
  final improvements = <Improvement>{};
  final singles = <String>{};
  for (var i = 0; i < a.orders.length; i++) {
    final o = a.orders[i];
    final label = 'Order ${i + 1} (${o.type})';
    final err = _validateOrder(s, p, o);
    if (err != null) return '$label: $err';
    if (_oncePerRound.contains(o.type)) {
      final key = o is HospitalCure ? 'useCure' : o.type;
      if (!singles.add(key)) return '$label: only once per round.';
    }
    final claimHex = switch (o) {
      BuildOutpost(:final hex) => hex,
      RefugeeOutpost(:final hex) => hex,
      Tunnel(:final hex) => hex,
      _ => null,
    };
    if (claimHex != null && !claimed.add(claimHex)) return '$label: you already target $claimHex.';
    if (o is Upgrade && !upgraded.add(o.hex)) return '$label: one upgrade per tile per round.';
    if (o is BuildImprovement && !improvements.add(o.improvement)) return '$label: duplicate improvement.';
    cost.add(_orderCost(s, p, o));
    if (o is UseCure) curesNeeded++;
  }
  if (!p.res.covers(cost)) return 'You cannot afford these orders (they cost $cost).';
  if (p.cures.length < curesNeeded) return 'You do not have enough Cures.';
  return null;
}

String? _validateContribution(GameState s, ProjectType type, ResourceBag bag) {
  if (bag.isEmpty || bag.hasNegative) return 'choose what to contribute';
  if (!projectInPlay(s, type)) return 'the ${type.label} is not needed: no ${type.protects.label} can strike this island';
  final proj = s.projects[type]!;
  if (proj.pledgedLevel >= ProjectType.maxLevel) return 'the ${type.label} is already complete';
  final cost = Rules.projectCost(type, proj.pledgedLevel);
  for (final r in bag.present) {
    if (cost[r] == 0) return 'the ${type.label} does not need ${r.label}';
  }
  return null;
}

String? _validateOrder(GameState s, Player p, ActOrder o) {
  Tile? tile(Hex h) => s.tiles[h];
  switch (o) {
    case BuildOutpost(:final hex):
      final t = tile(hex);
      if (t == null || !isBuildableEmpty(t)) return 'that tile is not free land';
      if (!canClaimOutpost(s, p.id, hex)) return 'it must be next to your land';
      return null;
    case RefugeeOutpost(:final hex):
      if (ownedTiles(s, p.id).isNotEmpty) return 'only players with no buildings get a free Outpost';
      final t = tile(hex);
      if (t == null || !isBuildableEmpty(t)) return 'that tile is not free land';
      return null;
    case Tunnel(:final hex):
      if (p.faction != Faction.deepminers) return 'only the Deepminers can tunnel';
      if (!abilityAvailable(s, p.id)) return 'ability already used this era';
      final t = tile(hex);
      if (t == null || !isBuildableEmpty(t) || t.terrain != Terrain.mountains) return 'choose a free Mountain tile';
      return null;
    case Upgrade(:final hex):
      final t = tile(hex);
      if (t == null || t.owner != p.id) return 'you do not own that tile';
      if (t.level < 1 || t.level > 2) return 'that building cannot be upgraded';
      return null;
    case BuildImprovement(:final improvement, :final hex):
      final t = tile(hex);
      if (t == null || t.owner != p.id || t.level == 0) return 'build it on one of your buildings';
      if (p.improvements.containsKey(improvement)) return 'you already have a ${improvement.label}';
      if (improvement == Improvement.weatherTower && p.faction != Faction.stormcallers) {
        return 'only the Stormcallers can build a Weather Tower';
      }
      return null;
    case BuildObservatory(:final hex):
      if (s.observatory != null) return 'the Observatory already stands';
      final t = tile(hex);
      if (t == null || t.owner != p.id || t.level < Rules.observatoryMinLevel) {
        return 'build it on your own Settlement or Citadel';
      }
      return null;
    case Contribute(:final project, :final bag):
      return _validateContribution(s, project, bag);
    case RottenPledge(:final project, :final bag):
      if (!p.isActiveSalvager || p.rottenPledgeUsed) return 'not available';
      return _validateContribution(s, project, bag);
    case Restore():
      return p.restoredRound == s.round ? 'already restored this round' : null;
    case UseCure():
      if (!p.infected) return 'you are not infected';
      return p.cures.isEmpty ? 'you have no Cure' : null;
    case HospitalCure(:final bag):
      if (!p.infected) return 'you are not infected';
      if (s.projects[ProjectType.hospital]!.pledgedLevel < 1) return 'there is no Hospital yet';
      if (bag.hasNegative || bag.food != bag.total || bag.total != Rules.hospitalCureFood) {
        return 'pay exactly ${Rules.hospitalCureFood} Food';
      }
      return null;
    case Brew(:final count):
      if (p.faction != Faction.healers) return 'only the Healers can brew Cures';
      if (count < 1 || count > Rules.brewMaxPerRound) return 'brew 1 to ${Rules.brewMaxPerRound} Cures';
      return null;
    case ControlledBurn(:final hex):
      if (p.faction != Faction.ashborn) return 'only the Ashborn can burn';
      if (!abilityAvailable(s, p.id)) return 'ability already used this era';
      final t = tile(hex);
      if (t == null || t.terrain != Terrain.forest || t.fireproof) return 'choose a Forest tile';
      if (t.owner != p.id && !adjacentToOwned(s, p.id, hex)) return 'it must be yours or next to your land';
      return null;
    case CastOmen():
      if (!p.isActiveSalvager) return 'not available';
      if (p.omenEra == s.era) return 'already used this era';
      if (s.era == 0 && !s.config.omenInCalm) return 'no Omens in the Calm era';
      return s.current == null ? 'there is no disaster this round' : null;
  }
}

ResourceBag _orderCost(GameState s, Player p, ActOrder o) => switch (o) {
      BuildOutpost(:final hex) => outpostCostFor(s, p.id, hex),
      Tunnel(:final hex) => outpostCostFor(s, p.id, hex),
      RefugeeOutpost() => ResourceBag(),
      Upgrade(:final hex) => Rules.upgradeCost(s.tiles[hex]!.level),
      BuildImprovement(:final improvement) => Rules.improvementCost(improvement),
      BuildObservatory() => Rules.observatoryCost(),
      Contribute(:final bag) => bag.copy(),
      RottenPledge(:final bag) => bag.copy(),
      Restore() => Rules.restorationCost(),
      UseCure() => ResourceBag(),
      HospitalCure(:final bag) => bag.copy(),
      Brew(:final count) => Rules.brewCost().scaled(count),
      ControlledBurn() => ResourceBag(),
      CastOmen() => ResourceBag(),
    };

void _submitAct(_Ctx c, SubmitAct a) {
  final s = c.s;
  s.submittedActs[a.player] = List.of(a.orders);
  c.log('act', '${c.name(a.player)} has given their orders.');
  if (s.submittedActs.length == s.playerCount) _endPhase(c);
}

/// Resolves every player's orders (GDD section 11, step 4).
void _resolveAct(_Ctx c) {
  final s = c.s;
  final n = s.playerCount;
  final order = [for (var i = 0; i < n; i++) (s.round - 1 + i) % n];
  List<ActOrder> ordersOf(int p) => s.submittedActs[p] ?? const <ActOrder>[];

  // 1. Cures.
  for (final pid in order) {
    final p = s.players[pid];
    for (final o in ordersOf(pid)) {
      switch (o) {
        case UseCure():
          if (p.infected && p.cures.isNotEmpty) {
            final origin = p.cures.removeLast();
            p.infected = false;
            if (origin >= 0 && origin < n) s.players[origin].brewedCuresUsed++;
            c.log('cure', '${p.name} used a Cure.');
          }
        case HospitalCure(:final bag):
          if (p.infected && p.res.covers(bag)) {
            p.res.subtract(bag);
            p.infected = false;
            c.log('cure', '${p.name} was cured at the Hospital.');
          }
        default:
          break;
      }
    }
  }

  // 2. Contributions and Restoration (revealed together). The island can be restored
  // only once per round: the first player in resolution order performs the Rite.
  var restored = false;
  for (final pid in order) {
    final p = s.players[pid];
    for (final o in ordersOf(pid)) {
      switch (o) {
        case Contribute(:final project, :final bag):
          _contribute(c, pid, project, bag, rotten: false);
        case RottenPledge(:final project, :final bag):
          p.rottenPledgeUsed = true;
          _contribute(c, pid, project, bag, rotten: true);
        case Restore():
          final cost = Rules.restorationCost();
          if (restored) {
            c.log('restore', 'Someone else already performed the Rite this round; you keep your resources.',
                to: {pid});
          } else if (p.restoredRound != s.round && p.res.covers(cost)) {
            restored = true;
            p.res.subtract(cost);
            p.restoredRound = s.round;
            s.collapse = math.max(0, s.collapse - 1);
            p.honor += Rules.restorationHonor;
            p.honorEarned += Rules.restorationHonor;
            c.log('restore', '${p.name} performs the Rite of Restoration: Collapse −1, now ${s.collapse}.');
          }
        default:
          break;
      }
    }
  }

  // 3. Builds and upgrades. Contested tiles go to the player with lower Legacy.
  final legacy = {for (var i = 0; i < n; i++) i: currentLegacy(s, i)};
  final claims = <Hex, List<(int, ActOrder)>>{};
  final observatoryClaims = <(int, Hex)>[];
  for (final pid in order) {
    final p = s.players[pid];
    for (final o in ordersOf(pid)) {
      switch (o) {
        case BuildOutpost(:final hex) || RefugeeOutpost(:final hex) || Tunnel(:final hex):
          (claims[hex] ??= []).add((pid, o));
        case Upgrade(:final hex):
          final t = s.tiles[hex]!;
          if (t.owner == pid && t.level >= 1 && t.level <= 2) {
            final cost = Rules.upgradeCost(t.level);
            if (p.res.covers(cost)) {
              p.res.subtract(cost);
              t.level++;
              c.log('build', '${p.name} upgrades to a ${Rules.buildingNames[t.level]} at $hex.');
            }
          }
        case BuildImprovement(:final improvement, :final hex):
          final t = s.tiles[hex]!;
          final cost = Rules.improvementCost(improvement);
          if (t.owner == pid && t.level > 0 && !p.improvements.containsKey(improvement) && p.res.covers(cost)) {
            p.res.subtract(cost);
            p.improvements[improvement] = hex;
            c.log('build', '${p.name} builds a ${improvement.label} at $hex.');
          }
        case BuildObservatory(:final hex):
          observatoryClaims.add((pid, hex));
        default:
          break;
      }
    }
  }
  for (final entry in claims.entries) {
    final hex = entry.key;
    final t = s.tiles[hex]!;
    if (!isBuildableEmpty(t)) continue;
    final contenders = entry.value;
    final winner = _lowestLegacy(c, [for (final e in contenders) e.$1], legacy);
    final o = contenders.firstWhere((e) => e.$1 == winner).$2;
    final p = s.players[winner];
    final cost = o is RefugeeOutpost ? ResourceBag() : outpostCostFor(s, winner, hex);
    if (!p.res.covers(cost)) continue;
    p.res.subtract(cost);
    if (t.ruined || t.terrain == Terrain.ashland || t.terrain == Terrain.obsidianField) p.rebuiltCount++;
    t.owner = winner;
    t.level = 1;
    t.ruined = false;
    if (o is Tunnel) p.abilityEra = s.era;
    c.log('build', '${p.name} builds an Outpost on ${t.terrain.label} $hex${o is Tunnel ? ' (tunnel)' : ''}.');
    for (final (other, _) in contenders) {
      if (other != winner) c.log('build', '${c.name(other)} lost the race for $hex to ${p.name}.');
    }
  }
  if (observatoryClaims.isNotEmpty && s.observatory == null) {
    final valid = [
      for (final (pid, hex) in observatoryClaims)
        if (s.tiles[hex]?.owner == pid &&
            s.tiles[hex]!.level >= Rules.observatoryMinLevel &&
            s.players[pid].res.covers(Rules.observatoryCost()))
          (pid, hex),
    ];
    if (valid.isNotEmpty) {
      final winner = _lowestLegacy(c, [for (final v in valid) v.$1], legacy);
      final hex = valid.firstWhere((v) => v.$1 == winner).$2;
      s.players[winner].res.subtract(Rules.observatoryCost());
      s.observatory = hex;
      c.log('observatory', '${c.name(winner)} builds the Observatory at $hex.');
    }
  }

  // 4. Faction abilities and secret actions.
  for (final pid in order) {
    final p = s.players[pid];
    for (final o in ordersOf(pid)) {
      switch (o) {
        case Brew(:final count):
          final cost = Rules.brewCost().scaled(count);
          if (p.res.covers(cost)) {
            p.res.subtract(cost);
            for (var i = 0; i < count; i++) {
              p.cures.add(pid);
            }
            c.log('brew', 'You brewed $count Cure(s).', to: {pid});
          }
        case ControlledBurn(:final hex):
          final t = s.tiles[hex]!;
          if (t.terrain == Terrain.forest && !t.fireproof) {
            t.terrain = Terrain.ashland;
            t.fireproof = true;
            p.abilityEra = s.era;
            c.log('burn', 'The Ashborn burn the forest at $hex into fertile ash.');
          }
        case CastOmen():
          final cur = s.current;
          if (cur != null && p.isActiveSalvager && p.omenEra != s.era && (s.era > 0 || s.config.omenInCalm)) {
            cur.omen = true;
            p.omenEra = s.era;
            c.log('omen', 'You whisper a dark Omen. This disaster will be stronger.', to: {pid});
          }
        default:
          break;
      }
    }
  }
}

int _lowestLegacy(_Ctx c, List<int> players, Map<int, int> legacy) {
  final best = players.map((p) => legacy[p]!).reduce(math.min);
  final tied = players.where((p) => legacy[p] == best).toList()..sort();
  return tied.length == 1 ? tied.single : c.rng.pick(tied);
}

/// Adds a contribution to a project's pledged (and, unless [rotten], true) progress.
void _contribute(_Ctx c, int pid, ProjectType type, ResourceBag offered, {required bool rotten}) {
  final s = c.s;
  final p = s.players[pid];
  final proj = s.projects[type]!;
  if (!p.res.covers(offered)) return;
  p.res.subtract(offered);
  final remaining = offered.copy();
  final accepted = ResourceBag();
  while (remaining.isNotEmpty && proj.pledgedLevel < ProjectType.maxLevel) {
    final take = remaining.minWith(proj.pledgedRemaining);
    if (take.isEmpty) break;
    proj.pledgedProgress.add(take);
    remaining.subtract(take);
    accepted.add(take);
    proj.contributors[pid] = (proj.contributors[pid] ?? 0) + Rules.honorValue(take);
    if (proj.pledgedRemaining.isEmpty) _completePledgedLevel(c, proj);
  }
  if (!rotten) _applyTrue(proj, accepted);
  p.res.add(remaining);
  if (accepted.isEmpty) return;
  final honor = Rules.honorValue(accepted);
  proj.pledgedBy[pid] = (proj.pledgedBy[pid] ?? 0) + honor;
  p.honor += honor;
  p.honorEarned += honor;
  c.log('pledge', '${p.name} pledged $accepted to the ${type.label} (+$honor Honor).');
}

void _completePledgedLevel(_Ctx c, Project proj) {
  final s = c.s;
  proj.pledgedLevel++;
  proj.pledgedProgress = ResourceBag();
  if (proj.contributors.isNotEmpty) {
    final top = proj.contributors.values.reduce(math.max);
    final winners = [
      for (final e in proj.contributors.entries)
        if (e.value == top) e.key,
    ]..sort();
    for (final id in winners) {
      final p = s.players[id];
      p.honor += Rules.topContributorBonus;
      p.honorEarned += Rules.topContributorBonus;
      p.topContributorCount++;
    }
    c.log('project',
        'The ${proj.type.label} reaches level ${proj.pledgedLevel}! Top contributor: ${winners.map(c.name).join(', ')}.');
  } else {
    c.log('project', 'The ${proj.type.label} reaches level ${proj.pledgedLevel}!');
  }
  proj.contributors = {};
}

void _applyTrue(Project proj, ResourceBag bag) {
  final remaining = bag.copy();
  while (remaining.isNotEmpty && proj.trueLevel < ProjectType.maxLevel) {
    final need = Rules.projectCost(proj.type, proj.trueLevel) - proj.trueProgress;
    final take = remaining.minWith(need);
    if (take.isEmpty) break;
    proj.trueProgress.add(take);
    remaining.subtract(take);
    if ((Rules.projectCost(proj.type, proj.trueLevel) - proj.trueProgress).isEmpty) {
      proj.trueLevel++;
      proj.trueProgress = ResourceBag();
    }
  }
}
