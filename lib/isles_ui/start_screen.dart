/// The landing page: the island under its storm, today's island, and every way to play.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/prefs.dart';
import '../isles/isles.dart';
import 'board.dart';
import 'fx.dart';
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

/// Today's island: the same for everyone on the same day.
int _islandOfTheDay() {
  final d = DateTime.now();
  return d.year * 10000 + d.month * 100 + d.day;
}

class IslesHomeScreen extends StatefulWidget {
  const IslesHomeScreen({super.key});

  @override
  State<IslesHomeScreen> createState() => _IslesHomeScreenState();
}

class _IslesHomeScreenState extends State<IslesHomeScreen> with SingleTickerProviderStateMixin {
  late final AnimationController storm = AnimationController(vsync: this, duration: const Duration(seconds: 14))
    ..repeat();

  // Pass & play setup.
  int players = 4;
  final seats = [Seat.human, Seat.human, Seat.bot, Seat.bot];
  final names = [for (var i = 0; i < Rules.maxPlayers; i++) TextEditingController()];
  final seed = TextEditingController();

  final roomCode = TextEditingController();
  final daily = _islandOfTheDay();
  late final Game dailyIsland = Game(GameConfig(seed: daily, names: const ['a', 'b', 'c']));

  SavedTable? saved;
  Game? savedGame;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  void _loadSaved() {
    saved = SavedTable.tryParse(Prefs.islesMatch.value);
    final s = saved;
    savedGame = s == null ? null : Game.replay(s.config, s.actions);
  }

  @override
  void dispose() {
    storm.dispose();
    for (final n in names) {
      n.dispose();
    }
    seed.dispose();
    roomCode.dispose();
    super.dispose();
  }

  Future<void> _open(Widget screen) async {
    final result = await Navigator.of(context).push(
      PageRouteBuilder<Object?>(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) => screen,
        transitionsBuilder: (_, a, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: Tween(begin: 1.04, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
            child: child,
          ),
        ),
      ),
    );
    // An ended match: drop its save again, in case a bot moved while the page closed.
    if (result == TableScreen.ended) Prefs.islesMatch.value = '';
    if (mounted) setState(_loadSaved);
  }

  Future<void> _endSaved() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Look.panel,
        title: const Text('End this match?'),
        content: const Text('The saved match is thrown away and cannot be continued.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _blood, foregroundColor: Look.parchment),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End match'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Prefs.islesMatch.value = '';
    setState(_loadSaved);
  }

  String get _me => Prefs.nameOr('You');

  /// Solo matches are played on today's island.
  void _solo() {
    final chosen = [Seat.human, Seat.bot, Seat.bot, Seat.bot];
    final config = GameConfig(seed: daily, names: [_me, _botNames[1], _botNames[2], _botNames[3]]);
    _open(TableScreen(config: config, seats: chosen));
  }

  void _startPassAndPlay() {
    final chosen = seats.take(players).toList();
    final fallback = _defaultNames(chosen);
    final config = GameConfig(
      seed: int.tryParse(seed.text.trim()) ?? DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
      names: [for (var i = 0; i < players; i++) names[i].text.trim().isEmpty ? fallback[i] : names[i].text.trim()],
    );
    _open(TableScreen(config: config, seats: chosen));
  }

  void _online(OnlineGo go, [String? code]) => _open(OnlinePlayScreen(go: go, code: code));

  String get _typedCode => roomCode.text.replaceAll(RegExp('[^A-Za-z0-9]'), '').toUpperCase();

  void _joinRoom() {
    if (_typedCode.length != 6) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Room codes have 6 letters and numbers.')));
      return;
    }
    _online(OnlineGo.join, _typedCode);
  }

  Future<void> _editName() async {
    final c = TextEditingController(text: Prefs.name.value);
    final v = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Look.panel,
        title: const Text('Your captain name'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 20,
          onSubmitted: (t) => Navigator.pop(context, t),
          decoration: const InputDecoration(border: OutlineInputBorder(), prefixIcon: Icon(Icons.sailing)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Save')),
        ],
      ),
    );
    c.dispose();
    if (v != null && mounted) setState(() => Prefs.name.value = v.trim());
  }

  void _passAndPlaySheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheet) {
          void update(VoidCallback f) {
            setState(f);
            setSheet(() {});
          }

          final humans = seats.take(players).where((s) => s == Seat.human).length;
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Panel(
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.groups_rounded, color: Look.bronze),
                          SizedBox(width: 10),
                          Text(
                            'Set the table',
                            style: TextStyle(fontFamily: 'Cinzel', fontSize: 22, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'One device, passed around. Any seat can be a bot.',
                        style: TextStyle(color: Colors.white60),
                      ),
                      const SizedBox(height: 16),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 3, label: Text('3 players')),
                          ButtonSegment(value: 4, label: Text('4 players')),
                        ],
                        selected: {players},
                        onSelectionChanged: (v) => update(() => players = v.first),
                      ),
                      const SizedBox(height: 12),
                      for (var i = 0; i < players; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: Look.player(i),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Look.bronze, width: 1.5),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextField(
                                  controller: names[i],
                                  decoration: InputDecoration(
                                    isDense: true,
                                    filled: true,
                                    fillColor: Colors.white.withValues(alpha: 0.04),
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
                                onSelectionChanged: (v) => update(() => seats[i] = v.first),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: seed,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.04),
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.tag),
                          labelText: 'Island number (optional)',
                          helperText: 'The same number always raises the same island.',
                        ),
                      ),
                      const SizedBox(height: 16),
                      ForgeButton(
                        label: humans == 0 ? 'Make at least one seat a person' : 'Raise the island',
                        icon: Icons.landscape_rounded,
                        onTap: humans == 0
                            ? null
                            : () {
                                Navigator.pop(sheetContext);
                                _startPassAndPlay();
                              },
                      ),
                      if (saved != null)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'Starting a new match replaces your saved one.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white38, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Look.deepSea,
      body: Stack(
        children: [
          Positioned.fill(child: StormBackdrop(animation: storm)),
          // on wide screens, a dark wash behind the headline so it reads over the island art
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) => box.maxWidth < 900
                  ? const SizedBox()
                  : const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xCC04070A), Color(0x9904070A), Color(0x0004070A)],
                          stops: [0.2, 0.45, 0.62],
                        ),
                      ),
                    ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= 900;
                return SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: wide ? 40 : 16, vertical: 16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Rise(order: 0, child: _topBar(wide)),
                          SizedBox(height: wide ? 36 : 20),
                          Rise(order: 1, child: _hero(wide)),
                          if (Prefs.islesRoom.value.isNotEmpty) ...[
                            const SizedBox(height: 28),
                            Rise(order: 2, child: _rejoinCard()),
                          ],
                          if (saved != null) ...[
                            const SizedBox(height: 28),
                            Rise(order: 2, child: _continueCard(wide)),
                          ],
                          const SizedBox(height: 40),
                          const Rise(order: 3, child: SectionLabel('CHOOSE YOUR STORM')),
                          const SizedBox(height: 14),
                          Rise(order: 3, child: _modes(wide)),
                          const SizedBox(height: 40),
                          const Rise(order: 4, child: SectionLabel('WHAT RULES THE ISLAND')),
                          const SizedBox(height: 14),
                          Rise(order: 4, child: _features(wide)),
                          const SizedBox(height: 32),
                          Rise(order: 5, child: _footer()),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _topBar(bool wide) {
    return Row(
      children: [
        _Crest(animation: storm),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'STORMBOUND ISLES',
                  style: TextStyle(
                    fontFamily: 'Cinzel',
                    fontWeight: FontWeight.w700,
                    letterSpacing: wide ? 4 : 1.5,
                    fontSize: wide ? 19 : 15,
                    color: Look.parchment,
                  ),
                ),
              ),
              if (wide)
                const Text('Build · trade · outlast the storm', style: TextStyle(color: Colors.white54, fontSize: 12)),
            ],
          ),
        ),
        _Pill(
          icon: Icons.sailing,
          text: Prefs.name.value.trim().isEmpty ? (wide ? 'Set your name' : 'Name') : Prefs.name.value.trim(),
          onTap: _editName,
        ),
        const SizedBox(width: 8),
        ValueListenableBuilder<bool>(
          valueListenable: Prefs.sound,
          builder: (context, on, _) => IconButton(
            tooltip: on ? 'Sound on' : 'Sound off',
            onPressed: () => Prefs.sound.value = !on,
            icon: Icon(on ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: Look.parchment),
          ),
        ),
        IconButton(
          tooltip: 'How to play',
          onPressed: () => showRulesSheet(context),
          icon: const Icon(Icons.menu_book_rounded, color: Look.parchment),
        ),
      ],
    );
  }

  Widget _hero(bool wide) {
    final text = Column(
      crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Beacon(animation: storm),
        const SizedBox(height: 18),
        // gilded lettering: parchment at the top, worked bronze below
        ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF6EDD6), Color(0xFFE2C27F), Look.bronze],
            stops: [0.0, 0.55, 1.0],
          ).createShader(r),
          child: Text(
            'Build. Trade.\nSurvive the storm.',
            textAlign: wide ? TextAlign.start : TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cinzel',
              color: Colors.white,
              fontSize: wide ? 54 : 32,
              height: 1.12,
              fontWeight: FontWeight.w700,
              shadows: const [Shadow(color: Colors.black, blurRadius: 18, offset: Offset(0, 4))],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Claim corners of a hex island, dig Tunnels, raise Bunkers and Strongholds. '
          'First to ${Rules.targetPoints} points wins. Every ${Rules.eventEvery} rounds a Flood, '
          'a Volcano or the Apocalypse tears the map apart.',
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            fontSize: 17,
            height: 1.5,
            color: Look.parchment.withValues(alpha: 0.78),
            shadows: const [Shadow(color: Colors.black, blurRadius: 10)],
          ),
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 14,
          runSpacing: 12,
          alignment: wide ? WrapAlignment.start : WrapAlignment.center,
          children: [
            ForgeButton(
              key: const Key('playOnline'),
              label: 'Quick Match',
              icon: Icons.public,
              big: true,
              onTap: () => _online(OnlineGo.quick),
            ),
            ForgeButton(
              key: const Key('soloBots'),
              label: 'Solo vs bots',
              icon: Icons.smart_toy_rounded,
              metal: Metal.iron,
              big: true,
              onTap: _solo,
            ),
          ],
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 26,
          runSpacing: 10,
          alignment: wide ? WrapAlignment.start : WrapAlignment.center,
          children: [
            _Stat(value: '${Rules.minPlayers}–${Rules.maxPlayers}', label: 'players'),
            _Stat(value: '${Rules.targetPoints}', label: 'points to win'),
            _Stat(value: '${dailyIsland.tiles.length}', label: 'hex tiles'),
            const _Stat(value: '3', label: 'disasters'),
          ],
        ),
      ],
    );

    final island = _islandCard();
    if (!wide) return Column(children: [text, const SizedBox(height: 28), island]);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(flex: 11, child: text),
        const SizedBox(width: 32),
        Expanded(flex: 10, child: island),
      ],
    );
  }

  /// Today's island, drawn by the board itself: the rendered tiles, plaques and harbours,
  /// with its weather moving over it.
  Widget _islandCard() {
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.today_rounded, size: 18, color: Look.bronze),
              const SizedBox(width: 8),
              const Expanded(child: Text("TODAY'S ISLAND", style: Look.label)),
              Text('#$daily', style: const TextStyle(color: Colors.white38, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: RadialGradient(radius: 0.9, colors: [Color(0xFF1A2830), Look.deepSea]),
              ),
              child: AspectRatio(aspectRatio: 1.2, child: IslesBoard(game: dailyIsland, version: 0, preview: true)),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final t in Terrain.values)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (t.resource case final r?)
                      ResourceIcon(r, size: 15)
                    else
                      Icon(Look.terrainIcon(t), size: 14, color: Look.terrain(t)),
                    const SizedBox(width: 4),
                    Text(t.label, style: const TextStyle(fontSize: 11, color: Colors.white60)),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Solo matches are played on this island. Come back tomorrow for a new one.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _rejoinCard() {
    final code = Prefs.islesRoom.value;
    return Panel(
      accent: Look.ember,
      padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
      child: Row(
        children: [
          const Icon(Icons.wifi_tethering_rounded, color: Look.ember),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'You have an online table waiting  '),
                  TextSpan(
                    text: code,
                    style: const TextStyle(
                      fontFamily: 'Cinzel',
                      letterSpacing: 3,
                      fontWeight: FontWeight.w700,
                      color: Look.ember,
                    ),
                  ),
                ],
              ),
            ),
          ),
          TextButton.icon(
            key: const Key('rejoin'),
            onPressed: () => _online(OnlineGo.rejoin, code),
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Back to it'),
          ),
          IconButton(
            tooltip: 'Forget it',
            onPressed: () => setState(() => Prefs.islesRoom.value = ''),
            icon: const Icon(Icons.close_rounded, color: Colors.white38),
          ),
        ],
      ),
    );
  }

  Widget _continueCard(bool wide) {
    final s = saved!;
    final g = savedGame!;
    var lead = 0;
    for (var p = 1; p < g.playerCount; p++) {
      if (g.points(p) > g.points(lead)) lead = p;
    }
    final status = g.phase == Phase.setup ? 'Placing first buildings' : 'Round ${g.round}';
    return Panel(
      accent: Look.bronze,
      padding: const EdgeInsets.all(18),
      child: Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: wide ? CrossAxisAlignment.center : CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF221D18),
                  border: Border.all(color: Look.bronze, width: 1.5),
                ),
                child: const Icon(Icons.hourglass_top_rounded, color: Look.bronze),
              ),
              const SizedBox(width: 14),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('MATCH IN PROGRESS', style: Look.label),
                    Text(
                      status,
                      style: const TextStyle(fontFamily: 'Cinzel', fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(width: wide ? 32 : 0, height: wide ? 0 : 16),
          _ExpandIf(
            wide,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var p = 0; p < g.playerCount; p++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Sigil(p, g.players[p].name, size: 22),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 110,
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  g.players[p].name,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontWeight: p == lead ? FontWeight.w800 : FontWeight.w500),
                                ),
                              ),
                              if (s.seats[p] == Seat.bot)
                                const Padding(
                                  padding: EdgeInsets.only(left: 4),
                                  child: Icon(Icons.smart_toy, size: 13, color: Colors.white38),
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              minHeight: 7,
                              value: (g.points(p) / Rules.targetPoints).clamp(0.0, 1.0),
                              color: Look.player(p),
                              backgroundColor: Colors.white10,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 44,
                          child: Text(
                            '${g.points(p)}/${Rules.targetPoints}',
                            textAlign: TextAlign.end,
                            style: const TextStyle(color: Colors.white60, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: wide ? 28 : 0, height: wide ? 0 : 16),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ForgeButton(
                key: const Key('continueMatch'),
                label: 'Continue',
                icon: Icons.play_arrow_rounded,
                onTap: () => _open(TableScreen(config: s.config, seats: s.seats, actions: s.actions)),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                key: const Key('endSaved'),
                style: TextButton.styleFrom(foregroundColor: const Color(0xFFE0806A)),
                onPressed: _endSaved,
                icon: const Icon(Icons.stop_circle_outlined, size: 18),
                label: const Text('End match'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _modes(bool wide) {
    final cards = [
      _ModeCard(
        key: const Key('modeFriends'),
        icon: Icons.vpn_key_rounded,
        tag: 'ONLINE',
        title: 'Friends room',
        text: 'Make a private room and share the code, or join a friend\'s room with theirs.',
        extra: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 14),
            ForgeButton(
              key: const Key('createRoom'),
              label: 'Create a room',
              icon: Icons.add_home_work_rounded,
              onTap: () => _online(OnlineGo.create),
            ),
            const SizedBox(height: 12),
            const Row(
              children: [
                Expanded(child: Divider(color: Colors.white12)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Text('OR JOIN', style: TextStyle(fontSize: 11, letterSpacing: 2, color: Colors.white38)),
                ),
                Expanded(child: Divider(color: Colors.white12)),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('landingCode'),
              controller: roomCode,
              textCapitalization: TextCapitalization.characters,
              maxLength: 7,
              onSubmitted: (_) => _joinRoom(),
              style: const TextStyle(fontFamily: 'Cinzel', letterSpacing: 5, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                isDense: true,
                counterText: '',
                hintText: 'ROOM CODE',
                hintStyle: const TextStyle(letterSpacing: 3, color: Colors.white24),
                filled: true,
                fillColor: Colors.black38,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Look.bronze.withValues(alpha: 0.35)),
                ),
                suffixIcon: IconButton(
                  key: const Key('joinRoom'),
                  tooltip: 'Join',
                  onPressed: _joinRoom,
                  icon: const Icon(Icons.arrow_forward_rounded, color: Look.bronze),
                ),
              ),
            ),
          ],
        ),
      ),
      _ModeCard(
        key: const Key('modePass'),
        icon: Icons.groups_rounded,
        tag: 'ONE DEVICE',
        title: 'Pass & play',
        text: '3 or 4 seats around one screen. Mix people and bots, pick any island number.',
        action: 'Set the table',
        onTap: _passAndPlaySheet,
      ),
    ];
    if (!wide) {
      return Column(
        children: [for (final c in cards) Padding(padding: const EdgeInsets.only(bottom: 14), child: c)],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cards.length; i++) ...[if (i > 0) const SizedBox(width: 16), Expanded(child: cards[i])],
        ],
      ),
    );
  }

  Widget _features(bool wide) {
    final items = [
      _Feature(
        icon: Icons.castle_rounded,
        color: Look.bronze,
        title: 'Build to ${Rules.targetPoints}',
        text:
            'Tunnels link your corners. Bunkers score ${Rules.bunkerPoints}, Strongholds score ${Rules.strongholdPoints} and produce double.',
      ),
      _Feature(
        icon: Icons.flood_rounded,
        color: Look.event(EventKind.flood),
        title: 'Floods & Volcanoes',
        text:
            'A disaster every ${Rules.eventEvery} rounds, warned one round early. Each one makes some resources boom and others crash.',
      ),
      _Feature(
        icon: Icons.dangerous_rounded,
        color: Look.event(EventKind.apocalypse),
        title: 'The Apocalypse',
        text: 'Grows likelier with every disaster. When it hits, every Stronghold drops to a Bunker.',
      ),
      _Feature(
        icon: Icons.casino_rounded,
        color: Look.ember,
        title: 'Roll a 7: the totem',
        text:
            'Move the totem anywhere and steal ${Rules.totemSteal} from a rival there. The next disaster hits its tile too.',
      ),
      _Feature(
        icon: Icons.anchor_rounded,
        color: Look.resource(Resource.fish),
        title: 'Harbours & trade',
        text:
            'Bank at ${Rules.bankRate}:1, harbours at ${Rules.harbourRate}:1 or ${Rules.specialHarbourRate}:1, or deal with rivals.',
      ),
      _Feature(
        icon: Icons.explore_rounded,
        color: Look.resource(Resource.wood),
        title: 'Expeditions',
        text: 'Each Stronghold sends one Expedition a turn to a tile next to it and brings back loot.',
      ),
    ];
    final columns = wide ? 3 : 1;
    return LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - 14 * (columns - 1)) / columns;
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [for (final f in items) SizedBox(width: w, child: f)],
        );
      },
    );
  }

  Widget _footer() {
    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in Resource.values)
              Chip(
                avatar: ResourceIcon(r, size: 18),
                label: Text(r.label),
                backgroundColor: Colors.black45,
                side: BorderSide(color: Look.bronze.withValues(alpha: 0.3)),
              ),
          ],
        ),
        const SizedBox(height: 18),
        TextButton.icon(
          onPressed: () => showRulesSheet(context),
          icon: const Icon(Icons.menu_book_rounded),
          label: const Text('Read the full rules'),
        ),
        const SizedBox(height: 4),
        const Text('Stormbound Isles · early build', style: TextStyle(color: Colors.white24, fontSize: 12)),
      ],
    );
  }
}

/// Blood red, for ending a match.
const _blood = Color(0xFFB3402A);

/// [Expanded] in a row, as it is in a column.
class _ExpandIf extends StatelessWidget {
  const _ExpandIf(this.expand, {required this.child});

  final bool expand;
  final Widget child;

  @override
  Widget build(BuildContext context) => expand ? Expanded(child: child) : child;
}

// ---- Pieces --------------------------------------------------------------------------------

/// One way to play: a stone card that lifts and warms its bronze edge on hover.
class _ModeCard extends StatefulWidget {
  const _ModeCard({
    super.key,
    required this.icon,
    required this.tag,
    required this.title,
    required this.text,
    this.action,
    this.onTap,
    this.extra,
  });

  final IconData icon;
  final String tag, title, text;
  final String? action;
  final VoidCallback? onTap;
  final Widget? extra;

  @override
  State<_ModeCard> createState() => _ModeCardState();
}

class _ModeCardState extends State<_ModeCard> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, hover ? -5 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xEE1E1813), Color(0xF2110D0A)],
          ),
          border: Border.all(
            color: Look.bronze.withValues(alpha: hover ? 0.85 : 0.4),
            width: hover ? 1.5 : 1,
          ),
          boxShadow: [
            const BoxShadow(color: Colors.black87, blurRadius: 30, offset: Offset(0, 10)),
            BoxShadow(color: Look.ember.withValues(alpha: hover ? 0.18 : 0), blurRadius: 36),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF221D18),
                          border: Border.all(color: Look.bronze, width: 1.5),
                        ),
                        child: Icon(widget.icon, color: Look.bronze, size: 26),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Look.bronze.withValues(alpha: 0.5)),
                        ),
                        child: Text(
                          widget.tag,
                          style: const TextStyle(
                            fontFamily: 'Cinzel',
                            fontSize: 10,
                            letterSpacing: 2,
                            color: Look.bronze,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    widget.title,
                    style: const TextStyle(
                      fontFamily: 'Cinzel',
                      fontSize: 23,
                      fontWeight: FontWeight.w700,
                      color: Look.parchment,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(widget.text, style: const TextStyle(color: Colors.white60, height: 1.45)),
                  ?widget.extra,
                  if (widget.action != null) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Text(
                          widget.action!,
                          style: const TextStyle(fontFamily: 'Cinzel', color: Look.bronze, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 6),
                        AnimatedSlide(
                          offset: Offset(hover ? 0.3 : 0, 0),
                          duration: const Duration(milliseconds: 200),
                          child: const Icon(Icons.arrow_forward_rounded, size: 18, color: Look.bronze),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.color, required this.title, required this.text});

  final IconData icon;
  final Color color;
  final String title, text;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: color,
            size: 28,
            shadows: const [Shadow(color: Colors.black, blurRadius: 8)],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Cinzel',
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: Look.parchment,
                  ),
                ),
                const SizedBox(height: 4),
                Text(text, style: const TextStyle(color: Colors.white60, height: 1.4, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value, label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontFamily: 'Cinzel',
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: Look.bronze,
            shadows: [Shadow(color: Colors.black, blurRadius: 10)],
          ),
        ),
        Text(label.toUpperCase(), style: const TextStyle(fontSize: 10, letterSpacing: 1.5, color: Colors.white54)),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.onTap});

  final IconData icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black45,
      shape: StadiumBorder(side: BorderSide(color: Look.bronze.withValues(alpha: 0.55))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: Look.bronze),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Text(
                  text,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, color: Look.parchment),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small banner over the headline, its signal fire flickering.
class _Beacon extends StatelessWidget {
  const _Beacon({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        color: Colors.black54,
        border: Border.all(color: Look.bronze.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final v = animation.value * math.pi * 2;
              final flicker = 0.55 + 0.25 * math.sin(v * 9) + 0.2 * math.sin(v * 23);
              return Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Look.ember,
                  boxShadow: [
                    BoxShadow(
                      color: Look.ember.withValues(alpha: flicker),
                      blurRadius: 4 + 8 * flicker,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          const Flexible(
            child: Text(
              'ONLINE · PASS & PLAY · SOLO',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'Cinzel', fontSize: 11, letterSpacing: 2, color: Look.parchment),
            ),
          ),
        ],
      ),
    );
  }
}

/// The game's crest: a wave in a bronze ring, lit from below as if by a lantern.
class _Crest extends StatelessWidget {
  const _Crest({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final glow = 0.5 + 0.5 * math.sin(animation.value * math.pi * 2 * 3);
        return Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(colors: [Color(0xFF2E2720), Color(0xFF120E0B)]),
            border: Border.all(color: Look.bronze, width: 2.2),
            boxShadow: [
              BoxShadow(
                color: Look.ember.withValues(alpha: 0.12 + 0.18 * glow),
                blurRadius: 10 + 10 * glow,
              ),
              const BoxShadow(color: Colors.black87, blurRadius: 10, offset: Offset(0, 3)),
            ],
          ),
          child: const Icon(Icons.tsunami, color: Look.parchment, size: 26),
        );
      },
    );
  }
}
