import 'dart:async';
import 'dart:convert';

import 'package:game_core/game_core.dart';

import 'session.dart';

/// The solo player's name when none is typed. Not "You": the match log reads names in the
/// third person ("Captain has given their orders").
const defaultPlayerName = 'Captain';

enum SeatKind { human, bot }

/// Who sits where in a local match.
class MatchSetup {
  MatchSetup({
    required this.seed,
    required this.names,
    required this.seats,
    this.tutorial = false,
    this.rounds = Rules.defaultRounds,
    this.config,
  }) : assert(names.length == seats.length);

  /// The guided first game: 3 players on an island picked for learning (you are an Islander,
  /// one bot is the Salvager), with walkthrough lessons.
  factory MatchSetup.tutorial({String name = defaultPlayerName}) => MatchSetup(
        seed: tutorialSeed,
        names: [name, _botNames[0], _botNames[1]],
        seats: const [SeatKind.human, SeatKind.bot, SeatKind.bot],
        tutorial: true,
        // The lessons were written for this island under the original rules: all seven
        // disasters, and the Salvager dealt to a bot whatever faction you pick.
        config: GameConfig(
          seed: tutorialSeed,
          playerNames: [name, _botNames[0], _botNames[1]],
          relevantDisasters: false,
          collapseLimit: 15,
          omenInCalm: true,
        ),
      );

  static const int tutorialSeed = 7;

  factory MatchSetup.fromJson(Map<String, dynamic> j) => MatchSetup(
        seed: j['seed'] as int,
        names: [for (final n in j['names'] as List<dynamic>) n as String],
        seats: [for (final k in j['seats'] as List<dynamic>) SeatKind.values.byName(k as String)],
        tutorial: j['tutorial'] as bool? ?? false,
        rounds: j['rounds'] as int? ?? Rules.defaultRounds,
      );

  Map<String, Object?> toJson() => {
        'seed': seed,
        'names': names,
        'seats': [for (final k in seats) k.name],
        if (tutorial) 'tutorial': true,
        if (rounds != Rules.defaultRounds) 'rounds': rounds,
      };

  /// One human against bots.
  factory MatchSetup.solo({
    required int players,
    required int seed,
    String name = defaultPlayerName,
    int rounds = Rules.defaultRounds,
  }) =>
      MatchSetup(
        seed: seed,
        names: [name, for (var i = 1; i < players; i++) _botNames[i - 1]],
        seats: [SeatKind.human, for (var i = 1; i < players; i++) SeatKind.bot],
        rounds: rounds,
      );

  /// Several humans sharing one device; any remaining seats are bots.
  factory MatchSetup.passAndPlay({
    required int humans,
    required int players,
    required int seed,
    List<String> humanNames = const [],
    int rounds = Rules.defaultRounds,
  }) =>
      MatchSetup(
        seed: seed,
        rounds: rounds,
        names: [
          for (var i = 0; i < players; i++)
            i < humans
                ? (i < humanNames.length && humanNames[i].trim().isNotEmpty ? humanNames[i].trim() : 'Player ${i + 1}')
                : _botNames[i - humans],
        ],
        seats: [for (var i = 0; i < players; i++) i < humans ? SeatKind.human : SeatKind.bot],
      );

  static const _botNames = ['Kai (bot)', 'Mira (bot)', 'Tavi (bot)', 'Rua (bot)'];

  final int seed;
  final List<String> names;
  final List<SeatKind> seats;
  final bool tutorial;

  /// Match length (12, 16 or 20 rounds).
  final int rounds;

  /// Fixed rules for this match; null means today's defaults for [names] and [rounds].
  final GameConfig? config;

  GameConfig get gameConfig => config ?? GameConfig(seed: seed, playerNames: names, rounds: rounds);
}

/// The local host for an offline match: wraps a [MatchHost], paces the bots and decides
/// which human is looking at the device. The UI only ever reads [view].
class GameController extends MatchSession {
  GameController(this.setup, {this.botDelay = const Duration(milliseconds: 300), GameConfig? config})
      : host = MatchHost(
          config ?? setup.gameConfig,
          [
            for (var i = 0; i < setup.seats.length; i++)
              setup.seats[i] == SeatKind.bot ? BotKind.heuristic.create(i, setup.seed) : null,
          ],
        ) {
    humans = host.humans;
    _viewer = _pendingHuman() ?? humans.first;
  }

  final MatchSetup setup;
  final MatchHost host;

  /// Pause before each visible bot action, so people can follow along.
  Duration botDelay;

  late final List<int> humans;
  late int _viewer;

  bool _pumping = false;
  bool _disposed = false;

  /// Pass-and-play: the device must be handed to [viewer] before showing their screen.
  @override
  bool handoffPending = false;

  GameState get state => host.state;
  List<GameAction> get actions => host.actions;
  @override
  int get viewer => _viewer;
  bool get isPassAndPlay => humans.length > 1;
  @override
  PlayerView get view => host.viewFor(_viewer);
  bool isHuman(int seat) => host.isHuman(seat);
  @override
  bool get busy => _pumping;

  @override
  bool get tutorial => setup.tutorial;

  @override
  MatchSetup get rematch => MatchSetup(
        seed: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
        names: setup.names,
        seats: setup.seats,
        rounds: setup.rounds,
      );

  /// True if the current viewer still has something to do in this phase.
  bool get viewerMustAct => host.needsInput(_viewer);

  void start() => unawaited(_pump());

  /// The match so far (setup and every action), to resume it after the app was closed.
  String saveJson() => jsonEncode({
        'version': saveVersion,
        'setup': setup.toJson(),
        'config': state.config.toJson(),
        'actions': [for (final a in actions) a.toJson()],
      });

  static const int saveVersion = 1;

  /// Rebuilds a match saved by [saveJson], or returns null if it cannot (an older format, or
  /// rules that changed since). Call [start] to let the bots carry on.
  static GameController? restore(String text, {Duration botDelay = const Duration(milliseconds: 300)}) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      if (j['version'] != saveVersion) return null;
      final setup = MatchSetup.fromJson((j['setup'] as Map).cast<String, dynamic>());
      // Saves from before the rules became match settings replay under the rules of that time.
      final config = GameConfig.fromJson(
          ((j['config'] as Map?) ?? {'seed': setup.seed, 'players': setup.names}).cast<String, dynamic>());
      if (config.seed != setup.seed || config.playerNames.toString() != setup.names.toString()) return null;
      final c = GameController(setup, botDelay: botDelay, config: config);
      for (final a in j['actions'] as List<dynamic>) {
        final action = GameAction.fromJson((a as Map).cast<String, dynamic>());
        if (Engine.validate(c.host.state, action) != null) return null;
        c.host.apply(action);
      }
      c._viewer = c._pendingHuman() ?? c.humans.first;
      c.handoffPending = c.isPassAndPlay;
      return c;
    } on Object {
      return null;
    }
  }

  /// A human action from the UI. Returns an error message, or null on success.
  @override
  String? perform(GameAction action) {
    final error = host.submit(_viewer, action);
    if (error != null) return error;
    _refreshViewer();
    notifyListeners();
    unawaited(_pump());
    return null;
  }

  /// The viewer is finished with the Forecast phase.
  @override
  void finishForecast() {
    if (!host.finishForecast(_viewer)) return;
    _refreshViewer();
    notifyListeners();
    unawaited(_pump());
  }

  @override
  bool forecastFinished(int seat) => host.forecastFinished(seat);

  @override
  void acknowledgeHandoff() {
    handoffPending = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _pump() async {
    if (_pumping || _disposed) return;
    _pumping = true;
    notifyListeners();
    try {
      while (!_disposed) {
        final action = host.nextAutomatic();
        if (action == null) break;
        if (botDelay > Duration.zero && _isWorthWatching(action)) {
          await Future<void>.delayed(botDelay);
          if (_disposed) return;
          if (Engine.validate(host.state, action) != null) continue; // a human acted meanwhile
        }
        host.apply(action);
        _refreshViewer();
        notifyListeners();
      }
    } finally {
      _pumping = false;
    }
    if (_disposed) return;
    _refreshViewer();
    notifyListeners();
  }

  static bool _isWorthWatching(GameAction a) =>
      a is PickFaction ||
      a is PlaceStart ||
      a is ProposeTrade ||
      a is AcceptTrade ||
      a is Accuse ||
      a is Steer ||
      a is Gust ||
      a is Quarantine ||
      a is Proclaim;

  int? _pendingHuman() {
    for (final h in humans) {
      if (host.mustVote(h)) return h;
    }
    for (final h in humans) {
      if (host.needsInput(h)) return h;
    }
    return null;
  }

  void _refreshViewer() {
    if (!isPassAndPlay) return;
    if (host.needsInput(_viewer) && !(host.state.phase == Phase.negotiate && host.state.vote != null)) return;
    final next = _pendingHuman();
    if (next != null && next != _viewer) {
      _viewer = next;
      handoffPending = true;
    }
  }
}
