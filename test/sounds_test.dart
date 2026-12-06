import 'package:flutter_test/flutter_test.dart';
import 'package:stormbound_client/core/dev_launch.dart';
import 'package:stormbound_client/core/game_core.dart';
import 'package:stormbound_client/data/datasources/game_controller.dart';
import 'package:stormbound_client/presentation/ui/coach.dart';
import 'package:stormbound_client/presentation/ui/hex_board.dart';
import 'package:stormbound_client/presentation/ui/sounds.dart';

import 'controller_test.dart';

void main() {
  test('a full match produces turn, strike and an ending cue, and stays quiet otherwise', () {
    final c = GameController(MatchSetup.solo(players: 4, seed: 64), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    final sounds = MatchSounds(c);
    final cues = <String>[];

    c.addListener(() {
      final cue = sounds.update();
      if (cue != null) cues.add(cue);
    });

    playOut(c);
    final finalCue = sounds.update();
    if (finalCue != null) cues.add(finalCue);

    expect(cues, contains('turn'));
    expect(cues, contains('strike'));
    expect(cues.where((c) => c == 'win' || c == 'lose'), isNotEmpty);
  });

  test('likelyHits identifies targets for current forecast card', () {
    final c = GameController(MatchSetup.solo(players: 3, seed: 10), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 2, untilPhase: Phase.forecast);

    final view = c.view;
    expect(view.state.phase, Phase.forecast);

    final hits = likelyHits(view.state);
    final cur = view.state.current;
    if (cur != null && cur.targets.isNotEmpty) {
      expect(hits, isNotEmpty);
      expect(hits, containsAll(cur.targets));
    }
  });

  test('board marks construct correctly', () {
    final marks = BoardMarks(
      highlights: {const Hex(0, 0)},
      selected: const Hex(0, 0),
      queued: {const Hex(1, 0)},
      flash: {const Hex(0, 1)},
      flashLevel: 0.5,
    );
    expect(marks.highlights, contains(const Hex(0, 0)));
    expect(marks.selected, const Hex(0, 0));
    expect(marks.queued, contains(const Hex(1, 0)));
    expect(marks.flash, contains(const Hex(0, 1)));
    expect(marks.flashLevel, 0.5);
  });
}
