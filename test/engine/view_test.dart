import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late GameState real;

  setUp(() {
    real = pastSetup(seed: 5);
    real.players[2].loyalty = Loyalty.salvager;
    for (final p in real.players) {
      if (p.id != 2) p.loyalty = Loyalty.islander;
    }
    real.projects[ProjectType.seaWall]!
      ..pledgedLevel = 1
      ..trueLevel = 0;
    real.phase = Phase.negotiate;
    real.offers.add(TradeOffer(id: 1, from: 2, to: 3, give: ResourceBag.of(timber: 1), get: ResourceBag()));
    real.log.add(const GameEvent(1, 'secret', 'only for 3', visibleTo: {3}));
  });

  test('hides other hands but shows their sizes', () {
    final v = PlayerView.of(real, 0);
    expect(v.me.res, real.players[0].res);
    expect(v.state.players[1].res.isEmpty, isTrue);
    expect(v.handSizes[1], real.players[1].res.total);
  });

  test('hides loyalty, objectives and the random seed', () {
    final v = PlayerView.of(real, 0);
    expect(v.state.players[2].loyalty, Loyalty.islander);
    expect(v.state.players[1].objective, isNull);
    expect(v.state.players[1].dealtObjectives, isEmpty);
    expect(v.me.objective, real.players[0].objective);
    expect(v.state.rngState, 0);
    real.players[2].exposed = true;
    expect(PlayerView.of(real, 0).state.players[2].loyalty, Loyalty.salvager);
  });

  test('hides future disasters and ominous flags', () {
    real.schedule[1] = const DisasterCard(DisasterType.flood, 2, ominous: true);
    final v = PlayerView.of(real, 0);
    expect(v.state.schedule.keys, everyElement(real.round));
    expect(v.state.schedule.values.every((c) => !c.ominous), isTrue);
  });

  test('Observatory forecasts include the Ominous flag for whoever saw them', () {
    real.schedule[2] = const DisasterCard(DisasterType.flood, 2, ominous: true);
    real.players[1].knownForecastRounds.add(2);
    expect(PlayerView.of(real, 1).state.schedule[2]!.ominous, isTrue);
    expect(PlayerView.of(real, 0).state.schedule[2], isNull);
  });

  test('only the Salvager sees the true project levels', () {
    expect(PlayerView.of(real, 0).state.projects[ProjectType.seaWall]!.trueLevel, 1);
    expect(PlayerView.of(real, 2).state.projects[ProjectType.seaWall]!.trueLevel, 0);
  });

  test('offers and private log lines are filtered', () {
    expect(PlayerView.of(real, 0).state.offers, isEmpty);
    expect(PlayerView.of(real, 3).state.offers.single.id, 1);
    expect(PlayerView.of(real, 0).state.log.any((e) => e.kind == 'secret'), isFalse);
    expect(PlayerView.of(real, 3).state.log.any((e) => e.kind == 'secret'), isTrue);
  });

  test('a view serialises to JSON', () {
    expect(PlayerView.of(real, 1).toJson()['viewer'], 1);
  });

  test('validate assumes hidden information is fine, the host checks for real', () {
    final v = PlayerView.of(real, 3);
    const accept = AcceptTrade(3, 1);
    expect(Engine.validate(v.state, accept), contains('proposer'));
    expect(v.validate(accept), isNull);
    expect(v.validate(const AcceptTrade(3, 99)), isNotNull);
    expect(PlayerView.of(real, 0).validate(const Ready(0)), isNull);
  });

  test('public evidence is the same on every phone and points at rotten pledges', () {
    final wall = real.projects[ProjectType.seaWall]!
      ..crumbled = true
      ..pledgedBy = {2: 3, 1: 1};
    real.projects[ProjectType.granary]!.pledgedBy = {0: 6, 1: 6, 3: 6};
    expect(wall.pledgedBy[2], 3);
    final fromReal = publicEvidence(real, 2).map((e) => e.text).toList();
    for (var viewer = 0; viewer < real.players.length; viewer++) {
      final view = PlayerView.of(real, viewer).state;
      expect(publicEvidence(view, 2).map((e) => e.text).toList(), fromReal);
    }
    expect(publicEvidence(real, 2).first.weight, greaterThan(0));
    expect(publicEvidence(real, 2).first.text, contains('crumbled'));
    expect(publicEvidence(real, 2).any((e) => e.text.contains('others average')), isTrue);
    expect(crumbledPledges(real), {2: 3, 1: 1});
    real.players[1].cleared = true;
    expect(publicEvidence(real, 1).single.weight, lessThan(0));
  });
}
