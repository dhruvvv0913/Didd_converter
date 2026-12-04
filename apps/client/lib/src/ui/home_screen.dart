import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import '../game_controller.dart';
import '../net_session.dart';
import '../prefs.dart';
import 'common.dart';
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
  int rounds = Rules.defaultRounds;
  int humans = 2;
  final seedField = TextEditingController();

  /// Pass & play: the people sharing the device.
  final humanFields = [for (var i = 0; i < Rules.maxPlayers; i++) TextEditingController()];
  final nameField = TextEditingController(text: Prefs.name.value.trim());

  /// The typed name (remembered for next time), or [fallback].
  String _name(String fallback) {
    final typed = nameField.text.trim();
    if (typed.isEmpty) return fallback;
    Prefs.name.value = typed;
    return typed;
  }

  @override
  void dispose() {
    seedField.dispose();
    for (final f in humanFields) {
      f.dispose();
    }
    nameField.dispose();
    super.dispose();
  }

  void _resume() {
    final c = GameController.restore(Prefs.savedMatch.value, botDelay: const Duration(milliseconds: 350));
    if (c == null) {
      Prefs.savedMatch.value = '';
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That match was saved by an older version and cannot continue.')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => GameScreen(session: c..start(), ownsSession: true)),
    );
  }

  void _tutorial() => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => GameScreen(
            setup: MatchSetup.tutorial(name: _name(defaultPlayerName)),
            botDelay: const Duration(milliseconds: 450),
          ),
        ),
      );

  void _start() {
    final typed = int.tryParse(seedField.text.trim());
    final seed = typed ?? DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
    final name = _name(defaultPlayerName);
    final setup = mode == _Mode.solo
        ? MatchSetup.solo(players: players, seed: seed, name: name, rounds: rounds)
        : MatchSetup.passAndPlay(
            humans: humans.clamp(2, players),
            players: players,
            seed: seed,
            humanNames: [for (final f in humanFields) f.text],
            rounds: rounds,
          );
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
                  'Trade, build and hold the island together through ${Rules.defaultRounds} rounds of disasters (or longer, if you choose). '
                  'Someone at the table may want it to sink.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: 20),
                ValueListenableBuilder<String>(
                  valueListenable: Prefs.onlineSeat,
                  builder: (context, text, _) {
                    final seat = SavedSeat.tryParse(text);
                    if (seat == null || !seat.fresh) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Card(
                        color: const Color(0xFF1C3B36),
                        child: ListTile(
                          leading: const Icon(Icons.public, color: Colors.tealAccent),
                          title: const Text('Back to your online match'),
                          subtitle: Text('Room ${seat.code}'),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => OnlineScreen(name: _name(''), resume: seat)),
                          ),
                          trailing: IconButton(
                            tooltip: 'Forget it',
                            icon: const Icon(Icons.close),
                            onPressed: () => Prefs.onlineSeat.value = '',
                          ),
                        ),
                      ),
                    );
                  },
                ),
                ValueListenableBuilder<String>(
                  valueListenable: Prefs.savedMatch,
                  builder: (context, saved, _) => saved.isEmpty
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Card(
                            color: const Color(0xFF1C3B36),
                            child: ListTile(
                              leading: const Icon(Icons.play_circle, color: Colors.tealAccent),
                              title: const Text('Continue your match'),
                              subtitle: Text(Prefs.savedMatchLabel.value),
                              onTap: _resume,
                              trailing: IconButton(
                                tooltip: 'Discard it',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => Prefs.savedMatch.value = '',
                              ),
                            ),
                          ),
                        ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: Prefs.tutorialDone,
                  builder: (context, done, _) => done
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 20),
                          child: Card(
                            color: const Color(0xFF2B2A4A),
                            child: ListTile(
                              leading: const Icon(Icons.school, color: Colors.amberAccent),
                              title: const Text('New here?'),
                              subtitle: const Text('Play a guided first game: 3 players, with tips at every step.'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: _tutorial,
                            ),
                          ),
                        ),
                ),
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
                    decoration: const InputDecoration(labelText: 'Your name', hintText: defaultPlayerName, border: OutlineInputBorder()),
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
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (var i = 0; i < humans.clamp(2, players); i++)
                      SizedBox(
                        width: 150,
                        child: TextField(
                          controller: humanFields[i],
                          textCapitalization: TextCapitalization.words,
                          maxLength: 16,
                          decoration: InputDecoration(
                            labelText: 'Player ${i + 1}',
                            hintText: 'Name',
                            counterText: '',
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                  ]),
                ],
                const SizedBox(height: 8),
                // Play-test settings, folded away so the main buttons stay on a phone's screen.
                Theme(
                  data: theme.copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 8),
                    title: const Text('Match options'),
                    subtitle: Text(
                      '$rounds rounds (${roundsLabel(rounds)})'
                      '${seedField.text.trim().isEmpty ? '' : ' · seed ${seedField.text.trim()}'}',
                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                    children: [
                      RoundsPicker(value: rounds, onChanged: (r) => setState(() => rounds = r)),
                      const SizedBox(height: 16),
                      TextField(
                        controller: seedField,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Seed (optional)',
                          helperText: 'Same seed = same island and disasters. Leave empty for a random game.',
                          helperMaxLines: 2,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _start,
                  icon: const Icon(Icons.play_arrow),
                  label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Start match')),
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => OnlineScreen(name: _name('')),
                    ),
                  ),
                  icon: const Icon(Icons.public),
                  label: const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('Play online (room code)')),
                ),
                // Until it is done, the "New here?" card at the top offers the tutorial.
                ValueListenableBuilder<bool>(
                  valueListenable: Prefs.tutorialDone,
                  builder: (context, done, _) => !done
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: OutlinedButton.icon(
                            onPressed: _tutorial,
                            icon: const Icon(Icons.school),
                            label: const Text('Replay the guided tutorial'),
                          ),
                        ),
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
