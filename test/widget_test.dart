import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stormbound_client/presentation/ui/home_screen.dart';
import 'package:stormbound_client/core/dev_launch.dart';
import 'package:stormbound_client/core/game_core.dart';
import 'package:stormbound_client/data/datasources/game_controller.dart';
import 'package:stormbound_client/presentation/ui/act_panel.dart';
import 'package:stormbound_client/presentation/ui/coach.dart';
import 'package:stormbound_client/presentation/ui/game_over_screen.dart';
import 'package:stormbound_client/presentation/ui/game_screen.dart';
import 'package:stormbound_client/presentation/ui/panels.dart';
import 'package:stormbound_client/presentation/ui/trade_panel.dart';
import 'package:stormbound_client/presentation/ui/tutorial.dart';

Future<void> setSize(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() async {
    await tester.binding.setSurfaceSize(null);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  testWidgets('every phase of a solo match renders on phone', (tester) async {
    await setSize(tester, const Size(420, 860));
    final c = GameController(MatchSetup.solo(players: 4, seed: 101), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);

    await tester.pumpWidget(MaterialApp(home: GameScreen(session: c)));
    expect(find.byType(GameScreen), findsOneWidget);

    final helpers = {for (final h in c.humans) h: BotKind.heuristic.create(h, h)};

    void showFrame() {
      final s = c.state;
      switch (s.phase) {
        case Phase.factionDraft:
          expect(find.textContaining('Pick a faction'), findsOneWidget);
        case Phase.objectives:
          expect(find.textContaining('Pick your secret objective'), findsOneWidget);
        case Phase.placement:
          expect(find.textContaining('Tap a glowing tile'), findsAtLeastNWidgets(1));
        case Phase.forecast:
          expect(find.textContaining('Disaster forecast'), findsOneWidget);
        case Phase.negotiate:
          expect(find.textContaining('Trade, gift, accuse'), findsOneWidget);
        case Phase.act:
          expect(find.textContaining('queued'), findsOneWidget);
        case Phase.gameOver:
          expect(find.byType(GameOverScreen), findsOneWidget);
      }
    }

    var steps = 0;
    final phasesSeen = <Phase>{};

    while (!c.state.isOver && steps++ < 3000) {
      phasesSeen.add(c.state.phase);
      await tester.pump();
      showFrame();

      final me = c.viewer;
      final bot = helpers[me]!;
      final action = bot.decide(c.view);
      if (action == null) {
        if (c.state.phase == Phase.forecast) {
          c.finishForecast();
        } else {
          fail('Helper for $me has no action in ${c.state.phase}');
        }
      } else {
        final error = c.perform(action);
        if (error != null) bot.rejected(action, error);
      }
    }

    expect(c.state.isOver, isTrue);
    phasesSeen.add(c.state.phase);
    await tester.pump();
    expect(find.byType(GameOverScreen), findsOneWidget);
    expect(phasesSeen.length, equals(Phase.values.length));
  });

  testWidgets('every phase of a solo match renders on small phone with large text', (tester) async {
    await setSize(tester, const Size(360, 740));
    final c = GameController(MatchSetup.solo(players: 4, seed: 102), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: MaterialApp(home: GameScreen(session: c)),
      ),
    );

    final helpers = {for (final h in c.humans) h: BotKind.heuristic.create(h, h)};
    var steps = 0;
    while (!c.state.isOver && steps++ < 3000) {
      await tester.pump();
      expect(tester.takeException(), isNull);
      final me = c.viewer;
      final bot = helpers[me]!;
      final action = bot.decide(c.view);
      if (action == null) {
        c.finishForecast();
      } else {
        final error = c.perform(action);
        if (error != null) bot.rejected(action, error);
      }
    }
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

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

    c.due = DateTime.now().add(const Duration(milliseconds: 4300));
    c.poke();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(c.state.phase != Phase.act || c.state.submittedActs.containsKey(0), isTrue);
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

    expect(find.text('Advisor'), findsOneWidget);
    await tester.tap(find.text('Advisor'));
    await tester.pump();

    expect(find.textContaining('advisor suggested'), findsOneWidget);
    expect(find.byType(ActPanel), findsOneWidget);
  });

  testWidgets('guided tutorial displays walkthrough cards and dismissal works', (tester) async {
    await setSize(tester, const Size(1400, 900));
    final c = GameController(MatchSetup.tutorial(name: 'Asha'), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);

    expect(c.tutorial, isTrue);

    await tester.pumpWidget(MaterialApp(home: GameScreen(session: c)));
    await tester.pump();

    final lesson = lessonFor(c.view, c.lessonsSeen);
    expect(lesson, isNotNull);
    expect(find.text(lesson!.title), findsOneWidget);

    expect(find.text('Got it'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pump();

    expect(c.lessonsSeen, contains(lesson.id));
  });

  testWidgets('panels and subpanels display state correctly', (tester) async {
    await setSize(tester, const Size(1400, 900));
    final c = GameController(MatchSetup.solo(players: 4, seed: 77), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 3, untilPhase: Phase.negotiate);

    await tester.pumpWidget(MaterialApp(home: GameScreen(session: c)));
    await tester.pump();

    expect(find.text('Trade'), findsAtLeastNWidgets(1));

    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    expect(find.byType(YouPanel), findsOneWidget);

    await tester.tap(find.text('Island'));
    await tester.pumpAndSettle();
    expect(find.byType(IslandPanel), findsOneWidget);

    await tester.tap(find.text('Players'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayersPanel), findsOneWidget);

    await tester.tap(find.text('Log'));
    await tester.pumpAndSettle();
    expect(find.byType(LogPanel), findsOneWidget);
  });

  testWidgets('trading panel allows creating an offer', (tester) async {
    await setSize(tester, const Size(1400, 900));
    final c = GameController(MatchSetup.solo(players: 4, seed: 88), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 2, untilPhase: Phase.negotiate);

    await tester.pumpWidget(MaterialApp(home: GameScreen(session: c)));
    await tester.pump();

    expect(find.byType(TradePanel), findsOneWidget);

    final me = c.view.me;
    final fish = me.res[Resource.fish];
    if (fish > 0) {
      final addFish = find.byTooltip('More Fish');
      if (addFish.evaluate().isNotEmpty) {
        await tester.tap(addFish.first);
        await tester.pump();
        expect(find.textContaining('Offer trade'), findsOneWidget);
      }
    }
  });

  testWidgets('game over screen displays scores and allows restart', (tester) async {
    await setSize(tester, const Size(1000, 800));
    final c = GameController(MatchSetup.solo(players: 3, seed: 999), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000);

    expect(c.state.isOver, isTrue);

    await tester.pumpWidget(MaterialApp(home: GameScreen(session: c)));
    await tester.pump();

    expect(find.byType(GameOverScreen), findsOneWidget);
    expect(find.textContaining('win'), findsAtLeastNWidgets(1));
  });

  testWidgets('a saved match is offered on the home screen and resumes', (tester) async {
    await setSize(tester, const Size(500, 1000));
    final c = GameController(MatchSetup.solo(players: 3, seed: 12), botDelay: Duration.zero)..start();
    autoPlayHumans(c, 100000, untilRound: 4, untilPhase: Phase.negotiate);
    Prefs.savedMatchLabel.value = 'Round 4 of 12 · 3 players';
    Prefs.savedMatch.value = c.saveJson();
    c.dispose();
    addTearDown(() => Prefs.savedMatch.value = '');

    await tester.pumpWidget(const MaterialApp(home: HomeScreen())); // the old game, now behind a link
    expect(find.text('Continue your match'), findsOneWidget);
    expect(find.text('Round 4 of 12 · 3 players'), findsOneWidget);
    await tester.tap(find.text('Continue your match'));
    await tester.pumpAndSettle();
    expect(find.byType(GameScreen), findsOneWidget);
    expect(find.textContaining('Round 4/12'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}

class _TimedController extends GameController {
  _TimedController(super.setup, {super.botDelay});

  DateTime? due;

  @override
  DateTime? get deadline => due;

  void poke() => notifyListeners();
}
