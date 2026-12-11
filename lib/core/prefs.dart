import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class Prefs {
  static final showTips = ValueNotifier<bool>(true);
  static final sound = ValueNotifier<bool>(true);
  static final name = ValueNotifier<String>('');
  static final serverUrl = ValueNotifier<String>('');
  static final savedMatch = ValueNotifier<String>('');
  static final savedMatchLabel = ValueNotifier<String>('');
  static final boardLetters = ValueNotifier<bool>(false);
  static final onlineSeat = ValueNotifier<String>('');
  static final tutorialDone = ValueNotifier<bool>(false);

  /// The unfinished pass & play match of the new game, as JSON (empty when there is none).
  static final islesMatch = ValueNotifier<String>('');

  /// The code of the online room this device last sat in, to rejoin after a refresh.
  static final islesRoom = ValueNotifier<String>('');

  static SharedPreferences? _store;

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
      islesMatch.value = store.getString('islesMatch') ?? islesMatch.value;
      islesRoom.value = store.getString('islesRoom') ?? islesRoom.value;
      showTips.addListener(() => store.setBool('showTips', showTips.value));
      name.addListener(() => store.setString('name', name.value));
      sound.addListener(() => store.setBool('sound', sound.value));
      serverUrl.addListener(() => store.setString('serverUrl', serverUrl.value));
      tutorialDone.addListener(() => store.setBool('tutorialDone', tutorialDone.value));
      boardLetters.addListener(() => store.setBool('boardLetters', boardLetters.value));
      onlineSeat.addListener(() => store.setString('onlineSeat', onlineSeat.value));
      savedMatch.addListener(() => store.setString('savedMatch', savedMatch.value));
      savedMatchLabel.addListener(() => store.setString('savedMatchLabel', savedMatchLabel.value));
      islesMatch.addListener(() => store.setString('islesMatch', islesMatch.value));
      islesRoom.addListener(() => store.setString('islesRoom', islesRoom.value));
    } on Object catch (e) {
      debugPrint('Settings are not saved on this device: $e');
    }
  }

  static String nameOr(String fallback) => name.value.trim().isEmpty ? fallback : name.value.trim();
}
