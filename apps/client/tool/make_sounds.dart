// Synthesizes the game's sound effects into assets/sounds/*.wav.
//
//   cd apps/client && dart run tool/make_sounds.dart
//
// Everything is generated from sine waves and noise, so there are no third-party sounds and
// no licenses to track. Tweak a recipe below and re-run to change a sound.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const rate = 22050;
final _rng = math.Random(7);

/// A mono buffer of samples in -1..1.
class Buf {
  Buf(double seconds) : s = Float64List((seconds * rate).round());
  final Float64List s;
  int get length => s.length;

  /// Adds a tone from [at] seconds: frequency glides from [f0] to [f1], with a short attack
  /// and an exponential decay of time constant [decay].
  void tone(double at, double dur, double f0, {double? f1, double vol = 0.5, double decay = 0.15, double harmonic = 0.2}) {
    final start = (at * rate).round();
    final n = (dur * rate).round();
    var phase = 0.0;
    for (var i = 0; i < n && start + i < length; i++) {
      final t = i / rate;
      final f = f0 + ((f1 ?? f0) - f0) * (i / n);
      phase += 2 * math.pi * f / rate;
      final env = math.min(1.0, t / 0.008) * math.exp(-t / decay) * (1 - i / n);
      s[start + i] += vol * env * (math.sin(phase) + harmonic * math.sin(2 * phase));
    }
  }

  /// Adds filtered noise: [smooth] near 1 makes it a low rumble, near 0 a hiss.
  void noise(double at, double dur, {double vol = 0.5, double decay = 0.3, double smooth = 0.9}) {
    final start = (at * rate).round();
    final n = (dur * rate).round();
    var last = 0.0;
    for (var i = 0; i < n && start + i < length; i++) {
      final t = i / rate;
      last = smooth * last + (1 - smooth) * (_rng.nextDouble() * 2 - 1);
      final env = math.min(1.0, t / 0.01) * math.exp(-t / decay) * (1 - i / n);
      s[start + i] += vol * env * last * (1 / (1 - smooth + 0.05));
    }
  }

  Uint8List wav() {
    var peak = 0.0;
    for (final v in s) {
      peak = math.max(peak, v.abs());
    }
    final gain = peak > 0.9 ? 0.9 / peak : 1.0;
    final data = ByteData(44 + length * 2);
    void str(int o, String t) {
      for (var i = 0; i < t.length; i++) {
        data.setUint8(o + i, t.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + length * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little) // PCM
      ..setUint16(22, 1, Endian.little) // mono
      ..setUint32(24, rate, Endian.little)
      ..setUint32(28, rate * 2, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, length * 2, Endian.little);
    for (var i = 0; i < length; i++) {
      data.setInt16(44 + i * 2, (s[i] * gain * 32767).round().clamp(-32768, 32767), Endian.little);
    }
    return data.buffer.asUint8List();
  }
}

double note(int semitonesFromA4) => 440 * math.pow(2, semitonesFromA4 / 12).toDouble();

final recipes = <String, Buf Function()>{
  // Your turn: a soft rising two-note chime.
  'turn': () => Buf(0.45)
    ..tone(0, 0.25, note(7), vol: 0.35, decay: 0.12)
    ..tone(0.11, 0.34, note(14), vol: 0.35, decay: 0.16),
  // An offer for you: a quick upward blip.
  'offer': () => Buf(0.16)..tone(0, 0.14, 880, f1: 1320, vol: 0.3, decay: 0.06, harmonic: 0.05),
  // A deal went through or a gift arrived: two bright pings.
  'deal': () => Buf(0.3)
    ..tone(0, 0.15, note(12), vol: 0.3, decay: 0.06)
    ..tone(0.08, 0.2, note(19), vol: 0.3, decay: 0.08),
  // The disaster strikes: low rumble with a falling boom.
  'strike': () => Buf(1.2)
    ..noise(0, 1.2, vol: 0.5, decay: 0.45, smooth: 0.97)
    ..tone(0, 1.0, 90, f1: 40, vol: 0.7, decay: 0.35, harmonic: 0.4),
  // A defense crumbles: a crack and falling debris.
  'crumble': () => Buf(0.7)
    ..noise(0, 0.08, vol: 0.6, decay: 0.03, smooth: 0.2)
    ..noise(0.05, 0.6, vol: 0.35, decay: 0.2, smooth: 0.85)
    ..tone(0.02, 0.5, 300, f1: 120, vol: 0.3, decay: 0.15),
  // A vote is called: two knocks of a gavel.
  'vote': () => Buf(0.45)
    ..noise(0, 0.06, vol: 0.5, decay: 0.02, smooth: 0.6)
    ..tone(0, 0.12, 180, vol: 0.5, decay: 0.04)
    ..noise(0.2, 0.06, vol: 0.5, decay: 0.02, smooth: 0.6)
    ..tone(0.2, 0.12, 180, vol: 0.5, decay: 0.04),
  // Someone is exposed or proven loyal: a dramatic minor stab.
  'reveal': () => Buf(1.0)
    ..tone(0, 0.9, note(-12), vol: 0.3, decay: 0.4)
    ..tone(0, 0.9, note(-9), vol: 0.25, decay: 0.4)
    ..tone(0, 0.9, note(-5), vol: 0.25, decay: 0.4)
    ..noise(0, 0.2, vol: 0.2, decay: 0.08, smooth: 0.5),
  // You won: a rising major arpeggio.
  'win': () => Buf(1.1)
    ..tone(0, 0.3, note(3), vol: 0.3, decay: 0.2)
    ..tone(0.12, 0.3, note(7), vol: 0.3, decay: 0.2)
    ..tone(0.24, 0.3, note(10), vol: 0.3, decay: 0.2)
    ..tone(0.36, 0.7, note(15), vol: 0.35, decay: 0.35),
  // You lost: a slow falling minor line.
  'lose': () => Buf(1.1)
    ..tone(0, 0.35, note(-2), vol: 0.3, decay: 0.25)
    ..tone(0.25, 0.35, note(-5), vol: 0.3, decay: 0.25)
    ..tone(0.5, 0.6, note(-9), vol: 0.3, decay: 0.35),
};

void main() {
  final dir = Directory('assets/sounds')..createSync(recursive: true);
  for (final e in recipes.entries) {
    final file = File('${dir.path}/${e.key}.wav')..writeAsBytesSync(e.value().wav());
    stdout.writeln('${file.path}  ${file.lengthSync()} bytes');
  }
}
