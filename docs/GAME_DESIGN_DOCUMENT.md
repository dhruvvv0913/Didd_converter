# Stormbound Isles: Game Design Document

> **Working title** (the final name is still to be decided) · Version 1.0 of this document · Dec 2026
> This one document holds **everything**: the rules, every number, the content and the technical plan.
> All numbers are **starting values**. Section 14 explains how the simulator will tune them.

---

## Contents
1. [Overview](#1-overview)
2. [How you win](#2-how-you-win)
3. [The island (map)](#3-the-island-map)
4. [Resources](#4-resources)
5. [Buildings and costs](#5-buildings-and-costs)
6. [Shared projects (defenses)](#6-shared-projects-defenses)
7. [Factions](#7-factions)
8. [The hidden Salvager](#8-the-hidden-salvager)
9. [Disasters](#9-disasters)
10. [Setup](#10-setup)
11. [The round, step by step](#11-the-round-step-by-step)
12. [Scoring](#12-scoring)
13. [Edge cases and clarifications](#13-edge-cases-and-clarifications)
14. [Balance targets](#14-balance-targets)
15. [Game modes, retention and monetization](#15-game-modes-retention-and-monetization)
16. [Technical plan (Flutter)](#16-technical-plan-flutter)
17. [Roadmap](#17-roadmap)
18. [Glossary](#18-glossary)
19. [Open decisions](#19-open-decisions)

---

## 1. Overview

| | |
|---|---|
| **Genre** | A semi-cooperative game of survival, trading and hidden roles |
| **Players** | **3–5** (bots fill empty seats; a game never needs 5 humans) |
| **Match length** | about **35 minutes** on standard timers (Quick about 27, Relaxed about 50) |
| **Platform** | Flutter: Android and the web first, iOS later |
| **Rounds** | **12 rounds** in **3 eras** (16 or 20 in a long match, a play-test option; section 9.1) |

**Pitch:** *Everyone must keep the island from collapsing. Everyone also wants a disaster, just the right one, aimed at someone else. And one of you might secretly want the whole island to sink.*

**Core tensions:**
1. **Save the island vs. get rich.** Resources given to shared defenses aren't spent on your own buildings.
2. **Disasters help some factions.** Each faction profits from certain disasters, so some players quietly hope a defense goes unbuilt.
3. **The hidden Salvager.** There might be a traitor who wins only if the island collapses, or there might not be one at all.

---

## 2. How you win

The game ends in one of two ways.

### A) The island survives (Collapse never reaches the limit by the end of round 12)
- The **Islander** with the most **Legacy points** wins (see section 12).
- **The Salvager cannot win this way**, even with the highest score.

### B) The island collapses (the Collapse Track reaches the limit, at any moment)
The game ends **immediately**.
- If a **Salvager exists and has not been exposed**, **the Salvager wins alone**. Nobody else wins.
- If there is **no Salvager**, or the Salvager **was exposed**, the player with the **most Honor** wins. An exposed Salvager is excluded.

### Tiebreakers
| Situation | Tiebreak order |
|---|---|
| Tied on Legacy | most Honor → most buildings → most resources in hand → shared win |
| Tied on Honor | most Legacy → most buildings → shared win |

### Collapse limit by player count
| Players | Collapse limit |
|---|---|
| 3 | **14** (15 until December 2026) |
| 4 | **12** |
| 5 | **9** |

Long matches (16 or 20 rounds) add 1: 15 / 13 / 10. Each match keeps its own limit in its settings, so replays of older matches still use the limit they were played with.

*Why the limit is lower with more players:* more players produce more resources to defend with, so the island must be more fragile to keep the pressure the same. These numbers were tuned with the simulator (section 14.1); the first draft's 13 / 12 / 11 made 3-player games collapse 41% of the time and 5-player games only 8%.

---

## 3. The island (map)

### 3.1 Grid
- **Hex tiles** in axial coordinates. They're drawn with **organic, irregular coastlines** so the game doesn't look like Catan.
- The island is **generated from a seed** for each match, and is surrounded by **sea tiles**.
- A **coastal tile** is any land tile next to sea or Shallows.

### 3.2 Terrain
| Terrain | Produces | Notes |
|---|---|---|
| 🌲 **Forest** | Timber | Can burn in a Wildfire, then becomes Ashland |
| 🌾 **Fields** | Grain | |
| ⛰️ **Hills** | Stone | |
| 🏔️ **Mountains** | Coal | Deepminers also dig +1 Stone |
| 🏖️ **Beach** | Fish | Always coastal |
| 🌋 **Volcano** | nothing | Exactly 1, near the centre; nothing can be built on it |
| ⬛ **Obsidian Field** | Obsidian | Created by cooled lava |
| 🟫 **Ashland** | Grain | Created when a Forest burns; permanent |
| 💧 **Shallows** | nothing (except to Mariners) | Created when a land tile sinks; counts as sea |

### 3.3 Island size and terrain mix
| Players | Land tiles | Volcano | Forest | Fields | Hills | Mountains | Beach |
|---|---|---|---|---|---|---|---|
| 3 | 19 | 1 | 4 | 4 | 4 | 3 | 3 |
| 4 | 25 | 1 | 5 | 5 | 5 | 4 | 5 |
| 5 | 31 | 1 | 7 | 6 | 6 | 5 | 6 |

### 3.4 Generation rules
1. The Volcano sits within 1 tile of the island's centre.
2. Beaches go only on coastal positions.
3. At least 2 Mountains sit within 2 tiles of the Volcano.
4. **Fairness check:** every possible starting area must have at least 3 different resource types within 2 tiles. If not, the island is regenerated with the next seed.

### 3.5 Tile states
| State | Meaning |
|---|---|
| **Cracked** | Shaken by an Earthquake. Sinks **first** in the next Flood. |
| **Smoldering** | Burned, or covered by lava, this round. Produces nothing next round. |
| **Ruined** | Its building was destroyed. The tile is empty and anyone can claim it. |

---

## 4. Resources

### 4.1 Basic resources (count toward your storage limit)
🪵 **Timber** · 🪨 **Stone** · 🌾 **Grain** · 🐟 **Fish** · ⛏️ **Coal**
- **Food** means Grain or Fish, whichever you prefer.

### 4.2 Special items (don't count toward storage)
| Item | Source | Use |
|---|---|---|
| ⬛ **Obsidian** | Obsidian Fields, Ashborn powers | Citadels, top-level defenses. Worth 2 Honor when contributed. |
| 💊 **Cure** | Healers brew them | Removes the Plague from a player |

### 4.3 Scores (not resources, and can't be traded)
- 🏅 **Honor**: earned by helping the island. It decides the winner if the island collapses with no Salvager.
- 🏛️ **Legacy**: final score if the island survives.

### 4.4 Storage limit
- You can hold **12 basic resources** at the end of a round (**18 with a Warehouse**).
- Anything over the limit is discarded at **Upkeep**, most plentiful types first. *(Build note: the engine currently makes this choice automatically; a "choose what to discard" screen can come later.)*

### 4.5 The Market (trading with the bank)
| Trade | Rate |
|---|---|
| Any basic → any basic | **3 : 1** |
| Sell Obsidian | 1 Obsidian → **2** basic of your choice |
| Buy Obsidian or Cures | **Not possible** |

You can use the Market only during the **Negotiate** phase. It has unlimited supply. **Market trades are private** (only player-to-player trades are announced).

### 4.6 What other players can see
| Public | Hidden |
|---|---|
| How many basic resources each player holds | **Which** types they hold |
| Obsidian and Cure counts | Secret objective |
| All buildings, Honor, infections | Loyalty (Islander or Salvager) |
| **Every completed trade between players, including its contents** | Whispers in chat, forecasts that were shared privately, Market trades |
| Every pledge to a project, and who made it | The **true** strength of a project (until its disaster strikes) |

---

## 5. Buildings and costs

### 5.1 Main buildings (one per tile; each upgrade replaces the level below)
| Building | Cost | Production | Legacy | Food at Feeding | Placement |
|---|---|---|---|---|---|
| **Outpost** | 1 🪵 + 1 🌾 | 1 | **1** | 0 | An empty land tile **next to a tile you own** |
| **Settlement** (upgrade) | 2 🪨 + 1 🪵 + 1 🐟 | 2 | **2** | 1 | On your Outpost |
| **Citadel** (upgrade) | 2 🪨 + 2 ⛏️ + 1 ⬛ | 3 | **4** | 2 | On your Settlement |

- **Production** means that many units of the tile's resource each round. Obsidian Fields are the exception: Outpost 1, Settlement 1, Citadel 2.
- **Citadels ignore damage of one level** from any disaster (quakes, fire, cyclones). They're still destroyed if their tile sinks or is covered by lava.

### 5.2 Damage levels
| Damage | Effect |
|---|---|
| **Downgrade** (1 level) | Citadel → Settlement → Outpost → destroyed |
| **Destroy** | The building is removed and the tile becomes Ruined |

### 5.3 Improvements (one of each per player, built on a tile you own)
| Improvement | Cost | Effect | Legacy |
|---|---|---|---|
| **Warehouse** | 2 🪵 + 1 🪨 | Storage limit 12 → **18** | 0 |
| **Weather Tower** *(Stormcallers only)* | 1 🪵 + 2 🪨 + 1 ⛏️ | Steer cyclones **2 lanes** instead of 1 | 0 |

An improvement is **lost** if the building on its tile is destroyed.

### 5.4 The Observatory (unique landmark: only one can exist)
| Cost | Effect | Legacy |
|---|---|---|
| 2 🪨 + 2 ⛏️ + 1 🪵 | Its owner **privately sees the next 2 disaster cards**, including whether they're Ominous | **+2** while owned |

- It's built on a tile you own that already has a Settlement or Citadel.
- If that tile's building is destroyed or the tile sinks, the Observatory is lost, and **anyone** can build it again.
- The owner can:
  - **Proclaim** the forecast: it's shown publicly with a ✅ *verified* badge, and costs nothing.
  - **Sell** it as a trade: the trade itself is public, but only the buyer sees the forecast.
  - **Whisper** about it in chat, which is **unverified**. Lying is allowed.

---

## 6. Shared projects (defenses)

- There are **seven shared projects, one for each disaster type.** Each has **level 1 and level 2.**
- Any player can contribute **any amount** of the listed resources during the **Act** phase.
- Progress carries over between rounds. A level is complete when its full cost has been paid; anything beyond level 2, or of a type the next level doesn't need, is refunded to whoever paid it. Contributions resolve in this round's seat order (section 11.4).
- **Contributions are hidden until the end of Act**, then revealed together. Nobody knows whether others will pay their share.

| Project | Protects against | Level 1 cost | Level 2 cost (in addition) | Special |
|---|---|---|---|---|
| 🧱 **Sea Wall** | Flood | 3 🪨 + 1 🪵 | 4 🪨 + 2 ⛏️ | **Level 2 also stops the Tide Rise** |
| 🔥 **Lava Channels** | Volcano | 2 🪨 + 2 ⛏️ | 3 🪨 + 2 ⛏️ + 1 ⬛ | Level 1+ stops lava flowing a second round |
| 🏚️ **Storm Shelters** | Cyclone | 3 🪵 + 1 🪨 | 3 🪵 + 3 🪨 | |
| 🌲 **Firebreaks** | Wildfire | 2 🪵 + 2 🪨 | 2 🪨 + 2 ⛏️ + 2 🌾 | |
| 🏥 **Hospital** | Plague | 2 🌾 + 2 🐟 | 3 🌾 + 3 🐟 | Level 1+: any player can cure themselves for **3 Food** |
| 🌾 **Granary** | Drought | 2 🪵 + 2 🌾 | 2 🪨 + 4 🌾 | |
| 🏗️ **Deep Foundations** | Earthquake | 3 🪨 + 1 ⛏️ | 3 🪨 + 3 ⛏️ | |

**How defenses work:** each completed level reduces the **Effective Severity** of its disaster by 1 (section 9.2).

### 6.1 The Rite of Restoration
- **Cost:** 2 🌾 + 2 🪵 + 1 🪨
- **Effect:** Collapse **−1**, and you gain **+5 Honor**
- **Limit:** **once per round for the whole island.** If several players order it, only the first in this round's seat order performs it; the others keep their resources. Collapse can't go below 0.
- *Why island-wide:* when every player could restore every round, 5-player games almost never collapsed (simulator: 8%), because restoration capacity grew with the player count while disasters didn't.

### 6.2 Earning Honor
| Action | Honor |
|---|---|
| Contributing to a project | **+1 per basic resource**, **+2 per Obsidian** |
| Being the top contributor when a level completes (ties: all tied players) | **+2** |
| Rite of Restoration | **+5** |
| **Aid**: giving resources to a player who **lost or had a building downgraded in the last disaster** | +1 per resource, **max 4 Honor per round** |
| Being wrongly accused (section 8.4) | **+3** |
| Making a wrong accusation that passes the vote | **−3** |
| Making an accusation that fails the vote | **−1** |

Honor never goes below 0.

---

## 7. Factions

There are **five factions**, and each player has a different one (all five are used in a 5-player game). Each faction has:
- a **Thrive** disaster that benefits it
- a **Fear** disaster that harms it
- a **passive** ability that always applies
- an **active** ability usable **once per era**, so 3 times per game
- a public **faction goal** worth +3 Legacy

### 7.0 The universal Fear rule
When **your Feared disaster** strikes with an Effective Severity (E) of at least 1:
1. You **discard E basic resources** (or as many as you have), most plentiful types first.
2. Any of your buildings that it damages take **one extra level** of damage.

---

### ⛏️ 7.1 Deepminers
| | |
|---|---|
| **Starting bonus** | +2 ⛏️ |
| **Passive: Rich Veins** | Each of your buildings on Mountains also produces **+1 🪨**. (Until December 2026 they also sold Coal at the Market 2 : 1; see section 19.) |
| **Thrive: Earthquake** | Your buildings **aren't damaged** by quakes. Gain **+2 ⛏️ for each quaked tile** that you own or that's next to one you own (max +6 per quake). |
| **Fear** | 🌊 Flood |
| **Active: Tunnel** | Build an Outpost on **any Mountain tile**, even one not next to your land (normal cost) |
| **Goal (+3)** | Own **3 or more** buildings on **Mountains or Hills** at the end of the game |

### 🩺 7.2 Healers
| | |
|---|---|
| **Starting bonus** | +1 🌾, +1 🐟, +1 💊 |
| **Passive: Remedy** | **Immune to the Plague.** In the Act phase you can **Brew**: 1 🌾 + 1 🐟 → 1 💊 (max 2 per round) |
| **Thrive: Plague** | When the Plague strikes, gain **E free Cures** |
| **Fear** | 🌋 Volcano |
| **Active: Quarantine** | Choose a player. They **can't trade** this round, and can't spread or catch the Plague. |
| **Goal (+3)** | **2 or more infections** cured with Cures **you brewed**, used by anyone (the game tracks where each Cure came from) |

### ⚓ 7.3 Mariners
| | |
|---|---|
| **Starting bonus** | +2 🐟 |
| **Passive: Sea Lanes** | You may build Outposts on **coastal tiles up to 2 tiles away** from one of your buildings (not only next to your land). **Fishing Grounds:** each Shallows tile next to your land gives you +1 🐟 per round (max 2). |
| **Thrive: Flood** | When your tiles sink, your buildings **survive as Stilt Villages**: the tile becomes Shallows, but your building stays, produces 🐟 at its level, and still scores Legacy. You also gain **+E 🐟**. |
| **Fear** | 🌀 Cyclone |
| **Active: Smuggle** | Make one trade this round that **ignores Cyclone trade locks and Quarantine** and **can't spread the Plague** |
| **Goal (+3)** | Control **6 or more** coastal tiles or Stilt Villages at the end of the game (on small islands almost every tile is coastal, so 4 was met 82–94% of the time) |

### 🌀 7.4 Stormcallers
| | |
|---|---|
| **Starting bonus** | +1 🪵, +1 🪨 |
| **Passive: Storm Sight** | You see any **Cyclone** among the next 2 disaster cards, as if you owned the Observatory, but only for Cyclones |
| **Thrive: Cyclone** | **Steer:** when a Cyclone is revealed, move its path **1 lane** left or right (2 lanes with a Weather Tower). Gain **+E basic resources** (the ones you hold fewest of). |
| **Fear** | 🔥 Wildfire |
| **Active: Gust** | During Forecast, **swap one tile** on a Flood, Wildfire or Earthquake target list with a neighbouring tile that could also be hit |
| **Goal (+3)** | Cyclones damage **2 or more buildings belonging to other players** during the game |

### 🔥 7.5 Ashborn
| | |
|---|---|
| **Starting bonus** | +2 🪵 |
| **Passive: Fire-born** | Your **Obsidian Fields produce +1**. Outposts on Ruined, Ashland or Obsidian tiles cost only **1 🪵**. |
| **Thrive: Wildfire and Volcano** | Your buildings are **immune** to fire and lava. When lava reaches your tile, it becomes an **Obsidian Field that stays yours.** Gain **+1 ⬛** whenever the Volcano erupts (E ≥ 1). |
| **Fear** | 🏜️ Drought |
| **Active: Controlled Burn** | Burn one Forest tile that you own or that's next to your land. It becomes Ashland now, without damaging buildings or smoldering, and **can never catch fire again.** |
| **Goal (+3)** | Own **3 or more** Ashland or Obsidian Field tiles at the end of the game |

---

## 8. The hidden Salvager

### 8.1 Loyalty cards
At setup, every player secretly gets a **Loyalty card**: **Islander** or **Salvager**. There is **at most one** Salvager, and **sometimes none:**

| Players | Chance a Salvager exists |
|---|---|
| 3 | 50% |
| 4 | 70% |
| 5 | 85% |

The Salvager still plays their faction normally, with all its powers.

### 8.2 How the Salvager wins
- **Only one way:** the island **collapses** while the Salvager is **unexposed**. Then **the Salvager alone wins.**
- If the island survives, **the Salvager loses**, whatever their score.

### 8.3 The Salvager's secret powers
| Power | Uses | Effect |
|---|---|---|
| **Scavenge** | always | Whenever a disaster destroys or downgrades **another player's** building, you secretly gain **1 basic resource** (the type you hold fewest of; max 3 per disaster). Your **hand count still visibly rises**, which gives observant players a clue. |
| **Omen** | once per era (with 3 players, not in the Calm era: 2 per game) | During Act, secretly **add +1 Severity** to this round's disaster. At the Strike everyone sees *"Dark omens strengthen the disaster…"*, the same message natural Ominous cards show, so it **doesn't prove** a Salvager exists. |
| **Rotten Pledge** | once per game | One of your contributions **looks real** (you get the Honor, and the project shows it as *pledged*) but **adds nothing.** The project's **real strength is revealed only when its disaster strikes**: *"The Sea Wall crumbled — it was built with rotten stone!"* |

**What the board shows:** projects display **pledged** progress. Their true strength is checked at the Strike. When a project **crumbles**, its pledged level drops to its true level (the fake part is gone), and it is marked *crumbled*. Every project keeps a public record of **how much each player has ever pledged to it**: that record is the main evidence for an accusation.

### 8.4 Accusations
- **When:** during **Negotiate**.
- **Limits:** each player may accuse **once per game**, and there can be **one accusation per round.**
- **Vote:** 15 seconds. Everyone except the accused votes Yes or No; not voting counts as No.
- **It passes if** more than half the voters say Yes:

| Players | Voters | Yes votes needed |
|---|---|---|
| 3 | 2 | 2 |
| 4 | 3 | 2 |
| 5 | 4 | 3 |

| Result | What happens |
|---|---|
| Passes, and the accused **is the Salvager** | **Exposed.** They lose all Salvager powers, their Honor drops to 0, and **they can no longer win**. They keep playing, or can hand their seat to a bot. |
| Passes, and the accused **is an Islander** | Their loyalty is revealed (they're marked *cleared*). Accuser **−3 Honor**, accused **+3 Honor**. |
| Fails | Nothing is revealed. Accuser **−1 Honor**. |

Votes are **public**, and the accuser automatically votes Yes.

**Evidence the app shows** (the same on every phone, built only from public facts by `publicEvidence` in `game_core`). Each player's card, the Accuse dialog and the vote prompt list:
- pledges to a project that later **crumbled** (the strongest clue, and the one bots vote on);
- total pledged to defenses compared with the table's average (well below looks suspicious, well above looks loyal);
- buildings of other players hit by a Cyclone this player steered;
- *Exposed* or *Proven loyal*, once known.

---

## 9. Disasters

### 9.1 The disaster deck
- Each of the **7 types** has **3 cards**, at Severity **S1, S2 and S3** (21 cards in total).
- The cards are split into three piles by Severity and shuffled with the match seed.
- At the start of the game, **2 random cards** from the S2 and S3 piles are secretly marked **Ominous** (+1 Severity, revealed at the Strike).
- **3 players: only relevant disasters** (adopted 4 December 2026 at the designers' request).
  - After the faction draft, the deck holds only the disasters that a faction in play **profits from or fears**. Any three factions touch 4–6 of the 7 types.
  - A pile with fewer than 7 types uses each type once before repeating any, and never deals the same disaster twice in a row.
  - Defenses against disasters that can't strike can't be pledged to and are hidden, so they give no Honor. The **Sea Wall always counts**, because its level 2 stops the Tide Rise.
  - Every disaster now matters to someone at the table, and every faction keeps its Fear.
  - It's a match setting (`GameConfig.relevantDisasters`, on by default for 3 players, off for 4–5), saved in each replay. Matches saved before it existed replay with the full deck.
  - Simulator results are in section 19.

| Era | Rounds | Disasters |
|---|---|---|
| 🌤️ **Calm** | 1–3 | Only in **round 3**: 1 card from the S1 pile |
| ⛈️ **Unrest** | 4–8 | **Every round**: 1 card from the S2 pile (5 of the 7) |
| 🌊 **Great Tide** | 9–12 | **Every round**: 1 card from the S3 pile (4 of the 7), **plus the Tide Rise** |

**Tide Rise:** in every Great Tide round, after the disaster, **Collapse +1**, unless the Sea Wall is at **level 2**.

**Long matches (16 or 20 rounds; play-test option chosen when creating a match, December 2026).**
- The Calm stays rounds 1–3. The Unrest gets 5/9 of the remaining rounds, and the Great Tide the rest:

  | Length | Calm | Unrest | Great Tide |
  |---|---|---|---|
  | 12 | 1–3 | 4–8 | 9–12 |
  | 16 | 1–3 | 4–10 | 11–16 |
  | 20 | 1–3 | 4–12 | 13–20 |

- Piles repeat as in the 3-player relevant-disasters rule when an era needs more than 7 cards.
- **Escalation:** after round 12, the disaster of every **even** round gets **+1 Severity**.
- The Collapse limit is 1 higher (section 2).
- Without escalation, longer matches get *safer*: by round 12 the defenses are complete, so even S3 disasters barely hurt. The simulator measured collapses falling to 5–8% at 20 rounds. +1 in *every* round overshoots, to 42–100% collapses (section 19).

### 9.2 Severity
```
S (shown on the card)  +1 if the card is Ominous  +1 if the Salvager used Omen  +combo bonuses
E (Effective Severity) = max(0, S − level of the matching defense)
Collapse increases by E.   All effects scale with E.   If E = 0, the disaster fizzles.
```
Faction **Thrive** bonuses also scale with E. A faction that profits from a disaster therefore wants **its defense left unbuilt.**

### 9.3 Target lists (revealed at Forecast)
For tile-based disasters, the Forecast shows an **ordered list of target tiles**, longer than needed. At the Strike, **the first E tiles on the list are hit.** Everyone can see exactly which tiles are at risk and pay to protect them.

### 9.4 The seven disasters

#### 🌊 Flood (defense: Sea Wall · Thrives: Mariners · Fears: Deepminers)
- **Targets:** coastal land tiles (not the Volcano). **Cracked** tiles come first, then a random order from the seed.
- **Effect:** the first **E** tiles **sink** and become Shallows. Their buildings are **destroyed** (Mariners' become Stilt Villages).
- **Silt:** any Fields tile next to a newly sunk tile produces **double** next round.

#### 🌋 Volcano (defense: Lava Channels · Thrives: Ashborn · Fears: Healers)
- **Targets:** a lava path from the Volcano outward, ordered by the seed.
- **Effect:** the first **E** tiles are covered by lava: their buildings are **destroyed** (Ashborn: see their Thrive) and the tiles become **Obsidian Fields** at once, smoldering (no production) next round. Anyone can claim them.
- **Still flowing:** in the **next** round's Strike, lava spreads to **1 more** tile on the list, unless Lava Channels are at level 1 or higher. This doesn't add Collapse.

#### 🌀 Cyclone (defense: Storm Shelters · Thrives: Stormcallers · Fears: Mariners)
- **Path:** a straight hex line from a random sea edge, shown at Forecast. Stormcallers may steer it before Negotiate.
- **Effect:** the first **2 × E** land tiles (or Stilt Villages) on the path are hit. Each building there is **downgraded** one level.
- **Trade lock:** players with any building in the **danger zone** (the first 2 × S tiles of the shown path) **can't trade** (with players or the Market) this round. Mariners can still Smuggle.

#### 🔥 Wildfire (defense: Firebreaks · Thrives: Ashborn · Fears: Stormcallers)
- **Targets:** a starting Forest, then spreading to connected Forests, then to next-door Fields (order set by the seed).
- **Effect:** the first **E** tiles burn. Buildings are **downgraded** one level, and the tiles **smolder** (produce nothing next round). Burned **Forests become Ashland** permanently.

#### 🦠 Plague (defense: Hospital · Thrives: Healers · Fears: none)
- **Effect:** **E** players become **Infected**, starting with whoever made the **most trades this round and last round** (ties broken by the seed). Healers and already-infected players are skipped.
- **Infected:** your production is **−2 per round** (min 0).
- **Spreading:** any trade between an infected and a healthy player **infects the healthy one.** Infection is **public**.
- **Ending it:** use a 💊 Cure in Act, pay 3 Food if the Hospital is level 1 or higher, or wait for the **end of the era**, which clears every infection.

#### 🏜️ Drought (defense: Granary · Thrives: none · Fears: Ashborn)
- **Effect:** for the next **E rounds**, everyone's **Grain and Fish production is halved** (round down, per player).

#### ⚡ Earthquake (defense: Deep Foundations · Thrives: Deepminers · Fears: none)
- **Targets:** random land tiles chosen by the seed.
- **Effect:** the first **E** tiles quake. Buildings are **downgraded** one level. Coastal tiles that quake become **Cracked**.

### 9.5 Chain reactions (checked at the Strike)
| If… | then… |
|---|---|
| the **previous** round had an **Earthquake** and this round is a **Flood** | E **+1** |
| the **previous** round had an **Earthquake** and this round is a **Volcano** | E **+1** |
| a **Drought is active** and this round is a **Wildfire** | the fire burns **twice as many** tiles (Collapse is still +E) |
| the **previous** round had a **Wildfire** and this round is a **Cyclone** | every **Forest** on the cyclone path also **burns** |
| the **previous** round had a **Flood** and this round is the **Plague** | E **+1** |

### 9.6 Expected pressure (for the simulator)
With **no defenses**, Collapse would rise by roughly **30** over a game. The players must remove most of that through defenses and Restoration to survive (limit 9–15). Random bots that never defend collapse the island in **100%** of games.

---

## 10. Setup

| Step | What happens | Timer |
|---|---|---|
| 1 | **Lobby:** 3–5 seats. Empty seats become bots. Solo play (1 human + bots) is allowed. | — |
| 2 | The island is generated from the match seed | — |
| 3 | **Faction draft:** random order, each player picks one of the remaining factions | 20 s each |
| 4 | **Secret objective:** you're dealt 2 and keep 1 | 20 s, all at once |
| 5 | **Loyalty cards** are dealt secretly | — |
| 6 | **Placement:** in snake order (1→N, then N→1). First round: place a **Settlement** on any land tile (not the Volcano) **at least 2 tiles away** from other players. Second round: an **Outpost** next to your Settlement. | 20 s each |
| 7 | **Starting resources:** 2 🪵, 2 🪨, 2 🌾, 1 🐟, 1 ⛏️, plus your faction bonus | — |

Collapse starts at **0**.

---

## 11. The round, step by step

```
1 FORECAST ─► 2 PRODUCE ─► 3 NEGOTIATE ─► 4 ACT ─► 5 STRIKE ─► 6 UPKEEP
```

### 1. 🔭 Forecast (10 s, plus 15 s if a Cyclone needs steering)
- This round's disaster card is revealed: its **type, Severity and target list or path** (none in rounds 1–2).
- Ominous status is **not** shown, except to the Observatory owner.
- The **Observatory** owner privately sees the next 2 cards.
- **Stormcallers** steer any Cyclone, and can use **Gust**.

### 2. 🌾 Produce (automatic)
In this order:
1. Each tile with a building produces according to its level and terrain.
2. Faction and silt bonuses are added.
3. **Drought** halves Grain and Fish (round down).
4. **Plague** takes −2 from the total (min 0).

### 3. 🤝 Negotiate (75 s; ends early when everyone presses **Ready**)
- **Trading between players:** propose, counter, accept. You can trade basic resources, Obsidian, Cures and forecast sales. Gifts are allowed.
- **Every completed trade is announced publicly with its contents.** Only the chat whispers before it stay private.
- You can use the **Market** (section 4.5).
- **Chat:** a public channel plus private whispers.
- **Accusations** (section 8.4).
- Cyclone **trade locks** and **Quarantine** apply.

### 4. 🏗️ Act (60 s, simultaneous and hidden)
Each player **secretly queues** actions. You can't trade during Act, so your hand can't change mid-phase. Queued actions are checked against what you hold.
- Build, upgrade, or build an improvement or the Observatory
- Contribute to projects
- Rite of Restoration
- Use a Cure, or Brew (Healers)
- Faction active abilities
- Salvager secret actions

**Order of resolution** when Act ends. Within each step, players resolve in **seat order starting with a different player each round** (round 1 starts with seat 1, round 2 with seat 2, and so on).
1. Cures are used.
2. Contributions and Restoration (pledges revealed together).
3. Upgrades and improvements, then new Outposts, then the Observatory. If several players claim the same tile, the player with **lower Legacy** (measured before any builds this round) gets it, ties broken by the seed; the others pay nothing. New Outposts must be next to land you owned **at the start of Act**.
4. Faction abilities and the Salvager's secret actions.

### 5. 💥 Strike (animation of about 10 s)
1. E is calculated (Ominous cards, Omen, combos, defenses, any Rotten Pledge). A crumbled defense is announced here.
2. Tile and player effects are applied.
3. Thrive and Fear effects.
4. Scavenge.
5. **Collapse +E**.
6. Lava from last round's eruption flows on, if it's still flowing.
7. **Tide Rise** (rounds 9–12).

The game checks for collapse **after every Collapse increase.**

### 6. 🧹 Upkeep (automatic, with a short choice timer)
- **At the end of each era (after rounds 3, 8 and 12; in long matches after the last Unrest and the last round):**
  - **Feeding:** pay 1 Food per Settlement and 2 per Citadel. Your biggest buildings are fed first; each building you can't feed is downgraded one level.
  - All **Plague infections clear.**
- **Storage limit:** then discard down to 12 (or 18). Feeding comes first, so food you're about to eat doesn't count against your storage.
- **After the last round (12, or 16/20 in a long match):** final scoring.

### Timer presets
| Preset | Negotiate | Act | About a round | About a match |
|---|---|---|---|---|
| Quick | 60 s | 45 s | 2 min 10 s | 27 min |
| **Standard** | **75 s** | **60 s** | **2 min 40 s** | **35 min** |
| Relaxed | 120 s | 90 s | 4 min | 50 min |

---

## 12. Scoring

### If the island survives: Legacy points
| Source | Legacy |
|---|---|
| Each Outpost / Settlement / Citadel (Mariners' Stilt Villages count at their level) | 1 / 2 / 4 |
| Owning the Observatory | 2 |
| Honor | **1 per 3 Honor** (round down). It was 1 per 2 in the first draft, but then Honor made up over half of a typical winner's score and pledging beat building. |
| Faction goal met | 3 |
| Secret objective met | 4 |

The **Islander** with the most Legacy wins. The Salvager is revealed and can't win.

### If the island collapses
An unexposed Salvager wins. Otherwise the player with the **most Honor** wins.

### End-of-match reveal screen
- Every loyalty card
- Which Omens were the Salvager's and which were natural, plus any Rotten Pledge
- Each player's secret objective
- Stats: trades made, Honor earned, buildings lost, the turning point of the match

### Secret objectives (12 cards; you're dealt 2 and keep 1)
| # | Objective | Condition at the end of the game unless stated |
|---|---|---|
| 1 | Coastal Baron | Own 4 or more coastal tiles |
| 2 | Highlander | Own 3 or more tiles next to the Volcano |
| 3 | Merchant Prince | Complete 8 or more trades with players during the game |
| 4 | Hoarder | Hold 10 or more basic resources |
| 5 | Master Builder | Own 3 or more Settlements or Citadels |
| 6 | Patron | Top contributor to 2 or more completed project levels |
| 7 | Untouched | None of your buildings destroyed by a disaster during the game |
| 8 | Rebuilder | Build on 3 or more Ruined, Ashland or Obsidian tiles during the game |
| 9 | Diversified | Own tiles of all 5 basic terrains |
| 10 | Stargazer | Own the Observatory |
| 11 | Clean Bill | Never infected |
| 12 | Opportunist | Trigger your faction's Thrive bonus 3 or more times |

---

## 13. Edge cases and clarifications

| Situation | Ruling |
|---|---|
| A player loses every building | **Refugee rule:** at their next Act, they place **a free Outpost** on any empty land tile. |
| A target list has fewer valid tiles than E | Effects stop when the list runs out. **Collapse still increases by the full E.** |
| An infected player trades with a Healer | The Healer is immune and doesn't spread it. |
| An infected player is Quarantined | They can't trade at all, so nothing spreads. |
| Contributions overpay a level | The extra flows into the next level; anything still left is refunded to whoever paid it. |
| Collapse reaches the limit partway through a Strike | The game ends **immediately.** Remaining effects don't happen. |
| An exposed Salvager | Keeps playing with their faction, has no secret powers, and can't win. |
| A player disconnects | A bot takes over after 30 s with no connection, or after 2 missed timers in a row. The player can **rejoin** at any time. |
| A player hasn't queued Act actions when time runs out | Their queued actions are submitted, or **pass** if there are none. |
| Two Stormcallers | Impossible: factions are unique. |
| The Ashborn own a tile on a Flood list | It sinks as normal (Ashborn are immune only to fire and lava). |
| Obsidian when contributing | It's worth 2 Honor, but only projects that list ⬛ accept it. |
| Who brewed a Cure | The game tracks each Cure's origin for the Healers' goal. Players don't see it. |

---

## 14. Balance targets

The **simulator** plays 10,000 or more games between bots for each change and checks these numbers.

| Metric | Target |
|---|---|
| Win rate per faction | 17–23% each in 5-player games (fair is 20%) |
| Island collapse rate | **25–35%** of games |
| Salvager win rate, when one exists | 30–40% |
| How often the Honor win decides a game (collapse with no unexposed Salvager) | ~~10–20%~~ **3–8%** (revised: with a Salvager in 50–85% of games and exposed in only ~25% of those, 10–20% isn't reachable without changing the Salvager odds) |
| Match length in rounds | Always 12 (or the chosen 16/20) if the island survives. Collapses mostly in rounds 9–12, rarely before round 7. |
| Winning Legacy score | about 28–38 |
| Rich-get-richer check | The leader after round 6 should win less than 45% of games |

**What to adjust first:** collapse limits → project costs → Restoration cost → disaster piles → faction numbers.

### 14.1 Simulator results (heuristic bots, 1,000 matches per player count, December 2026)
Run it yourself: `cd tools/simulator && dart run simulator --games 1000 --players all`

Since December 2026 the bots no longer waste their late-game surplus, and no longer spend what their own open offers promised. Until then they used the Market only when they wanted something, and after round 8, with the projects complete and the island full, they discarded 5% / 11% / 15% of everything produced (3 / 4 / 5 players), mostly Coal and Stone. Now they trade 3-for-1 out of an overflow and perform a Rite of Restoration with what is left over (losses: 2% / 5% / 7%, shown as "Production lost to storage"). They also made about 0.8 moves per match that the host refused, almost all accepting offers whose proposer had spent the goods since; now none. That is how a sensible player plays (the app's storehouse card and coach suggest it), so these numbers are a better guide to real play. The bots' old waste made the island collapse more often than people would let it (M0 numbers in brackets).

| Metric | 3 players | 4 players | 5 players | Target |
|---|---|---|---|---|
| Crashes / broken invariants | 0 | 0 | 0 | 0 |
| Island collapsed | 27.8% ✅ (28.5) | 24.2% ≈ (30.3) | 32.8% ✅ (33.3) | 25–35% |
| Collapses before round 9 | 0 | 0 | 1.3% | rare |
| Salvager won (when present) | 47.3% ⚠️ (47.5) | 29.7% ≈ (36.3) | 36.3% ✅ (36.9) | 30–40% |
| Won by Honor | 4.8% | 3.0% | 2.4% | 3–8% |
| Winning Legacy (mean) | 34.7 ✅ | 34.4 ✅ | 34.3 ✅ | 28–38 |
| Round-6 leader won | 57.3% ⚠️ | 52.2% ⚠️ | 43.8% ✅ | < 45% |
| Faction win rates (fair share) | 28–42% (33%) | 19–29% (25%) | **18–22% ✅** (20%) | 17–23% at 5p |
| Faction goals met | 23–54% | 20–61% | 23–76% | ~50% |
| Trades per player per match | 13.0 | 13.7 | 13.1 | |
| Production lost to storage | 1.6% | 3.5% | 5.6% | |

(Measured with Deepminers' Coal at 3-for-1, adopted the same day. The 3-player column uses the full deck. With the 3-player changes adopted later that day (relevant disasters, section 9.1; no Calm-era Omen and a Collapse limit of 14, section 8.3), the 3-player numbers are: collapse 21.9%, Salvager 35.0% ✅, factions 29.3–39.6%; details in section 19.)

The outliers were the **Deepminers** (42.9% / 38.8% / 25.8%): they traded Coal at 2-for-1, and Coal is the resource everyone has too much of late in a match. **Adopted (December 2026):** Deepminers now trade Coal at the normal 3-for-1 (section 19).

**Changes the simulator drove** (from the first draft): collapse limits 13/12/11 → **15/12/9**; Honor → Legacy **2:1 → 3:1**; Restoration **once per round for the whole island**; Deepminers +1 Stone on Mountains (instead of double Coal) and Coal at 2:1; Mariners coastal reach limited to 2 tiles and Fishing Grounds max 2; Ashborn +1 on Obsidian only; faction goals retuned (Deepminers 3 Mountains/Hills, Healers 2 Cures, Mariners 6 coastal, Stormcallers 2 hits, Ashborn 3 tiles).

**Still open:** the Healers' goal (21%) is the hardest and Deepminers' at 5 players (77%) the easiest; snowballing and the 3-player Salvager (section 19). Bots are only a proxy for people, so real play-tests come next.

---

## 15. Game modes, retention and monetization

### Modes
| Mode | Description | When |
|---|---|---|
| **Private room** | Join with a room code, 3–5 seats, bots fill any gaps | M2 |
| **Solo vs bots** | Includes the tutorial | M1 |
| **Quick match** | Public matchmaking | M5 |
| **Ranked** | Rating based on Elo, with seasons | M5 |
| **Asynchronous** | Each phase lasts hours; matches run over 1–2 days, with push notifications | M5 |
| **Storm of the Day** | A solo puzzle with a fixed daily seed and a leaderboard | M5 |

### Retention
- **Seasons every 6–8 weeks:** a new faction and disaster each time (for example the **Frostborn** and the **Blizzard**).
- **Faction mastery:** cosmetic rewards for playing each faction.
- **Replays and clips:** matches are seeded, so the best betrayals can become short videos that players share.

### Monetization (cosmetics only, never pay-to-win)
- **Cosmetics:** faction skins, island themes (Goa, a pirate cove, a frozen north), disaster effects, emotes.
- **Season pass:** ₹99–149.
- **Rewarded ads** (optional, e.g. a free cosmetic spin). **No forced ads.**

---

## 16. Technical plan (Flutter)

### 16.1 What the technology has to support
| Requirement | Technical answer |
|---|---|
| Hidden info (loyalty, secret objectives, whispers, forecasts, hand types) | **The server decides everything.** Each phone gets only its own view. |
| Simultaneous Act | The server collects actions until the deadline, then resolves them in the order in section 11 |
| Matches don't need every player | **Bots** take empty or dropped seats; players can rejoin |
| Replays and clips | **Seeded random numbers plus an action log** |
| Seasonal content | Factions, disasters and objectives are **data plus rule hooks** |

### 16.2 Architecture
```
┌──────────────────────────────┐        WebSocket (JSON)        ┌──────────────────────────────┐
│ Flutter app (Android/Web/iOS)│  ◄──────────────────────────►  │ Dart game server             │
│  • CustomPainter hex board   │   actions ↑   per-player       │  • rooms, lobbies, timers    │
│  • Flutter UI: menus, trades │            ↓   view            │  • bots for empty seats      │
│  • GameController (state)    │                                │  • game_core (in charge)     │
│  • game_core (previews only) │                                │                              │
└──────────────┬───────────────┘                                └──────────────┬───────────────┘
               ▼                                                               ▼
        Firebase Auth (free)                                    Firestore (profiles, results, replays)
```

### 16.3 The shared `game_core` package (pure Dart)
```dart
GameState Engine.newGame(GameConfig config);                // island, deck and draft order from the seed
String?   Engine.validate(GameState s, GameAction a);       // null if legal, else a readable reason
GameState Engine.apply(GameState s, GameAction a);          // pure; the random-number state lives inside s
PlayerView PlayerView.of(GameState s, int viewer);          // hides other players' secrets
List<String> checkInvariants(GameState s);                  // rules that must always hold (used by tests)
MatchReport MatchRunner(config, bots).run();                // the host loop, shared by simulator and app
GameState Replay(config, actions).run();                    // rebuilds any match exactly
```
- A match is stored as its **seed plus its list of actions**, a few KB.
- **Every number lives in one file:** `packages/game_core/lib/src/content/rules.dart` holds every cost, limit and bonus in this document, so it can be tuned without changing the rules code.
- **Determinism is tested across platforms:** the random-number generator matches the reference JavaScript implementation, and a full 5-player bot match produces the same fingerprint on the Dart VM and compiled to JavaScript (web).

### 16.4 Technology
| Area | Choice |
|---|---|
| App | **Flutter 3.x** (Android and the web first) |
| Board | **`CustomPainter`** inside an `InteractiveViewer` (pan and zoom). No extra dependency. Flame can be added later for lava, flood and cyclone effects. |
| App state | One **`GameController`** (`ChangeNotifier`) per match: it owns the real state, runs the bots and serves each human their `PlayerView`. Riverpod only if the app outgrows this. |
| Networking | `web_socket_channel` in the app; `shelf` plus `shelf_web_socket` on the server |
| Server | **Dart**, packaged with Docker |
| Login | **Firebase Auth** (anonymous and Google sign-in) |
| Data | **Firestore** (profiles, results, replays, leaderboards) |
| Push notifications | Firebase Cloud Messaging (asynchronous mode) |
| Payments and ads | `in_app_purchase`, `google_mobile_ads` (rewarded ads only) |
| Tests | `package:test` (rules), a simulator, `flutter_test` (screens) |

### 16.4.1 The offline app (M1)
- `apps/client/lib/src/game_controller.dart` is the local host. It applies human actions through `Engine.validate`/`apply`, then lets bots act (with a short delay for actions worth watching) and ends a phase once every human is done. It has no Flutter widgets in it, so M2 can swap it for a network client with the same interface.
- **Pass-and-play:** when the next human to act is a different person, the app shows a "pass the device" screen before revealing their view.
- **Previews never lie:** every button checks its order with `Engine.validate` on the viewer's redacted state, and costs come from `Engine.orderCost`, so the UI cannot drift from the rules.
- **Dev launch:** `?play=4&seed=7&round=5&phase=act` (web) opens a solo match the bots have already played up to that point. It is used for screenshots and for testing one phase.

### 16.5 Messages (as built in M2)
One JSON object per WebSocket text frame, defined in `packages/game_core/lib/src/net/protocol.dart`:
```
app → server:   create{name, players, timers, seed?} · join{code, name} · rejoin{code, token}
                start · action{GameAction} · finishForecast · leave · chat{text, to?} · resync · restart · ping
server → app:   joined{code, seat, token} · lobby{code, host, players, seats}
                view{PlayerView without log, logFrom, log, seats, forecastDone, deadline, now, botPlaying}
                chat{line} · chatHistory{lines} · error{message} · pong
```
- **The server is in charge.** It validates every action with the same `Engine` and sends each player only their own `PlayerView` after every change. Votes and Ready are ordinary actions.
- **Only new log lines travel.** A view leaves out the log and carries just the lines the player hasn't received (`logFrom` = how many they already have; 0 means "here is all of it", sent on joining, rejoining and at game over, when private lines are revealed). If the app ever finds a gap it sends `resync`. In a 5-player match this cut the average view from about 20 KB to about 7 KB, and it no longer grows as the match goes on.
- **Rooms:** 4-letter codes (no I, L or O). The host starts the match, and bots take the open seats.
- **Timers** per phase (`relaxed` / `normal` / `fast`). When time runs out the host loop ends the phase: unsent orders count as a pass, and setup picks are made automatically. The app sends orders still waiting in a player's list 4 seconds before the Act timer ends, so a slow finger does not cost a round.
- **Dropped players** get a 20-second grace period. After that a bot plays their seat until they rejoin with their token. The app retries by itself (1, 2, 3, 5, 8, 13 seconds, then every 20 seconds for about 20 minutes, long enough for a phone in a pocket) and at once when it comes back on screen. The device also keeps the room and token, so a reloaded tab or restarted app takes the seat back (offered on the home screen for 3 hours). Rooms nobody is connected to are forgotten after 10 minutes.
- **Server restarts:** live rooms (seats, tokens, chat, and each match as its seed plus every action) are saved to a file every 10 seconds when something changed, and on shutdown. A restarted server replays them exactly. The apps are already retrying, so players rejoin with their tokens into the same match; the current phase gets a fresh timer. Seats nobody reclaims go to bots after the usual grace period.
- **Join links:** `http://<server>/?join=ABCD` opens the app straight into that room.
- **Play again:** after a match the host (or, if the host has gone, the first player still connected) can restart the room on a new island. Everyone still connected keeps their seat; seats of players who left go to bots. Each match's replay is saved separately.
- **Abuse limits:** messages over 16 KB are refused; each connection may send a burst of 40 messages, then 10 a second (a client that keeps flooding is disconnected); one connection may create at most 10 rooms.
- **One process:** `dart run bin/server.dart --web ../client/build/web` serves the web app (gzipped, about 3 MB; nothing is loaded from other servers, so a LAN without internet works), the socket (`/ws`) and `/health` together. The Dockerfile in `apps/server` builds the server alone; it is untested so far because Docker isn't installed on the dev machine.

### 16.6 Bots (rule-based to start)
Bots see only their own `PlayerView`, exactly like a human's phone.
- **HeuristicBot priorities in Act:** cure itself → fund the defense against this round's disaster (fully if its tiles are threatened or Collapse pressure is high) → Restoration if pressure ≥ 70% → Citadel, Observatory, Settlement, Outposts (avoiding tiles in the danger zone) → improvements → faction abilities → Restoration if pressure ≥ 45% → pledge leftovers, saving toward its next build.
- **In Negotiate:** votes on accusations from public evidence (who pledged to a project that crumbled), answers offers by value, sends aid to players hit last round, sells Cures (Healers), uses the Market, and proposes 1-for-1 trades for what it lacks.
- **As the Salvager:** never funds the threatened defense, uses Rotten Pledge when it would fake-complete a level, uses Omen when E ≥ 2 or at an era's end, and only pledges to projects nobody needs right now.
- **RandomBot** plays random (often illegal) actions to fuzz the engine.
- **Difficulty levels** (later) control how often a bot makes the best move rather than a random legal one.

### 16.7 Repository layout: everything in one place
```
/
├─ packages/game_core/      # rules, state, content data, bots, scoring, tests
├─ apps/client/             # Flutter app
├─ apps/server/             # Dart WebSocket server and Dockerfile
├─ tools/simulator/         # bot-only balance runs
├─ docs/GAME_DESIGN_DOCUMENT.md   # this file
└─ docs/ART_BRIEF.md             # what every picture must show, with prompts and file specs
```

### 16.8 Hosting and costs
| Item | Cost |
|---|---|
| Flutter, Flame, Dart, Firebase free tier | ₹0 |
| Game server: **Oracle Cloud Always Free VM** (or Cloud Run / your own PC with Cloudflare Tunnel while testing) | ₹0. Free tiers change, so check before relying on one. |
| Google Play developer account | **$25 once**, needed only at M4 |
| Apple developer program | $99/year, so **put off iOS** |

### 16.9 Screens
1. Home: Play, Solo, Settings
2. Lobby: room code, seats, bots, timer preset
3. Draft: faction, secret objective, loyalty reveal
4. **Board:** the map, Collapse Track, era and round, the disaster card, the target overlay
5. Trade panel and public trade log. **Suggest** shows what the advisor would do in your seat (fills the form, never sends). Incoming offers can be countered. A **Storehouses full** card appears when your hand is over the limit, with a one-tap Market trade that keeps Feeding Food. Your own open offers warn you once you no longer have what they give.
6. Act panel: build, contribute, restore, abilities
7. Projects panel: pledged progress for all 7 projects
8. Chat (public and whispers) and the accusation vote dialog
9. Strike animation and summary
10. End-of-match reveal and stats, with highlights (the round Collapse rose most, the biggest pledger, the busiest trader, the most Honor earned, the most buildings lost)
11. Tutorial (solo, scripted seed)

---

## 17. Roadmap

| Milestone | Contents | Done when |
|---|---|---|
| **M0: Rules engine** ✅ | `game_core` with **all** content (5 factions, 7 disasters, combos, Observatory, Salvager, accusations, objectives), player views, bots, simulator, replays, tests | A full bot-only game runs in the terminal. *Done: 84 tests, 6,000+ simulated matches with no crashes or broken invariants.* |
| **M1: Offline prototype** ✅ | Flutter app with a simple board, solo vs bots and pass-and-play | You two can play against bots. *Done: every phase playable on web and Android builds; the app runs the same engine and bots as the simulator; widget tests play full matches through the UI on phone and desktop sizes.* |
| **M2: Online** ✅ | Server, room codes, simultaneous Act, reconnecting with bots stepping in | 3–5 phones play one match. *Done: the Dart server in `apps/server` and the app's "Play online" mode. Tests play whole matches over real WebSockets, including a dropped and restored connection. Next: host it for free and try it on real phones.* |
| **M3: Play-testing** | Chat, accusation UI polish, tutorial, balance from real games | Play-tests with 10–20 friends. *So far: table chat and whispers, coach tips and an Advisor, a guided tutorial match, the public evidence board for accusations, online Play again, sound effects and vibration, strike flashes on the map, remembered settings, smaller online updates with abuse limits and a version check, saved replays of real matches (`simulator --real`), end-of-match highlights, a one-line reason under every queued order, optional owner initials on buildings for colour-blind players, reconnecting through a phone's sleep, and LAN play with no internet (the web app no longer loads anything from Google's servers). A full online match was played through a Cloudflare quick tunnel.* |
| **M4: Polish** | Art, sound, tutorial, login, match history, balance passes with the simulator | Internal test on the Play Store |
| **M5: Live** | Ranked, asynchronous mode, Storm of the Day, cosmetics, season system | Public launch |

---

## 18. Glossary
| Term | Meaning |
|---|---|
| **Collapse Track** | Shared damage to the island. Reaching the limit ends the game. |
| **S / E** | Printed Severity / Effective Severity after defenses |
| **Era** | Calm (rounds 1–3), Unrest (4–8), Great Tide (9–12); stretched in long matches (section 9.1) |
| **Honor** | Score for helping the island. Decides a collapse with no Salvager. |
| **Legacy** | Final score if the island survives |
| **Ominous** | A hidden +1 Severity on a disaster card |
| **Pledged** | Project progress as displayed, which may include a Rotten Pledge |
| **Target list** | The ordered tiles a disaster will hit. The first E are hit. |
| **Thrive / Fear** | A faction's favourite and most damaging disaster |
| **Tide Rise** | +1 Collapse in each Great Tide round unless the Sea Wall is at level 2 |

---

## 19. Open decisions
- [ ] **Game name** (deferred)
- [x] **Art style:** decided on 4 December 2026: **stylised hand-painted 2D ("painterly-lite")**, made with free AI image tools. There is one leader character per faction, plus the hooded Salvager. The full asset list, prompts and file specs are in **[ART_BRIEF.md](ART_BRIEF.md)**.
- [ ] The free hosting provider for the M2 server. Until then, run it on one PC and join from phones on the same Wi-Fi. As checked in December 2026 (details in the README):
  - **Cloudflare quick tunnel** from a home PC: ₹0, no account; a new address each time; for testing only. Best for M3 play-test evenings. `play.bat -Internet` (repo root) builds, serves and opens the tunnel in one step.
  - **Render free web service:** a fixed address, but it sleeps after about 15 idle minutes and drops live rooms.
  - **Oracle Cloud Always Free VM** and **Cloud Run** are still unchecked.
  - **Fly.io** has no free tier for new accounts any more.
- [ ] Whether to add voice chat in private rooms (probably after launch)
- [ ] **Snowballing:** the round-6 Legacy leader wins 60% of 3-player and 54% of 4-player games (45% with 5; target < 45%; simulator, 1,000 matches each, December 2026). Candidates: stronger catch-up in tile races, or Feeding costs that grow with building count. Tried and rejected (simulator, 1,000 matches per size, today's bots): **extra production for the player(s) with the fewest buildings** (+1 or +2 a round from round 2). The round-6 leader still wins 60% / 50–53% (3 / 4 players), while collapses fall to 13–19%: the extra goes into defenses, not into catching up. A lead at round 6 is mostly buildings, and Legacy from buildings lasts, so catch-up probably has to touch Legacy or building costs, not resources. The < 45% target may also be strict for a 12-round game.
- [ ] **Longer matches** (asked for by the designers: "12 rounds seems short"; built 4 December 2026 as a **play-test option**, the default stays 12). The host picks **12, 16 or 20 rounds** when creating a match (section 9.1).
  - Simulator: 1,000 matches per cell, today's bots and today's 3-player rules. Each cell reads collapse / Salvager wins when present.

    | Rule set | 3p 16 | 4p 16 | 5p 16 | 3p 20 | 4p 20 | 5p 20 |
    |---|---|---|---|---|---|---|
    | Just more rounds | 17.9 / 30.5 | 17.1 / 22.7 | 13.3 / 14.3 | 8.0 / 14.8 | 7.4 / 8.9 | 5.1 / 5.7 |
    | +1 Severity every round after 12 | 42.3 / 55.5 | 61.4 / 61.0 | 78.5 / 71.4 | 99.3 / 57.7 | 100 / 63.3 | 100 / 74.9 |
    | +1 every even round after 12 | 28.4 / 43.4 | 37.9 / 42.3 | 44.4 / 45.2 | 25.9 / 36.3 | 39.8 / 41.0 | 50.1 / 45.4 |
    | **…and limit +1 (adopted)** | **23.5 / 35.9** | **28.7 / 33.5** | **27.3 / 27.1** | **20.3 / 29.2** | **30.4 / 30.9** | **29.3 / 26.8** |

  - Adopted (all percentages): faction win rates stay fair at 4–5 players (16 rounds: 21–31% at 4p, 17–24% at 5p). At 3 players the Mariners stay strong (41–43%).
  - The winning Legacy rises to about 40 (16 rounds) and 44 (20 rounds).
  - **Watch in play-tests:**
    - Late-game surplus: production lost to storage reaches 7–14% (16 rounds) and 12–19% (20 rounds), because by then there is nothing left to build. Longer matches may need new things to spend on, such as a fourth building level, more landmarks or rebuilding sunk land.
    - Snowballing stays high: the round-6 leader wins 44–56%.
- [x] **3 players: only relevant disasters** (the designers' idea, adopted 4 December 2026; section 9.1). Simulator, 1,000 three-player matches on the same seeds, today's bots:

  | | Full deck | Relevant disasters only | Relevant only + Collapse limit 14 |
  |---|---|---|---|
  | Island collapsed (target 25–35%) | 27.8% | 23.2% | 29.1% |
  | Salvager won, when present (target 30–40%) | 47.3% ⚠️ | **38.8% ✅** | 47.3% ⚠️ |
  | Faction win rates (fair 33%) | 28.1–42.4% | **28.6–39.1%** | 28.4–38.1% |
  | Won by Honor | 4.8% | 3.0% | 4.5% |
  | Winning Legacy | 34.7 | 32.9 | 33.1 |
  | Round-6 leader won | 57.3% | 58.3% | 57.0% |

  - The rule fixes the long-standing 3-player Salvager problem (below) and evens out the factions, especially the Mariners (42% → 39%).
  - Collapses fall slightly below target, because fewer defenses need funding.
  - A 3-player Collapse limit of 14 on its own brings collapses back to 29% but undoes the Salvager fix. Later that day it was adopted together with the Calm-era Omen ban (next entry), which keeps the fix.
  - Production lost to storage rises from 1.6% to 2.8%, since there are fewer projects to pour surplus into.
- [x] **3-player Salvager nerf** (asked for by the designers; adopted 4 December 2026, verdict pending real play-tests). **With 3 players the Salvager can't cast an Omen in the Calm era** (2 Omens per game instead of 3), and the **Collapse limit is 14** (was 15).
  - Simulator: 1,000 three-player matches each, same seeds, with the relevant-disasters rule on.

    | Variant | Collapse | Salvager wins (present) | Notes |
    |---|---|---|---|
    | Before (relevant disasters only) | 23.2% | 38.8% | |
    | Scavenge max 2 / 1 / 0 (was 3) | 23.3–23.9% | 38.8–40.4% | Stealing barely matters |
    | Salvager chance 40% / 35% (was 50%) | 19.4% / 16.1% | 39.5% / 38.4% | Fewer Salvagers, but almost every collapse needs one |
    | No Rotten Pledge (reference) | 23.9% | 45.6% | Rotten Pledges are what get Salvagers exposed (0% without) |
    | Omen once per game | 11.3% | 18.5% | Too strong a nerf |
    | No Omen in the Calm era | 16.1% | 27.7% | |
    | **No Calm Omen + limit 14 (adopted)** | **21.9%** | **35.0% ✅** | Factions 29–40% |
    | No Calm Omen + limit 13 | 28.7% | 44.6% | |

  - The Salvager wins through Omens, not through Scavenge. Lowering how often a Salvager is dealt makes the island too safe, because collapses mostly happen in games with one.
  - 4 and 5 players are unchanged: there the Salvager is already at 29.7% / 36.3%.
- [ ] **3-player Salvager is strong** (wins 47.7% when present vs a 30–40% target; 44.2% with today's bots). *Addressed by the two entries above (35.0%); re-check after real play-tests.* Simulator experiments, 1,000 three-player games each, not adopted:
  - Note: "a vote passes with 1 Yes plus the accuser" is already the rule, because the accuser is one of the 2 voters and votes Yes automatically. The real alternative is **ties pass** (the accuser's Yes alone exposes). With bots it changes **nothing**: bots read the same public evidence, so the second voter always agrees. Only play-tests can judge it.
  - **Omen once per game** (instead of once per era) in 3-player games: Salvager wins 39.7% ✓, but collapses fall to 21% (target 25–35%) and Honor wins to 1.7%.
  - Omen once per game **plus** a 3-player Collapse limit of 14: collapses 26.6% ✓, but the Salvager is back to 49.6%.
  - Takeaway: in 3-player games almost every collapse happens in a game with a Salvager, so the two targets pull against each other. Options: accept a stronger 3-player Salvager, lower the 3-player Salvager chance (today 50%) so collapses without one matter more, or lower the collapse target for 3 players.
- [ ] **Honor wins are rare, and the targets cannot all be met** (simulator with the earlier bots, 1,000 matches per size, December 2026; with today's bots, which waste less, Honor wins are rarer still: 3.8% / 1.7% / 2.3%). Honor decides only collapses without a hidden Salvager, so Honor wins = collapse rate − Salvager chance × Salvager win rate:

  | Players | Collapse | Salvager chance × win rate | Honor wins (sum) | Honor wins (simulated) |
  |---|---|---|---|---|
  | 3 | 28.4% | 50% × 47.7% | 4.6% | 5.2% |
  | 4 | 30.4% | 70% × 36.4% | 4.9% | 4.4% |
  | 5 | 33.4% | 85% × 36.9% | 2.0% | 2.5% |

  Even at the edges of the other targets (collapse 35%, Salvager win 30%), 5-player Honor wins top out near 9.5%, below the 10–20% target. Options: lower the Honor target (about 3–8%); lower the Salvager chance with 4–5 players, so more collapses happen without one; or accept that Honor mostly matters as a tie-break and as Legacy. Honor already counts toward Legacy (+13 on average for survival winners), so it is not wasted in the other 95% of games.
- [x] **Deepminers' 2-for-1 Coal was too strong once players trade their surplus.** **Adopted on 4 December 2026: Coal at 3-for-1 like everyone else** (left to Claude by the user, to be revisited after real play-tests; it is one number, `Rules.deepminersCoalRate`). With bots that sell their late-game overflow (section 14.1), Deepminers win 38.8% of 4-player games (fair 25%) and 25.8% of 5-player games (fair 20%; target 17–23%). The island also collapses less (20.3% at 4 players). Experiment: the same bots with Deepminers trading Coal at the normal 3-for-1 (1,000 matches per size, other seeds):

  | Players | Collapse | Salvager win | Faction win rates (fair) |
  |---|---|---|---|
  | 3 | 25.3% | 46.3% | 28–41% (33%) |
  | 4 | 26.3% ✅ | 33.3% ✅ | 17–29% (25%) |
  | 5 | 34.3% ✅ | 37.9% ✅ | **18–22% (20%) ✅** |

  This puts 4 and 5 players back inside the collapse and Salvager targets, and 5 players inside the faction target. Deepminers keep +1 Stone on Mountains, and their goal stays the easiest (77% met at 5 players). The other option tried, a 4-player Collapse limit of 11 instead of 12 (with the earlier bots), fixed the collapse and Salvager numbers but not the Deepminers. The 3-player Salvager stays strong either way (see above).
- [ ] Choices the engine makes automatically today (discards at the storage limit, Fear discards, Thrive and Scavenge picks): decide which deserve a "you choose" screen in the app.
- [ ] **Accusations rarely find the Salvager** (simulator, 400 matches per size, December 2026). Per match there are 0.37 / 0.69 / 0.70 accusations with 3 / 4 / 5 players, and 59% / 77% / 77% of them hit a loyal Islander. Accusations come in about a quarter of matches, often several in a row once a project crumbles. The main clue, "pledged to a project that crumbled", points at every honest contributor as much as at the Salvager. Proposals (rule changes, not adopted):
  - **A crumble names the round** the rotten materials went in, which narrows suspicion to that round's pledgers;
  - or **pledges are shown per round** on the Island tab, so players can reason about it themselves.

  The app's evidence board (section 8.4) would pick either up. Play-tests should show whether humans already do better than the bots.
