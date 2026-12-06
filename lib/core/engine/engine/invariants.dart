import '../content/enums.dart';
import '../content/rules.dart';
import '../model/game_state.dart';

/// Rules that must hold in every reachable state. Returns a description of each violation.
///
/// The simulator runs this after every action; tests assert it returns nothing.
List<String> checkInvariants(GameState s) {
  final out = <String>[];
  void fail(String m) => out.add('R${s.round} ${s.phase.name}: $m');

  if (s.round < 0 || s.round > Rules.totalRounds) fail('round ${s.round} out of range');
  if (s.collapse < 0) fail('negative collapse ${s.collapse}');
  if (!s.isOver && s.collapse >= s.collapseLimit) fail('collapse ${s.collapse} reached the limit but the game goes on');
  if (s.isOver != (s.result != null)) fail('gameOver phase and result disagree');
  if (s.result != null && s.result!.winners.isEmpty) fail('the game ended without a winner');

  final salvagers = s.players.where((p) => p.loyalty == Loyalty.salvager).length;
  if (salvagers > 1) fail('$salvagers Salvagers');

  for (final t in s.tiles.values) {
    if (t.level < 0 || t.level > 3) fail('tile ${t.hex} has level ${t.level}');
    if ((t.level > 0) != (t.owner != null)) fail('tile ${t.hex}: level ${t.level} but owner ${t.owner}');
    if (t.owner != null && (t.owner! < 0 || t.owner! >= s.playerCount)) fail('tile ${t.hex} has bad owner ${t.owner}');
    if (t.level > 0 && !t.isLand && !t.stilt) fail('building on water at ${t.hex}');
    if (t.stilt && (t.terrain != Terrain.shallows || t.level == 0)) fail('bad stilt village at ${t.hex}');
    if (t.level > 0 && t.terrain == Terrain.volcano) fail('building on the volcano at ${t.hex}');
    if (t.level > 0 && t.ruined) fail('ruined tile ${t.hex} has a building');
  }

  for (final p in s.players) {
    if (p.res.hasNegative) fail('${p.name} has negative resources ${p.res}');
    if (p.honor < 0) fail('${p.name} has negative honor');
    if (p.infected && p.faction == Faction.healers) fail('the Healers are infected');
    if (s.phase == Phase.forecast && p.res.basicTotal > p.storageLimit) {
      fail('${p.name} holds ${p.res.basicTotal} > storage ${p.storageLimit} after upkeep');
    }
    for (final e in p.improvements.entries) {
      final t = s.tiles[e.value];
      if (t == null || t.owner != p.id || t.level == 0) fail('${p.name}\'s ${e.key.label} stands on a tile they lost');
    }
    if (p.exposed && p.loyalty != Loyalty.salvager) fail('${p.name} exposed but not the Salvager');
  }

  for (final proj in s.projects.values) {
    if (proj.trueLevel > proj.pledgedLevel) fail('${proj.type.label} true level above pledged');
    if (proj.pledgedLevel > ProjectType.maxLevel || proj.trueLevel < 0) fail('${proj.type.label} level out of range');
    if (proj.pledgedProgress.hasNegative || proj.trueProgress.hasNegative) fail('${proj.type.label} negative progress');
  }

  final obs = s.observatory;
  if (obs != null && s.tiles[obs]?.owner == null) fail('the Observatory stands on an empty tile');
  if (s.phase != Phase.negotiate && s.offers.isNotEmpty) fail('offers left open outside negotiation');
  if (s.vote != null && s.phase != Phase.negotiate) fail('vote open outside negotiation');
  if (s.droughtRemaining < 0) fail('negative drought');
  return out;
}
