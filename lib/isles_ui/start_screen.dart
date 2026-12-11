/// The new game's home: start a pass & play match (any seat can be a bot) or continue one.
library;

import 'package:flutter/material.dart';

import '../core/prefs.dart';
import '../isles/isles.dart';
import '../presentation/ui/home_screen.dart';
import 'look.dart';
import 'online_play.dart';
import 'rules_sheet.dart';
import 'table.dart';
import 'table_screen.dart';

/// Opens a match straight from the address bar, for testing:
/// `?isles=hhbb&seed=5&auto=60` (h = human, b = bot; bots play `auto` moves for everyone first).
class IslesLaunch {
  const IslesLaunch(this.seats, this.seed, this.autoplay);

  static IslesLaunch? fromUri(Uri uri) {
    final q = uri.queryParameters;
    final code = q['isles'];
    if (code == null) return null;
    final seats = [for (final ch in code.split('')) ch == 'b' ? Seat.bot : Seat.human];
    if (seats.length < Rules.minPlayers || seats.length > Rules.maxPlayers) return null;
    return IslesLaunch(seats, int.tryParse(q['seed'] ?? '') ?? 1, int.tryParse(q['auto'] ?? '') ?? 0);
  }

  final List<Seat> seats;
  final int seed;
  final int autoplay;

  Widget screen() => TableScreen(
    config: GameConfig(seed: seed, names: _defaultNames(seats)),
    seats: seats,
    save: false,
    autoplay: autoplay,
  );
}

const _humanNames = ['Asha', 'Ben', 'Chitra', 'Dev'];
const _botNames = ['Bot Coral', 'Bot Gale', 'Bot Ember', 'Bot Reef'];

List<String> _defaultNames(List<Seat> seats) => [
  for (var i = 0; i < seats.length; i++) seats[i] == Seat.bot ? _botNames[i] : _humanNames[i],
];

class IslesHomeScreen extends StatefulWidget {
  const IslesHomeScreen({super.key});

  @override
  State<IslesHomeScreen> createState() => _IslesHomeScreenState();
}

class _IslesHomeScreenState extends State<IslesHomeScreen> {
  int players = 4;
  final seats = [Seat.human, Seat.human, Seat.bot, Seat.bot];
  final names = [for (var i = 0; i < Rules.maxPlayers; i++) TextEditingController()];
  final seed = TextEditingController();
  SavedTable? saved;

  @override
  void initState() {
    super.initState();
    saved = SavedTable.tryParse(Prefs.islesMatch.value);
  }

  @override
  void dispose() {
    for (final n in names) {
      n.dispose();
    }
    seed.dispose();
    super.dispose();
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) setState(() => saved = SavedTable.tryParse(Prefs.islesMatch.value));
  }

  void _start() {
    final chosen = seats.take(players).toList();
    final fallback = _defaultNames(chosen);
    final config = GameConfig(
      seed: int.tryParse(seed.text.trim()) ?? DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
      names: [for (var i = 0; i < players; i++) names[i].text.trim().isEmpty ? fallback[i] : names[i].text.trim()],
    );
    _open(TableScreen(config: config, seats: chosen));
  }

  @override
  Widget build(BuildContext context) {
    final humans = seats.take(players).where((s) => s == Seat.human).length;
    final s = saved;
    return Scaffold(
      backgroundColor: Look.deepSea,
      body: Stack(
        children: [
          // the title picture: the island under the storm (falls back to plain dark water)
          Positioned.fill(
            child: Image.asset(
              'assets/isles/board/title.webp',
              fit: BoxFit.cover,
              alignment: const Alignment(0, 0.35),
              errorBuilder: (_, _, _) => const SizedBox(),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99040608), Color(0x33040608), Color(0x66040608), Color(0xE6040608)],
                  stops: [0, 0.3, 0.6, 1],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  shrinkWrap: true,
                  children: [
                    const SizedBox(height: 8),
                    const Text(
                      'Stormbound Isles',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cinzel',
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: Look.parchment,
                      ),
                    ),
                    const Text(
                      'Build, trade and outlast the disasters.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Look.parchment, fontSize: 15, shadows: [Shadow(blurRadius: 8)]),
                    ),
                    const SizedBox(height: 24),
                    if (s != null) ...[
                      FilledButton.icon(
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                        onPressed: () => _open(TableScreen(config: s.config, seats: s.seats, actions: s.actions)),
                        icon: const Icon(Icons.play_arrow),
                        label: Text('Continue: ${s.config.names.join(', ')}'),
                      ),
                      const SizedBox(height: 20),
                    ],
                    FilledButton.icon(
                      key: const Key('playOnline'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        backgroundColor: Look.bronze,
                      ),
                      onPressed: () => _open(const OnlinePlayScreen()),
                      icon: const Icon(Icons.public),
                      label: const Text(
                        'Play online: Quick Match or a room with friends',
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      color: Look.panel.withValues(alpha: 0.88),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: Look.bronze.withValues(alpha: 0.35)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Pass & play', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                            const Text(
                              'One device, passed between players. Any seat can be a bot.',
                              style: TextStyle(color: Colors.white60),
                            ),
                            const SizedBox(height: 12),
                            SegmentedButton<int>(
                              segments: const [
                                ButtonSegment(value: 3, label: Text('3 players')),
                                ButtonSegment(value: 4, label: Text('4 players')),
                              ],
                              selected: {players},
                              onSelectionChanged: (v) => setState(() => players = v.first),
                            ),
                            const SizedBox(height: 12),
                            for (var i = 0; i < players; i++)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  children: [
                                    CircleAvatar(radius: 9, backgroundColor: Look.player(i)),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: TextField(
                                        controller: names[i],
                                        decoration: InputDecoration(
                                          isDense: true,
                                          border: const OutlineInputBorder(),
                                          hintText: seats[i] == Seat.bot ? _botNames[i] : _humanNames[i],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SegmentedButton<Seat>(
                                      showSelectedIcon: false,
                                      segments: const [
                                        ButtonSegment(value: Seat.human, icon: Icon(Icons.person), tooltip: 'Person'),
                                        ButtonSegment(value: Seat.bot, icon: Icon(Icons.smart_toy), tooltip: 'Bot'),
                                      ],
                                      selected: {seats[i]},
                                      onSelectionChanged: (v) => setState(() => seats[i] = v.first),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: seed,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                isDense: true,
                                border: OutlineInputBorder(),
                                labelText: 'Island number (optional: the same number makes the same island)',
                              ),
                            ),
                            const SizedBox(height: 14),
                            FilledButton(
                              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                              onPressed: humans == 0 ? null : _start,
                              child: Text(
                                humans == 0
                                    ? 'Make at least one seat a person'
                                    : s != null
                                    ? 'Start a new match (replaces the saved one)'
                                    : 'Start the match',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () => showRulesSheet(context),
                          icon: const Icon(Icons.menu_book),
                          label: const Text('How to play'),
                        ),
                        TextButton(
                          onPressed: () =>
                              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HomeScreen())),
                          child: const Text('Old version (online)', style: TextStyle(color: Colors.white38)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
