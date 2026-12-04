import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Settings remembered between visits on this device. Everything works without them (tests,
/// private browsing): values then last only for the session.
abstract final class Prefs {
  /// Coach tips above the phase panel.
  static final showTips = ValueNotifier<bool>(true);

  /// Sound effects.
  static final sound = ValueNotifier<bool>(true);

  /// The name typed on the home screen ('' = not set yet).
  static final name = ValueNotifier<String>('');

  /// A server address typed by hand (apps only; the web app always uses its own server).
  static final serverUrl = ValueNotifier<String>('');

  /// The offline match in progress (GameController.saveJson), '' if none, and a short label.
  static final savedMatch = ValueNotifier<String>('');
  static final savedMatchLabel = ValueNotifier<String>('');

  /// Write each owner's initial on their buildings, for players who find the colours hard
  /// to tell apart.
  static final boardLetters = ValueNotifier<bool>(false);

  /// The online seat this device holds (SavedSeat.encode), '' if none.
  static final onlineSeat = ValueNotifier<String>('');

  /// The guided tutorial was played to the end at least once.
  static final tutorialDone = ValueNotifier<bool>(false);

  static SharedPreferences? _store;

  /// Reads saved values and saves every later change. Safe to call more than once.
  static Future<void> load() async {
    if (_store != null) return;
    try {
      final store = await SharedPreferences.getInstance();
      _store = store;
      showTips.value = store.getBool('showTips') ?? showTips.value;
      name.value = store.getString('name') ?? name.value;
      sound.value = store.getBool('sound') ?? sound.value;
      serverUrl.value = store.getString('serverUrl') ?? serverUrl.value;
      tutorialDone.value = store.getBool('tutorialDone') ?? tutorialDone.value;
      boardLetters.value = store.getBool('boardLetters') ?? boardLetters.value;
      onlineSeat.value = store.getString('onlineSeat') ?? onlineSeat.value;
      savedMatch.value = store.getString('savedMatch') ?? savedMatch.value;
      savedMatchLabel.value = store.getString('savedMatchLabel') ?? savedMatchLabel.value;
      showTips.addListener(() => store.setBool('showTips', showTips.value));
      name.addListener(() => store.setString('name', name.value));
      sound.addListener(() => store.setBool('sound', sound.value));
      serverUrl.addListener(() => store.setString('serverUrl', serverUrl.value));
      tutorialDone.addListener(() => store.setBool('tutorialDone', tutorialDone.value));
      boardLetters.addListener(() => store.setBool('boardLetters', boardLetters.value));
      onlineSeat.addListener(() => store.setString('onlineSeat', onlineSeat.value));
      savedMatch.addListener(() => store.setString('savedMatch', savedMatch.value));
      savedMatchLabel.addListener(() => store.setString('savedMatchLabel', savedMatchLabel.value));
    } on Object catch (e) {
      debugPrint('Settings are not saved on this device: $e');
    }
  }

  /// The player's name, or [fallback] if they have not typed one.
  static String nameOr(String fallback) => name.value.trim().isEmpty ? fallback : name.value.trim();
}
