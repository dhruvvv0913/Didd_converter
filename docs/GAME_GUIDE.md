# Stormbound Isles: the complete game, where it stands, and what comes next

> Written Dec 10, 2026 for everyone working on the game. Read this first.
> The short rulebook is [GAME_DESIGN_DOCUMENT.md](GAME_DESIGN_DOCUMENT.md); this guide explains the same rules in
> more depth, says **why** each decision was made, what is already built, and what is still to do.

---

## Contents
1. [The big change](#1-the-big-change)
2. [The game in one minute](#2-the-game-in-one-minute)
3. [Complete gameplay](#3-complete-gameplay)
4. [Why the rules are the way they are](#4-why-the-rules-are-the-way-they-are)
5. [What is built today](#5-what-is-built-today)
6. [What is not built yet](#6-what-is-not-built-yet)
7. [Scope and roadmap](#7-scope-and-roadmap)
8. [Open decisions](#8-open-decisions)
9. [For developers](#9-for-developers)
10. [Balance numbers](#10-balance-numbers)
11. [Glossary](#11-glossary)

---

## 1. The big change

On **Dec 9, 2026 the game was redesigned from scratch.** The earlier design (5 factions, a hidden Salvager
traitor, shared defence projects, a collapse track, 7 disaster types, 12 fixed rounds) was too complex to
understand quickly, so it was dropped. **The new design is now the official game.**

What that means for the code:
- The **new game** lives in new folders: `lib/isles` (rules engine) and `lib/isles_ui` (screens). It is what the app
  opens on.
- The **old game** (`lib/core/engine`, `lib/presentation`, `lib/server`) is still in the repo, only because online
  play has not moved to the new rules yet. It is reachable from a small "Old version (online)" link on the home
  screen and **will be deleted** once online play is rebuilt. Please don't build new features on it.
- The BLoC structure from the last pull request is kept: the old screens still use it, and the new table screen
  uses a `Cubit` from `flutter_bloc` too.

---

## 2. The game in one minute

3–4 players settle a small island of 19 hex tiles surrounded by sea. Each tile produces one of 5 resources when
its number is rolled. Players connect corners with **Tunnels**, build **Bunkers** (1 point) on corners, and upgrade
them to **Strongholds** (2 points). **First to 10 points wins.**

Rolling a **7** lets you move the **totem** to any tile and take 1 resource from a rival with a building there.

Every 5 rounds a disaster strikes, always announced one round before:
- a **Flood** swamps the whole coast;
- a **Volcano** erupts on one tile and buries the tiles around it;
- either one **also hits the tile the totem stands on**;
- or, more and more likely as the game goes on, the **Apocalypse** flattens buildings.

Floods and Volcanoes don't destroy anything. They change **what tiles produce** for the next 5 rounds: some tiles
go silent, some produce double. The Apocalypse is the only thing that destroys buildings, and only your **Home**
and your **Strongholds** (which drop back to Bunkers) survive it.

---

## 3. Complete gameplay

### 3.1 The island
- **19 land tiles** in a hexagon: 1 centre tile, a middle ring of 6, and a coast of 12. Sea all around.
- **Terrain and what it produces:**

  | Terrain | Count | Produces |
  |---|---|---|
  | Fields | 4 | Wheat |
  | Forest | 4 | Wood |
  | Fishing grounds | 4 | Fish (**always on the coast**) |
  | Clay pit | 3 | Clay |
  | Quarry | 3 | Stone |
  | Desert | 1 | nothing |

- **Number tokens** on every tile except the Desert: 2, 3, 3, 4, 4, 5, 5, 6, 6, 8, 8, 9, 9, 10, 10, 11, 11, 12. No 7.
  The dots under a number show how often it comes up (6 and 8 most often, shown in red). **A 6 or 8 is never
  next to another 6 or 8.**
- **Corners** (54) hold buildings; **sides** (72) hold Tunnels.
- **9 harbours** sit on coast sides (section 3.8).
- **Each match has an island number (seed).** The same number always gives the same island, harbours and dice.

### 3.2 Resources and costs

| Build | Cost | Points | Limit |
|---|---|---|---|
| Tunnel | 1 Wood + 1 Clay | 0 | 15 per player |
| Bunker | 2 Wood + 1 Clay + 1 Stone | 1 | 5 per player |
| Stronghold (upgrades a Bunker) | 2 Stone + 1 Clay + 1 Wheat + 1 Fish | 2 | 4 per player |

### 3.3 Setup
1. Order is a **snake**: with 4 players, 1-2-3-4 then 4-3-2-1. The player who places first places last.
2. Each placement is **one Bunker plus one free Tunnel touching it**.
3. A starting Bunker needs a free corner with **no building on any neighbouring corner** (the corner rule).
4. Your **first Bunker is your Home** (marked "H"). The Apocalypse can never destroy it.
5. Your **second Bunker gives you 1 of each resource** on the tiles around it, so you start with up to 3 cards.
6. When everyone has placed both, **round 1** starts with player 1.

### 3.4 A turn
A **round** = every player takes one turn. On your turn:
1. **Roll two dice.** Every tile showing that number produces for everyone (not just you):
   - each **Bunker** on its corners gets **1** of its resource;
   - each **Stronghold** gets **2**;
   - all multiplied by the tile's disaster multiplier that round (×0, ×1 or ×2, section 3.9).
   - **A 7 produces nothing.** Instead you must **move the totem** before doing anything else (section 3.12).
2. Then do any of these, in any order, as often as you can afford:
   - **build** a Tunnel, Bunker or Stronghold;
   - send **Expeditions** from your Strongholds (section 3.7);
   - **trade** with the bank, a harbour or another player (section 3.8).
3. **End your turn.**

### 3.5 Building rules
- **Tunnel:** must continue your network: it touches one of your buildings, or one of your Tunnels **through a
  corner that has no rival building on it** (a rival's building blocks your Tunnel from passing through).
- **Bunker:** on a free corner that **touches one of your Tunnels**, with **no building on any neighbouring corner**.
- **Stronghold:** upgrades one of **your own Bunkers** (including your Home, which then stays your Home).

### 3.6 Production example
Tile "Forest 8". Asha has a Bunker on one of its corners and Ben a Stronghold on another. An 8 is rolled:
- normally Asha gets 1 Wood, Ben 2 Wood;
- if a Flood made the forest **Rich** this round (×2), Asha gets 2 and Ben 4;
- if a Volcano **stopped** it this round (×0), nobody gets anything.

### 3.7 Expeditions
- After rolling, **each Stronghold you own can send one Expedition** that turn (2 Strongholds = 2 Expeditions).
- Choose **any resource tile next to that Stronghold**. The Expedition brings back **what the tile makes this
  round**: 1 normally, **2 if the tile is rich (×2), nothing if it is stopped (×0)**.
- It does not need the tile's number to be rolled. It is a Stronghold's guaranteed extra income, and the
  reason a Stronghold is worth more than 2 Bunkers.
- On screen every eligible tile shows "+0", "+1" or "+2" before you choose.

### 3.8 Trading and harbours
- **Bank:** 4 of one resource → 1 of any other.
- **Harbours:** 9 along the coast, evenly spaced, kinds shuffled each match:
  - 4 **general** harbours: **3 → 1** for any resource;
  - 5 **special** harbours, one per resource: **2 → 1** for that resource.
- You use a harbour if **one of your buildings is on either of its 2 corners**. Your best rate is used
  automatically.
- **Disasters never affect harbours.**
- **Player trades:** on your turn, offer any mix of resources to one other player in exchange for any mix of theirs.
  They accept, decline, or send back a counter-offer (a changed trade); you can then accept, decline or counter
  again, up to 3 counters per trade, after which it must be accepted or declined. You can withdraw an offer while
  they decide. Only the player whose turn it is can start offers. (Bots accept or decline counters, but do not send
  their own.)

### 3.9 Disasters (Flood and Volcano)

**Timing.** An event strikes at the start of every 5th round (5, 10, 15, …) and is **announced at the start of
the round before** (4, 9, 14, …). During the warning round the board outlines every tile that will be hit, so
players can prepare (build elsewhere, trade, pick Expedition targets).

**Which event.** The game first rolls for the Apocalypse (section 3.10). If it is not the Apocalypse, Flood and
Volcano are 50/50.

**Where it hits:**
- **Flood:** **all 12 coast tiles** at once, because the sea surrounds the island.
- **Volcano:** erupts on one tile, the **crater**, and hits the crater **plus every land tile touching it** (up to 7
  tiles). All of them are treated the same. Craters are **likelier towards the middle**, like a real volcanic
  island: weight 6 for the centre tile, 3 for each middle-ring tile, 1 for each coast tile. (In practice craters
  land about 17% centre, 50% middle ring, 33% coast.)
- **Plus the totem's tile:** once anyone has rolled a 7, the tile the totem stands on **when the disaster
  strikes** is hit as well, wherever it is (section 3.12). If it is already inside the area, nothing extra happens.
  So a 7 during the warning round can still change the added tile.

**What it does.** Every hit tile follows a **5-round pattern** that multiplies its production, starting the round
it strikes. After 5 rounds the tile is back to normal, just before the next event can arrive.

| Pattern | Round 1 | Round 2 | Round 3 | Round 4 | Round 5 | Total over 5 rounds |
|---|---|---|---|---|---|---|
| **Rich** | ×2 | ×2 | ×1 | ×1 | ×1 | 7 (normal is 5) |
| **Reborn** | ×0 | ×0 | ×2 | ×2 | ×1 | 5, but delayed |
| **Shaken** | ×0 | ×0 | ×1 | ×1 | ×1 | 3 |

**Which pattern each resource gets:**

| Resource | Flood | Volcano | Story |
|---|---|---|---|
| Wheat | Shaken | Reborn | Floods drown crops; volcanic ash makes soil fertile again |
| Wood | Rich | Shaken | Water feeds forests; lava burns them |
| Stone | Shaken | Rich | Floods bury quarries; eruptions throw up new rock |
| Fish | Rich | Shaken | Floods bring fish in; hot water drives them away |
| Clay | Reborn | Shaken | Floods leave fresh clay once the water drains |

Every resource has **one disaster that helps it and one that hurts it**.

**Example.** A Volcano strikes in round 10 on a Fields tile: Wheat is Reborn, so that field makes nothing in rounds
10 and 11, double in rounds 12 and 13, and normal from round 14.

**On screen:** a stopped tile is darkened with "×0", a rich tile has a gold border and "×2", and a strip of 5 small
boxes under the tile shows the pattern with the current round outlined.

### 3.10 The Apocalypse

**How likely.** At each announcement:

| Situation | Chance it is the Apocalypse |
|---|---|
| The first event of the match (round 5) | 0% |
| For each Flood or Volcano since the last Apocalypse | +40% |
| Maximum | 80% |
| The event right after an Apocalypse | 5% (back-to-back is rare) |

Without any Apocalypse yet: round 5 → 0%, round 10 → 40%, round 15 and later → 80%.
The top bar always shows the current chance and when the next announcement comes.

**What it does.** It hits **buildings, not tiles**:
- every **Stronghold drops to a Bunker** and survives (its owner loses 1 point for each);
- every **other Bunker is destroyed** and its corner becomes free again, **except Homes**;
- **Tunnels are not touched**, so you can rebuild quickly on your old network.

Points always come from the buildings you have **now**, so destroyed buildings take their points with them.
**The game continues** after an Apocalypse.

### 3.11 Winning
- You **win the moment you reach 10 points** (Bunker 1, Stronghold 2), on your own build.
- There is no round limit and no end-of-game scoring.

### 3.12 The totem (rolling a 7)

Decided Dec 10, 2026.

- When you roll a **7**, nothing is produced. You **must move the totem** before you build, trade or end your turn.
- Put it on **any land tile** you like, the desert included. It may stay on the same tile.
- Then **take 1 resource at random** from one rival who has a Bunker or Stronghold on a corner of that tile. If
  several rivals are there, **you choose** whom to take from. Rivals with an empty hand can't be picked. If nobody
  can be robbed, the totem just moves.
- The totem **never stops a tile producing.**
- Disasters strike **as usual** (a Flood on the whole coast, a Volcano on its crater by the area-wise odds and the
  tiles around it, section 3.9). The totem **adds one tile**: the tile it stands on when the disaster strikes is
  hit too, with that disaster's pattern. Moving it during the warning round changes which tile is added.
  The Apocalypse ignores the totem.
- Before the first 7 there is no totem on the island, so nothing is added.

**Bots** put the totem where adding that tile to the next disaster will hurt rivals' production most and their own least (rivals'
Strongholds count double), prefer tiles where they can take a resource, and take from the rival with the most
points.

**On screen:** after your 7 every tile lights up ("Totem", or "Totem +1" where you can take a resource); tap one,
and pick a player if more than one could be robbed. The totem is drawn on its tile, and the warning outline
follows it.

---

## 4. Why the rules are the way they are

| Decision | Reason |
|---|---|
| Much simpler than the old design | The old game was too complex to understand quickly |
| A "turn" for disaster timing means a full round | So every player gets the same number of turns between events |
| Floods hit the coast, Volcanoes hit an area | Earlier ideas rolled disaster dice for numbers, but low numbers got hit far more often, and it didn't feel real. Areas feel like real floods and eruptions |
| Patterns last at most 5 rounds | So one disaster's effects never overlap the next one |
| One helping and one hurting disaster per resource | Every disaster is good news for someone; Wood was buffed so it isn't punished by both |
| Announced one round early | Players can react, which makes disasters a planning puzzle rather than pure luck |
| Apocalypse never first, rarely twice in a row, rising chance | Tension builds over the match. The steeper +40% curve was chosen so most games actually see it |
| Home Bunker survives | In simulations each Apocalypse leaves about 2 players with nothing else; without a Home they would be out of the game |
| Strongholds drop instead of dying | Rewards investing in Strongholds |
| Expeditions use the tile's current output | Consistent with the patterns, and disasters matter for Strongholds too |
| Fish only on the coast | Realism, and it ties Fish to Floods (which make them rich) |
| Harbours unaffected by disasters | Keeps the rules simple |
| 19 tiles for 3–4 players | The classic island size; a bigger map for 5–6 players will be an extension |
| Victory points, game continues after Apocalypse | Simple scoring; an Apocalypse is a setback, not an ending |

The map uses the classic 19-hex island layout as a mechanic only. The name, art and look must be our own.

---

## 5. What is built today

### 5.1 Rules engine (`lib/isles`), done
- Every rule in section 3, with all numbers in one file (`lib/isles/rules.dart`).
- Every move is checked before it happens (`validate`) and gives a plain-English reason when refused
  ("You need 1 Clay more.", "Roll the dice first.").
- **Deterministic:** a match = seed + player names + list of moves. Any match can be replayed exactly
  (`Game.replay`), and every move converts to and from JSON. This is what saved games use today, and what online
  play will use.
- A **bot** that can fill any seat: picks good starting spots (dice odds, resource variety, harbours), builds
  toward Strongholds, avoids building Bunkers when an Apocalypse is announced, uses Expeditions, moves the totem
  on a 7, trades with the bank and harbours, and answers trade offers sensibly. (It does not make offers to players yet.)
- A **balance simulator** (`bin/isles_sim.dart`) that plays thousands of bot games and reports game length, win
  rates by seat, event mix, Apocalypse damage, builds, Expeditions and trades.
- **30 tests** for the new game (`test/isles`, `test/isles_ui`), including 80 complete bot games that must finish
  and replay identically. The old game's tests still pass too (189 tests in total).

### 5.2 Pass & play screens (`lib/isles_ui`), done (first version)
- **Home screen:** choose 3 or 4 players; name each seat and set it to **person or bot**; optional island number;
  **Continue** a saved match; "How to play"; link to the old version.
- **Solo against bots** works now: make one seat a person and the rest bots.
- **Hand-over screen:** when the device must go to another person, the screen is covered by "Pass the device to
  Ben" until Ben taps "I am Ben". Hands are hidden between players. Trade offers to another person go through the
  same hand-over, and back again.
- **The board:** tiles with terrain colour, icon, number and odds dots; harbours with their rate; Tunnels and
  buildings in player colours; Home marked "H" (also on a Home Stronghold); legal spots light up when you are
  building; disaster effects (×0, ×2, 5-box pattern strip); the totem; warning outlines (coast or crater, plus
  the totem's tile) and a crater marker before an event.
- **Side panel:** whose turn, dice, your hand with your trade rate per resource, build buttons with cost and the
  reason when you can't build, Expedition button, Trade window (bank/harbour and player offers), End turn, all
  players' points, buildings, card counts and harbours, and a running log.
- **Top bar:** round, the announced event (or when the next announcement comes and the Apocalypse chance), rules.
- **Rules sheet:** built from the rule numbers, so it always matches the code.
- **End screen:** winner, ranking, Play again (same players, new island) or Home.
- **Saving:** the match is saved after every move, in the browser or phone storage, so a refresh doesn't lose it.
- Works on desktop (board + side panel) and phones (board above, panel below).

---

## 6. What is not built yet

- **Online play with the new rules.** The server (`lib/server`) and online session (`lib/data/datasources/net_session.dart`)
  still speak the old game's protocol. Today's "Play online" button is the old game.
- **Final art.** The screens use colours and Material icons as placeholders. `docs/ART_BRIEF.md` still describes
  the old game and must be rewritten for the new pieces (list in GAME_DESIGN_DOCUMENT section 13).
- **Sound** in the new screens (the sound files and player from the old game exist in `assets/sounds` and
  `lib/presentation/ui/sounds.dart`).
- **A tutorial** for the new game.
- **Bots making trade offers** to players.
- **Android build and testing** of the new screens.
- The open game rules in section 8.

---

## 7. Scope and roadmap

### 7.1 In scope for the first full version
- The rules in section 3, plus whatever the open decisions in section 8 add.
- 3–4 players, any seat a bot.
- Pass & play and solo on one device; online with room codes (rebuilt on the new engine).
- Web and Android.
- Our own art.

### 7.2 Planned for later
- A **5–6 player extension** with a bigger island.

### 7.3 Dropped or shelved
- **Dropped:** factions, the hidden Salvager, shared defence projects, the collapse track, the old 7 disasters.
- **Shelved ("not now"):** music, a house-rules panel, an in-game feedback form, server hosting with Docker.

### 7.4 Proposed order of work
1. **Finish the game idea:** settle the open rules (section 8).
2. **Decide how it is played on screen:** for example whether hands stay hidden in pass & play.
3. **Polish solo and pass & play:** sound, a short tutorial, bot trade offers.
4. **Online on the new engine:** the server keeps one `Game` per room, validates and applies each player's move,
   and sends updates. Because the engine is deterministic and moves are JSON, much of the old server's room, timer
   and reconnection code can be reused.
5. **Delete the old game** (engine, screens, simulator and their tests).
6. **Art:** new brief, then replace placeholders.
7. **Android release** and play-tests.

This order is a proposal, not a schedule. Steps 1–2 come first.

---

## 8. Open decisions

1. ~~**What a roll of 7 does.**~~ Decided Dec 10: the totem (section 3.12).
2. **More uses for Wheat and Fish.** Today only the Stronghold needs them.
3. **Should disasters affect Tunnels?**
4. **The 5–6 player map extension.**
5. **How the game is shown on screen**, for example hidden or open hands in pass & play.
6. **First-seat advantage with 3 players** (about 38% wins in bot games since the totem; 33% would be fair).
   Accepted for now.
7. **The final name** of the game.

---

## 9. For developers

### 9.1 Code map

| Path | What it is |
|---|---|
| `lib/isles/rules.dart` | **Every rule number**: costs, limits, terrain, numbers, patterns, event timing, Apocalypse chance, harbours |
| `lib/isles/game.dart` | The engine: island and harbour generation, queries (legal spots, trade rates), `validate`, `apply`, events |
| `lib/isles/actions.dart` | Every move (PlaceBunker, PlaceTunnel, Roll, Expedition, BuildTunnel, BuildBunker, BuildStronghold, BankTrade, OfferTrade, AnswerOffer, CancelOffer, EndTurn), with JSON |
| `lib/isles/geometry.dart` | Hexes (axial coordinates), corners (`Vertex` = 3 hexes) and sides (`Edge` = 2 hexes) |
| `lib/isles/bot.dart` | The bot |
| `lib/isles/rng.dart` | The seeded random number generator |
| `lib/isles_ui/table.dart` | `TableCubit`: the match on one device, bot timing, hand-over logic, saving |
| `lib/isles_ui/board.dart` | The board painter and tap handling |
| `lib/isles_ui/table_screen.dart` | The match screen |
| `lib/isles_ui/start_screen.dart` | The home screen and the `?isles=` test link |
| `lib/isles_ui/rules_sheet.dart`, `look.dart` | Rules sheet; colours, icons and small shared widgets |
| `test/isles/`, `test/isles_ui/` | Tests for the new game |
| `bin/isles_sim.dart` | The balance simulator |
| `docs/GAME_DESIGN_DOCUMENT.md` | The short rulebook |

### 9.2 How the engine works
- `Game(GameConfig(seed: …, names: […]))` builds the island. `game.validate(action)` returns why a move is not
  allowed (or `null`); `game.apply(action)` performs it (and throws if it is not allowed).
- `game.actor` is whose move it is (during setup the snake order; during a pending offer, the player who must
  answer).
- Unlike the old engine, `Game` is **mutable**: `apply` changes it in place and records the move in
  `game.history`. To rebuild a match, use `Game.replay(config, actions)`.
- `lib/isles` is **pure Dart** (no Flutter imports), so the server and the simulator can use it.
- To change a rule number, edit `rules.dart`, run the tests and the simulator.

### 9.3 Commands
```sh
flutter pub get
flutter test test/isles test/isles_ui           # the new game's tests
flutter test                                    # everything
dart run bin/isles_sim.dart --games 1000 --players all   # balance report (3 and 4 players)
flutter run -d chrome                           # play it in the browser
```
- `play.bat` (Windows) rebuilds the web app and serves it at `http://localhost:8080`.
- In the browser, `?isles=hbbb&seed=3&auto=120` opens a match directly: one letter per seat (`h` = person,
  `b` = bot), and bots play the first 120 moves for everyone, handy for testing later rounds.
- Web builds: do a clean build (`flutter clean && flutter build web`); incremental web builds can drop the font
  list.

### 9.4 Conventions
- Keep every rule number in `rules.dart`, and the rules sheet and documents in step with it.
- Every rule change gets a test; the whole-game tests must still finish and replay identically.
- Moves from the UI go through `TableCubit.act`, which validates them; never change `Game` fields from the UI.

---

## 10. Balance numbers

From `bin/isles_sim.dart`, 1,000 bot games each (Dec 10, 2026, with the totem). Bots only trade with the bank, so games between
people will probably be a little faster.

| | 3 players | 4 players |
|---|---|---|
| Rounds to win (median) | 18 | 14 |
| Middle half of games | 14–23 rounds | 12–17 rounds |
| Games with at least one Apocalypse | 70% | 53% |
| Events per game | 3.4 | 2.5 |
| Players left with only their Home, per Apocalypse | 1.6 | 1.8 |
| Wins by seat | 38 / 31 / 32% | 28 / 25 / 24 / 23% |
| Tunnels / Bunkers / Strongholds built per game | 16 / 11 / 11 | 22 / 12 / 13 |
| Resources per Expedition | 1.2 | 1.2 |
| Bank trades made at a harbour | 31% | 44% |
| Totem moves per game (with a steal) | 9.8 (99%) | 9.6 (99.7%) |
| Floods and Volcanoes where the totem added a tile | 71% | 79% |

---

## 11. Glossary

| Word | Meaning |
|---|---|
| Round | Every player takes one turn |
| Corner | Where 3 tiles meet; buildings stand here |
| Side | Where 2 tiles meet; Tunnels run here |
| Home | Your first starting Bunker; never destroyed by the Apocalypse |
| Expedition | A Stronghold's once-per-turn trip to a neighbouring tile for its current output |
| Harbour | A coast side giving a 3:1 or 2:1 trade rate to buildings on its corners |
| Event | A Flood, Volcano or the Apocalypse, every 5 rounds |
| Warning round | The round before an event, when it is announced |
| Pattern | Rich, Reborn or Shaken: a tile's ×0/×1/×2 production over the 5 rounds after a disaster |
| Crater | The tile a Volcano erupts on |
| Totem | Moved by whoever rolls a 7, who robs 1 resource there; Floods and Volcanoes also hit its tile |
| Seed / island number | The number that fixes a match's island, harbours and dice |
