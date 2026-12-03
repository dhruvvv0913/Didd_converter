# Stormbound Isles (working title)

A semi-cooperative trading and survival game for 3–5 players on a disaster-struck island,
built with Flutter. Everyone must keep the island from collapsing, every faction secretly
profits from some disasters, and one player may be a hidden Salvager who wins only if the
island sinks.

The full rules, numbers and plans are in **[docs/GAME_DESIGN_DOCUMENT.md](docs/GAME_DESIGN_DOCUMENT.md)**.

## Layout

```
packages/game_core/   Pure-Dart rules engine: state, rules, bots, player views, replays, tests
tools/simulator/      Bot-only matches for balance and stress testing
apps/client/          Flutter app (M1)
docs/                 Game design document
```

## Requirements

- Flutter 3.47+ (includes Dart 3.13+)

## Common commands

```sh
dart pub get                                  # once, from the repo root

cd packages/game_core
dart test                                     # all rules tests
dart test -p chrome test/core_test.dart       # check determinism when compiled to the web

cd tools/simulator
dart run simulator --games 1000 --players all # balance stats vs the design targets
dart run simulator --games 1 --players 4 --seed 42 --watch   # print one match's log
dart run simulator --replay sim_out/<file>.json              # re-run a saved failure

cd apps/client
flutter run -d chrome                         # play in the browser (solo vs bots or pass & play)
flutter test                                  # controller and screen tests (full matches)
flutter build web                             # static site in build/web
flutter build apk                             # Android (needs the Android SDK licenses accepted)
```

While developing on the web, `?play=4&seed=7&round=5&phase=act` opens a solo match that the
bots have already played up to round 5's Act phase.

## How the engine works

- `Engine.apply(state, action)` is pure: it never changes the state it is given.
- Every random choice comes from a seeded generator stored in the state, so a match is fully
  described by its seed and its list of actions (a `Replay`).
- `PlayerView.of(state, player)` is all a client or bot may see.
- Every tunable number lives in `packages/game_core/lib/src/content/rules.dart`.

## Status

- **M0, rules engine: done.** All 5 factions, 7 disasters, chain reactions, Observatory,
  hidden Salvager, accusations and objectives; 85 tests; 6,000+ simulated matches with no
  crashes or broken invariants.
- **M1, offline Flutter prototype: done.** Solo vs 2–4 bots and pass-and-play on one device;
  hex map with disaster targets, every phase (draft, objective, placement, forecast, trading,
  secret orders, accusations and votes), round reports and a full end-of-game reveal.
- **M2, online play:** next.
