import 'package:flutter_test/flutter_test.dart';
import 'package:stormbound_client/src/dev_launch.dart';
import 'package:stormbound_client/src/game_controller.dart';
import 'package:stormbound_client/src/ui/sounds.dart';

void main() {
  test('a full match produces turn, strike and an ending cue, and stays quiet otherwise', () {
    final c = GameController(MatchSetup.solo(players: 4, seed: 64), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    final sounds = MatchSounds(c);
    final cues = <String>[];
    var updates = 0;
    c.addListener(() {
      updates++;
      final cue = sounds.update();
      if (cue != null) cues.add(cue);
    });
    autoPlayHumans(c, 100000);
    expect(c.state.isOver, isTrue);
    expect(cues, contains('turn'));
    expect(cues, contains('strike'));
    expect(cues.last, anyOf('win', 'lose'));
    expect(cues.where((q) => q == 'win' || q == 'lose'), hasLength(1));
    // Strikes once per disaster round at most (calm rounds have none).
    expect(cues.where((q) => q == 'strike').length, lessThanOrEqualTo(10));
    // Most updates are silent: bots acting in the background should not make noise.
    expect(cues.length, lessThan(updates ~/ 3));
  });
}
