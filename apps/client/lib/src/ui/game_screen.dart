import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:game_core/game_core.dart';

import '../game_controller.dart';
import '../presentation/bloc/game/game_bloc.dart';
import '../presentation/bloc/game/game_event.dart';
import '../presentation/bloc/game/game_state.dart';
import '../session.dart';
import 'act_panel.dart';
import 'chat_panel.dart';
import 'coach.dart';
import 'common.dart';
import 'game_over_screen.dart';
import 'hex_board.dart';
import 'panels.dart';
import 'rules_dialog.dart';
import 'setup_panel.dart';
import 'sounds.dart';
import 'style.dart';
import 'trade_panel.dart';
import 'tutorial.dart';

/// One match on screen: the board, the panels and the viewer's unsent choices.
class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    this.setup,
    this.botDelay = const Duration(milliseconds: 350),
    this.session,
    this.ownsSession = false,
  }) : assert(setup != null || session != null);

  final MatchSetup? setup;
  final Duration botDelay;
  final MatchSession? session;
  final bool ownsSession;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final MatchSession _session = widget.session ?? (GameController(widget.setup!, botDelay: widget.botDelay)..start());
  late final GameBloc _bloc = GameBloc(_session, ownsSession: widget.ownsSession || widget.session == null);

  @override
  void dispose() {
    _bloc.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _bloc,
      child: _GameScreenContent(
        session: _session,
        ownsSession: widget.ownsSession || widget.session == null,
      ),
    );
  }
}

class _GameScreenContent extends StatefulWidget {
  const _GameScreenContent({
    required this.session,
    required this.ownsSession,
  });

  final MatchSession session;
  final bool ownsSession;

  @override
  State<_GameScreenContent> createState() => _GameScreenContentState();
}

class _GameScreenContentState extends State<_GameScreenContent> with TickerProviderStateMixin {
  late final MatchSession c = widget.session;
  late final TabController tabs = TabController(length: c.hasChat ? 6 : 5, vsync: this)..addListener(_onTab);

  /// Phones: give the panel most of the screen (the map shrinks to a strip).
  bool _bigPanel = false;
  final List<ActOrder> draft = [];
  String _stageKey = '';

  static const _chatTab = 5;

  void _onTab() {
    context.read<GameBloc>().add(GameTabChanged(tabs.index));
  }

  @override
  void initState() {
    super.initState();
    _sounds = MatchSounds(c);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateTitle();
    });
    _lifecycle = AppLifecycleListener(onResume: () {
      if (c.canReconnect) context.read<GameBloc>().add(const GameReconnectRequested());
    });
    _prevState = c.view.state;
    c.addListener(_onSessionChange);
  }

  late MatchSounds _sounds;
  late final AppLifecycleListener _lifecycle;

  /// Tiles hurt by the latest change pulse red for a moment.
  late final AnimationController _flashAnim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  Set<Hex> _flash = const {};
  GameState? _prevState;

  Timer? _saveTimer;
  bool _left = false;

  Timer? _autoSubmit;
  DateTime? _autoSubmitFor;

  bool? _titleSaysYourMove;

  void _updateTitle({bool reset = false}) {
    if (!c.isOnline) return;
    final yourMove = !reset && !c.view.state.isOver && viewerNeedsInput(c);
    if (yourMove == _titleSaysYourMove) return;
    _titleSaysYourMove = yourMove;
    SystemChrome.setApplicationSwitcherDescription(ApplicationSwitcherDescription(
      label: yourMove ? 'Your move · Stormbound Isles' : 'Stormbound Isles',
      primaryColor: 0xFF00695C,
    ));
  }

  void _armAutoSubmit() {
    final deadline = c.deadline;
    final s = c.view.state;
    final due = deadline != null && s.phase == Phase.act && !s.submittedActs.containsKey(c.viewer);
    if (!due) {
      _autoSubmit?.cancel();
      _autoSubmitFor = null;
      return;
    }
    if (_autoSubmitFor == deadline && _autoSubmit != null) return;
    _autoSubmitFor = deadline;
    _autoSubmit?.cancel();
    final wait = deadline.difference(DateTime.now()) - const Duration(seconds: 4);
    _autoSubmit = Timer(wait.isNegative ? Duration.zero : wait, () {
      final v = c.view;
      if (!mounted || v.state.phase != Phase.act || v.state.submittedActs.containsKey(v.viewer)) return;
      final error = c.perform(SubmitAct(v.viewer, List.of(draft)));
      if (error != null) return;
      if (mounted) {
        setState(draft.clear);
        context.read<GameBloc>().add(const GameDraftCleared());
        showError(context, 'Time was nearly up, so your queued orders were sent.');
      }
    });
  }

  void _autosave() {
    final g = c;
    if (g is! GameController) return;
    final s = g.state;
    if (s.isOver) {
      Prefs.savedMatch.value = '';
      return;
    }
    if (s.phase.index < Phase.forecast.index) return;
    Prefs.savedMatchLabel.value = 'Round ${s.round} of ${Rules.totalRounds} · ${s.playerCount} players'
        '${g.isPassAndPlay ? ' · pass & play' : ''}';
    Prefs.savedMatch.value = g.saveJson();
  }

  void _onSessionChange() {
    if (c is GameController) {
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(seconds: 1), _autosave);
    }
    _sounds.react();
    _armAutoSubmit();
    _updateTitle();
    final s = c.view.state;
    final prev = _prevState;
    _prevState = s;
    if (prev != null && s.round >= prev.round && (!prev.isOver || s.isOver)) {
      final hurt = hurtTiles(prev, s);
      if (hurt.isNotEmpty) {
        _flash = hurt;
        _flashAnim.forward(from: 0);
      }
    }
    if (mounted) setState(() {});
  }

  double get _flashLevel {
    final v = _flashAnim.value;
    if (!_flashAnim.isAnimating) return 0;
    return (1 - v) * (0.5 + 0.5 * math.cos(v * 6 * math.pi));
  }

  @override
  void dispose() {
    c.removeListener(_onSessionChange);
    _saveTimer?.cancel();
    _autoSubmit?.cancel();
    _updateTitle(reset: true);
    if (!_left) scheduleMicrotask(_autosave);
    if (widget.ownsSession) c.dispose();
    tabs.dispose();
    _flashAnim.dispose();
    _lifecycle.dispose();
    super.dispose();
  }

  String? perform(GameAction a) {
    final bloc = context.read<GameBloc>();
    final error = c.perform(a);
    if (error == null) {
      bloc.add(GameSessionChanged(c));
    }
    return error;
  }

  void _syncStage(GameState s, GameBlocState blocState) {
    final key = '${s.round}:${s.phase.name}:${c.viewer}';
    if (key == _stageKey) return;
    final viewerChanged = !_stageKey.endsWith(':${c.viewer}');
    _stageKey = key;

    draft.clear();
    final bloc = context.read<GameBloc>();
    bloc.add(const GameDraftCleared());
    bloc.add(const GameGustModeToggled(enabled: false));
    if (viewerChanged || s.phase != Phase.act) {
      bloc.add(const GameHexSelected(null));
    }
    if (s.phase == Phase.placement) {
      _bigPanel = false;
    }
    if (tabs.index != 0 && tabs.index != _chatTab) {
      WidgetsBinding.instance.addPostFrameCallback((_) => tabs.animateTo(0));
    }
  }

  void _onTap(PlayerView view, Hex h, GameBlocState blocState) {
    final bloc = context.read<GameBloc>();
    final s = view.state;
    final me = view.viewer;
    if (s.phase == Phase.placement && s.placementOrder[s.placementIndex].player == me) {
      showError(context, perform(PlaceStart(me, h)));
      return;
    }
    if (s.phase == Phase.forecast && blocState.gustMode) {
      final cur = s.current;
      if (blocState.gustFrom == null) {
        if (cur != null && cur.targets.contains(h)) {
          bloc.add(GameGustModeToggled(enabled: true, from: h));
        }
        return;
      }
      if (h == blocState.gustFrom) {
        bloc.add(GameGustModeToggled(enabled: true, from: null));
        return;
      }
      final error = perform(Gust(me, blocState.gustFrom!, h));
      showError(context, error);
      if (error == null) {
        bloc.add(const GameGustModeToggled(enabled: false));
      }
      return;
    }
    final nextSelected = blocState.selected == h ? null : h;
    bloc.add(GameHexSelected(nextSelected));
    if (s.phase == Phase.act && nextSelected != null && MediaQuery.sizeOf(context).width < 900) {
      tabs.animateTo(0);
    }
  }

  BoardMarks _marks(PlayerView view, GameBlocState blocState) {
    final s = view.state;
    final me = view.viewer;
    var highlights = <Hex>{};
    if (s.phase == Phase.placement && s.placementOrder[s.placementIndex].player == me) {
      highlights = startSites(s, me, settlement: s.placementOrder[s.placementIndex].settlement).toSet();
    } else if (s.phase == Phase.forecast && blocState.gustMode) {
      highlights = blocState.gustFrom == null
          ? s.current?.targets.toSet() ?? {}
          : {
              for (final n in blocState.gustFrom!.neighbors)
                if (view.validate(Gust(me, blocState.gustFrom!, n)) == null) n,
            };
    } else if (s.phase == Phase.act && !s.submittedActs.containsKey(me)) {
      highlights = {
        for (final h in outpostSites(s, me))
          if (!draft.any((o) => orderHex(o) == h)) h,
      };
    }
    return BoardMarks(
      highlights: highlights,
      selected: blocState.gustFrom ?? blocState.selected,
      queued: {for (final o in draft) ?orderHex(o)},
      flash: _flash,
      flashLevel: _flashLevel,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<GameBloc, GameBlocState>(
      listenWhen: (prev, curr) => prev.errorMessage != curr.errorMessage && curr.errorMessage != null,
      listener: (context, state) {
        if (state.errorMessage case final err?) {
          showError(context, err);
        }
      },
      child: BlocBuilder<GameBloc, GameBlocState>(
        builder: (context, blocState) {
          final view = c.view;
          _armAutoSubmit();
          if (view.state.isOver) {
            if (c.tutorial && !Prefs.tutorialDone.value) {
              WidgetsBinding.instance.addPostFrameCallback((_) => Prefs.tutorialDone.value = true);
            }
            return GameOverScreen(
              state: view.state,
              viewer: c.viewer,
              markViewer: !(c is GameController && (c as GameController).isPassAndPlay),
              rematch: c.rematch,
              onRestart: c.canRestart ? c.restart : null,
              note: !c.isOnline
                  ? null
                  : c.canRestart
                      ? 'Play again starts a new island with everyone still here.'
                      : 'Stay here: the host can start another match for this table.',
            );
          }
          if (c.handoffPending) {
            return HandoffScreen(
              name: view.state.players[c.viewer].name,
              onReady: () => context.read<GameBloc>().add(const GameHandoffAcknowledged()),
            );
          }
          _syncStage(view.state, blocState);

          final screen = MediaQuery.sizeOf(context);
          final wide = screen.width >= 900 || (screen.width >= 600 && screen.width > screen.height * 1.2);
          final panelWidth = math.min(430.0, screen.width * 0.55);
          final sel = blocState.selected;

          final board = Stack(children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _flashAnim,
                builder: (context, _) => HexBoard(
                  state: view.state,
                  marks: _marks(view, blocState),
                  onTap: (h) => _onTap(view, h, blocState),
                ),
              ),
            ),
            if (sel != null && view.state.tiles[sel] != null)
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Center(
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Text(
                        tileDescription(view.state, sel) +
                            (likelyHits(view.state).contains(sel) ? " · in the path of this round's disaster" : ''),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
          ]);

          final panel = _Panels(
            tabs: tabs,
            actions: _actionsPanel(view, blocState),
            view: view,
            onAccuse: (target) => _confirmAccuse(view, target),
            onVote: (yes) => showError(context, perform(CastVote(view.viewer, yes: yes))),
            chat: c.hasChat ? ChatPanel(session: c, me: view.viewer) : null,
            seats: c.seatInfo,
            trailing: wide
                ? null
                : IconButton(
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 34),
                    padding: EdgeInsets.zero,
                    tooltip: _bigPanel ? 'Bigger map' : 'Bigger panel',
                    icon: Icon(_bigPanel ? Icons.unfold_less : Icons.unfold_more),
                    onPressed: () => setState(() => _bigPanel = !_bigPanel),
                  ),
            unreadChat: c.unreadChat,
          );

          if (tabs.index == _chatTab && c.unreadChat > 0) {
            WidgetsBinding.instance.addPostFrameCallback((_) => context.read<GameBloc>().add(const GameChatRead()));
          }

          return PopScope(
            canPop: !c.isOnline,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _confirmBack(context);
            },
            child: Scaffold(
              body: SafeArea(
                bottom: false,
                child: Column(children: [
                  StatusStrip(
                    view: view,
                    busy: c.busy,
                    deadline: c.deadline,
                    onMenu: () => _menu(context),
                  ),
                  if (c.banner case final banner?)
                    MaterialBanner(
                      content: Text(banner),
                      leading: const Icon(Icons.wifi_off),
                      actions: [
                        if (c.canReconnect)
                          TextButton(
                            onPressed: () => context.read<GameBloc>().add(const GameReconnectRequested()),
                            child: const Text('Reconnect now'),
                          )
                        else if (c.seatLost)
                          TextButton(onPressed: () => goHome(context), child: const Text('Main menu'))
                        else
                          const SizedBox.shrink(),
                      ],
                    ),
                  Expanded(
                    child: wide
                        ? Row(children: [
                            Expanded(child: board),
                            const VerticalDivider(width: 1),
                            SizedBox(width: panelWidth, child: panel),
                          ])
                        : Column(children: [
                            Expanded(flex: _bigPanel ? 2 : 5, child: board),
                            const Divider(height: 1),
                            Expanded(flex: _bigPanel ? 9 : 6, child: panel),
                          ]),
                  ),
                ]),
              ),
              bottomNavigationBar: SafeArea(
                top: false,
                child: PhaseBar(
                  view: view,
                  controller: c,
                  draft: draft,
                  onSubmit: () {
                    final error = perform(SubmitAct(view.viewer, List.of(draft)));
                    showError(context, error);
                    if (error == null) {
                      setState(draft.clear);
                      context.read<GameBloc>().add(const GameDraftCleared());
                    }
                  },
                  perform: (a) => showError(context, perform(a)),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _actionsPanel(PlayerView view, GameBlocState blocState) {
    final panel = _phasePanel(view, blocState);
    final lesson = c.tutorial && lessonFor(view, c.lessonsSeen) != null;
    final Widget? note = lesson
        ? TutorialCard(session: c, view: view)
        : view.state.phase.index >= Phase.forecast.index
            ? CoachCard(view: view, queuedOrders: draft.length)
            : null;
    if (note == null) return panel;
    return LayoutBuilder(
      builder: (context, box) => Column(children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: box.maxHeight * 0.45),
          child: SingleChildScrollView(child: note),
        ),
        Expanded(child: panel),
      ]),
    );
  }

  void _advise(PlayerView view) {
    final suggestion = HeuristicBot(view.viewer, view.state.round * 101 + 7).decide(view);
    if (suggestion is! SubmitAct || view.validate(suggestion) != null) {
      showError(context, 'The advisor has nothing to suggest.');
      return;
    }
    setState(() {
      draft
        ..clear()
        ..addAll(suggestion.orders);
    });
    _armAutoSubmit();
    final bloc = context.read<GameBloc>();
    bloc.add(const GameDraftCleared());
    for (final order in suggestion.orders) {
      bloc.add(GameDraftActionAdded(order));
    }
    showError(
      context,
      suggestion.orders.isEmpty
          ? 'The advisor suggests saving your resources this round.'
          : 'The advisor suggested ${suggestion.orders.length} order${suggestion.orders.length > 1 ? 's' : ''}. Review them before you submit.',
    );
  }

  Widget _phasePanel(PlayerView view, GameBlocState blocState) {
    final s = view.state;
    final bloc = context.read<GameBloc>();
    return switch (s.phase) {
      Phase.factionDraft || Phase.objectives || Phase.placement => SetupPanel(view: view, perform: perform),
      Phase.forecast => ForecastPanel(
          view: view,
          perform: perform,
          gustMode: blocState.gustMode,
          gustFrom: blocState.gustFrom,
          done: c.forecastFinished(view.viewer),
          onGustMode: (on) => bloc.add(GameGustModeToggled(enabled: on, from: null)),
        ),
      Phase.negotiate => TradePanel(key: ValueKey('trade-${view.viewer}'), view: view, perform: perform),
      Phase.act => ActPanel(
          view: view,
          draft: draft,
          selected: blocState.selected,
          onAdd: (o) {
            setState(() => draft.add(o));
            _armAutoSubmit();
            bloc.add(GameDraftActionAdded(o));
          },
          onRemove: (i) {
            setState(() => draft.removeAt(i));
            _armAutoSubmit();
            bloc.add(GameDraftActionRemoved(i));
          },
          onAdvise: () => _advise(view),
        ),
      Phase.gameOver => const SizedBox.shrink(),
    };
  }

  Future<void> _confirmAccuse(PlayerView view, int target) async {
    final name = view.state.players[target].name;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Accuse $name?'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              'Everyone else votes. If the majority agrees and they are the Salvager, they are exposed and lose. '
              'If you are wrong, you lose ${Rules.wrongAccusationPenalty} Honor and they gain ${Rules.wronglyAccusedBonus}. '
              'You can accuse only once per game.',
            ),
            const SizedBox(height: 12),
            Text('What the table knows about $name', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            EvidenceList(
              state: view.state,
              player: target,
              empty: 'Nothing public points at them yet. A crumbled project is the strongest clue.',
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Accuse')),
        ],
      ),
    );
    if (ok == true && mounted) showError(context, perform(Accuse(view.viewer, target)));
  }

  void _leave(BuildContext context) {
    _left = true;
    if (c is GameController) Prefs.savedMatch.value = '';
    if (c.isOnline) Prefs.onlineSeat.value = '';
    c.leave();
    goHome(context);
  }

  Future<void> _confirmBack(BuildContext context) async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Leave the match?'),
        content: const Text('A bot plays your seat for the rest of this match.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Stay')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Leave')),
        ],
      ),
    );
    if (leave == true && context.mounted) _leave(context);
  }

  void _menu(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Menu'),
        children: [
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(dialogContext);
              showDialog<void>(context: context, builder: (_) => const RulesDialog());
            },
            child: const ListTile(leading: Icon(Icons.menu_book), title: Text('How to play')),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(dialogContext);
              _leave(context);
            },
            child: ListTile(
              leading: const Icon(Icons.logout),
              title: Text(c.isOnline ? 'Leave the match (a bot takes your seat)' : 'Leave the match'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Prefs.showTips.value = !Prefs.showTips.value;
              Navigator.pop(dialogContext);
            },
            child: ListTile(
              leading: Icon(Prefs.showTips.value ? Icons.lightbulb : Icons.lightbulb_outline),
              title: Text(Prefs.showTips.value ? 'Hide tips' : 'Show tips'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Prefs.sound.value = !Prefs.sound.value;
              Navigator.pop(dialogContext);
            },
            child: ListTile(
              leading: Icon(Prefs.sound.value ? Icons.volume_up : Icons.volume_off),
              title: Text(Prefs.sound.value ? 'Sound off' : 'Sound on'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Prefs.boardLetters.value = !Prefs.boardLetters.value;
              Navigator.pop(dialogContext);
            },
            child: ListTile(
              leading: const Icon(Icons.text_fields),
              title: Text(Prefs.boardLetters.value ? 'Hide initials on buildings' : 'Show initials on buildings'),
              subtitle: const Text('Helps if player colours are hard to tell apart'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext),
            child: const ListTile(leading: Icon(Icons.close), title: Text('Back to the game')),
          ),
        ],
      ),
    );
  }
}

class _Panels extends StatelessWidget {
  const _Panels({
    required this.tabs,
    required this.actions,
    required this.view,
    required this.onAccuse,
    required this.onVote,
    this.chat,
    this.unreadChat = 0,
    this.trailing,
    this.seats = const [],
  });

  final List<SeatInfo> seats;
  final Widget? chat;
  final Widget? trailing;
  final int unreadChat;

  final TabController tabs;
  final Widget actions;
  final PlayerView view;
  final ValueChanged<int> onAccuse;
  final ValueChanged<bool> onVote;

  @override
  Widget build(BuildContext context) {
    final s = view.state;
    final voteWaiting = s.vote != null && s.vote!.voters.contains(view.viewer) && !s.vote!.votes.containsKey(view.viewer);
    final actionsLabel = switch (s.phase) {
      Phase.factionDraft || Phase.objectives || Phase.placement => 'Setup',
      Phase.forecast => 'Forecast',
      Phase.negotiate => 'Trade',
      Phase.act => 'Orders',
      Phase.gameOver => 'End',
    };
    final tabBar = TabBar(
      controller: tabs,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      labelPadding: const EdgeInsets.symmetric(horizontal: 8),
      tabs: [
        Tab(text: actionsLabel),
        const Tab(text: 'You'),
        const Tab(text: 'Island'),
        Tab(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Text('Players'),
            if (voteWaiting)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.how_to_vote, size: 16, color: Colors.amber),
              ),
          ]),
        ),
        const Tab(text: 'Log'),
        if (chat != null)
          Tab(
            child: Badge(
              isLabelVisible: unreadChat > 0,
              label: Text('$unreadChat'),
              child: const Padding(padding: EdgeInsets.only(right: 4), child: Text('Chat')),
            ),
          ),
      ],
    );
    return Column(children: [
      if (trailing case final t?) Row(children: [Expanded(child: tabBar), t]) else tabBar,
      Expanded(
        child: TabBarView(controller: tabs, children: [
          actions,
          YouPanel(view: view),
          IslandPanel(view: view),
          PlayersPanel(view: view, handSizes: view.handSizes, onAccuse: onAccuse, onVote: onVote, seats: seats),
          LogPanel(view: view),
          ?chat,
        ]),
      ),
    ]);
  }
}

class StatusStrip extends StatelessWidget {
  const StatusStrip({super.key, required this.view, required this.busy, required this.onMenu, this.deadline});

  final PlayerView view;
  final bool busy;
  final VoidCallback onMenu;
  final DateTime? deadline;

  @override
  Widget build(BuildContext context) {
    final s = view.state;
    final fraction = s.collapseLimit == 0 ? 0.0 : (s.collapse / s.collapseLimit).clamp(0.0, 1.0);
    final danger = fraction >= 0.7 ? Colors.redAccent : (fraction >= 0.45 ? Colors.orangeAccent : Colors.tealAccent);
    final me = view.me;
    return Material(
      color: const Color(0xFF10232E),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
        child: Row(children: [
          CircleAvatar(radius: 7, backgroundColor: Style.player(me.id)),
          const SizedBox(width: 6),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              const titleStyle = TextStyle(fontWeight: FontWeight.w600);
              final phase = Style.phaseName(s.phase);
              final round = 'Round ${s.round}/${Rules.totalRounds}';
              final full = s.round == 0 ? phase : '$round · $phase';
              final painter = TextPainter(
                text: TextSpan(text: full, style: DefaultTextStyle.of(context).style.merge(titleStyle)),
                textDirection: TextDirection.ltr,
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout();
              final fits = painter.width <= box.maxWidth;
              painter.dispose();
              final who = s.round == 0 ? me.name : '${me.name} · ${Rules.eraNames[s.era]} era';
              return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(fits ? full : phase, maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle),
                Text(
                  fits || s.round == 0 ? who : '$round · $who',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.white60),
                ),
              ]);
            }),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: MediaQuery.sizeOf(context).width < 480 ? 104 : 150,
            child: Tooltip(
              message: 'Collapse: the island falls at ${s.collapseLimit}.',
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Collapse ${s.collapse}/${s.collapseLimit}', style: TextStyle(fontSize: 11, color: danger)),
                const SizedBox(height: 2),
                LinearProgressIndicator(
                  value: fraction,
                  color: danger,
                  backgroundColor: Colors.white12,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
              ]),
            ),
          ),
          if (deadline case final d?) Countdown(deadline: d),
          SizedBox(
            width: 28,
            child: busy ? const Padding(padding: EdgeInsets.all(6), child: CircularProgressIndicator(strokeWidth: 2)) : null,
          ),
          IconButton(onPressed: onMenu, icon: const Icon(Icons.menu), tooltip: 'Menu'),
        ]),
      ),
    );
  }
}

class Countdown extends StatefulWidget {
  const Countdown({super.key, required this.deadline});

  final DateTime deadline;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.deadline.difference(DateTime.now()).inSeconds.clamp(0, 9999);
    final urgent = left <= 10;
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.timer, size: 16, color: urgent ? Colors.redAccent : Colors.white70),
        const SizedBox(width: 2),
        Text(
          '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
          style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], color: urgent ? Colors.redAccent : null),
        ),
      ]),
    );
  }
}

class PhaseBar extends StatelessWidget {
  const PhaseBar({
    super.key,
    required this.view,
    required this.controller,
    required this.draft,
    required this.onSubmit,
    required this.perform,
  });

  final PlayerView view;
  final MatchSession controller;
  final List<ActOrder> draft;
  final VoidCallback onSubmit;
  final ValueChanged<GameAction> perform;

  @override
  Widget build(BuildContext context) {
    final s = view.state;
    final me = view.viewer;
    final vote = s.vote;
    final mustVote = vote != null && vote.voters.contains(me) && !vote.votes.containsKey(me);
    final (String text, Widget? button) = switch (s.phase) {
      _ when mustVote => (
          'Is ${s.players[vote.accused].name} the Salvager? (accused by ${s.players[vote.accuser].name})',
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            IconButton(
              tooltip: 'Evidence',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.info_outline),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text('Evidence about ${s.players[vote.accused].name}'),
                  content: SingleChildScrollView(
                    child: EvidenceList(state: s, player: vote.accused, empty: 'Nothing public points at them.'),
                  ),
                  actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
                ),
              ),
            ),
            OutlinedButton(onPressed: () => perform(CastVote(me, yes: false)), child: const Text('No')),
            FilledButton(onPressed: () => perform(CastVote(me, yes: true)), child: const Text('Yes')),
          ]),
        ),
      Phase.factionDraft => (
          s.draftOrder[s.draftIndex] == me ? 'Your pick.' : 'Drafting factions…',
          null,
        ),
      Phase.objectives => (view.me.objective == null ? 'Choose your secret objective.' : 'Waiting for the others…', null),
      Phase.placement => (
          s.placementOrder[s.placementIndex].player == me ? 'Tap a glowing tile.' : 'Others are placing…',
          null,
        ),
      Phase.forecast => controller.forecastFinished(me)
          ? ('Waiting for the others…', null)
          : (
              'Disaster forecast. Plan ahead.',
              FilledButton.icon(
                onPressed: controller.finishForecast,
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Continue'),
              ),
            ),
      Phase.negotiate => view.me.ready
          ? ('You are done trading. You can still answer offers.', null)
          : (
              'Trade, gift, accuse. Then press Done.',
              FilledButton.icon(
                onPressed: () => perform(Ready(me)),
                icon: const Icon(Icons.check),
                label: const Text('Done trading'),
              ),
            ),
      Phase.act => s.submittedActs.containsKey(me)
          ? ('Orders submitted. Waiting for the others…', null)
          : (
              draft.isEmpty ? 'No orders queued.' : '${draft.length} order${draft.length > 1 ? 's' : ''} queued.',
              FilledButton.icon(
                onPressed: onSubmit,
                icon: const Icon(Icons.send),
                label: Text(draft.isEmpty ? 'Pass' : 'Submit orders'),
              ),
            ),
      Phase.gameOver => ('The game is over.', null),
    };
    return Material(
      color: const Color(0xFF10232E),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          Expanded(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          ?button,
        ]),
      ),
    );
  }
}

class HandoffScreen extends StatelessWidget {
  const HandoffScreen({super.key, required this.name, required this.onReady});

  final String name;
  final VoidCallback onReady;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.phonelink_lock, size: 64),
            const SizedBox(height: 16),
            Text('Pass the device to $name', style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            const Text('Everyone else, look away: the next screen shows secret information.', textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton.icon(onPressed: onReady, icon: const Icon(Icons.visibility), label: Text('I am $name')),
          ]),
        ),
      ),
    );
  }
}
