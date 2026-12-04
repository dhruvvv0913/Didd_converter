import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:stormbound_client/src/app.dart';
import 'package:stormbound_client/src/dev_launch.dart';
import 'package:stormbound_client/src/game_controller.dart';
import 'package:stormbound_client/src/ui/act_panel.dart';
import 'package:stormbound_client/src/ui/coach.dart';
import 'package:stormbound_client/src/ui/game_over_screen.dart';
import 'package:stormbound_client/src/ui/game_screen.dart';
import 'package:stormbound_client/src/ui/panels.dart';
import 'package:stormbound_client/src/ui/trade_panel.dart';
import 'package:stormbound_client/src/ui/tutorial.dart';


Future<void> setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('home screen offers solo, pass and play and the rules', (tester) async {
    await setSize(tester, const Size(500, 1000));
    await tester.pumpWidget(const StormboundApp());
    expect(find.text('Stormbound Isles'), findsOneWidget);
    expect(find.text('Start match'), findsOneWidget);
    await tester.tap(find.text('Pass & play'));
    await tester.pump();
    expect(find.textContaining('Humans sharing this device'), findsOneWidget);
    expect(find.text('New here?'), findsOneWidget); // the tutorial is offered until played
    await tester.scrollUntilVisible(find.text('How to play'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('How to play'));
    await tester.pumpAndSettle();
    expect(find.text('The goal'), findsOneWidget);
    expect(find.text('Who wins'), findsOneWidget);
  });

  testWidgets('home and online screens fit a small phone with large text', (tester) async {
    await setSize(tester, const Size(360, 740));
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const StormboundApp());
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Pass & play'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Pass & play'));
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Play online (room code)'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Play online (room code)'));
    await tester.pumpAndSettle();
    expect(find.text('Create a room'), findsOneWidget);
  });

  for (final (label, size, textScale) in [
    ('phone', const Size(420, 860), 1.0),
    // A small phone with the system font size turned up.
    ('small phone with large text', const Size(360, 740), 1.3),
    ('phone held sideways', const Size(844, 390), 1.0),
    ('desktop', const Size(1400, 900), 1.0),
  ]) {
    testWidgets('every phase of a solo match renders on $label', (tester) async {
      await setSize(tester, size);
      final c = GameController(MatchSetup.solo(players: 4, seed: 321), botDelay: Duration.zero)..start();
      addTearDown(c.dispose);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
        home: GameScreen(session: c),
      ));
      final seen = <Phase>{};
      var tabsVisited = 0;
      var frames = 0;
      Future<void> showFrame() async {
        await tester.pump();
        seen.add(c.state.phase);
        frames++;
        // Now and then, open every tab of the side panel too.
        if (frames % 25 == 0 && !c.state.isOver) {
          for (final tab in ['You', 'Island', 'Players', 'Log']) {
            await tester.tap(find.widgetWithText(Tab, tab));
            await tester.pumpAndSettle();
            tabsVisited++;
          }
        }
      }

      // Drive the human seat step by step, rendering after each step.
      final helper = BotKind.heuristic.create(0, 777);
      var steps = 0;
      while (!c.state.isOver && steps++ < 3000) {
        await showFrame();
        final action = helper.decide(c.view);
        if (action == null) {
          c.finishForecast();
        } else {
          final error = c.perform(action);
          if (error != null) helper.rejected(action, error);
        }
      }
      await tester.pumpAndSettle();
      expect(c.state.isOver, isTrue);
      expect(seen, containsAll([Phase.factionDraft, Phase.placement, Phase.forecast, Phase.negotiate, Phase.act]));
      expect(tabsVisited, greaterThan(0));
      expect(find.text('Game over'), findsOneWidget);
      expect(find.text('Play again'), findsOneWidget);
    });
  }

  testWidgets('pass and play shows a handoff screen', (tester) async {
    await setSize(tester, const Size(420, 860));
    final c = GameController(MatchSetup.passAndPlay(humans: 2, players: 3, seed: 8), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    await tester.pumpWidget(MaterialApp(home: GameScreen(session: c)));
    var sawHandoff = false;
    var steps = 0;
    final helpers = {for (final h in c.humans) h: BotKind.heuristic.create(h, h)};
    while (!c.state.isOver && steps++ < 4000 && !sawHandoff) {
      await tester.pump();
      if (c.handoffPending) {
        sawHandoff = true;
        expect(find.textContaining('Pass the device to'), findsOneWidget);
        await tester.tap(find.byType(FilledButton));
        await tester.pump();
        expect(c.handoffPending, isFalse);
        break;
      }
      final bot = helpers[c.viewer]!;
      final action = bot.decide(c.view);
      if (action == null) {
        c.finishForecast();
      } else if (c.perform(action) case final error?) {
        bot.rejected(action, error);
      }
    }
    expect(sawHandoff, isTrue);
  });

  testWidgets('queued orders are sent when the phase timer is about to run out', (tester) async {
    await setSize(tester, const Size(1400, 900));
    final c = _TimedController(MatchSetup.solo(players: 4, seed: 55), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 4, untilPhase: Phase.act);
    await tester.pumpWidget(MaterialApp(home: GameScreen(session: c)));
    await tester.pump();
    await tester.tap(find.text('Advisor'));
    await tester.pump();
    expect(find.textContaining('advisor suggested'), findsOneWidget);
    expect(c.state.submittedActs.containsKey(0), isFalse);
    // The server's timer: a little over the 4-second margin left.
    c.due = DateTime.now().add(const Duration(milliseconds: 4300));
    c.poke();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(c.state.phase != Phase.act || c.state.submittedActs.containsKey(0), isTrue);
    expect(find.textContaining('queued orders were sent'), findsOneWidget);
  });

  testWidgets('the advisor fills in legal orders and the coach gives tips', (tester) async {
    await setSize(tester, const Size(1400, 900));
    final c = GameController(MatchSetup.solo(players: 4, seed: 55), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 4, untilPhase: Phase.act);
    expect(c.state.phase, Phase.act);
    expect(coachTips(c.view), isNotEmpty);
    await tester.pumpWidget(MaterialApp(home: GameScreen(session: c)));
    await tester.pump();
    expect(find.byType(CoachCard), findsOneWidget);
    await tester.tap(find.text('Advisor'));
    await tester.pump();
    expect(find.textContaining('advisor'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump();
    expect(c.state.phase == Phase.act ? c.state.submittedActs.containsKey(0) : true, isTrue);
    // Tips can be switched off.
    Prefs.showTips.value = false;
    await tester.pump();
    expect(find.textContaining('Advisor for suggested'), findsNothing);
    Prefs.showTips.value = true;
  });

  testWidgets('the tutorial walks through each phase and its island makes you an Islander', (tester) async {
    await setSize(tester, const Size(412, 915));
    final c = GameController(MatchSetup.tutorial(), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    expect(c.tutorial, isTrue);
    await tester.pumpWidget(MaterialApp(home: GameScreen(session: c)));
    await tester.pump();
    expect(find.text('Welcome! First, pick a faction'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pump();
    expect(find.text('Welcome! First, pick a faction'), findsNothing);
    expect(c.lessonsSeen, {'draft'});

    // Play on, dismissing every lesson as it shows up, until the first disaster.
    final shown = <String>['draft'];
    for (var guard = 0; guard < 3000 && !(c.state.round >= 3 && c.state.phase == Phase.act); guard++) {
      final lesson = lessonFor(c.view, c.lessonsSeen);
      if (lesson != null) {
        shown.add(lesson.id);
        c.dismissLesson(lesson.id);
        continue;
      }
      autoPlayHumans(c, 1);
    }
    expect(shown, containsAllInOrder(['draft', 'objectives', 'placement', 'loyalty', 'calm', 'negotiate', 'act', 'disaster']));
    expect(c.state.players[0].loyalty, Loyalty.islander);
    expect(c.state.players.where((p) => p.loyalty == Loyalty.salvager), hasLength(1));
    await tester.pump();
  });

  testWidgets('Counter fills the offer form with the reversed deal', (tester) async {
    await setSize(tester, const Size(1400, 900));
    final c = GameController(MatchSetup.solo(players: 4, seed: 77), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 5, untilPhase: Phase.negotiate);
    expect(c.state.phase, Phase.negotiate);
    final state = c.state.copy();
    state.players[0].res = ResourceBag.of(stone: 1, grain: 3);
    state.offers
      ..clear()
      ..add(TradeOffer(id: 900, from: 1, to: 0, give: ResourceBag.of(timber: 2), get: ResourceBag.of(stone: 2)));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: TradePanel(view: PlayerView.of(state, 0), perform: (_) => null)),
    ));
    await tester.tap(find.text('Counter'));
    await tester.pumpAndSettle();
    // Kai is picked, you ask for their 2 Timber, and you give the Stone you have (1, not 2).
    final kai = tester.widget<ChoiceChip>(find.ancestor(of: find.textContaining('Kai'), matching: find.byType(ChoiceChip)));
    expect(kai.selected, isTrue);
    expect(find.text('Propose'), findsOneWidget);
    expect(find.text('1/1'), findsOneWidget); // Stone you give, of what you hold

    // Your own offer that you can no longer pay for says so.
    state.offers.add(TradeOffer(id: 901, from: 0, to: 2, give: ResourceBag.of(stone: 3), get: ResourceBag.of(fish: 1)));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: TradePanel(view: PlayerView.of(state, 0), perform: (_) => null)),
    ));
    expect(find.textContaining('You no longer have what this offer gives'), findsOneWidget);
  });

  testWidgets('a hand over the storehouse limit gets a card with a one-tap Market trade', (tester) async {
    await setSize(tester, const Size(1400, 900));
    final c = GameController(MatchSetup.solo(players: 4, seed: 77), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 5, untilPhase: Phase.negotiate);
    final state = c.state.copy();
    state.players[0]
      ..res = ResourceBag.of(coal: 9, stone: 4, grain: 2, timber: 1)
      ..improvements.remove(Improvement.warehouse);
    final done = <GameAction>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TradePanel(
          view: PlayerView.of(state, 0),
          perform: (a) {
            done.add(a);
            return null;
          },
        ),
      ),
    ));
    expect(find.text('Storehouses full: 4 too many'), findsOneWidget);
    final rate = marketRateFor(state, 0, Resource.coal);
    await tester.tap(find.text('Market: $rate Coal for 1 Fish'));
    final trade = done.single as MarketTrade;
    expect([trade.give, trade.get], [Resource.coal, Resource.fish]);

    // At an era's end Feeding comes first: Grain the buildings will eat is not offered.
    state
      ..round = 8
      ..players[0].res = ResourceBag.of(grain: 9, coal: 4, stone: 2);
    final food = foodUpkeepFor(state, 0);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: TradePanel(view: PlayerView.of(state, 0), perform: (_) => null)),
    ));
    final offersGrain = find.textContaining('Grain for 1').evaluate().isNotEmpty;
    expect(offersGrain, 9 - food >= 4, reason: 'Feeding needs $food');

    // What a full storehouse threw away shows in that player's round report.
    state.log.add(const GameEvent(4, 'storage', 'Your storehouses overflow: you discard 2 Coal.', visibleTo: {0}));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: RoundReport(view: PlayerView.of(state, 0), round: 4, expanded: true)),
    ));
    expect(find.textContaining('you discard 2 Coal'), findsOneWidget);

    // Within the limit there is no card.
    state.players[0].res = ResourceBag.of(coal: 6, stone: 4);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: TradePanel(view: PlayerView.of(state, 0), perform: (_) => null)),
    ));
    expect(find.byKey(const Key('overflow')), findsNothing);
  });

  testWidgets('Suggest shows what the advisor would do, and never does it', (tester) async {
    await setSize(tester, const Size(1400, 900));
    final c = GameController(MatchSetup.solo(players: 4, seed: 77), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 6, untilPhase: Phase.negotiate);
    final state = c.state.copy()..offers.clear();
    state.players[0].res = ResourceBag.of(coal: 7, stone: 5, grain: 1);
    final done = <GameAction>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TradePanel(
          view: PlayerView.of(state, 0),
          perform: (a) {
            done.add(a);
            return null;
          },
        ),
      ),
    ));
    await tester.tap(find.text('Suggest'));
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
    final said = tester.widget<Text>(find.descendant(of: find.byType(SnackBar), matching: find.byType(Text))).data!;
    expect(done, isEmpty);
    if (said.contains('an offer to') || said.contains('a gift to')) {
      // The form is filled in and ready to send.
      final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, said.contains('gift') ? 'Give' : 'Propose'));
      expect(button.onPressed, isNotNull);
    } else {
      expect(said, anyOf(startsWith('Suggested'), startsWith('Nothing more'), startsWith('The public evidence')));
    }
    printOnFailure(said);
  });

  testWidgets('on a narrow phone the phase is never cut off: the round moves to the second line', (tester) async {
    final c = GameController(MatchSetup.solo(players: 4, seed: 21), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 7, untilPhase: Phase.negotiate);
    await setSize(tester, const Size(360, 640));
    await tester.pumpWidget(MaterialApp(home: GameScreen(session: c)));
    await tester.pump();
    expect(find.text('Negotiate'), findsOneWidget);
    expect(find.textContaining('Round 7/12 · '), findsOneWidget);
    expect(find.text('Round 7/12 · Negotiate'), findsNothing);
    // Wide enough: all on the first line, as before.
    await setSize(tester, const Size(800, 900));
    await tester.pump();
    expect(find.text('Round 7/12 · Negotiate'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tapping a tile in Act brings its orders on screen', (tester) async {
    await setSize(tester, const Size(390, 420));
    final c = GameController(MatchSetup.solo(players: 4, seed: 21), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 7, untilPhase: Phase.act);
    final view = c.view;
    final hex = view.state.tiles.keys.first;
    Widget panel(Hex? selected) => MaterialApp(
          home: Scaffold(
            body: ActPanel(view: view, draft: const [], selected: selected, onAdd: (_) {}, onRemove: (_) {}),
          ),
        );
    await tester.pumpWidget(panel(null));
    expect(find.text('SELECTED TILE'), findsNothing);
    await tester.pumpWidget(panel(hex));
    await tester.pumpAndSettle();
    final top = tester.getTopLeft(find.text('SELECTED TILE')).dy;
    expect(top, inInclusiveRange(0, 420 - 40));
  });

  testWidgets('a win on a tie-break says so', (tester) async {
    await setSize(tester, const Size(1400, 1200));
    final c = GameController(MatchSetup.solo(players: 5, seed: 9), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000);
    final s = c.state;
    // Make it a survival win tied on Legacy with a rival who has less Honor.
    final w = s.players.firstWhere((p) => p.loyalty != Loyalty.salvager).id;
    final rival = s.players.firstWhere((p) => p.id != w && p.loyalty != Loyalty.salvager);
    s.players[w].honor = rival.honor + 2;
    final scores = {
      for (final p in s.players)
        p.id: ScoreBreakdown(buildings: p.id == w || p.id == rival.id ? 20 : 5, observatory: 0, honorLegacy: 0, factionGoal: 0, objective: 0),
    };
    s.result = GameResult(collapsed: false, winners: [w], reason: 'legacy', scores: scores);
    await tester.pumpWidget(MaterialApp(home: GameOverScreen(state: s, viewer: 0)));
    expect(find.text('Tied with ${rival.name} on Legacy; ahead on Honor.'), findsOneWidget);

    // A clear win says nothing extra.
    s.result = GameResult(collapsed: false, winners: [w], reason: 'legacy', scores: {
      for (final p in s.players)
        p.id: ScoreBreakdown(buildings: p.id == w ? 20 : 5, observatory: 0, honorLegacy: 0, factionGoal: 0, objective: 0),
    });
    await tester.pumpWidget(MaterialApp(home: GameOverScreen(key: UniqueKey(), state: s, viewer: 0)));
    expect(find.textContaining('Tied with'), findsNothing);
  });

  testWidgets('players show public evidence, and accusing shows it before confirming', (tester) async {
    await setSize(tester, const Size(1400, 900));
    final c = GameController(MatchSetup.solo(players: 4, seed: 77), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 5, untilPhase: Phase.negotiate);
    expect(c.state.phase, Phase.negotiate);
    // Seat 2 pledged to a project that turned out rotten; nobody has accused anyone yet.
    c.state.projects[ProjectType.seaWall]!
      ..crumbled = true
      ..pledgedBy = {2: 4};
    c.state
      ..vote = null
      ..accusationThisRound = false;
    c.state.players[0].hasAccused = false;
    c.state.players[2]
      ..exposed = false
      ..cleared = false;
    await tester.pumpWidget(MaterialApp(home: GameScreen(session: c)));
    await tester.pump();
    await tester.tap(find.text('Players'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sea Wall, which crumbled'), findsOneWidget);
    // Accuse buttons for seats 1, 2 and 3: the second one is seat 2.
    expect(find.text('Accuse'), findsNWidgets(3));
    await tester.tap(find.text('Accuse').at(1));
    await tester.pumpAndSettle();
    expect(find.textContaining('What the table knows about'), findsOneWidget);
    expect(find.textContaining('Sea Wall, which crumbled'), findsNWidgets(2));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('a saved match is offered on the home screen and resumes', (tester) async {
    await setSize(tester, const Size(500, 1000));
    final c = GameController(MatchSetup.solo(players: 3, seed: 12), botDelay: Duration.zero)..start();
    autoPlayHumans(c, 100000, untilRound: 4, untilPhase: Phase.negotiate);
    Prefs.savedMatchLabel.value = 'Round 4 of 12 · 3 players';
    Prefs.savedMatch.value = c.saveJson();
    c.dispose();
    addTearDown(() => Prefs.savedMatch.value = '');

    await tester.pumpWidget(const StormboundApp());
    expect(find.text('Continue your match'), findsOneWidget);
    expect(find.text('Round 4 of 12 · 3 players'), findsOneWidget);
    await tester.tap(find.text('Continue your match'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(GameScreen), findsOneWidget);
    expect(find.textContaining('Round 4/12'), findsOneWidget);
    // Leave the screen so its timers stop.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}

/// A local match with a phase deadline, like an online one.
class _TimedController extends GameController {
  _TimedController(super.setup, {super.botDelay});

  DateTime? due;

  @override
  DateTime? get deadline => due;

  void poke() => notifyListeners();
}
