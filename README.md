# Stormbound Isles (working title)

A semi-cooperative trading and survival game for 3–5 players on a disaster-struck island,
built with Flutter. Everyone must keep the island from collapsing, every faction secretly
profits from some disasters, and one player may be a hidden Salvager who wins only if the
island sinks.

The full rules, numbers and plans are in **[docs/GAME_DESIGN_DOCUMENT.md](docs/GAME_DESIGN_DOCUMENT.md)**.

## Layout

```
One Flutter package at the repo root:

lib/core/engine/      Pure-Dart rules engine: state, rules, bots, player views, replays
lib/data/, lib/domain/  Match sessions: offline (GameController) and online (NetSession)
lib/presentation/     Screens and their BLoC state management
lib/server/           Game server: rooms, timers, bots, WebSocket (started by bin/server.dart)
bin/simulator.dart    Bot-only matches for balance and stress testing
test/engine/          Rules tests; the other files in test/ cover the app and the server
tools/play.ps1        What play.bat runs
docs/                 Game design document; ART_BRIEF.md (what every image must show, prompts, file specs)
```

## Requirements

- Flutter 3.47+ (includes Dart 3.13+)

## Common commands

```sh
# everything from the repo root
flutter pub get                               # once
flutter test                                  # all tests: rules, app, server
flutter test test/engine                      # just the rules

dart run bin/simulator.dart --games 1000 --players all # balance stats vs the design targets
dart run bin/simulator.dart --games 1 --players 4 --seed 42 --watch   # print one match's log
dart run bin/simulator.dart --replay sim_out/<file>.json              # re-run a saved failure
dart run bin/simulator.dart --real matches                            # summarize real online matches

flutter run -d chrome                         # play in the browser (solo vs bots or pass & play)
flutter build web                             # static site in build/web
flutter build apk                             # Android (needs the Android SDK licenses accepted)
```

### Game night (Windows, the quick way)

Double-click **`play.bat`** in the repo root. It rebuilds the web app if the code changed,
starts the game server, and prints the addresses to open:

- **On this PC** and **Same Wi-Fi** (`http://<your-PC's-IP>:8080`) for everyone nearby.
- `play.bat -Internet` also prints an `https://….trycloudflare.com` address for friends
  elsewhere. It needs `cloudflared` once: `winget install --id Cloudflare.cloudflared`, or
  put `cloudflared.exe` in `tools\bin\`. The quick-tunnel notes below apply.
- `play.bat -Port 9000` uses another port; `play.bat -Rebuild` forces a fresh web build.

Everyone opens the address, chooses **Play online**, and one person creates a room and shares
its code or join link. Empty seats are filled with bots when the host starts. Allow "dart"
through the Windows firewall the first time it asks. Stop with **Ctrl+C**: rooms in progress
are saved and come back the next time you start. Afterwards,
`dart run bin/simulator.dart --real matches` summarizes the real matches you played.

### Play online on your own network

What `play.bat` does, by hand (on any OS):

```sh
flutter clean && flutter build web            # clean build: incremental web builds can drop assets
dart run bin/server.dart --web build/web
```

Open `http://<your-PC's-IP>:8080` on every phone or laptop on the same Wi-Fi, choose
**Play online**, create a room and share the 4-letter code (or the join link shown in the
lobby). Allow port 8080 through the Windows firewall if other devices can't connect.
The Wi-Fi doesn't need internet access: the app's engine and fonts load from your PC (about
3 MB compressed the first time; browsers then reuse their copy until you rebuild).
Every finished online match is saved as a replay in `matches/` (turn this off
with `--no-save`), so balance can be checked against real games. Rooms in progress are
written to `matches/live_rooms.json` every 10 seconds and when you stop the
server, so if the PC restarts the server (or you close it by mistake), start it again and
everyone's app reconnects into the same matches. `--state FILE` keeps them elsewhere;
`--no-state` turns this off.

### Play with friends over the internet (free options)

Each option makes your server reachable by anyone who has the address, so decide before you
run one. Free tiers change often; check each provider's
pricing page first. (Notes checked December 2026.)

- **Cloudflare quick tunnel (₹0, no account, best for a play-test evening).** Run the server
  as above, then in another terminal:
  `cloudflared tunnel --url http://localhost:8080` (on college or office Wi-Fi that blocks
  UDP, add `--protocol http2`). It prints a random
  `https://….trycloudflare.com` address; send that to your friends. The app connects back
  over `wss://` by itself. The address changes every time, there is no uptime guarantee,
  and Cloudflare says quick tunnels are for testing only. They allow up to 200 requests in
  flight, which is plenty for a few tables. Your PC must stay on for the whole match.
  Tested on 4 December 2026: a full online match with a dropped and restored connection ran
  through a quick tunnel over HTTP/2.
- **Render free web service (Docker, always the same address).** Needs a Dockerfile again:
  the old `apps/server/Dockerfile` was removed with the move to one package (it was never tested). Free
  services sleep after about 15 minutes without traffic. The first visitor then waits for it
  to wake, and a sleep or redeploy drops rooms in progress (the free plan's disk is wiped each time). Free
  bandwidth is small, but one player uses about 1.6 MB per match, so it covers many matches.
- **Fly.io** no longer has a free tier for new accounts, and **Koyeb** now asks for a card hold.

While developing on the web, `?play=4&seed=7&round=5&phase=act` opens a solo match that the
bots have already played up to round 5's Act phase.

## How the engine works

- `Engine.apply(state, action)` is pure: it never changes the state it is given.
- Every random choice comes from a seeded generator stored in the state, so a match is fully
  described by its seed and its list of actions (a `Replay`).
- `PlayerView.of(state, player)` is all a client or bot may see.
- Every tunable number lives in `lib/core/engine/content/rules.dart`.

## Status

- **M0, rules engine: done.** All 5 factions, 7 disasters, chain reactions, Observatory,
  hidden Salvager, accusations and objectives; 85 tests; 6,000+ simulated matches with no
  crashes or broken invariants.
- **M1, offline Flutter prototype: done.** Solo vs 2–4 bots and pass-and-play on one device;
  hex map with disaster targets, every phase (draft, objective, placement, forecast, trading,
  secret orders, accusations and votes), round reports and a full end-of-game reveal.
- **M2, online play: done.** Server with room codes, phase timers, bots in empty or dropped
  seats, automatic reconnection and join links; the app's "Play online" mode.
- **M3, play-testing: in progress.** Done so far:
  - table chat and whispers;
  - coach tips and an Advisor that suggests orders;
  - a guided tutorial match;
  - public evidence on player cards, in the Accuse dialog and in the vote prompt;
  - online updates that send only new log lines;
  - saved replays of real matches, summarized by `simulator --real`;
  - free-hosting notes (above), with a quick tunnel tested end to end;
  - online **Play again** at the same table;
  - sound effects (in `assets/sounds/`) and vibration on phones;
  - the map flashes tiles a strike just hurt;
  - settings remembered on the device (name, tips, sound, tutorial progress);
  - a bigger-panel toggle on phones;
  - server limits on message size, message rate and rooms per connection;
  - a protocol version check, so an outdated app is told to reload;
  - no service worker, so players never get a stale copy of the web app;
  - end-of-match highlights (darkest round, island defender, busiest trader);
  - online play keeps reconnecting through a phone's sleep (about 20 minutes), reconnects as
    soon as the app is back on screen, and takes the seat back after a reload;
  - the Back button asks before leaving an online match;
  - LAN play without internet, and the web app gzipped (about 3 MB instead of 8.5 MB);
  - live rooms survive a server restart (players' apps reconnect into the same match);
  - a **Suggest** button for trading, and a storehouse card with a one-tap Market trade when
    your hand is over the limit;
  - bots that sell their late-game surplus instead of discarding it, and never spend what
    their open offers promised (no refused moves in simulation).

  Next: real play-tests with friends.
