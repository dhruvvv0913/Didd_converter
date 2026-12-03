part of 'engine.dart';

/// A building that a disaster destroyed or downgraded.
class _Hit {
  _Hit(this.owner, this.hex, {required this.destroyed});
  final int owner;
  final Hex hex;
  final bool destroyed;
}

// ---- Forecast: building target lists ---------------------------------------------------

ActiveDisaster _makeActiveDisaster(_Ctx c, DisasterCard card) {
  final s = c.s;
  // Longer than needed: room for Ominous, Omen and chain-reaction bonuses.
  final length = card.severity + 4;
  final land = [
    for (final t in s.tiles.values)
      if (t.isLand && t.terrain != Terrain.volcano) t.hex,
  ];
  switch (card.type) {
    case DisasterType.flood:
      final coast = land.where((h) => isCoastal(s, h)).toList();
      final cracked = coast.where((h) => s.tiles[h]!.cracked).toList();
      final others = coast.where((h) => !s.tiles[h]!.cracked).toList();
      c.rng.shuffle(cracked);
      c.rng.shuffle(others);
      return ActiveDisaster(card, [...cracked, ...others].take(length).toList());
    case DisasterType.earthquake:
      final shuffled = List.of(land);
      c.rng.shuffle(shuffled);
      return ActiveDisaster(card, shuffled.take(length).toList());
    case DisasterType.volcano:
      final volcano = volcanoHex(s);
      if (volcano == null) return ActiveDisaster(card, []);
      final shuffled = List.of(land);
      c.rng.shuffle(shuffled);
      final indexed = [for (var i = 0; i < shuffled.length; i++) (i, shuffled[i])]
        ..sort((a, b) {
          final d = a.$2.distanceTo(volcano).compareTo(b.$2.distanceTo(volcano));
          return d != 0 ? d : a.$1.compareTo(b.$1);
        });
      return ActiveDisaster(card, [for (final e in indexed.take(length + 1)) e.$2]);
    case DisasterType.wildfire:
      return ActiveDisaster(card, _wildfireTargets(c, length * 2));
    case DisasterType.cyclone:
      return _makeCyclone(c, card);
    case DisasterType.plague || DisasterType.drought:
      return ActiveDisaster(card, []);
  }
}

List<Hex> _wildfireTargets(_Ctx c, int maxLength) {
  final s = c.s;
  bool forest(Hex h) {
    final t = s.tiles[h];
    return t != null && t.terrain == Terrain.forest && !t.fireproof;
  }

  final forests = [
    for (final t in s.tiles.values)
      if (forest(t.hex)) t.hex,
  ];
  if (forests.isEmpty) return [];
  final start = c.rng.pick(forests);
  final out = <Hex>[start];
  final seen = <Hex>{start};
  for (var i = 0; i < out.length; i++) {
    final next = out[i].neighbors.where((n) => forest(n) && !seen.contains(n)).toList();
    c.rng.shuffle(next);
    for (final n in next) {
      seen.add(n);
      out.add(n);
    }
  }
  final fields = <Hex>[];
  for (final h in List.of(out)) {
    for (final n in h.neighbors) {
      final t = s.tiles[n];
      if (t != null && t.terrain == Terrain.fields && seen.add(n)) fields.add(n);
    }
  }
  c.rng.shuffle(fields);
  return [...out, ...fields].take(maxLength).toList();
}

ActiveDisaster _makeCyclone(_Ctx c, DisasterCard card) {
  final s = c.s;
  var bestDir = 0;
  var bestLane = 0;
  var bestLength = -1;
  for (var attempt = 0; attempt < 12; attempt++) {
    final dir = c.rng.nextInt(6);
    final lane = c.rng.nextInt(5) - 2;
    final length = cyclonePath(s, dir, lane).length;
    if (length > bestLength) {
      bestLength = length;
      bestDir = dir;
      bestLane = lane;
    }
    if (length >= 2 * card.severity + 2) break;
  }
  return ActiveDisaster(card, cyclonePath(s, bestDir, bestLane))
    ..cycloneDirection = bestDir
    ..cycloneLane = bestLane;
}

// ---- Strike ---------------------------------------------------------------------------

int _comboBonus(GameState s, DisasterType type) {
  final prev = s.previousStrike;
  if (type == DisasterType.flood && prev == DisasterType.earthquake) return 1;
  if (type == DisasterType.volcano && prev == DisasterType.earthquake) return 1;
  if (type == DisasterType.plague && prev == DisasterType.flood) return 1;
  return 0;
}

int _fearExtra(GameState s, int owner, DisasterType type) => s.players[owner].faction?.fears == type ? 1 : 0;

/// The strike step of a round (GDD section 11, step 5).
void _strike(_Ctx c) {
  final s = c.s;
  final flowing = s.pendingLava;
  s.pendingLava = null;
  DisasterType? struck;
  final cur = s.current;
  if (cur != null) {
    final type = cur.card.type;
    final project = s.projects[ProjectType.forDisaster(type)]!;
    var severity = cur.card.severity;
    if (cur.card.ominous) severity++;
    if (cur.omen) severity++;
    if (cur.card.ominous || cur.omen) c.log('omen', 'Dark omens strengthen the ${type.label}…');
    final combo = _comboBonus(s, type);
    if (combo > 0) {
      c.log('chain', 'Chain reaction! The last ${s.previousStrike!.label} makes this ${type.label} worse (+$combo).');
    }
    severity += combo;
    if (project.trueLevel < project.pledgedLevel) {
      c.log('crumble',
          'The ${project.type.label} crumbled: it was built with rotten materials! Its true level is ${project.trueLevel}.');
    }
    final e = math.max(0, severity - project.trueLevel);
    c.log('strike',
        e == 0 ? 'The ${type.label} fizzles against the ${project.type.label}.' : 'The ${type.label} strikes (effective severity $e).');
    if (e > 0) {
      final hits = <_Hit>[];
      final quaked = <Hex>[];
      switch (type) {
        case DisasterType.flood:
          _flood(c, cur, e, hits);
        case DisasterType.earthquake:
          _earthquake(c, cur, e, hits, quaked);
        case DisasterType.volcano:
          _volcano(c, cur, e, hits);
        case DisasterType.cyclone:
          _cyclone(c, cur, e, hits);
        case DisasterType.wildfire:
          _wildfire(c, cur, e, hits);
        case DisasterType.plague:
          _plague(c, e);
        case DisasterType.drought:
          s.droughtRemaining = math.max(s.droughtRemaining, e);
          c.log('drought', 'Drought! Grain and Fish production is halved for the next $e round(s).');
      }
      for (final h in hits) {
        s.players[h.owner].hitRound = s.round;
      }
      _thriveAndFear(c, type, e, quaked);
      _scavenge(c, hits);
      struck = type;
      s.collapse += e;
      c.log('collapse', 'Collapse +$e → ${s.collapse}/${s.collapseLimit}.');
      if (_checkCollapse(c)) return;
    }
  }
  _flowLava(c, flowing);
  s.previousStrike = struck;
  if (Rules.isTideRound(s.round)) {
    if (s.projects[ProjectType.seaWall]!.trueLevel >= ProjectType.maxLevel) {
      c.log('tide', 'The Sea Wall holds back the Great Tide.');
    } else {
      s.collapse++;
      c.log('tide', 'The Great Tide rises: Collapse +1 → ${s.collapse}/${s.collapseLimit}.');
      _checkCollapse(c);
    }
  }
}

bool _checkCollapse(_Ctx c) {
  if (c.s.collapse >= c.s.collapseLimit) {
    _endGame(c, collapsed: true);
    return true;
  }
  return false;
}

/// Damages the building on [t] by [levels]. Citadels ignore one level of damage.
_Hit? _damage(_Ctx c, Tile t, int levels) {
  final owner = t.owner;
  if (t.level == 0 || owner == null) return null;
  final effective = t.level == 3 ? levels - 1 : levels;
  if (effective <= 0) {
    c.log('damage', 'The Citadel at ${t.hex} withstands the blow.');
    return null;
  }
  final newLevel = t.level - effective;
  if (newLevel <= 0) {
    _destroy(c, t);
    return _Hit(owner, t.hex, destroyed: true);
  }
  final old = t.level;
  t.level = newLevel;
  c.log('damage',
      '${c.name(owner)}\'s ${Rules.buildingNames[old]} at ${t.hex} is damaged to a ${Rules.buildingNames[newLevel]}.');
  return _Hit(owner, t.hex, destroyed: false);
}

void _destroy(_Ctx c, Tile t) {
  final s = c.s;
  final owner = t.owner;
  final old = t.level;
  t.level = 0;
  t.owner = null;
  t.stilt = false;
  t.ruined = true;
  if (s.observatory == t.hex) {
    s.observatory = null;
    c.log('observatory', 'The Observatory at ${t.hex} is destroyed! Anyone may rebuild it.');
  }
  if (owner != null) {
    final p = s.players[owner];
    p.improvements.removeWhere((_, h) => h == t.hex);
    p.lostBuildingToDisaster = true;
    p.buildingsLost++;
    c.log('damage', '${p.name}\'s ${Rules.buildingNames[old]} at ${t.hex} is destroyed.');
  }
}

void _flood(_Ctx c, ActiveDisaster cur, int e, List<_Hit> hits) {
  final s = c.s;
  var sunk = 0;
  for (final h in cur.targets) {
    if (sunk >= e) break;
    final t = s.tiles[h];
    if (t == null || !t.isLand || t.terrain == Terrain.volcano) continue;
    sunk++;
    final owner = t.owner;
    if (owner != null && t.level > 0 && s.players[owner].faction == Faction.mariners) {
      t.terrain = Terrain.shallows;
      t.stilt = true;
      t.cracked = false;
      c.log('flood', '${c.name(owner)}\'s ${Rules.buildingNames[t.level]} at $h survives as a Stilt Village.');
    } else {
      if (owner != null && t.level > 0) {
        _destroy(c, t);
        hits.add(_Hit(owner, h, destroyed: true));
      }
      t.terrain = Terrain.shallows;
      t.owner = null;
      t.cracked = false;
      t.ruined = false;
      c.log('flood', 'The sea swallows $h.');
    }
    for (final n in h.neighbors) {
      final nt = s.tiles[n];
      if (nt != null && nt.terrain == Terrain.fields) nt.siltRound = s.round + 1;
    }
  }
}

void _earthquake(_Ctx c, ActiveDisaster cur, int e, List<_Hit> hits, List<Hex> quaked) {
  final s = c.s;
  for (final h in cur.targets) {
    if (quaked.length >= e) break;
    final t = s.tiles[h];
    if (t == null || !t.isLand || t.terrain == Terrain.volcano) continue;
    quaked.add(h);
    final owner = t.owner;
    if (owner != null && t.level > 0) {
      if (s.players[owner].faction == Faction.deepminers) {
        c.log('quake', 'The Deepminers\' tunnels absorb the quake at $h.');
      } else {
        final hit = _damage(c, t, 1 + _fearExtra(s, owner, DisasterType.earthquake));
        if (hit != null) hits.add(hit);
      }
    }
    if (isCoastal(s, h)) t.cracked = true;
  }
  c.log('quake', 'The ground shakes at ${quaked.join(', ')}.');
}

bool _lavaCanReach(Tile? t) => t != null && t.isLand && t.terrain != Terrain.volcano;

void _lava(_Ctx c, Tile t, List<_Hit> hits) {
  final s = c.s;
  final owner = t.owner;
  if (owner != null && t.level > 0 && s.players[owner].faction == Faction.ashborn) {
    t.terrain = Terrain.obsidianField;
    t.smolderRound = s.round + 1;
    c.log('volcano', 'Lava flows around the Ashborn at ${t.hex}, leaving obsidian.');
    return;
  }
  if (owner != null && t.level > 0) {
    _destroy(c, t);
    hits.add(_Hit(owner, t.hex, destroyed: true));
  }
  t.terrain = Terrain.obsidianField;
  t.owner = null;
  t.cracked = false;
  t.smolderRound = s.round + 1;
  c.log('volcano', 'Lava covers ${t.hex}. It will cool into an Obsidian Field.');
}

void _volcano(_Ctx c, ActiveDisaster cur, int e, List<_Hit> hits) {
  final s = c.s;
  var count = 0;
  var next = cur.targets.length;
  for (var i = 0; i < cur.targets.length; i++) {
    if (count >= e) {
      next = i;
      break;
    }
    final t = s.tiles[cur.targets[i]];
    if (!_lavaCanReach(t)) continue;
    _lava(c, t!, hits);
    count++;
  }
  for (var i = next; i < cur.targets.length; i++) {
    if (_lavaCanReach(s.tiles[cur.targets[i]])) {
      s.pendingLava = cur.targets[i];
      c.log('volcano', 'Lava is still flowing toward ${cur.targets[i]}. Lava Channels would stop it.');
      break;
    }
  }
}

void _flowLava(_Ctx c, Hex? hex) {
  if (hex == null) return;
  final s = c.s;
  if (s.projects[ProjectType.lavaChannels]!.trueLevel >= 1) {
    c.log('volcano', 'The Lava Channels divert the flowing lava.');
    return;
  }
  final t = s.tiles[hex];
  if (!_lavaCanReach(t)) return;
  final hits = <_Hit>[];
  _lava(c, t!, hits);
  for (final h in hits) {
    s.players[h.owner].hitRound = s.round;
  }
  _scavenge(c, hits);
}

void _cyclone(_Ctx c, ActiveDisaster cur, int e, List<_Hit> hits) {
  final s = c.s;
  final fireSpreads = s.previousStrike == DisasterType.wildfire;
  final storm = s.playerWithFaction(Faction.stormcallers);
  var count = 0;
  for (final h in cur.targets) {
    if (count >= 2 * e) break;
    final t = s.tiles[h];
    if (t == null) continue;
    count++;
    final owner = t.owner;
    if (owner != null && t.level > 0) {
      final hit = _damage(c, t, 1 + _fearExtra(s, owner, DisasterType.cyclone));
      if (hit != null) {
        hits.add(hit);
        if (storm != null && storm.id != owner) storm.cycloneDamageToOthers++;
      }
    }
    if (fireSpreads && t.terrain == Terrain.forest && !t.fireproof) {
      c.log('chain', 'The cyclone fans the embers: the forest at $h catches fire.');
      _burn(c, t, hits);
    }
  }
  c.log('cyclone', 'The cyclone tears across ${cur.targets.take(2 * e).join(', ')}.');
}

bool _burnable(Tile? t) =>
    t != null && ((t.terrain == Terrain.forest && !t.fireproof) || t.terrain == Terrain.fields);

void _burn(_Ctx c, Tile t, List<_Hit> hits) {
  final s = c.s;
  final owner = t.owner;
  final ashborn = owner != null && s.players[owner].faction == Faction.ashborn;
  if (!ashborn) {
    if (owner != null && t.level > 0) {
      final hit = _damage(c, t, 1 + _fearExtra(s, owner, DisasterType.wildfire));
      if (hit != null) hits.add(hit);
    }
    t.smolderRound = s.round + 1;
  }
  if (t.terrain == Terrain.forest) t.terrain = Terrain.ashland;
}

void _wildfire(_Ctx c, ActiveDisaster cur, int e, List<_Hit> hits) {
  final s = c.s;
  final doubled = s.droughtRemaining > 0;
  final count = doubled ? e * 2 : e;
  if (doubled) c.log('chain', 'The drought fans the flames: the fire spreads twice as far.');
  final burned = <Hex>[];
  for (final h in cur.targets) {
    if (burned.length >= count) break;
    final t = s.tiles[h];
    if (!_burnable(t)) continue;
    _burn(c, t!, hits);
    burned.add(h);
  }
  c.log('fire', burned.isEmpty ? 'The fire finds nothing to burn.' : 'Wildfire burns ${burned.join(', ')}.');
}

void _plague(_Ctx c, int e) {
  final s = c.s;
  final candidates = [
    for (final p in s.players)
      if (p.faction != Faction.healers && !p.infected) p,
  ];
  c.rng.shuffle(candidates);
  int recent(Player p) => (p.tradesByRound[s.round] ?? 0) + (p.tradesByRound[s.round - 1] ?? 0);
  final indexed = [for (var i = 0; i < candidates.length; i++) (i, candidates[i])]
    ..sort((a, b) {
      final byTrades = recent(b.$2).compareTo(recent(a.$2));
      return byTrades != 0 ? byTrades : a.$1.compareTo(b.$1);
    });
  final victims = [for (final e in indexed.take(e)) e.$2];
  for (final p in victims) {
    p.infected = true;
    p.everInfected = true;
  }
  c.log('plague',
      victims.isEmpty ? 'The Plague finds no one to infect.' : 'The Plague strikes ${victims.map((p) => p.name).join(', ')}.');
}

ResourceBag _discard(Player p, int n) {
  final lost = ResourceBag();
  for (var i = 0; i < n; i++) {
    final r = p.res.mostPlentifulBasic();
    if (r == null) break;
    p.res[r]--;
    lost[r]++;
  }
  return lost;
}

void _thriveAndFear(_Ctx c, DisasterType type, int e, List<Hex> quaked) {
  final s = c.s;
  for (final p in s.players) {
    final f = p.faction;
    if (f == null) continue;
    if (f.fears == type) {
      final lost = _discard(p, e);
      if (lost.isNotEmpty) c.log('fear', '${p.name} (${f.label}) suffers from the ${type.label} and loses $lost.');
    }
    if (!f.thrives.contains(type)) continue;
    p.thriveCount++;
    final gain = ResourceBag();
    switch ((f, type)) {
      case (Faction.deepminers, DisasterType.earthquake):
        final near = quaked
            .where((h) => s.tiles[h]?.owner == p.id || adjacentToOwned(s, p.id, h))
            .length;
        gain[Resource.coal] = math.min(near * Rules.deepminersQuakeCoal, Rules.deepminersQuakeCoalMax);
      case (Faction.healers, DisasterType.plague):
        for (var i = 0; i < e; i++) {
          p.cures.add(p.id);
        }
        c.log('thrive', 'The Healers gather $e Cure(s) while tending the sick.');
      case (Faction.mariners, DisasterType.flood):
        gain[Resource.fish] = e;
      case (Faction.stormcallers, DisasterType.cyclone):
        for (var i = 0; i < e; i++) {
          gain[(p.res + gain).fewestBasic()]++;
        }
      case (Faction.ashborn, DisasterType.volcano):
        gain[Resource.obsidian] = 1;
      default:
        break;
    }
    if (gain.isNotEmpty) {
      p.res.add(gain);
      c.log('thrive', '${p.name} (${f.label}) thrives on the ${type.label}: +$gain.');
    }
  }
}

void _scavenge(_Ctx c, List<_Hit> hits) {
  final sal = c.s.salvager;
  if (sal == null || sal.exposed) return;
  final count = math.min(hits.where((h) => h.owner != sal.id).length, Rules.scavengeMax);
  if (count == 0) return;
  final gain = ResourceBag();
  for (var i = 0; i < count; i++) {
    gain[(sal.res + gain).fewestBasic()]++;
  }
  sal.res.add(gain);
  c.log('scavenge', 'You scavenge the ruins: +$gain.', to: {sal.id});
}
