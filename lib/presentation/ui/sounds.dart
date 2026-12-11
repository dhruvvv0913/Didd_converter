import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:stormbound_client/core/game_core.dart';
import 'package:stormbound_client/core/prefs.dart';
import 'package:stormbound_client/data/datasources/session.dart';

abstract final class SoundFx {
  static bool _enabled = false;
  static final Map<String, AudioPlayer> _players = {};

  static void enable() => _enabled = true;

  static Future<void> play(String name, {double volume = 0.8}) async {
    if (!_enabled || !Prefs.sound.value) return;
    try {
      final player = _players.putIfAbsent(name, () => AudioPlayer()..setReleaseMode(ReleaseMode.stop));
      await player.stop();
      await player.play(AssetSource('sounds/$name.wav'), volume: volume);
    } on Object catch (e) {
      debugPrint('Sound $name failed: $e');
    }
  }

  /// Plays [name] after [seconds].
  static void later(String name, double seconds, {double volume = 0.8}) {
    if (!_enabled) return;
    if (seconds <= 0) {
      unawaited(play(name, volume: volume));
    } else {
      Timer(Duration(milliseconds: (seconds * 1000).round()), () => unawaited(play(name, volume: volume)));
    }
  }

  static AudioPlayer? _loop;
  static String? _loopName;
  static double _loopVolume = 0.4;

  /// Keeps [name] looping quietly underneath everything (while sound is on) until [stopLoop].
  static void loop(String name, {double volume = 0.4}) {
    if (!_enabled) return;
    _loopName = name;
    _loopVolume = volume;
    Prefs.sound.removeListener(_soundChanged);
    Prefs.sound.addListener(_soundChanged);
    _soundChanged();
  }

  static void stopLoop() {
    _loopName = null;
    Prefs.sound.removeListener(_soundChanged);
    _soundChanged();
  }

  static void _soundChanged() {
    unawaited(() async {
      try {
        final name = _loopName;
        if (name == null || !Prefs.sound.value) {
          await _loop?.stop();
          return;
        }
        final player = _loop ??= AudioPlayer();
        await player.setReleaseMode(ReleaseMode.loop);
        await player.play(AssetSource('sounds/$name.wav'), volume: _loopVolume);
      } on Object catch (e) {
        debugPrint('Sound loop failed: $e');
      }
    }());
  }
}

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

  void react() {
    final cue = update();
    if (cue == null) return;
    unawaited(SoundFx.play(cue));
    if (cue == 'turn' || cue == 'strike' || cue == 'vote') {
      unawaited(HapticFeedback.mediumImpact());
    }
  }
}
