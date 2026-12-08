// Stormbound Isles match simulator.
//
//   dart run bin/simulator.dart --games 1000 --players all --bot heuristic
//   dart run bin/simulator.dart --games 1 --players 4 --seed 42 --watch
//   dart run bin/simulator.dart --replay sim_out/failure_123.json
//   dart run bin/simulator.dart --real matches
//
// Prints balance statistics against the targets in docs/GAME_DESIGN_DOCUMENT.md (section 14)
// and writes a replay file for every match that crashed or broke an invariant.
import 'dart:io';

import 'package:stormbound_client/core/game_core.dart';

const _usage = '''
Options:
  --games N         matches per player count (default 200)
  --players P       3, 4, 5 or all (default all)
  --seed S          first seed (default 1); match i uses seed S+i
  --bot B           heuristic, random or mixed (default heuristic)
  --watch           print the full public log of the first match
  --out DIR         where failure replays go (default sim_out)
  --replay FILE     re-run a saved replay and print its log
  --real DIR        summarize real matches the server saved (replays of online games)
  --no-invariants   skip invariant checks (faster)
  --rounds N        match length: 12, 16 or 20 (default 12)
  --limit N         Collapse limit (default: the rules' default for the player count)
  --relevant on|off only the disasters the factions in play profit from or fear
                    (default: the rules' default, on for 3 players)
''';

void main(List<String> argv) {
  final args = _parse(argv);
  if (args.containsKey('help')) {
    stdout.write(_usage);
    return;
  }
  if (args['replay'] != null) {
    _runReplay(args['replay']!);
    return;
  }
  if (args['real'] != null) {
    _summarizeReal(args['real']!);
    return;
  }
  final games = int.parse(args['games'] ?? '200');
  final seed = int.parse(args['seed'] ?? '1');
  final botArg = args['bot'] ?? 'heuristic';
  final playersArg = args['players'] ?? 'all';
  final counts = playersArg == 'all' ? [3, 4, 5] : [int.parse(playersArg)];
  final outDir = args['out'] ?? 'sim_out';
  final watch = args.containsKey('watch');
  final verify = !args.containsKey('no-invariants');
  final relevant = switch (args['relevant']) { 'on' => true, 'off' => false, _ => null };
  final rounds = args['rounds'] == null ? null : int.parse(args['rounds']!);
  final limit = args['limit'] == null ? null : int.parse(args['limit']!);

  var failures = 0;
  for (final n in counts) {
    final stats = _Stats(n);
    final clock = Stopwatch()..start();
    for (var i = 0; i < games; i++) {
      final gameSeed = seed + i;
      final config = GameConfig(
          seed: gameSeed, playerNames: [for (var p = 0; p < n; p++) 'Bot ${p + 1}'], relevantDisasters: relevant, rounds: rounds, collapseLimit: limit);
      final bots = [
        for (var p = 0; p < n; p++)
          switch (botArg) {
            'random' => BotKind.random,
            'mixed' => p.isEven ? BotKind.heuristic : BotKind.random,
            _ => BotKind.heuristic,
          }
              .create(p, gameSeed),
      ];
      final tracker = _Tracker();
      final report = MatchRunner(
        config: config,
        bots: bots,
        checkInvariants: verify,
        onAction: tracker.observe,
      ).run();
      stats.add(report, tracker);
      if (!report.ok) {
        failures++;
        final file = File('$outDir/failure_${n}p_seed$gameSeed.json');
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(Replay(
          config,
          report.replay.actions,
          meta: {
            ...report.replay.meta,
            'error': report.error?.toString(),
            'violations': report.violations,
          },
        ).encode());
        stderr.writeln('FAIL ${n}p seed $gameSeed: ${report.error ?? report.violations.first}');
        if (report.stackTrace != null) stderr.writeln(report.stackTrace);
      }
      if (watch && i == 0) {
        for (final e in report.state.log) {
          if (e.visibleTo == null) stdout.writeln(e);
        }
      }
    }
    clock.stop();
    stats.print(clock.elapsed);
  }
  if (failures > 0) {
    stderr.writeln('\n$failures failing match(es); replays saved in $outDir/.');
    exitCode = 1;
  }
}

Map<String, String?> _parse(List<String> argv) {
  final out = <String, String?>{};
  for (var i = 0; i < argv.length; i++) {
    final a = argv[i];
    if (!a.startsWith('--')) continue;
    final key = a.substring(2);
    final takesValue = const {'games', 'players', 'seed', 'bot', 'out', 'replay', 'real', 'relevant', 'rounds', 'limit'}.contains(key);
    out[key] = takesValue && i + 1 < argv.length ? argv[++i] : null;
  }
  return out;
}

void _runReplay(String path) {
  final replay = Replay.decode(File(path).readAsStringSync());
  stdout.writeln('Replaying seed ${replay.config.seed}, ${replay.actions.length} actions. Meta: ${replay.meta}');
  final s = replay.run(onState: (i, s) {
    final v = checkInvariants(s);
    if (v.isNotEmpty) stdout.writeln('Invariant broken after action $i: ${v.join('; ')}');
  });
  for (final e in s.log) {
    stdout.writeln(e);
  }
}

/// Re-runs every saved real match in [dir] and prints how they went.
void _summarizeReal(String dir) {
  final files = Directory(dir).existsSync()
      ? (Directory(dir)
          .listSync()
          .whereType<File>()
          // The server keeps its live rooms in the same folder: not a finished match.
          .where((f) => f.path.endsWith('.json') && !f.uri.pathSegments.last.startsWith('live_rooms'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path)))
      : <File>[];
  if (files.isEmpty) {
    stdout.writeln('No saved matches in $dir.');
    return;
  }
  var finished = 0, collapsed = 0, salvagerGames = 0, salvagerWins = 0, humanWins = 0, broken = 0;
  final rounds = <int>[];
  final factionWins = <Faction, int>{};
  final factionSeats = <Faction, int>{};
  final reasons = <String, int>{};
  for (final f in files) {
    final Replay replay;
    final GameState s;
    try {
      replay = Replay.decode(f.readAsStringSync());
      s = replay.run();
    } on Object catch (e) {
      broken++;
      stdout.writeln('  ${f.path}: does not replay ($e)');
      continue;
    }
    final r = s.result;
    if (r == null) continue;
    finished++;
    rounds.add(s.round);
    if (r.collapsed) collapsed++;
    reasons[r.reason] = (reasons[r.reason] ?? 0) + 1;
    if (s.salvager != null) {
      salvagerGames++;
      if (r.salvagerWon) salvagerWins++;
    }
    final humans = [for (final h in replay.meta['humans'] as List<dynamic>? ?? const []) h as int];
    if (r.winners.any(humans.contains)) humanWins++;
    for (final p in s.players) {
      final fa = p.faction;
      if (fa == null) continue;
      factionSeats[fa] = (factionSeats[fa] ?? 0) + 1;
      if (r.winners.contains(p.id)) factionWins[fa] = (factionWins[fa] ?? 0) + 1;
    }
  }
  String pct(int a, int b) => b == 0 ? '-' : '${(100 * a / b).toStringAsFixed(0)}%';
  stdout
    ..writeln('Real matches in $dir: ${files.length} saved, $finished finished${broken > 0 ? ', $broken broken' : ''}.')
    ..writeln('  Island collapsed: ${pct(collapsed, finished)}  (average last round ${rounds.isEmpty ? '-' : (rounds.reduce((a, b) => a + b) / rounds.length).toStringAsFixed(1)})')
    ..writeln('  Salvager present: $salvagerGames, won ${pct(salvagerWins, salvagerGames)}')
    ..writeln('  A human won: ${pct(humanWins, finished)}')
    ..writeln('  Win reasons: ${reasons.entries.map((e) => '${e.key} ${e.value}').join(', ')}')
    ..writeln('  Faction win rate: ${[
      for (final f in Faction.values) '${f.label} ${pct(factionWins[f] ?? 0, factionSeats[f] ?? 0)}',
    ].join(', ')}');
}

/// Watches a match as it is played (for statistics that need mid-game snapshots).
class _Tracker {
  Set<int>? leadersAfterRound6;
  int accusations = 0;

  void observe(GameAction action, GameState s) {
    if (action is Accuse) accusations++;
    if (leadersAfterRound6 == null && s.round >= 7) {
      final legacy = {for (final p in s.players) p.id: currentLegacy(s, p.id)};
      final top = legacy.values.reduce((a, b) => a > b ? a : b);
      leadersAfterRound6 = {
        for (final e in legacy.entries)
          if (e.value == top) e.key,
      };
    }
  }
}

/// The total of a bag the log printed, such as "3 Timber, 1 Coal".
int _bagTotal(String text) => RegExp(r'(\d+) [A-Z]').allMatches(text).fold(0, (a, m) => a + int.parse(m[1]!));

class _Stats {
  int limit = 0;
  _Stats(this.players);

  final int players;
  int games = 0;
  int failed = 0;
  int illegal = 0;
  int collapsed = 0;
  int salvagerPresent = 0;
  int salvagerWins = 0;
  int salvagerExposed = 0;
  int honorWins = 0;
  int legacyWins = 0;
  int accusations = 0;
  int wrongAccusations = 0;
  int restorations = 0;
  int produced = 0;
  int discarded = 0;
  int trades = 0;
  int sharedWins = 0;
  int leaderTracked = 0;
  int leaderWon = 0;
  final collapseRounds = <int, int>{};
  final finalCollapse = <int, int>{};
  final winnerParts = <String, int>{};
  final factionWins = <Faction, double>{};
  final factionSeats = <Faction, int>{};
  final factionGoals = <Faction, int>{};
  final winningLegacy = <int>[];
  final projectLevels = <ProjectType, int>{};
  final projectGames = <ProjectType, int>{};
  int objectivesMet = 0;
  int goalsMet = 0;
  int seats = 0;

  void add(MatchReport r, _Tracker t) {
    games++;
    limit = r.state.collapseLimit;
    illegal += r.illegalActions;
    accusations += t.accusations;
    if (!r.ok) {
      failed++;
      return;
    }
    final s = r.state;
    final result = s.result!;
    if (result.collapsed) {
      collapsed++;
      collapseRounds[s.round] = (collapseRounds[s.round] ?? 0) + 1;
    }
    final sal = s.salvager;
    if (sal != null) {
      salvagerPresent++;
      if (result.salvagerWon) salvagerWins++;
      if (sal.exposed) salvagerExposed++;
    }
    if (result.reason == 'honor') honorWins++;
    finalCollapse[s.collapse] = (finalCollapse[s.collapse] ?? 0) + 1;
    if (result.reason == 'legacy') {
      legacyWins++;
      final score = result.scores[result.winners.first]!;
      winningLegacy.add(score.total);
      for (final e in score.toJson().entries) {
        winnerParts[e.key] = (winnerParts[e.key] ?? 0) + (e.value! as int);
      }
    }
    if (result.winners.length > 1) sharedWins++;
    for (final w in result.winners) {
      final f = s.players[w].faction!;
      factionWins[f] = (factionWins[f] ?? 0) + 1 / result.winners.length;
    }
    for (final p in s.players) {
      seats++;
      factionSeats[p.faction!] = (factionSeats[p.faction!] ?? 0) + 1;
      trades += p.tradesCompleted;
      if (p.cleared) wrongAccusations++;
      if (objectiveMet(s, p.id)) objectivesMet++;
      if (factionGoalMet(s, p.id)) {
        goalsMet++;
        factionGoals[p.faction!] = (factionGoals[p.faction!] ?? 0) + 1;
      }
    }
    restorations += s.log.where((e) => e.kind == 'restore' && e.visibleTo == null).length;
    for (final e in s.log) {
      if (e.kind == 'produce') produced += _bagTotal(e.text);
      if (e.kind == 'storage') discarded += _bagTotal(e.text);
    }
    for (final proj in s.projects.values) {
      if (!projectInPlay(s, proj.type)) continue;
      projectGames[proj.type] = (projectGames[proj.type] ?? 0) + 1;
      projectLevels[proj.type] = (projectLevels[proj.type] ?? 0) + proj.trueLevel;
    }
    final leaders = t.leadersAfterRound6;
    if (leaders != null) {
      leaderTracked++;
      if (leaders.any(result.winners.contains)) leaderWon++;
    }
  }

  String _pct(int a, int b) => b == 0 ? '  n/a' : '${(100 * a / b).toStringAsFixed(1).padLeft(5)}%';

  void print(Duration elapsed) {
    final ok = games - failed;
    final out = StringBuffer()
      ..writeln()
      ..writeln('=== $players players: $games matches (${elapsed.inMilliseconds} ms, '
          '${(elapsed.inMicroseconds / games / 1000).toStringAsFixed(1)} ms/match) ===')
      ..writeln('Crashes / invariant failures   $failed')
      ..writeln('Illegal bot actions per match  ${(illegal / games).toStringAsFixed(2)}')
      ..writeln('Island collapsed               ${_pct(collapsed, ok)}   (target 25-35%)')
      ..writeln('  collapse rounds              ${_histogram(collapseRounds)}')
      ..writeln('Salvager in game               ${_pct(salvagerPresent, ok)}')
      ..writeln('  Salvager won (when present)  ${_pct(salvagerWins, salvagerPresent)}   (target 30-40%)')
      ..writeln('  Salvager exposed             ${_pct(salvagerExposed, salvagerPresent)}')
      ..writeln('Won by Honor (collapse)        ${_pct(honorWins, ok)}   (target 10-20%)')
      ..writeln('Won by Legacy (survival)       ${_pct(legacyWins, ok)}')
      ..writeln('Shared wins (ties)             ${_pct(sharedWins, ok)}')
      ..writeln('Final Collapse (limit $limit)       ${_histogram(finalCollapse, prefix: '')}')
      ..writeln('Winning Legacy (survival)      ${_summary(winningLegacy)}   (target ~28-38)')
      ..writeln('  average winner breakdown     ${winnerParts.entries.where((e) => e.key != 'total').map((e) => '${e.key} ${(e.value / (legacyWins == 0 ? 1 : legacyWins)).toStringAsFixed(1)}').join(', ')}')
      ..writeln('Round-6 leader went on to win  ${_pct(leaderWon, leaderTracked)}   (target < 45%)')
      ..writeln('Accusations per match          ${(accusations / games).toStringAsFixed(2)}'
          '  (${_pct(wrongAccusations, accusations)} hit a loyal Islander)')
      ..writeln('Restorations per match         ${(restorations / (ok == 0 ? 1 : ok)).toStringAsFixed(2)}')
      ..writeln('Production lost to storage     ${_pct(discarded, produced == 0 ? 1 : produced)}')
      ..writeln('Trades per player per match    ${(trades / (seats == 0 ? 1 : seats)).toStringAsFixed(2)}')
      ..writeln('Objectives met                 ${_pct(objectivesMet, seats)}')
      ..writeln('Faction goals met              ${_pct(goalsMet, seats)}')
      ..writeln('Win rate by faction (wins / seats; fair = ${(100 / players).toStringAsFixed(0)}%), and faction goal met:');
    for (final f in Faction.values) {
      final seatsF = factionSeats[f] ?? 0;
      final wins = factionWins[f] ?? 0;
      out.writeln('  ${f.label.padRight(14)} '
          '${seatsF == 0 ? '  n/a' : '${(100 * wins / seatsF).toStringAsFixed(1).padLeft(5)}%'}   '
          'goal ${_pct(factionGoals[f] ?? 0, seatsF)}');
    }
    out.writeln('Average true project level at the end (matches where it was needed):');
    for (final p in ProjectType.values) {
      final g = projectGames[p] ?? 0;
      out.writeln('  ${p.label.padRight(16)} ${g == 0 ? ' n/a' : ((projectLevels[p] ?? 0) / g).toStringAsFixed(2)}'
          '${g == ok ? '' : '   (needed in ${_pct(g, ok)} of matches)'}');
    }
    stdout.write(out);
  }

  String _histogram(Map<int, int> h, {String prefix = 'R'}) {
    final keys = h.keys.toList()..sort();
    return keys.isEmpty ? '-' : keys.map((k) => '$prefix$k:${h[k]}').join(' ');
  }

  String _summary(List<int> xs) {
    if (xs.isEmpty) return 'n/a';
    final sorted = List.of(xs)..sort();
    final mean = xs.reduce((a, b) => a + b) / xs.length;
    return 'mean ${mean.toStringAsFixed(1)}, median ${sorted[sorted.length ~/ 2]}, '
        'range ${sorted.first}-${sorted.last}';
  }
}
