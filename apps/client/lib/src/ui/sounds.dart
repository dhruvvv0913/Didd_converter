import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:game_core/game_core.dart';

import '../prefs.dart';
import '../session.dart';

/// Short sound effects (assets/sounds, made by tool/make_sounds.dart).
abstract final class SoundFx {
  static bool _enabled = false;
  static final Map<String, AudioPlayer> _players = {};

  /// Called once by main(); until then (tests) every sound is silent.
  static void enable() => _enabled = true;

  static Future<void> play(String name) async {
    if (!_enabled || !Prefs.sound.value) return;
    try {
      final player = _players.putIfAbsent(name, () => AudioPlayer()..setReleaseMode(ReleaseMode.stop));
      await player.stop();
      await player.play(AssetSource('sounds/$name.wav'), volume: 0.8);
    } on Object catch (e) {
      debugPrint('Sound $name failed: $e');
    }
  }
}

/// True if the player looking at [c] has something to do right now.
bool viewerNeedsInput(MatchSession c) {
  final view = c.view;
  final s = view.state;
  final me = view.viewer;
  final p = view.me;
  final vote = s.vote;
  final mustVote = vote != null && vote.voters.contains(me) && !vote.votes.containsKey(me);
  return switch (s.phase) {
    Phase.factionDraft => s.draftOrder[s.draftIndex] == me,
    Phase.placement => s.placementOrder[s.placementIndex].player == me,
    Phase.objectives => p.objective == null,
    Phase.forecast => !c.forecastFinished(me),
    Phase.negotiate => mustVote || !p.ready,
    Phase.act => !s.submittedActs.containsKey(me),
    Phase.gameOver => false,
  };
}

/// Watches a match and plays one cue per update: the most important thing that just happened.
class MatchSounds {
  MatchSounds(this.session) {
    _logLength = session.view.state.log.length;
    _needed = viewerNeedsInput(session);
    _over = session.view.state.isOver;
    _viewer = session.viewer;
  }

  final MatchSession session;
  late int _logLength;
  late bool _needed;
  late bool _over;
  late int _viewer;

  /// What to play after the session changed, or null. Also remembers the new state.
  String? update() {
    final view = session.view;
    final s = view.state;
    final me = view.viewer;
    final name = s.players[me].name;
    final log = s.log;
    final needed = viewerNeedsInput(session);
    final viewerChanged = me != _viewer;
    final fresh = log.length >= _logLength && !viewerChanged ? log.sublist(_logLength) : const <GameEvent>[];
    final cue = switch (fresh) {
      _ when s.isOver && !_over => s.result!.winners.contains(me) ? 'win' : 'lose',
      _ when fresh.any((e) => e.kind == 'strike') => 'strike',
      _ when fresh.any((e) => e.kind == 'crumble') => 'crumble',
      _ when fresh.any((e) => e.kind == 'vote' && (e.text.contains('EXPOSED') || e.text.contains('loyal'))) => 'reveal',
      _ when fresh.any((e) => e.kind == 'accuse') => 'vote',
      _ when fresh.any((e) => e.kind == 'trade' && e.text.contains(name)) => 'deal',
      _ when fresh.any((e) => e.kind == 'offer' && e.text.contains('offers $name ')) => 'offer',
      _ when needed && (!_needed || viewerChanged) => 'turn',
      _ => null,
    };
    _logLength = log.length;
    _needed = needed;
    _over = s.isOver;
    _viewer = me;
    return cue;
  }

  /// [update], then play the cue and buzz the phone for the important ones.
  void react() {
    final cue = update();
    if (cue == null) return;
    unawaited(SoundFx.play(cue));
    if (cue == 'turn' || cue == 'strike' || cue == 'vote') {
      unawaited(HapticFeedback.mediumImpact());
    }
  }
}
