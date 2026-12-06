import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../core/game_core.dart';
import '../../data/datasources/game_controller.dart';
import 'common.dart';
import 'game_screen.dart';
import 'hex_board.dart';
import 'panels.dart';
import 'style.dart';

/// Winners, reveals and the full score breakdown.
class GameOverScreen extends StatelessWidget {
  const GameOverScreen({
    super.key,
    required this.state,
    required this.viewer,
    this.markViewer = true,
    this.rematch,
    this.onRestart,
    this.note,
  });

  final GameState state;
  final int viewer;

  /// Label the viewer's own score card "(you)".
  final bool markViewer;

  /// Offline: the table to play again with. Null online.
  final MatchSetup? rematch;

  /// Online host: start another match at the same table.
  final VoidCallback? onRestart;

  /// A line above the buttons (online: who can start the next match).
  final String? note;

  String _headline() {
    final r = state.result!;
    final names = r.winners.map((w) => state.players[w].name).join(' & ');
    return switch (r.reason) {
      'salvager' => 'The island collapsed. $names, the hidden Salvager, wins!',
      'honor' => 'The island collapsed. $names win${r.winners.length > 1 ? '' : 's'} with the most Honor.',
      _ => 'The island survived the Great Tide! $names win${r.winners.length > 1 ? '' : 's'} with the most Legacy.',
    };
  }

  /// When the winner only won a tie-break, says with whom and on what (the engine's order).
  String? _tieBreak() {
    final r = state.result!;
    if (r.reason == 'salvager') return null;
    final w = r.winners.first;
    int legacy(int id) => r.scores[id]?.total ?? 0;
    int honor(int id) => state.players[id].honor;
    final keys = <(String, int Function(int))>[
      if (r.reason == 'honor') ...[('Honor', honor), ('Legacy', legacy)] else ...[('Legacy', legacy), ('Honor', honor)],
      ('buildings', (id) => buildingCount(state, id)),
      if (r.reason != 'honor') ('resources left', (id) => state.players[id].res.total),
    ];
    final first = keys.first;
    final tied = [
      for (final p in state.players)
        if (!r.winners.contains(p.id) && p.loyalty != Loyalty.salvager && first.$2(p.id) == first.$2(w)) p,
    ];
    if (tied.isEmpty) return null;
    // The first key on which the winner pulls ahead of everyone tied with them.
    var pool = tied;
    for (final (label, key) in keys.skip(1)) {
      if (pool.every((p) => key(p.id) < key(w))) {
        return 'Tied with ${tied.map((p) => p.name).join(' & ')} on ${first.$1}; ahead on $label.';
      }
      pool = [for (final p in pool) if (key(p.id) == key(w)) p];
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final r = state.result!;
    final salvager = state.salvager;
    final tieBreak = _tieBreak();
    final order = [...state.players]
      ..sort((a, b) {
        final wa = r.winners.contains(a.id) ? 0 : 1;
        final wb = r.winners.contains(b.id) ? 0 : 1;
        if (wa != wb) return wa - wb;
        return (r.scores[b.id]?.total ?? 0) - (r.scores[a.id]?.total ?? 0);
      });
    final view = PlayerView.of(state, viewer);
    return Scaffold(
      appBar: AppBar(title: const Text('Game over'), automaticallyImplyLeading: false),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              if (note case final n?)
                Text(n, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
              if (onRestart case final restart?)
                FilledButton.icon(icon: const Icon(Icons.replay), label: const Text('Play again'), onPressed: restart),
              if (rematch case final next?)
                FilledButton.icon(
                  icon: const Icon(Icons.replay),
                  label: const Text('Play again'),
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(builder: (_) => GameScreen(setup: next)),
                  ),
                ),
              OutlinedButton.icon(
                icon: const Icon(Icons.home),
                label: const Text('Main menu'),
                onPressed: () => goHome(context),
              ),
            ],
          ),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 900 || (box.maxWidth >= 600 && box.maxWidth > box.maxHeight * 1.2);
          final summary = ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Icon(
                r.collapsed ? Icons.waves : Icons.wb_sunny,
                size: 48,
                color: r.salvagerWon ? Colors.redAccent : Colors.amber,
              ),
              const SizedBox(height: 8),
              Text(_headline(), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
              if (tieBreak != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(tieBreak, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
                ),
              const SizedBox(height: 8),
              Text(
                salvager == null
                    ? 'There was no Salvager this game.'
                    : 'The Salvager was ${salvager.name}${salvager.exposed ? ' (exposed)' : ''}.',
                textAlign: TextAlign.center,
              ),
              Text(
                'Final Collapse ${state.collapse}/${state.collapseLimit} after round ${math.min(state.round, Rules.totalRounds)}.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              for (final p in order)
                _ScoreCard(
                  state: state,
                  player: p,
                  score: r.scores[p.id] ?? scoreFor(state, p.id),
                  won: r.winners.contains(p.id),
                  mine: markViewer && p.id == viewer,
                ),
              _Highlights(state: state),
              const SizedBox(height: 8),
              Text(
                'Seed ${state.config.seed}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white38),
              ),
            ],
          );
          final board = HexBoard(state: state);
          if (wide) {
            return Row(
              children: [
                Expanded(child: board),
                SizedBox(width: math.min(480, box.maxWidth * 0.55), child: summary),
              ],
            );
          }
          return DefaultTabController(
            length: 3,
            child: Column(
              children: [
                const TabBar(
                  tabs: [
                    Tab(text: 'Scores'),
                    Tab(text: 'Island'),
                    Tab(text: 'Log'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      summary,
                      board,
                      LogPanel(view: view),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Talking points for the table: the worst round and who stood out.
class _Highlights extends StatelessWidget {
  const _Highlights({required this.state});

  final GameState state;

  @override
  Widget build(BuildContext context) {
    final items = matchHighlights(state);
    if (items.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Highlights', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          for (final h in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 22,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: h.players.isEmpty
                        ? const Icon(Icons.waves, size: 14, color: Colors.white54)
                        : CircleAvatar(radius: 6, backgroundColor: Style.player(h.players.first)),
                  ),
                ),
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '${h.title}. ', style: const TextStyle(fontWeight: FontWeight.w600)),
                    TextSpan(text: h.text),
                  ])),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.state, required this.player, required this.score, required this.won, this.mine = false});

  final GameState state;
  final Player player;
  final ScoreBreakdown score;
  final bool won;

  /// The card of the person holding the device.
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final salvager = p.loyalty == Loyalty.salvager;
    return Card(
      shape: won
          ? RoundedRectangleBorder(
              side: const BorderSide(color: Colors.amber, width: 2),
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (won)
                  const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Icon(Icons.emoji_events, color: Colors.amber),
                  ),
                CircleAvatar(radius: 7, backgroundColor: Style.player(p.id)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${p.name}${mine ? ' (you)' : ''} · ${p.faction?.label ?? '?'}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (salvager)
                  Chip(
                    label: Text(p.exposed ? 'Salvager (exposed)' : 'SALVAGER'),
                    backgroundColor: const Color(0xFF5B1A1A),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                Text('Legacy ${score.total}', style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('(${p.honor} Honor)', style: const TextStyle(color: Colors.white60)),
                Text('Buildings +${score.buildings}'),
                if (score.observatory > 0) Text('Observatory +${score.observatory}'),
                Text('Honor +${score.honorLegacy}'),
                Text('Faction goal +${score.factionGoal}'),
                Text('Objective +${score.objective}'),
              ],
            ),
            if (p.objective != null)
              Text(
                'Objective: ${p.objective!.label} (${p.objective!.description}) · ${score.objective > 0 ? 'done' : 'missed'}',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            if (salvager && !won)
              Text(
                state.result?.collapsed ?? false
                    ? 'Exposed, so the collapse did not count for them.'
                    : 'The Salvager wins only if the island collapses, so Legacy does not count for them.',
                style: const TextStyle(fontSize: 12, color: Colors.redAccent),
              ),
          ],
        ),
      ),
    );
  }
}
