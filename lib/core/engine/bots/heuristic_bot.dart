import 'dart:math' as math;

import '../content/enums.dart';
import '../content/rules.dart';
import '../core/hex.dart';
import '../core/resources.dart';
import '../core/rng.dart';
import '../engine/engine.dart';
import '../engine/queries.dart';
import '../model/actions.dart';
import '../model/game_state.dart';
import '../view/player_view.dart';
import 'bot.dart';

/// What a bot intends to do in the coming Act phase.
class _Plan {
  final List<ActOrder> orders = [];

  /// Resources the plan spends.
  final ResourceBag cost = ResourceBag();

  /// Resources missing for the next thing the bot wants (trade targets).
  final ResourceBag wish = ResourceBag();

  /// Resources the bot can give away without hurting its plan.
  ResourceBag surplus = ResourceBag();
}

/// A rules-aware bot: defends the island, builds for Legacy, trades for what it lacks,
/// and (as the Salvager) quietly sabotages. Plays from its [PlayerView] only.
class HeuristicBot extends Bot {
  HeuristicBot(super.seat, int seed) : _rng = Rng(seed * 31 + seat * 7919 + 17);

  final Rng _rng;

  String _phaseKey = '';
  final Set<String> _tried = {};
  final Set<int> _handledOffers = {};
  final Set<int> _proposedTo = {};
  final Set<int> _curesOffered = {};
  int _marketTrades = 0;
  bool _aided = false;
  bool _soldObsidian = false;
  bool _actFailed = false;

  @override
  String get kind => 'heuristic';

  @override
  void rejected(GameAction action, String reason) {
    _tried.add(_key(action));
    if (action is SubmitAct) _actFailed = true;
  }

  @override
  GameAction? decide(PlayerView view) {
    final s = view.state;
    final key = '${s.round}:${s.phase.name}';
    if (key != _phaseKey) {
      _phaseKey = key;
      _tried.clear();
      _handledOffers.clear();
      _proposedTo.clear();
      _curesOffered.clear();
      _marketTrades = 0;
      _aided = false;
      _soldObsidian = false;
      _actFailed = false;
    }
    final action = switch (s.phase) {
      Phase.factionDraft => _draft(s),
      Phase.objectives => _objective(view),
      Phase.placement => _placement(s),
      Phase.forecast => _forecast(view),
      Phase.negotiate => _negotiate(view),
      Phase.act => _act(view),
      Phase.gameOver => null,
    };
    if (action != null && _tried.contains(_key(action))) return null;
    return action;
  }

  static String _key(GameAction a) => a.toJson().toString();

  bool _legal(GameState s, GameAction a) => Engine.validate(s, a) == null && !_tried.contains(_key(a));

  // ---- Setup ------------------------------------------------------------------------

  GameAction? _draft(GameState s) {
    if (s.draftOrder[s.draftIndex] != seat) return null;
    final free = Faction.values.where((f) => s.players.every((p) => p.faction != f)).toList();
    return PickFaction(seat, _rng.pick(free));
  }

  static const _objectiveRank = [
    Objective.hoarder,
    Objective.masterBuilder,
    Objective.stargazer,
    Objective.merchantPrince,
    Objective.patron,
    Objective.diversified,
    Objective.cleanBill,
    Objective.untouched,
    Objective.coastalBaron,
    Objective.opportunist,
    Objective.highlander,
    Objective.rebuilder,
  ];

  GameAction? _objective(PlayerView v) {
    final me = v.me;
    if (me.objective != null || me.dealtObjectives.isEmpty) return null;
    int rank(Objective o) {
      if (o == Objective.cleanBill && me.faction == Faction.healers) return -1;
      if (o == Objective.coastalBaron && me.faction == Faction.mariners) return -1;
      return _objectiveRank.indexOf(o);
    }

    final best = me.dealtObjectives.reduce((a, b) => rank(a) <= rank(b) ? a : b);
    return KeepObjective(seat, best);
  }

  GameAction? _placement(GameState s) {
    final step = s.placementOrder[s.placementIndex];
    if (step.player != seat) return null;
    final sites = startSites(s, seat, settlement: step.settlement);
    return PlaceStart(seat, _bestSite(s, sites, const {}));
  }

  // ---- Map evaluation -----------------------------------------------------------------

  double _terrainValue(GameState s, Terrain t) {
    final me = s.players[seat];
    final r = t.produces;
    if (r == null) return 0;
    var v = switch (r) {
      Resource.stone => 1.15,
      Resource.timber => 1.05,
      Resource.grain => 1.0,
      Resource.fish => 0.9,
      Resource.coal => 0.85,
      Resource.obsidian => 1.3,
    };
    if (me.faction == Faction.deepminers && t == Terrain.mountains) v += 1.6;
    if (me.faction == Faction.ashborn && t == Terrain.obsidianField) v += 0.8;
    if (me.faction == Faction.mariners && t == Terrain.beach) v += 0.3;
    return v;
  }

  double _siteScore(GameState s, Hex h, Set<Hex> avoid) {
    final me = s.players[seat];
    final t = s.tiles[h]!;
    var score = _terrainValue(s, t.terrain);
    final produced = {for (final o in ownedTiles(s, seat)) o.terrain.produces};
    final r = t.terrain.produces;
    if (r != null && !produced.contains(r)) score += me.objective == Objective.diversified ? 1.2 : 0.7;
    final near = <Resource>{};
    for (final n in h.neighbors) {
      final nt = s.tiles[n];
      final nr = nt?.terrain.produces;
      if (nt != null && nt.isLand && nr != null) near.add(nr);
    }
    score += 0.2 * near.length;
    final coastal = isCoastal(s, h);
    final volcano = volcanoHex(s);
    final nearVolcano = volcano != null && h.distanceTo(volcano) <= 1;
    switch (me.faction) {
      case Faction.mariners:
        if (coastal) score += 0.5;
      case Faction.ashborn:
        if (nearVolcano) score += 0.3;
      default:
        if (coastal) score -= 0.3;
        if (nearVolcano) score -= 0.5;
    }
    if (me.objective == Objective.coastalBaron && coastal) score += 0.7;
    if (me.objective == Objective.highlander && nearVolcano) score += 0.9;
    if (avoid.contains(h)) score -= 2.5;
    return score + _rng.nextInt(100) / 1000.0;
  }

  Hex _bestSite(GameState s, List<Hex> sites, Set<Hex> avoid) {
    final sorted = List.of(sites)..sort();
    Hex? best;
    var bestScore = double.negativeInfinity;
    for (final h in sorted) {
      final sc = _siteScore(s, h, avoid);
      if (sc > bestScore) {
        bestScore = sc;
        best = h;
      }
    }
    return best!;
  }

  // ---- Threat assessment -----------------------------------------------------------------

  /// Expected effective severity of this round's disaster, from what this bot can see.
  int _estimatedE(GameState s) {
    final cur = s.current;
    if (cur == null) return 0;
    final defense = s.projects[ProjectType.forDisaster(cur.card.type)]!;
    return math.max(0, cur.card.severity + chainBonus(s, cur.card.type) + (cur.omen ? 1 : 0) - defense.trueLevel);
  }

  /// Tiles likely to be hit this round.
  Set<Hex> _danger(GameState s, int e) {
    final cur = s.current;
    if (cur == null || e == 0) return const {};
    final reach = switch (cur.card.type) {
      DisasterType.cyclone || DisasterType.wildfire => 2 * (e + 1),
      DisasterType.plague || DisasterType.drought => 0,
      _ => e + 1,
    };
    return cur.targets.take(reach).toSet();
  }

  bool _threatened(GameState s, int e, Set<Hex> danger) {
    final cur = s.current;
    if (cur == null || e == 0) return false;
    final me = s.players[seat];
    return switch (cur.card.type) {
      DisasterType.plague => me.faction != Faction.healers,
      DisasterType.drought => true,
      _ => ownedTiles(s, seat).any((t) => danger.contains(t.hex)) || me.faction?.fears == cur.card.type,
    };
  }

  // ---- Act planning ----------------------------------------------------------------------

  static ResourceBag _spendable(ResourceBag budget, int foodReserve) {
    final b = budget.copy();
    final allowedFood = math.max(0, budget.food - foodReserve);
    b[Resource.grain] = math.min(budget[Resource.grain], allowedFood);
    b[Resource.fish] = math.min(budget[Resource.fish], allowedFood - b[Resource.grain]);
    return b;
  }

  static ResourceBag? _foodBag(ResourceBag budget, int n) {
    if (budget.food < n) return null;
    final grain = math.min(budget[Resource.grain], n);
    return ResourceBag.of(grain: grain, fish: n - grain);
  }

  /// Trims [bag] down to at most [max] cards, dropping from the largest piles first.
  static ResourceBag _trim(ResourceBag bag, int max) {
    final b = bag.copy();
    while (b.total > max) {
      final r = b.mostPlentifulBasic() ?? Resource.obsidian;
      b[r]--;
    }
    return b;
  }

  /// What this bot holds that none of its open offers has promised (they may still be
  /// accepted, so spending it elsewhere would leave the other side unable to accept).
  ResourceBag _uncommitted(GameState s, Player me) {
    final b = me.res.copy();
    for (final o in s.offers) {
      if (o.from == seat) b.subtract(o.give);
    }
    for (final r in Resource.values) {
      if (b[r] < 0) b[r] = 0;
    }
    return b;
  }

  _Plan _plan(PlayerView v) {
    final s = v.state;
    final me = v.me;
    final plan = _Plan();
    final budget = _uncommitted(s, me);
    final salvager = me.isActiveSalvager;
    final lastRound = s.round >= s.rounds;
    final eraEnd = s.isEraEnd;
    var foodReserve = eraEnd ? foodUpkeepFor(s, seat) : 0;
    ResourceBag? saving;
    final claimed = <Hex>{};

    bool pay(ActOrder o, ResourceBag cost) {
      if (!budget.covers(cost) || budget.food - cost.food < foodReserve) return false;
      budget.subtract(cost);
      plan.cost.add(cost);
      plan.orders.add(o);
      return true;
    }

    void want(ResourceBag cost) {
      if (saving != null) return;
      saving = cost.copy();
      plan.wish.add(budget.lacking(cost));
    }

    final e = _estimatedE(s);
    final danger = _danger(s, e);
    final threatened = _threatened(s, e, danger);
    final cur = s.current;
    final defense = cur == null ? null : s.projects[ProjectType.forDisaster(cur.card.type)]!;
    final tide = s.isTideRound && s.projects[ProjectType.seaWall]!.trueLevel < ProjectType.maxLevel ? 1 : 0;
    final pressure = (s.collapse + e + tide) / s.collapseLimit;

    // 1. Cures.
    if (me.infected && !eraEnd) {
      if (me.cures.isNotEmpty) {
        plan.orders.add(const UseCure());
      } else if (s.projects[ProjectType.hospital]!.pledgedLevel >= 1) {
        final bag = _foodBag(_spendable(budget, foodReserve), Rules.hospitalCureFood);
        if (bag != null) pay(HospitalCure(bag), bag);
      }
    }

    // 2. A free Outpost if every building is gone.
    final owned = ownedTiles(s, seat).toList()
      ..sort((a, b) {
        final byValue = _terrainValue(s, b.terrain).compareTo(_terrainValue(s, a.terrain));
        return byValue != 0 ? byValue : a.hex.compareTo(b.hex);
      });
    if (owned.isEmpty) {
      final sites = [
        for (final t in s.tiles.values)
          if (isBuildableEmpty(t) && !danger.contains(t.hex)) t.hex,
      ];
      if (sites.isNotEmpty) {
        final h = _bestSite(s, sites, danger);
        claimed.add(h);
        plan.orders.add(RefugeeOutpost(h));
      }
    }

    // 3. Answer the disaster.
    if (defense != null && e > 0 && defense.pledgedLevel < ProjectType.maxLevel) {
      final need = defense.pledgedRemaining;
      if (!salvager && (threatened || pressure >= 0.5 || lastRound || cur!.card.severity >= 2)) {
        var give = _spendable(budget, foodReserve).minWith(need);
        if (!threatened && pressure < 0.5) give = _trim(give, math.max(2, need.total ~/ 2));
        if (give.isNotEmpty) pay(Contribute(defense.type, give), give);
        if (threatened || pressure >= 0.6) want(need - give);
      } else if (salvager && !me.rottenPledgeUsed && s.round >= 4) {
        final give = _spendable(budget, foodReserve).minWith(need);
        if (give == need) pay(RottenPledge(defense.type, give), give);
      }
    }
    if (salvager &&
        cur != null &&
        me.omenEra != s.era &&
        (s.era > 0 || s.config.omenInCalm) &&
        e >= 1 &&
        (e >= 2 || eraEnd || pressure >= 0.6)) {
      plan.orders.add(const CastOmen());
    }
    if (!salvager && pressure >= 0.7 && me.restoredRound != s.round) {
      pay(const Restore(), Rules.restorationCost());
    }

    // 4. Build.
    for (final t in owned.where((t) => t.level == 2 && !danger.contains(t.hex))) {
      if (budget[Resource.obsidian] == 0) break;
      if (pay(Upgrade(t.hex), Rules.citadelCost())) {
        if (eraEnd) foodReserve += 1;
      } else {
        want(Rules.citadelCost());
      }
    }
    if (s.observatory == null) {
      final site = owned.where((t) => t.level >= Rules.observatoryMinLevel && !danger.contains(t.hex)).firstOrNull;
      if (site != null && !pay(BuildObservatory(site.hex), Rules.observatoryCost())) {
        if (me.objective == Objective.stargazer || s.round >= 6) want(Rules.observatoryCost());
      }
    }
    for (final t in owned.where((t) => t.level == 1 && !danger.contains(t.hex))) {
      if (pay(Upgrade(t.hex), Rules.settlementCost())) {
        if (eraEnd) foodReserve += 1;
      } else {
        want(Rules.settlementCost());
        break;
      }
    }
    if (me.faction == Faction.deepminers && abilityAvailable(s, seat)) {
      final mountains = [
        for (final t in s.tiles.values)
          if (isBuildableEmpty(t) && t.terrain == Terrain.mountains && !danger.contains(t.hex)) t.hex,
      ];
      if (mountains.isNotEmpty) {
        final h = _bestSite(s, mountains, danger);
        if (pay(Tunnel(h), outpostCostFor(s, seat, h))) claimed.add(h);
      }
    }
    final sites = outpostSites(s, seat).where((h) => !danger.contains(h) && !claimed.contains(h)).toList();
    for (var built = 0; built < 2 && sites.isNotEmpty; built++) {
      final h = _bestSite(s, sites, danger);
      sites.remove(h);
      final cost = outpostCostFor(s, seat, h);
      if (!pay(BuildOutpost(h), cost)) {
        want(cost);
        break;
      }
      claimed.add(h);
    }
    final anyBuilding = owned.where((t) => t.level > 0).firstOrNull;
    if (anyBuilding != null) {
      if (!me.improvements.containsKey(Improvement.warehouse) && budget.basicTotal >= 9 && !lastRound) {
        pay(BuildImprovement(Improvement.warehouse, anyBuilding.hex), Rules.improvementCost(Improvement.warehouse));
      }
      if (me.faction == Faction.stormcallers &&
          !me.improvements.containsKey(Improvement.weatherTower) &&
          s.round < Rules.tideStart(s.rounds) &&
          budget.basicTotal >= 7) {
        pay(
          BuildImprovement(Improvement.weatherTower, anyBuilding.hex),
          Rules.improvementCost(Improvement.weatherTower),
        );
      }
    }

    // 5. Faction abilities.
    if (me.faction == Faction.healers) {
      final sick = s.players.where((p) => p.id != seat && p.infected).length;
      final plagueSoon = s.schedule.entries.any((en) => en.key >= s.round && en.value.type == DisasterType.plague);
      final target = math.min(Rules.brewMaxPerRound, math.max(0, sick + (plagueSoon ? 2 : 1) - me.cures.length));
      for (var n = target; n >= 1; n--) {
        if (pay(Brew(n), Rules.brewCost().scaled(n))) break;
      }
    }
    if (me.faction == Faction.ashborn && abilityAvailable(s, seat)) {
      final forests =
          [
            for (final t in s.tiles.values)
              if (t.terrain == Terrain.forest &&
                  !t.fireproof &&
                  (t.owner == seat || (t.owner == null && adjacentToOwned(s, seat, t.hex))))
                t,
          ]..sort((a, b) {
            final mine = (b.owner == seat ? 1 : 0).compareTo(a.owner == seat ? 1 : 0);
            return mine != 0 ? mine : a.hex.compareTo(b.hex);
          });
      if (forests.isNotEmpty && !claimed.contains(forests.first.hex)) {
        plan.orders.add(ControlledBurn(forests.first.hex));
      }
    }

    // 6. Restoration when the island is in trouble.
    if (!salvager && pressure >= 0.45 && me.restoredRound != s.round && !plan.orders.any((o) => o is Restore)) {
      pay(const Restore(), Rules.restorationCost());
    }

    // 7. What's left: keep some for trading and for saving up, pledge the rest.
    final keepFor = saving ?? ResourceBag();
    plan.surplus = keepFor.lacking(_spendable(budget, foodReserve));
    final hoarding = me.objective == Objective.hoarder && s.round >= s.rounds - 1;
    final keep = lastRound ? (hoarding ? 10 : 0) : (hoarding ? 10 : 3);
    var excess = salvager ? budget.basicTotal - me.storageLimit : budget.basicTotal - keep;
    final overflow = budget.basicTotal - me.storageLimit;
    if (excess > 0) {
      var pool = keepFor.lacking(_spendable(budget, foodReserve));
      if (overflow > 0 && pool.total < overflow) pool = _spendable(budget, foodReserve);
      final upcoming = {
        for (final en in s.schedule.entries)
          if (en.key > s.round) ProjectType.forDisaster(en.value.type),
      };
      final order = [
        if (defense != null && !salvager) defense.type,
        ...upcoming.where((p) => !salvager),
        ...ProjectType.values,
      ];
      final done = <ProjectType>{};
      for (final type in order) {
        if (excess <= 0) break;
        if (!done.add(type) || !projectInPlay(s, type)) continue;
        if (salvager && (type == defense?.type || upcoming.contains(type))) continue;
        final proj = s.projects[type]!;
        if (proj.pledgedLevel >= ProjectType.maxLevel) continue;
        final give = _trim(pool.minWith(proj.pledgedRemaining), excess);
        if (give.isEmpty) continue;
        if (pay(Contribute(type, give), give)) {
          pool.subtract(give);
          excess -= give.total;
        }
      }
    }

    // 8. Anything still over the storehouse limit is lost at upkeep: a Rite of Restoration
    // turns it into Honor and a lower Collapse instead (late, when projects are complete).
    if (!salvager &&
        budget.basicTotal > me.storageLimit &&
        s.collapse > 0 &&
        me.restoredRound != s.round &&
        !plan.orders.any((o) => o is Restore)) {
      pay(const Restore(), Rules.restorationCost());
    }
    return plan;
  }

  // ---- Forecast ---------------------------------------------------------------------------

  GameAction? _forecast(PlayerView v) {
    final s = v.state;
    final me = v.me;
    final cur = s.current;
    final candidates = <GameAction?>[
      if (cur != null && me.faction == Faction.stormcallers && cur.card.type == DisasterType.cyclone)
        _bestSteer(s, cur),
      if (cur != null && me.faction == Faction.stormcallers) _bestGust(s, cur),
      if (me.faction == Faction.healers && !me.isActiveSalvager) _quarantine(s),
      if (s.observatoryOwner == seat && !me.isActiveSalvager) _proclaim(s),
    ];
    for (final a in candidates) {
      if (a != null && _legal(s, a)) {
        _tried.add(_key(a));
        return a;
      }
    }
    return null;
  }

  GameAction? _bestSteer(GameState s, ActiveDisaster cur) {
    final me = s.players[seat];
    if (me.steeredRound == s.round) return null;
    final max = me.improvements.containsKey(Improvement.weatherTower)
        ? Rules.weatherTowerSteerLanes
        : Rules.stormcallerSteerLanes;
    final reach = 2 * (cur.card.severity + 1);
    double score(int lane) {
      var sc = 0.0;
      for (final h in cyclonePath(s, cur.cycloneDirection, lane).take(reach)) {
        final owner = s.tiles[h]?.owner;
        if (owner == null) continue;
        sc += owner == seat ? 3 : (me.isActiveSalvager ? -1 : -0.4);
      }
      return sc;
    }

    var bestScore = score(cur.cycloneLane);
    int? best;
    for (var d = -max; d <= max; d++) {
      if (d == 0) continue;
      final sc = score(cur.cycloneLane + d);
      if (sc < bestScore - 0.01) {
        bestScore = sc;
        best = d;
      }
    }
    return best == null ? null : Steer(seat, best);
  }

  GameAction? _bestGust(GameState s, ActiveDisaster cur) {
    if (!abilityAvailable(s, seat)) return null;
    final type = cur.card.type;
    if (type != DisasterType.flood && type != DisasterType.wildfire && type != DisasterType.earthquake) return null;
    for (final h in cur.targets.take(cur.card.severity + 2)) {
      if (s.tiles[h]?.owner != seat) continue;
      for (final n in h.neighbors) {
        final t = s.tiles[n];
        if (t == null || t.owner == seat) continue;
        final a = Gust(seat, h, n);
        if (_legal(s, a)) return a;
      }
    }
    return null;
  }

  GameAction? _quarantine(GameState s) {
    final sick = s.players.where((p) => p.id != seat && p.infected && !isTradeBlocked(s, p.id)).toList();
    return sick.isEmpty ? null : Quarantine(seat, sick.first.id);
  }

  GameAction? _proclaim(GameState s) {
    final rounds = upcomingCards(s).keys.toList();
    if (rounds.isEmpty) return null;
    final someoneMissing = s.players.any((p) => !rounds.every(p.knownForecastRounds.contains));
    return someoneMissing ? Proclaim(seat) : null;
  }

  // ---- Negotiation -----------------------------------------------------------------------

  /// Suspicion from public evidence: honor each player pledged to projects that crumbled.
  Map<int, int> _suspicion(GameState s) => {
    for (final e in crumbledPledges(s).entries)
      if (e.key != seat && !s.players[e.key].exposed && !s.players[e.key].cleared) e.key: e.value,
  };

  GameAction? _negotiate(PlayerView v) {
    final s = v.state;
    final me = v.me;

    final vote = s.vote;
    if (vote != null && vote.voters.contains(seat) && !vote.votes.containsKey(seat)) {
      final suspects = _suspicion(s);
      return CastVote(seat, yes: (suspects[vote.accused] ?? 0) > 0);
    }

    final plan = _plan(v);
    for (final o in s.offers) {
      if (o.to != seat || !_handledOffers.add(o.id)) continue;
      return _likes(v, plan, o) ? AcceptTrade(seat, o.id) : CancelTrade(seat, o.id);
    }

    final accusation = _accusation(v);
    if (accusation != null) return accusation;

    if (!isTradeBlocked(s, seat)) {
      final candidates = <GameAction? Function()>[
        () => _aid(v, plan),
        () => _sellCure(v, plan),
        () => _marketTrade(s, plan),
        () => _overflowMarket(s, me, plan),
        () => _sellObsidianAction(v, plan),
        () => _propose(v, plan),
      ];
      for (final make in candidates) {
        final a = make();
        if (a != null && _legal(s, a)) return a;
      }
    }
    return me.ready ? null : Ready(seat);
  }

  GameAction? _accusation(PlayerView v) {
    final s = v.state;
    final me = v.me;
    if (me.loyalty == Loyalty.salvager || me.hasAccused || s.vote != null || s.accusationThisRound) return null;
    final ranked = _suspicion(s).entries.toList()
      ..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));
    if (ranked.isEmpty) return null;
    if (ranked.length > 1 && ranked[0].value * 2 < ranked[1].value * 3) return null;
    return Accuse(seat, ranked.first.key);
  }

  bool _likes(PlayerView v, _Plan plan, TradeOffer o) {
    final s = v.state;
    final me = v.me;
    if (!o.smuggle && s.players[o.from].infected && !me.infected && me.faction != Faction.healers) return false;
    if (!_uncommitted(s, me).covers(o.get) || me.cures.length < o.getCures) return false;
    double value(Resource r) {
      final base = r == Resource.obsidian ? 2.0 : 1.0;
      if (plan.wish[r] > 0) return base * 2;
      if (plan.surplus[r] > 0) return base * 0.6;
      return base;
    }

    var gain = 0.0;
    var loss = 0.0;
    for (final r in Resource.values) {
      gain += o.give[r] * value(r);
      loss += o.get[r] * value(r);
    }
    gain += o.giveCures * (me.infected && me.cures.isEmpty ? 4.0 : 1.0);
    loss += o.getCures * 1.5;
    if (o.forecast) gain += 1.5;
    if (o.isGift) return true;
    final slack = me.objective == Objective.merchantPrince ? 0.6 : 0.0;
    return gain + slack >= loss;
  }

  Resource? _mostWanted(ResourceBag wish) {
    Resource? best;
    for (final r in Resource.basics) {
      if (wish[r] > 0 && (best == null || wish[r] > wish[best])) best = r;
    }
    return best;
  }

  bool _canTradeWith(GameState s, Player me, int other) {
    final p = s.players[other];
    if (isTradeBlocked(s, other)) return false;
    if (p.infected && !me.infected && me.faction != Faction.healers) return false;
    return true;
  }

  GameAction? _aid(PlayerView v, _Plan plan) {
    final s = v.state;
    final me = v.me;
    if (_aided || me.isActiveSalvager || s.round < 2) return null;
    final hit = s.players
        .where((p) => p.id != seat && p.hitRound == s.round - 1 && !p.exposed && _canTradeWith(s, me, p.id))
        .toList();
    if (hit.isEmpty) return null;
    final gift = _trim(plan.surplus, math.min(Rules.aidHonorCapPerRound, 2 + s.round ~/ 6));
    gift[Resource.obsidian] = 0;
    if (gift.isEmpty) return null;
    _aided = true;
    final target = hit.reduce((a, b) => buildingCount(s, a.id) <= buildingCount(s, b.id) ? a : b);
    return ProposeTrade(seat, to: target.id, give: gift, get: ResourceBag());
  }

  GameAction? _sellCure(PlayerView v, _Plan plan) {
    final s = v.state;
    final me = v.me;
    if (me.faction != Faction.healers || me.cures.isEmpty) return null;
    for (final p in s.players) {
      if (p.id == seat || !p.infected || isTradeBlocked(s, p.id) || !_curesOffered.add(p.id)) continue;
      final want = _mostWanted(plan.wish);
      return ProposeTrade(
        seat,
        to: p.id,
        give: ResourceBag(),
        get: want == null ? ResourceBag() : ResourceBag.single(want),
        giveCures: 1,
      );
    }
    return null;
  }

  GameAction? _marketTrade(GameState s, _Plan plan) {
    if (_marketTrades >= 2) return null;
    final want = _mostWanted(plan.wish);
    if (want == null) return null;
    Resource? give;
    for (final r in Resource.basics) {
      if (r == want || plan.surplus[r] < marketRateFor(s, seat, r)) continue;
      if (give == null || plan.surplus[r] > plan.surplus[give]) give = r;
    }
    if (give == null) return null;
    _marketTrades++;
    return MarketTrade(seat, give: give, get: want);
  }

  /// Late in a match there is often nothing left to want, and the extra is lost at upkeep.
  /// Every 3-for-1 Market trade holds 2 fewer, and buys what a Rite of Restoration lacks.
  GameAction? _overflowMarket(GameState s, Player me, _Plan plan) {
    if (_marketTrades >= 4) return null;
    final left = _uncommitted(s, me) - plan.cost;
    if (left.basicTotal <= me.storageLimit) return null;
    final rite = Rules.restorationCost();
    final keep = me.isActiveSalvager || me.restoredRound == s.round ? ResourceBag() : rite.copy();
    if (s.isEraEnd) {
      final food = foodUpkeepFor(s, seat);
      keep[Resource.grain] += food;
      keep[Resource.fish] += food;
    }
    Resource? give;
    for (final r in Resource.basics) {
      if (left[r] - keep[r] < marketRateFor(s, seat, r)) continue;
      if (give == null || left[r] - keep[r] > left[give] - keep[give]) give = r;
    }
    if (give == null) return null;
    final lack = keep.isEmpty ? ResourceBag() : left.lacking(rite);
    final want =
        _mostWanted(lack) ?? Resource.basics.where((r) => r != give).reduce((a, b) => left[a] <= left[b] ? a : b);
    _marketTrades++;
    return MarketTrade(seat, give: give, get: want);
  }

  GameAction? _sellObsidianAction(PlayerView v, _Plan plan) {
    final s = v.state;
    final me = v.me;
    if (_soldObsidian || me.res[Resource.obsidian] == 0 || plan.wish.basicTotal == 0) return null;
    final citadelHopes = ownedTiles(s, seat).any((t) => t.level == 2);
    if (citadelHopes && me.res[Resource.obsidian] <= 1) return null;
    final get = ResourceBag();
    final wish = plan.wish.copy();
    while (get.total < Rules.obsidianSellValue) {
      final r = _mostWanted(wish) ?? Resource.stone;
      get[r]++;
      if (wish[r] > 0) wish[r]--;
    }
    _soldObsidian = true;
    return SellObsidian(seat, get);
  }

  GameAction? _propose(PlayerView v, _Plan plan) {
    final s = v.state;
    final me = v.me;
    if (_proposedTo.length >= 2) return null;
    final want = _mostWanted(plan.wish);
    if (want == null) return null;
    Resource? give;
    for (final r in Resource.basics) {
      if (r == want || plan.surplus[r] < 1) continue;
      if (give == null || plan.surplus[r] > plan.surplus[give]) give = r;
    }
    if (give == null) return null;
    final partners = [
      for (final p in s.players)
        if (p.id != seat && !_proposedTo.contains(p.id) && _canTradeWith(s, me, p.id)) p.id,
    ];
    if (partners.isEmpty) return null;
    final to = _rng.pick(partners);
    _proposedTo.add(to);
    return ProposeTrade(seat, to: to, give: ResourceBag.single(give), get: ResourceBag.single(want));
  }

  // ---- Act -----------------------------------------------------------------------------------

  GameAction? _act(PlayerView v) {
    if (v.state.submittedActs.containsKey(seat)) return null;
    if (_actFailed) return SubmitAct(seat, const []);
    return SubmitAct(seat, _plan(v).orders);
  }
}
