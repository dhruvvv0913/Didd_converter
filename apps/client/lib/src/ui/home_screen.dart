import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import '../game_controller.dart';
import 'game_screen.dart';
import 'online_screen.dart';
import 'rules_dialog.dart';
import 'style.dart';

enum _Mode { solo, passAndPlay }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  _Mode mode = _Mode.solo;
  int players = 4;
  int humans = 2;
  final seedField = TextEditingController();
  final nameField = TextEditingController(text: 'You');

  @override
  void dispose() {
    seedField.dispose();
    nameField.dispose();
    super.dispose();
  }

  void _start() {
    final typed = int.tryParse(seedField.text.trim());
    final seed = typed ?? DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
    final name = nameField.text.trim().isEmpty ? 'You' : nameField.text.trim();
    final setup = mode == _Mode.solo
        ? MatchSetup.solo(players: players, seed: seed, name: name)
        : MatchSetup.passAndPlay(humans: humans.clamp(2, players), players: players, seed: seed);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => GameScreen(setup: setup)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Style.sea, Color(0xFF06202F)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(padding: const EdgeInsets.all(24), shrinkWrap: true, children: [
                const Icon(Icons.tsunami, size: 64, color: Colors.tealAccent),
                const SizedBox(height: 8),
                Text('Stormbound Isles', textAlign: TextAlign.center, style: theme.textTheme.displaySmall),
                const SizedBox(height: 6),
                Text(
                  'Trade, build and hold the island together through ${Rules.totalRounds} rounds of disasters. '
                  'Someone at the table may want it to sink.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: 28),
                SegmentedButton<_Mode>(
                  segments: const [
                    ButtonSegment(value: _Mode.solo, icon: Icon(Icons.smart_toy), label: Text('Solo vs bots')),
                    ButtonSegment(value: _Mode.passAndPlay, icon: Icon(Icons.groups), label: Text('Pass & play')),
                  ],
                  selected: {mode},
                  onSelectionChanged: (v) => setState(() => mode = v.first),
                ),
                const SizedBox(height: 20),
                Text('Players at the table', style: theme.textTheme.titleSmall),
                const SizedBox(height: 6),
                SegmentedButton<int>(
                  segments: [
                    for (var n = Rules.minPlayers; n <= Rules.maxPlayers; n++) ButtonSegment(value: n, label: Text('$n')),
                  ],
                  selected: {players},
                  onSelectionChanged: (v) => setState(() {
                    players = v.first;
                    if (humans > players) humans = players;
                  }),
                ),
                const SizedBox(height: 16),
                if (mode == _Mode.solo)
                  TextField(
                    controller: nameField,
                    decoration: const InputDecoration(labelText: 'Your name', border: OutlineInputBorder()),
                  )
                else ...[
                  Text('Humans sharing this device (the rest are bots)', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 6),
                  SegmentedButton<int>(
                    segments: [
                      for (var n = 2; n <= players; n++) ButtonSegment(value: n, label: Text('$n')),
                    ],
                    selected: {humans.clamp(2, players)},
                    onSelectionChanged: (v) => setState(() => humans = v.first),
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: seedField,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Seed (optional)',
                    helperText: 'Same seed = same island and disasters. Leave empty for a random game.',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _start,
                  icon: const Icon(Icons.play_arrow),
                  label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Start match')),
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => OnlineScreen(name: nameField.text.trim().isEmpty ? 'Player' : nameField.text.trim()),
                    ),
                  ),
                  icon: const Icon(Icons.public),
                  label: const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('Play online (room code)')),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => GameScreen(
                        setup: MatchSetup.tutorial(name: nameField.text.trim().isEmpty ? 'You' : nameField.text.trim()),
                        botDelay: const Duration(milliseconds: 450),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.school),
                  label: const Text('First game? Guided tutorial'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => showDialog<void>(context: context, builder: (_) => const RulesDialog()),
                  icon: const Icon(Icons.menu_book),
                  label: const Text('How to play'),
                ),
                const SizedBox(height: 24),
                const Text('v0.2 · prototype', textAlign: TextAlign.center, style: TextStyle(color: Colors.white38)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
