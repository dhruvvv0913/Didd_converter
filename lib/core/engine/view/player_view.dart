import '../engine/engine.dart';
import '../content/enums.dart';
import '../core/resources.dart';
import '../model/actions.dart';
import '../model/game_state.dart';

/// What one player is allowed to know. Clients and bots only ever see this.
///
/// [state] is a redacted copy of the real state, so every query helper still works on it.
/// Hidden: other players' hand contents (only sizes, in [handSizes]), loyalty (unless exposed),
/// objectives, Omen use and Rotten Pledges; the random seed; future disaster cards the viewer
/// has not been shown; hidden Ominous flags; the true level of shared projects; other
/// players' offers and Act orders; private log lines.
class PlayerView {
  PlayerView._(this.viewer, this.state, this.handSizes, this.cureCounts);

  factory PlayerView.fromJson(Map<String, dynamic> j) {
    Map<int, int> ints(Object? o) => {
          for (final e in (o as Map).cast<String, dynamic>().entries) int.parse(e.key): e.value as int,
        };
    return PlayerView._(
      j['viewer'] as int,
      GameState.fromJson((j['state'] as Map).cast<String, dynamic>()),
      ints(j['handSizes']),
      ints(j['cureCounts']),
    );
  }

  /// Redacts [real] for [viewer]. Bots pass [includeLog] false: they never read it.
  factory PlayerView.of(GameState real, int viewer, {bool includeLog = true}) {
    final s = real.copy();
    if (!includeLog) s.log = [];
    final handSizes = {for (final p in real.players) p.id: p.res.total};
    final cureCounts = {for (final p in real.players) p.id: p.cures.length};
    if (real.isOver) {
      s.rngState = 0;
      return PlayerView._(viewer, s, handSizes, cureCounts);
    }
    final me = s.players[viewer];
    final isSalvager = me.loyalty == Loyalty.salvager;

    for (final p in s.players) {
      if (p.id == viewer) continue;
      if (!p.exposed) p.loyalty = Loyalty.islander;
      p
        ..dealtObjectives = []
        ..objective = null
        ..res = ResourceBag()
        ..cures = List.filled(p.cures.length, -1)
        ..omenEra = -1
        ..rottenPledgeUsed = false
        ..aidHonorThisRound = 0
        ..brewedCuresUsed = p.faction == Faction.healers ? p.brewedCuresUsed : 0;
    }

    // Disaster deck: only the current card and cards this viewer was shown. A forecast from
    // the Observatory (seen, bought or proclaimed) includes the hidden Ominous flag.
    final forecast = me.knownForecastRounds;
    final known = <int>{s.round, ...forecast};
    s.schedule = {
      for (final e in real.schedule.entries)
        if (known.contains(e.key)) e.key: forecast.contains(e.key) ? e.value : e.value.withoutOminous(),
    };
    final cur = s.current;
    if (cur != null) {
      final card = forecast.contains(s.round) ? cur.card : cur.card.withoutOminous();
      s.current = ActiveDisaster(card, List.of(cur.targets))
        ..cycloneDirection = cur.cycloneDirection
        ..cycloneLane = cur.cycloneLane
        ..omen = isSalvager && cur.omen;
    }

    // Projects: everyone sees the pledged level. Only the Salvager knows what is rotten.
    if (!isSalvager) {
      for (final p in s.projects.values) {
        p
          ..trueLevel = p.pledgedLevel
          ..trueProgress = p.pledgedProgress.copy();
      }
    }

    s.offers = [
      for (final o in s.offers)
        if (o.from == viewer || o.to == viewer) o,
    ];
    s.submittedActs = {
      for (final e in s.submittedActs.entries) e.key: e.key == viewer ? e.value : const <ActOrder>[],
    };
    if (includeLog) {
      s.log = [
        for (final e in s.log)
          if (e.visibleFor(viewer)) e,
      ];
    }
    s.rngState = 0;
    return PlayerView._(viewer, s, handSizes, cureCounts);
  }

  final int viewer;
  final GameState state;

  /// Number of resource cards each player holds (contents are hidden).
  final Map<int, int> handSizes;
  final Map<int, int> cureCounts;

  Player get me => state.players[viewer];

  /// [Engine.validate] for the viewer's own actions, as far as the viewer can know.
  ///
  /// Checks that depend on hidden information are assumed to pass: when accepting an offer,
  /// the proposer is assumed to still hold what they offered (the host checks for real).
  String? validate(GameAction action) {
    if (action is AcceptTrade) {
      final offer = state.offers.where((o) => o.id == action.offerId).firstOrNull;
      if (offer != null && offer.from != viewer) {
        final s = state.copy();
        s.players[offer.from]
          ..res = s.players[offer.from].res + offer.give
          ..cures = [...s.players[offer.from].cures, for (var i = 0; i < offer.giveCures; i++) -1];
        return Engine.validate(s, action);
      }
    }
    return Engine.validate(state, action);
  }

  Map<String, Object?> toJson() => {
        'viewer': viewer,
        'state': state.toJson(),
        'handSizes': {for (final e in handSizes.entries) '${e.key}': e.value},
        'cureCounts': {for (final e in cureCounts.entries) '${e.key}': e.value},
      };
}
