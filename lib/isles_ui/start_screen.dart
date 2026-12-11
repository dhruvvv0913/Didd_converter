/// The landing page: a storm-lit dashboard for every way to play the new game.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/prefs.dart';
import '../isles/isles.dart';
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

/// The landing page's own palette, on top of [Look].
abstract final class _Neon {
  static const cyan = Color(0xFF3DFCE0);
  static const teal = Color(0xFF14B8A6);
  static const violet = Color(0xFF8B5CF6);
  static const magenta = Color(0xFFE040FB);
  static const amber = Color(0xFFFFC14D);
  static const ink = Color(0xFF040E16);
  static const glass = Color(0x2212344A);
  static const edge = Color(0x3365F0E0);
}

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
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE53935)),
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

  void _solo({int? islandSeed}) {
    final chosen = [Seat.human, Seat.bot, Seat.bot, Seat.bot];
    final config = GameConfig(
      seed: islandSeed ?? DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
      names: [_me, _botNames[1], _botNames[2], _botNames[3]],
    );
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

  void _joinRoom() {
    final code = roomCode.text.trim().toUpperCase();
    _open(OnlinePlayScreen(joinCode: code.isEmpty ? null : code));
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
                child: _Glass(
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(20),
                  glow: _Neon.violet,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.groups_rounded, color: _Neon.violet),
                          SizedBox(width: 10),
                          Text('Set the table', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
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
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: Look.player(i),
                                  shape: BoxShape.circle,
                                  boxShadow: [BoxShadow(color: Look.player(i), blurRadius: 10)],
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
                      _GlowButton(
                        label: humans == 0 ? 'Make at least one seat a person' : 'Raise the island',
                        icon: Icons.bolt,
                        colors: const [_Neon.violet, _Neon.magenta],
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
      backgroundColor: _Neon.ink,
      body: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: _StormPainter(storm))),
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
                          _Rise(order: 0, child: _topBar(wide)),
                          SizedBox(height: wide ? 36 : 20),
                          _Rise(order: 1, child: _hero(wide)),
                          if (saved != null) ...[
                            const SizedBox(height: 28),
                            _Rise(order: 2, child: _continueCard(wide)),
                          ],
                          const SizedBox(height: 36),
                          _Rise(order: 3, child: _label('CHOOSE YOUR STORM')),
                          const SizedBox(height: 14),
                          _Rise(order: 3, child: _modes(wide)),
                          const SizedBox(height: 40),
                          _Rise(order: 4, child: _label('WHAT RULES THE ISLAND')),
                          const SizedBox(height: 14),
                          _Rise(order: 4, child: _features(wide)),
                          const SizedBox(height: 32),
                          _Rise(order: 5, child: _footer()),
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

  Widget _label(String text) => Row(
    children: [
      Container(
        width: 28,
        height: 3,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [_Neon.cyan, _Neon.violet]),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Text(
          text,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(letterSpacing: 3, fontWeight: FontWeight.w700, fontSize: 13, color: Colors.white70),
        ),
      ),
    ],
  );

  Widget _topBar(bool wide) {
    return Row(
      children: [
        _PulseLogo(animation: storm),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'STORMBOUND ISLES',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: wide ? 4 : 2, fontSize: wide ? 18 : 15),
              ),
              if (wide)
                const Text(
                  'Hex survival · build · trade · outlast',
                  style: TextStyle(color: Colors.white38, fontSize: 12),
                ),
            ],
          ),
        ),
        _Pill(
          icon: Icons.sailing,
          text: Prefs.name.value.trim().isEmpty ? (wide ? 'Set your name' : 'Name') : Prefs.name.value.trim(),
          color: _Neon.cyan,
          onTap: _editName,
        ),
        const SizedBox(width: 8),
        ValueListenableBuilder<bool>(
          valueListenable: Prefs.sound,
          builder: (context, on, _) => IconButton(
            tooltip: on ? 'Sound on' : 'Sound off',
            onPressed: () => Prefs.sound.value = !on,
            icon: Icon(on ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: Colors.white70),
          ),
        ),
        IconButton(
          tooltip: 'How to play',
          onPressed: () => showRulesSheet(context),
          icon: const Icon(Icons.menu_book_rounded, color: Colors.white70),
        ),
      ],
    );
  }

  Widget _hero(bool wide) {
    final text = Column(
      crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        _LiveBadge(animation: storm),
        const SizedBox(height: 18),
        ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            colors: [Colors.white, _Neon.cyan, _Neon.violet],
            stops: [0.0, 0.55, 1.0],
          ).createShader(r),
          child: Text(
            'Build. Trade.\nSurvive the storm.',
            textAlign: wide ? TextAlign.start : TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: wide ? 64 : 40,
              height: 1.02,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.5,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Claim corners of a hex island, dig Tunnels, raise Bunkers and Strongholds. '
          'First to ${Rules.targetPoints} points wins. Every ${Rules.eventEvery} rounds a Flood, '
          'a Volcano or the Apocalypse tears the map apart.',
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: const TextStyle(fontSize: 17, height: 1.5, color: Colors.white70),
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 14,
          runSpacing: 12,
          alignment: wide ? WrapAlignment.start : WrapAlignment.center,
          children: [
            _GlowButton(
              key: const Key('playOnline'),
              label: 'Quick Match',
              icon: Icons.public,
              colors: const [_Neon.teal, _Neon.cyan],
              big: true,
              onTap: () => _open(const OnlinePlayScreen()),
            ),
            _GlowButton(
              key: const Key('soloBots'),
              label: 'Solo vs bots',
              icon: Icons.smart_toy_rounded,
              colors: const [_Neon.violet, _Neon.magenta],
              big: true,
              onTap: _solo,
            ),
          ],
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 22,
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
        Expanded(flex: 9, child: island),
      ],
    );
  }

  Widget _islandCard() {
    return _Glass(
      padding: const EdgeInsets.all(18),
      glow: _Neon.cyan,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.today_rounded, size: 18, color: _Neon.cyan),
              const SizedBox(width: 8),
              const Expanded(
                child: Text("TODAY'S ISLAND", style: TextStyle(letterSpacing: 2, fontWeight: FontWeight.w700)),
              ),
              Text(
                '#$daily',
                style: const TextStyle(color: Colors.white38, fontFeatures: []),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AspectRatio(aspectRatio: 1.05, child: CustomPaint(painter: _IslandPainter(dailyIsland, storm))),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final t in Terrain.values)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Look.terrainIcon(t), size: 14, color: Look.terrain(t)),
                    const SizedBox(width: 4),
                    Text(t.label, style: const TextStyle(fontSize: 11, color: Colors.white60)),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const Key('dailyIsland'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: const BorderSide(color: _Neon.cyan),
              foregroundColor: _Neon.cyan,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => _solo(islandSeed: daily),
            icon: const Icon(Icons.flag_rounded),
            label: const Text('Play this island vs bots', style: TextStyle(fontWeight: FontWeight.w700)),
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
    return _Glass(
      glow: _Neon.amber,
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
                  color: _Neon.amber.withValues(alpha: 0.15),
                  border: Border.all(color: _Neon.amber.withValues(alpha: 0.6)),
                ),
                child: const Icon(Icons.hourglass_top_rounded, color: _Neon.amber),
              ),
              const SizedBox(width: 14),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'MATCH IN PROGRESS',
                      style: TextStyle(letterSpacing: 2, fontSize: 12, color: _Neon.amber),
                    ),
                    Text(status, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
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
                        Icon(s.seats[p] == Seat.bot ? Icons.smart_toy : Icons.person, size: 16, color: Look.player(p)),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 110,
                          child: Text(
                            g.players[p].name,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: p == lead ? FontWeight.w800 : FontWeight.w500),
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              minHeight: 8,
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
              _GlowButton(
                key: const Key('continueMatch'),
                label: 'Continue',
                icon: Icons.play_arrow_rounded,
                colors: const [Color(0xFFFF9F1C), _Neon.amber],
                onTap: () => _open(TableScreen(config: s.config, seats: s.seats, actions: s.actions)),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                key: const Key('endSaved'),
                style: TextButton.styleFrom(foregroundColor: const Color(0xFFFF6B6B)),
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
        key: const Key('modeQuick'),
        icon: Icons.travel_explore_rounded,
        glow: _Neon.cyan,
        tag: 'ONLINE',
        title: 'Quick Match',
        text: 'Jump into a table with players anywhere. Bots fill empty seats if nobody shows within a minute.',
        action: 'Find a match',
        onTap: () => _open(const OnlinePlayScreen()),
      ),
      _ModeCard(
        key: const Key('modeFriends'),
        icon: Icons.vpn_key_rounded,
        glow: _Neon.amber,
        tag: 'ONLINE',
        title: 'Friends room',
        text: 'Make a private room and share its code, or punch in a friend\'s code below.',
        action: 'Create or join',
        onTap: _joinRoom,
        extra: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextField(
            key: const Key('landingCode'),
            controller: roomCode,
            textCapitalization: TextCapitalization.characters,
            maxLength: 7,
            onSubmitted: (_) => _joinRoom(),
            style: const TextStyle(letterSpacing: 4, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              isDense: true,
              counterText: '',
              hintText: 'ROOM CODE',
              filled: true,
              fillColor: Colors.black26,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              suffixIcon: IconButton(
                tooltip: 'Join',
                onPressed: _joinRoom,
                icon: const Icon(Icons.arrow_forward_rounded, color: _Neon.amber),
              ),
            ),
          ),
        ),
      ),
      _ModeCard(
        key: const Key('modePass'),
        icon: Icons.groups_rounded,
        glow: _Neon.violet,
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
        color: _Neon.cyan,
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
        color: _Neon.amber,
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
                avatar: Icon(Look.resourceIcon(r), size: 16, color: Look.resource(r)),
                label: Text(r.label),
                backgroundColor: Colors.white.withValues(alpha: 0.05),
                side: BorderSide(color: Look.resource(r).withValues(alpha: 0.35)),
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

/// [Expanded] in a row, as it is in a column.
class _ExpandIf extends StatelessWidget {
  const _ExpandIf(this.expand, {required this.child});

  final bool expand;
  final Widget child;

  @override
  Widget build(BuildContext context) => expand ? Expanded(child: child) : child;
}

// ---- Pieces --------------------------------------------------------------------------------

/// A frosted, glowing panel.
class _Glass extends StatelessWidget {
  const _Glass({required this.child, this.padding, this.margin, this.glow = _Neon.cyan});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [glow.withValues(alpha: 0.10), _Neon.glass, Colors.black.withValues(alpha: 0.35)],
        ),
        border: Border.all(color: glow.withValues(alpha: 0.28)),
        boxShadow: [BoxShadow(color: glow.withValues(alpha: 0.12), blurRadius: 40, spreadRadius: -6)],
      ),
      child: child,
    );
  }
}

/// A gradient button with a neon glow that brightens on hover.
class _GlowButton extends StatefulWidget {
  const _GlowButton({
    super.key,
    required this.label,
    required this.icon,
    required this.colors,
    this.onTap,
    this.big = false,
  });

  final String label;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback? onTap;
  final bool big;

  @override
  State<_GlowButton> createState() => _GlowButtonState();
}

class _GlowButtonState extends State<_GlowButton> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    final colors = on ? widget.colors : [Colors.white12, Colors.white10];
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      cursor: on ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: AnimatedScale(
        scale: hover && on ? 1.04 : 1,
        duration: const Duration(milliseconds: 160),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(colors: colors),
            boxShadow: on
                ? [
                    BoxShadow(
                      color: widget.colors.last.withValues(alpha: hover ? 0.65 : 0.35),
                      blurRadius: hover ? 30 : 18,
                      spreadRadius: hover ? 1 : -2,
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: widget.onTap,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.big ? 28 : 22, vertical: widget.big ? 18 : 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(widget.icon, color: on ? _Neon.ink : Colors.white38, size: widget.big ? 24 : 20),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        widget.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: on ? _Neon.ink : Colors.white38,
                          fontWeight: FontWeight.w800,
                          fontSize: widget.big ? 18 : 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatefulWidget {
  const _ModeCard({
    super.key,
    required this.icon,
    required this.glow,
    required this.tag,
    required this.title,
    required this.text,
    required this.action,
    required this.onTap,
    this.extra,
  });

  final IconData icon;
  final Color glow;
  final String tag, title, text, action;
  final VoidCallback onTap;
  final Widget? extra;

  @override
  State<_ModeCard> createState() => _ModeCardState();
}

class _ModeCardState extends State<_ModeCard> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    final g = widget.glow;
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, hover ? -6 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              g.withValues(alpha: hover ? 0.22 : 0.12),
              Colors.black.withValues(alpha: 0.4),
            ],
          ),
          border: Border.all(
            color: g.withValues(alpha: hover ? 0.8 : 0.3),
            width: hover ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: g.withValues(alpha: hover ? 0.35 : 0.1),
              blurRadius: hover ? 36 : 24,
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: g.withValues(alpha: 0.16),
                          boxShadow: [BoxShadow(color: g.withValues(alpha: 0.3), blurRadius: 16)],
                        ),
                        child: Icon(widget.icon, color: g, size: 28),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: g.withValues(alpha: 0.5)),
                        ),
                        child: Text(
                          widget.tag,
                          style: TextStyle(fontSize: 10, letterSpacing: 2, color: g, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(widget.title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(widget.text, style: const TextStyle(color: Colors.white60, height: 1.45)),
                  ?widget.extra,
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        widget.action,
                        style: TextStyle(color: g, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 6),
                      AnimatedSlide(
                        offset: Offset(hover ? 0.3 : 0, 0),
                        duration: const Duration(milliseconds: 200),
                        child: Icon(Icons.arrow_forward_rounded, size: 18, color: g),
                      ),
                    ],
                  ),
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
    return _Glass(
      glow: color,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: color,
            size: 30,
            shadows: [Shadow(color: color, blurRadius: 16)],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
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
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: _Neon.cyan,
            shadows: [Shadow(color: _Neon.cyan, blurRadius: 14)],
          ),
        ),
        Text(label.toUpperCase(), style: const TextStyle(fontSize: 10, letterSpacing: 1.5, color: Colors.white54)),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.color, required this.onTap});

  final IconData icon;
  final String text;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.10),
      shape: StadiumBorder(side: BorderSide(color: color.withValues(alpha: 0.45))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Text(
                  text,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        color: Colors.black38,
        border: Border.all(color: _Neon.edge),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final pulse = 0.5 + 0.5 * math.sin(animation.value * math.pi * 2 * 7);
              return Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF4ADE80),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF4ADE80).withValues(alpha: pulse),
                      blurRadius: 4 + 8 * pulse,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          const Flexible(
            child: Text(
              'ONLINE MULTIPLAYER IS LIVE',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseLogo extends StatelessWidget {
  const _PulseLogo({required this.animation});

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
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(colors: [_Neon.teal, _Neon.violet]),
            boxShadow: [
              BoxShadow(
                color: _Neon.cyan.withValues(alpha: 0.25 + 0.35 * glow),
                blurRadius: 10 + 14 * glow,
              ),
            ],
          ),
          child: const Icon(Icons.tsunami, color: Colors.white, size: 28),
        );
      },
    );
  }
}

/// Fades and lifts its child in, one beat after the one before it.
class _Rise extends StatelessWidget {
  const _Rise({required this.order, required this.child});

  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 500 + order * 120),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}

// ---- Painters ------------------------------------------------------------------------------

/// Rain, drifting glows, rolling waves and the odd lightning strike.
class _StormPainter extends CustomPainter {
  _StormPainter(this.t) : super(repaint: t);

  final Animation<double> t;

  static double _hash(int i) {
    final x = math.sin(i * 12.9898) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    final rect = Offset.zero & size;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0B1E33), Color(0xFF071824), _Neon.ink],
        ).createShader(rect),
    );

    // Drifting colour clouds.
    void blob(Offset c, double r, Color col) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [col, col.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    final a = v * math.pi * 2;
    blob(
      Offset(size.width * (0.2 + 0.08 * math.sin(a)), size.height * 0.18),
      size.width * 0.45,
      _Neon.teal.withValues(alpha: 0.16),
    );
    blob(
      Offset(size.width * (0.85 + 0.06 * math.cos(a)), size.height * (0.3 + 0.05 * math.sin(a))),
      size.width * 0.4,
      _Neon.violet.withValues(alpha: 0.16),
    );
    blob(
      Offset(size.width * 0.5, size.height * (0.95 + 0.03 * math.sin(a * 2))),
      size.width * 0.5,
      _Neon.cyan.withValues(alpha: 0.08),
    );

    // Lightning: two strikes per loop.
    for (final at in const [0.18, 0.66]) {
      final d = v - at;
      if (d >= 0 && d < 0.035) {
        final fade = 1 - d / 0.035;
        final flicker = (d * 400).floor().isEven ? 1.0 : 0.55;
        canvas.drawRect(rect, Paint()..color = const Color(0xFFBFD9FF).withValues(alpha: 0.10 * fade * flicker));
        final seedBase = (at * 1000).round();
        var p = Offset(size.width * (0.15 + 0.7 * _hash(seedBase)), 0);
        final path = Path()..moveTo(p.dx, p.dy);
        final steps = 12;
        for (var i = 1; i <= steps; i++) {
          p = Offset(p.dx + (_hash(seedBase + i) - 0.5) * 70, size.height * 0.55 * i / steps);
          path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7
            ..color = _Neon.cyan.withValues(alpha: 0.25 * fade)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = Colors.white.withValues(alpha: 0.9 * fade * flicker),
        );
      }
    }

    // Rain.
    final rain = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    const drops = 140;
    for (var i = 0; i < drops; i++) {
      final speed = 3 + 3 * _hash(i + 7);
      final len = 10 + 18 * _hash(i + 11);
      final x0 = _hash(i) * (size.width + 200) - 100;
      final y = ((_hash(i + 3) + v * speed) % 1) * (size.height + len) - len;
      final x = x0 + y * 0.18;
      rain.color = Colors.white.withValues(alpha: 0.05 + 0.10 * _hash(i + 5));
      canvas.drawLine(Offset(x, y), Offset(x + len * 0.18, y + len), rain);
    }

    // Waves rolling along the bottom.
    for (var layer = 0; layer < 3; layer++) {
      final base = size.height * (0.86 + layer * 0.05);
      final amp = 10.0 + layer * 4;
      final path = Path()..moveTo(0, size.height);
      for (double x = 0; x <= size.width + 10; x += 10) {
        final y =
            base +
            amp * math.sin(x / (140 + layer * 40) + a * (layer.isEven ? 1 : -1) * (1 + layer)) +
            amp * 0.5 * math.sin(x / 60 + a * 2);
        path.lineTo(x, y);
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = Color.lerp(const Color(0xFF0C4A5E), _Neon.ink, layer / 2.5)!.withValues(alpha: 0.55),
      );
    }
  }

  @override
  bool shouldRepaint(_StormPainter old) => false;
}

/// The real island for a seed, drawn as glowing hexes, with a storm ring sweeping over it.
class _IslandPainter extends CustomPainter {
  _IslandPainter(this.game, this.t) : super(repaint: t);

  final Game game;
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    final a = v * math.pi * 2;
    final hexes = game.tiles.keys.toList();
    var radius = 0;
    for (final h in hexes) {
      radius = math.max(radius, math.max(h.q.abs(), math.max(h.r.abs(), (h.q + h.r).abs())));
    }
    final span = radius * 2 + 1.6;
    final unit = math.min(size.width / (span * math.sqrt(3)), size.height / (span * 1.5 + 0.5));
    final center = size.center(Offset(0, 3 * math.sin(a * 2)));

    Offset at(Hex h) => center + Offset(unit * math.sqrt(3) * (h.q + h.r / 2), unit * 1.5 * h.r);
    Path hexPath(Offset c, double r) {
      final p = Path();
      for (var i = 0; i < 6; i++) {
        final ang = math.pi / 180 * (60 * i - 90);
        final pt = c + Offset(r * math.cos(ang), r * math.sin(ang));
        i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      return p..close();
    }

    // Sea halo.
    final halo = unit * (radius + 1.4) * 1.75;
    canvas.drawCircle(
      center,
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: [_Neon.cyan.withValues(alpha: 0.18), Look.sea.withValues(alpha: 0.25), Colors.transparent],
          stops: const [0.4, 0.75, 1],
        ).createShader(Rect.fromCircle(center: center, radius: halo)),
    );

    // Which tile the storm strikes this beat.
    final beat = (v * 6).floor();
    final struck = hexes[(beat * 7 + 3) % hexes.length];
    final strikePhase = (v * 6) - beat;

    for (final h in hexes) {
      final tile = game.tiles[h]!;
      final c = at(h);
      final col = Look.terrain(tile.terrain);
      final path = hexPath(c, unit * 0.94);
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(col, Colors.white, 0.15)!, Color.lerp(col, Colors.black, 0.35)!],
          ).createShader(Rect.fromCircle(center: c, radius: unit)),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: 0.25),
      );
      if (h == struck && strikePhase < 0.35) {
        final f = 1 - strikePhase / 0.35;
        canvas.drawPath(
          path,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.55 * f)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
      }
      final n = tile.number;
      if (n != null) {
        final hot = n == 6 || n == 8;
        canvas.drawCircle(c, unit * 0.36, Paint()..color = const Color(0xFFF5EBD6));
        final tp = TextPainter(
          text: TextSpan(
            text: '$n',
            style: TextStyle(
              fontSize: unit * 0.38,
              fontWeight: FontWeight.w800,
              color: hot ? const Color(0xFFD32F2F) : const Color(0xFF1B2A33),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
      }
    }

    // Storm sweep: a rotating arc of light around the island.
    final ring = Rect.fromCircle(center: center, radius: unit * (radius + 1) * 1.62);
    canvas.drawArc(
      ring,
      a * 2,
      1.4,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: a * 2,
          endAngle: a * 2 + 1.4,
          colors: [Colors.transparent, _Neon.cyan, _Neon.violet],
          transform: GradientRotation(0),
        ).createShader(ring),
    );
  }

  @override
  bool shouldRepaint(_IslandPainter old) => old.game != game;
}
