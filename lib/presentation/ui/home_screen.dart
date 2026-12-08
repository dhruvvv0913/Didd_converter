import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/game_core.dart';
import '../../data/datasources/game_controller.dart';
import '../../data/datasources/net_session.dart';
import '../../data/repositories/session_repository_impl.dart';
import '../bloc/home/home_bloc.dart';
import '../bloc/home/home_event.dart';
import '../bloc/home/home_state.dart';
import 'common.dart';
import 'game_screen.dart';
import 'online_screen.dart';
import 'rules_dialog.dart';
import 'style.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => HomeBloc()..add(const HomeStarted()),
      child: const _HomeScreenContent(),
    );
  }
}

class _HomeScreenContent extends StatefulWidget {
  const _HomeScreenContent();

  @override
  State<_HomeScreenContent> createState() => _HomeScreenContentState();
}

class _HomeScreenContentState extends State<_HomeScreenContent> {
  final seedField = TextEditingController();
  final humanFields = [for (var i = 0; i < Rules.maxPlayers; i++) TextEditingController()];
  late final nameField = TextEditingController();

  final _sessionRepo = const SessionRepositoryImpl();

  @override
  void initState() {
    super.initState();
    final bloc = context.read<HomeBloc>();
    nameField.text = bloc.state.name;
    nameField.addListener(() {
      bloc.add(HomeNameChanged(nameField.text));
    });
    seedField.addListener(() {
      bloc.add(HomeSeedChanged(seedField.text));
    });
    for (var i = 0; i < humanFields.length; i++) {
      final index = i;
      humanFields[i].addListener(() {
        bloc.add(HomeHumanNameChanged(index, humanFields[index].text));
      });
    }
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

  String _getEffectiveName(HomeState state, String fallback) {
    final typed = state.name.trim();
    return typed.isEmpty ? fallback : typed;
  }

  void _resume(HomeState state) {
    final c = _sessionRepo.restoreOfflineMatch(state.savedMatch, botDelay: const Duration(milliseconds: 350));
    if (c == null) {
      context.read<HomeBloc>().add(const HomeClearSavedMatchRequested());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That match was saved by an older version and cannot continue.')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => GameScreen(session: c..start(), ownsSession: true)),
    );
  }

  void _tutorial(HomeState state) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => GameScreen(
            setup: MatchSetup.tutorial(name: _getEffectiveName(state, defaultPlayerName)),
            botDelay: const Duration(milliseconds: 450),
          ),
        ),
      );

  void _start(HomeState state) {
    final typed = int.tryParse(state.seed.trim());
    final seed = typed ?? DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
    final name = _getEffectiveName(state, defaultPlayerName);
    final setup = state.mode == HomeMode.solo
        ? MatchSetup.solo(players: state.players, seed: seed, name: name, rounds: state.rounds)
        : MatchSetup.passAndPlay(
            humans: state.humans.clamp(2, state.players),
            players: state.players,
            seed: seed,
            humanNames: state.humanNames,
            rounds: state.rounds,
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
              child: BlocBuilder<HomeBloc, HomeState>(
                builder: (context, state) {
                  final savedSeat = SavedSeat.tryParse(state.onlineSeat);
                  return ListView(
                    padding: const EdgeInsets.all(24),
                    shrinkWrap: true,
                    children: [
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
                      if (savedSeat != null && savedSeat.fresh)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Card(
                            color: const Color(0xFF1C3B36),
                            child: ListTile(
                              leading: const Icon(Icons.public, color: Colors.tealAccent),
                              title: const Text('Back to your online match'),
                              subtitle: Text('Room ${savedSeat.code}'),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => OnlineScreen(
                                    name: _getEffectiveName(state, ''),
                                    resume: savedSeat,
                                  ),
                                ),
                              ),
                              trailing: IconButton(
                                tooltip: 'Forget it',
                                icon: const Icon(Icons.close),
                                onPressed: () => context.read<HomeBloc>().add(const HomeClearOnlineSeatRequested()),
                              ),
                            ),
                          ),
                        ),
                      if (state.savedMatch.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Card(
                            color: const Color(0xFF1C3B36),
                            child: ListTile(
                              leading: const Icon(Icons.play_circle, color: Colors.tealAccent),
                              title: const Text('Continue your match'),
                              subtitle: Text(state.savedMatchLabel),
                              onTap: () => _resume(state),
                              trailing: IconButton(
                                tooltip: 'Discard it',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => context.read<HomeBloc>().add(const HomeClearSavedMatchRequested()),
                              ),
                            ),
                          ),
                        ),
                      if (!state.tutorialDone)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 20),
                          child: Card(
                            color: const Color(0xFF2B2A4A),
                            child: ListTile(
                              leading: const Icon(Icons.school, color: Colors.amberAccent),
                              title: const Text('New here?'),
                              subtitle: const Text('Play a guided first game: 3 players, with tips at every step.'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _tutorial(state),
                            ),
                          ),
                        ),
                      SegmentedButton<HomeMode>(
                        segments: const [
                          ButtonSegment(value: HomeMode.solo, icon: Icon(Icons.smart_toy), label: Text('Solo vs bots')),
                          ButtonSegment(value: HomeMode.passAndPlay, icon: Icon(Icons.groups), label: Text('Pass & play')),
                        ],
                        selected: {state.mode},
                        onSelectionChanged: (v) => context.read<HomeBloc>().add(HomeModeChanged(v.first)),
                      ),
                      const SizedBox(height: 20),
                      Text('Players at the table', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 6),
                      SegmentedButton<int>(
                        segments: [
                          for (var n = Rules.minPlayers; n <= Rules.maxPlayers; n++) ButtonSegment(value: n, label: Text('$n')),
                        ],
                        selected: {state.players},
                        onSelectionChanged: (v) => context.read<HomeBloc>().add(HomePlayersCountChanged(v.first)),
                      ),
                      const SizedBox(height: 16),
                      if (state.mode == HomeMode.solo)
                        TextField(
                          controller: nameField,
                          decoration: const InputDecoration(
                            labelText: 'Your name',
                            hintText: defaultPlayerName,
                            border: OutlineInputBorder(),
                          ),
                        )
                      else ...[
                        Text('Humans sharing this device (the rest are bots)', style: theme.textTheme.titleSmall),
                        const SizedBox(height: 6),
                        SegmentedButton<int>(
                          segments: [
                            for (var n = 2; n <= state.players; n++) ButtonSegment(value: n, label: Text('$n')),
                          ],
                          selected: {state.humans.clamp(2, state.players)},
                          onSelectionChanged: (v) => context.read<HomeBloc>().add(HomeHumansCountChanged(v.first)),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (var i = 0; i < state.humans.clamp(2, state.players); i++)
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
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      // Play-test settings, folded away so the main buttons stay on a phone's screen.
                      Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: const EdgeInsets.only(bottom: 8),
                          title: const Text('Match options'),
                          subtitle: Text(
                            '${state.rounds} rounds (${roundsLabel(state.rounds)})'
                            '${state.seed.trim().isEmpty ? '' : ' · seed ${state.seed.trim()}'}',
                            style: const TextStyle(color: Colors.white60, fontSize: 12),
                          ),
                          children: [
                            RoundsPicker(
                              value: state.rounds,
                              onChanged: (r) => context.read<HomeBloc>().add(HomeRoundsChanged(r)),
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: seedField,
                              keyboardType: TextInputType.number,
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
                        onPressed: () => _start(state),
                        icon: const Icon(Icons.play_arrow),
                        label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Start match')),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => OnlineScreen(name: _getEffectiveName(state, '')),
                          ),
                        ),
                        icon: const Icon(Icons.public),
                        label: const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('Play online (room code)')),
                      ),
                      if (state.tutorialDone)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: OutlinedButton.icon(
                            onPressed: () => _tutorial(state),
                            icon: const Icon(Icons.school),
                            label: const Text('Replay the guided tutorial'),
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
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
