/// A match of the new game on one device: solo against bots, or pass & play.
library;

import 'dart:async';

import 'package:flutter/material.dart' hide Action;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/prefs.dart';
import '../isles/isles.dart';
import '../online/room_session.dart';
import 'board.dart';
import 'dice.dart';
import 'look.dart';
import 'rules_sheet.dart';
import 'table.dart';

class TableScreen extends StatelessWidget {
  const TableScreen({
    super.key,
    required this.config,
    required this.seats,
    this.actions = const [],
    this.save = true,
    this.autoplay = 0,
  }) : online = null;

  /// An online match, kept in step with the room by [online].
  const TableScreen.online(RoomSession this.online, {super.key})
    : config = null,
      seats = const [],
      actions = const [],
      save = false,
      autoplay = 0;

  final RoomSession? online;

  /// What a local match's route returns when it was ended (its save is then dropped).
  static const ended = 'ended';

  final GameConfig? config;
  final List<Seat> seats;
  final List<Action> actions;

  /// Keep the match in the browser's storage so it survives a refresh.
  final bool save;

  /// For testing: bots play this many moves for everyone first.
  final int autoplay;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => online != null
          ? TableCubit.online(online!)
          : TableCubit(
              config: config!,
              seats: seats,
              actions: actions,
              autoplay: autoplay,
              onSave: save ? (json) => Prefs.islesMatch.value = json : null,
            ),
      child: const _Table(),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table();

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<TableCubit, TableState>(
      listenWhen: (_, s) => s.message != null,
      listener: (context, s) => ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.message!), duration: const Duration(seconds: 3))),
      builder: (context, s) {
        final t = context.read<TableCubit>();
        final board = _Board(t, s);
        return Scaffold(
          body: Container(
            decoration: const BoxDecoration(gradient: RadialGradient(radius: 1.2, colors: [Look.sea, Look.deepSea])),
            child: SafeArea(
              child: Stack(
                children: [
                  LayoutBuilder(
                    builder: (context, box) {
                      final wide = box.maxWidth >= 860 && box.maxWidth > box.maxHeight;
                      if (wide) {
                        return Row(
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  _TopBar(t),
                                  Expanded(child: board),
                                ],
                              ),
                            ),
                            SizedBox(width: 380, child: _Panel(t, s)),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          _TopBar(t),
                          Expanded(flex: 5, child: board),
                          Expanded(flex: 5, child: _Panel(t, s)),
                        ],
                      );
                    },
                  ),
                  if (t.mustPass) _PassCurtain(t),
                  if (t.game.isOver) _GameOver(t),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---- The board, and what a tap on it does -----------------------------------------------------

class _Board extends StatelessWidget {
  const _Board(this.t, this.s);
  final TableCubit t;
  final TableState s;

  Game get g => t.game;

  /// Every Stronghold of [p] that has not sent its Expedition this turn.
  List<Vertex> _freeStrongholds(int p) => [
    for (final e in g.buildings.entries)
      if (e.value.owner == p && e.value.stronghold && !g.expeditionsUsed.contains(e.key)) e.key,
  ];

  BoardTargets _targets() {
    final p = t.me;
    if (p == null || !t.myMove) return BoardTargets.none;
    if (g.phase == Phase.setup) {
      final placed = g.setupBunker;
      if (placed == null) {
        return BoardTargets(
          corners: {
            for (final v in g.allVertices)
              if (g.spotFree(v)) v,
          },
        );
      }
      return BoardTargets(
        sides: {
          for (final e in placed.edges)
            if (g.edgeOnIsland(e) && !g.tunnels.containsKey(e)) e,
        },
      );
    }
    if (g.offer != null || !g.rolled) return BoardTargets.none;
    if (g.placingTotem) {
      return BoardTargets(
        tiles: {
          for (final h in g.tiles.keys)
            if (h != g.totem) h: g.totemVictims(h, p).isEmpty ? 'Totem' : 'Totem +1',
        },
      );
    }
    return switch (s.tool) {
      Tool.tunnel => BoardTargets(sides: g.tunnelSpots(p).toSet()),
      Tool.bunker => BoardTargets(corners: g.bunkerSpots(p).toSet()),
      Tool.stronghold => BoardTargets(
        corners: {
          for (final e in g.buildings.entries)
            if (e.value.owner == p && !e.value.stronghold) e.key,
        },
      ),
      Tool.expedition => BoardTargets(
        tiles: {
          for (final v in _freeStrongholds(p))
            for (final h in g.expeditionTiles(v)) h: '+${g.expeditionYield(h)}',
        },
      ),
      Tool.none => BoardTargets.none,
    };
  }

  /// Moves the totem to [h]; asks whom to take from when more than one rival is there.
  Future<void> _placeTotem(BuildContext context, int p, Hex h) async {
    final victims = g.totemVictims(h, p);
    if (victims.length <= 1) {
      t.act(PlaceTotem(p, h, from: victims.isEmpty ? null : victims.single));
      return;
    }
    final from = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Take a resource from'),
        children: [
          for (final v in victims)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(v),
              child: Row(
                children: [
                  CircleAvatar(radius: 7, backgroundColor: Look.player(v)),
                  const SizedBox(width: 10),
                  Text('${g.players[v].name} (${g.players[v].hand.total} in hand, ${g.points(v)} points)'),
                ],
              ),
            ),
        ],
      ),
    );
    if (from != null) t.act(PlaceTotem(p, h, from: from));
  }

  @override
  Widget build(BuildContext context) {
    final p = t.me ?? 0;
    // pinch or scroll to look closer: on a phone the island is small
    return InteractiveViewer(
      maxScale: 3,
      child: IslesBoard(
        game: g,
        version: s.version * 10 + s.tool.index,
        targets: _targets(),
        onCorner: (v) {
          if (g.phase == Phase.setup) {
            t.act(PlaceBunker(p, v));
          } else if (s.tool == Tool.bunker) {
            t.act(BuildBunker(p, v));
          } else if (s.tool == Tool.stronghold) {
            t.act(BuildStronghold(p, v));
          }
        },
        onSide: (e) {
          if (g.phase == Phase.setup) {
            t.act(PlaceTunnel(p, e));
          } else if (s.tool == Tool.tunnel) {
            t.act(BuildTunnel(p, e));
          }
        },
        onTile: (h) {
          if (g.placingTotem) {
            _placeTotem(context, p, h);
            return;
          }
          final from = _freeStrongholds(p).where((v) => v.hexes.contains(h));
          if (from.isNotEmpty) t.act(Expedition(p, from.first, h));
        },
      ),
    );
  }
}

/// Asks, then ends the match: online (host only) for everyone, on this device by dropping the save.
Future<void> endMatch(BuildContext context, TableCubit t) async {
  final online = t.online;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('End the match?'),
      content: Text(
        online != null
            ? 'The match ends for everyone at the table. Nobody wins.'
            : 'The match is thrown away and cannot be continued.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep playing')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB3402A), foregroundColor: Look.parchment),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('End match'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  if (online != null) {
    try {
      await online.endMatch();
    } on Object catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not end the match: $e')));
      }
    }
    return;
  }
  Prefs.islesMatch.value = '';
  Navigator.of(context).pop(TableScreen.ended);
}

// ---- The bar above the board -------------------------------------------------------------------

class _TopBar extends StatelessWidget {
  const _TopBar(this.t);
  final TableCubit t;

  @override
  Widget build(BuildContext context) {
    final g = t.game;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: t.online != null ? 'Leave the match' : 'Leave (the match is saved)',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Text(
            g.phase == Phase.setup ? 'Setting up' : 'Round ${g.round}',
            style: const TextStyle(
              fontFamily: 'Cinzel',
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: Look.parchment,
            ),
          ),
          const SizedBox(width: 12),
          if (t.online != null && !g.isOver) _TurnTimer(t),
          Expanded(child: _EventChip(g)),
          if (!g.isOver && (t.online == null || (t.online!.isHost && !t.online!.endedEarly)))
            IconButton(
              key: const Key('endMatch'),
              tooltip: 'End match',
              icon: const Icon(Icons.stop_circle_outlined, color: Color(0xFFE0806A)),
              onPressed: () => endMatch(context, t),
            ),
          IconButton(tooltip: 'Rules', icon: const Icon(Icons.menu_book), onPressed: () => showRulesSheet(context)),
        ],
      ),
    );
  }
}

/// Online: how long the player to move has left before a bot moves for them.
class _TurnTimer extends StatefulWidget {
  const _TurnTimer(this.t);
  final TableCubit t;

  @override
  State<_TurnTimer> createState() => _TurnTimerState();
}

class _TurnTimerState extends State<_TurnTimer> {
  late final Timer _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final left = t.secondsLeft;
    final mine = t.myMove;
    final low = left <= 15;
    return Tooltip(
      message: 'When time runs out, a bot makes the move.',
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: (low ? Colors.redAccent : Colors.white).withValues(alpha: mine ? 0.25 : 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.timer, size: 15, color: low ? Colors.redAccent : Colors.white70),
            const SizedBox(width: 4),
            Text(
              '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
              style: TextStyle(fontWeight: FontWeight.w700, color: low ? Colors.redAccent : Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

/// What disaster is coming, and when.
class _EventChip extends StatelessWidget {
  const _EventChip(this.g);
  final Game g;

  @override
  Widget build(BuildContext context) {
    final next = g.next;
    if (next != null) {
      final colour = Look.event(next.kind);
      String name(Hex h) => '${g.tiles[h]!.terrain.label} ${g.tiles[h]!.number ?? ''}'.trim();
      final totem = g.totem;
      final plusTotem = totem != null && !next.tiles.contains(totem) ? ' + the totem\'s ${name(totem)}' : '';
      final where = switch (next.kind) {
        EventKind.flood => 'the whole coast$plusTotem',
        EventKind.volcano => 'the ${name(next.crater!)} and around it$plusTotem',
        EventKind.apocalypse => 'every building',
      };
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: colour.withValues(alpha: 0.18),
            border: Border.all(color: colour),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Look.eventIcon(next.kind), size: 18, color: colour),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '${next.kind.label} next round: $where',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colour, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final String text;
    if (g.phase == Phase.setup) {
      text = 'Disasters begin in round ${Rules.eventEvery}, with a warning the round before';
    } else {
      var warn = g.round;
      while (!Rules.isWarningRound(warn)) {
        warn++;
      }
      final chance = Rules.apocalypseChance(
        eventsSinceApocalypse: g.eventsSinceApocalypse,
        hadApocalypse: g.hadApocalypse,
      );
      text = 'Next disaster announced in round $warn · Apocalypse chance $chance%';
    }
    return Text(
      text,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: Colors.white60),
    );
  }
}

// ---- The side panel --------------------------------------------------------------------------

class _Panel extends StatelessWidget {
  const _Panel(this.t, this.s);
  final TableCubit t;
  final TableState s;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Look.panel.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Look.bronze.withValues(alpha: 0.35)),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [_TurnCard(t, s), const SizedBox(height: 10), _Players(t), const SizedBox(height: 10), _Log(t.game)],
      ),
    );
  }
}

class _TurnCard extends StatelessWidget {
  const _TurnCard(this.t, this.s);
  final TableCubit t;
  final TableState s;

  Game get g => t.game;

  @override
  Widget build(BuildContext context) {
    final actor = g.actor;
    final me = t.me;
    final children = <Widget>[
      Row(
        children: [
          CircleAvatar(radius: 7, backgroundColor: Look.player(g.phase == Phase.setup ? actor : g.current)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              g.phase == Phase.setup ? '${g.players[actor].name} is placing' : '${g.players[g.current].name}\'s turn',
              style: const TextStyle(
                fontFamily: 'Cinzel',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Look.parchment,
              ),
            ),
          ),
          if (g.dice case (final a, final b)) RollingDice(a, b, size: 30),
        ],
      ),
      const SizedBox(height: 8),
    ];

    if (me != null) {
      children.add(
        Row(
          children: [
            Expanded(
              child: Text(
                '${g.players[me].name}\'s hand',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white60),
              ),
            ),
            Text('${g.points(me)} / ${Rules.targetPoints} points', style: const TextStyle(color: Colors.white60)),
          ],
        ),
      );
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: BagChips(
            g.players[me].hand,
            size: 20,
            showZero: true,
            rates: g.phase == Phase.play ? {for (final r in Resource.values) r: g.tradeRate(me, r)} : null,
          ),
        ),
      );
    } else if (t.shared && !g.isOver) {
      children.add(
        Text(
          t.mustPass ? 'Hands are hidden until the device is passed.' : 'Hands are hidden while the bots play.',
          style: const TextStyle(color: Colors.white54),
        ),
      );
    }

    children.addAll(_moves(context));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  List<Widget> _moves(BuildContext context) {
    final me = t.me;
    if (g.isOver) return const [];
    if (!t.myMove || me == null) {
      final who = g.players[g.actor].name;
      return [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 10),
              Text(g.offer != null ? '$who is thinking about the offer…' : '$who is playing…'),
            ],
          ),
        ),
      ];
    }

    if (g.phase == Phase.setup) {
      final second = g.setupStep >= g.playerCount;
      final text = g.setupBunker != null
          ? 'Tap a glowing side next to it for its free Tunnel.'
          : second
          ? 'Place your second Bunker on a glowing corner. You get 1 of each resource around it.'
          : 'Place your Home Bunker on a glowing corner. No Apocalypse can destroy it.';
      return [_Hint(text)];
    }

    if (g.offer case final o?) {
      if (o.to == me) {
        final from = g.players[o.from].name;
        final left = Rules.maxCounters - o.counters;
        return [
          _Hint(o.counters == 0 ? '$from offers you a trade.' : '$from sends back a counter-offer.'),
          _OfferLine('You get', o.give),
          _OfferLine('You give', o.get),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: g.validate(AnswerOffer(me, accept: true)) == null
                      ? () => t.act(AnswerOffer(me, accept: true))
                      : null,
                  child: const Text('Accept'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => t.act(AnswerOffer(me, accept: false)),
                  child: const Text('Decline'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Tooltip(
            message: 'Send back a changed offer. $left more on this trade.',
            child: OutlinedButton.icon(
              onPressed: o.canCounter
                  ? () => showDialog<void>(context: context, builder: (_) => _CounterDialog(t, me, o))
                  : null,
              icon: const Icon(Icons.reply, size: 18),
              label: Text(o.canCounter ? 'Counter ($left left)' : 'No counters left: accept or decline'),
            ),
          ),
        ];
      }
      return [
        _Hint('Waiting for ${g.players[o.to].name} to answer your offer.'),
        OutlinedButton(onPressed: () => t.act(CancelOffer(me)), child: const Text('Withdraw the offer')),
      ];
    }

    if (!g.rolled) {
      return [
        FilledButton.icon(
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: () => t.act(Roll(me)),
          icon: const Icon(Icons.casino),
          label: const Text('Roll the dice', style: TextStyle(fontSize: 16)),
        ),
      ];
    }

    if (g.placingTotem) {
      return const [
        _Hint(
          'You rolled a 7. Tap any tile to move the totem there. You take 1 resource from a rival '
          'with a building on that tile. The next Flood or Volcano also hits the tile the totem stands on.',
        ),
      ];
    }

    final hand = g.players[me].hand;
    final free = [
      for (final e in g.buildings.entries)
        if (e.value.owner == me && e.value.stronghold && !g.expeditionsUsed.contains(e.key)) e.key,
    ];
    String? blocked(BuildKind k) {
      final (left, spots) = switch (k) {
        BuildKind.tunnel => (g.tunnelCount(me) < Rules.maxTunnels, g.tunnelSpots(me).isNotEmpty),
        BuildKind.bunker => (g.bunkers(me) < Rules.maxBunkers, g.bunkerSpots(me).isNotEmpty),
        BuildKind.stronghold => (
          g.strongholds(me) < Rules.maxStrongholds,
          g.buildings.values.any((b) => b.owner == me && !b.stronghold),
        ),
      };
      if (!left) return 'None left';
      if (!spots) return k == BuildKind.bunker ? 'No free corner on your Tunnels' : 'Nowhere to build';
      if (!hand.covers(Rules.cost(k))) return 'Need ${hand.shortfall(Rules.cost(k))}';
      return null;
    }

    final tool = s.tool;
    return [
      for (final (k, tk) in [
        (BuildKind.tunnel, Tool.tunnel),
        (BuildKind.bunker, Tool.bunker),
        (BuildKind.stronghold, Tool.stronghold),
      ])
        _BuildButton(kind: k, selected: tool == tk, blocked: blocked(k), onTap: () => t.setTool(tk)),
      if (free.isNotEmpty)
        _ToolButton(
          icon: Icons.explore,
          title: 'Send an Expedition (${free.length} left)',
          subtitle: 'Fetch what one tile next to a Stronghold makes this round',
          selected: tool == Tool.expedition,
          onTap: () => t.setTool(Tool.expedition),
        ),
      if (tool != Tool.none)
        _Hint(switch (tool) {
          Tool.tunnel => 'Tap a glowing side to dig a Tunnel.',
          Tool.bunker => 'Tap a glowing corner to build a Bunker.',
          Tool.stronghold => 'Tap one of your Bunkers to raise it into a Stronghold.',
          Tool.expedition => 'Tap a tile: the number shows what it gives this round.',
          Tool.none => '',
        }),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _trade(context, me),
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Trade'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              onPressed: () => t.act(EndTurn(me)),
              icon: const Icon(Icons.done),
              label: const Text('End turn'),
            ),
          ),
        ],
      ),
    ];
  }

  void _trade(BuildContext context, int me) {
    showDialog<void>(context: context, builder: (_) => _TradeDialog(t, me));
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(text, style: const TextStyle(color: Look.bronze)),
  );
}

/// Sending a changed offer back: it starts from the offer as it stands, seen from this side.
class _CounterDialog extends StatefulWidget {
  const _CounterDialog(this.t, this.me, this.offer);
  final TableCubit t;
  final int me;
  final Offer offer;

  @override
  State<_CounterDialog> createState() => _CounterDialogState();
}

class _CounterDialogState extends State<_CounterDialog> {
  late Bag give = widget.offer.get.copy();
  late Bag get = widget.offer.give.copy();

  @override
  Widget build(BuildContext context) {
    final g = widget.t.game;
    final o = widget.offer;
    final them = g.players[o.from].name;
    final hand = g.players[widget.me].hand;
    final counter = CounterOffer(widget.me, give, get);
    final error = g.validate(counter);
    final left = Rules.maxCounters - o.counters - 1;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
        decoration: Look.card(radius: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('COUNTER-OFFER', style: Look.label),
            const SizedBox(height: 4),
            Text(
              'Send $them a changed offer',
              style: const TextStyle(fontFamily: 'Cinzel', fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              left > 0
                  ? 'They can accept, decline or counter again ($left more counter${left == 1 ? '' : 's'} on this trade).'
                  : 'This is the last counter on this trade: they can only accept or decline it.',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 14),
            const Text('You give', style: TextStyle(color: Colors.white54, fontSize: 12)),
            BagPicker(value: give, max: hand, onChanged: (b) => setState(() => give = b)),
            const SizedBox(height: 8),
            const Text('You get', style: TextStyle(color: Colors.white54, fontSize: 12)),
            BagPicker(value: get, onChanged: (b) => setState(() => get = b)),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(error ?? '', style: const TextStyle(color: Look.ember, fontSize: 12)),
                ),
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: error == null
                      ? () {
                          if (widget.t.act(counter) == null) Navigator.pop(context);
                        }
                      : null,
                  child: Text('Send to $them'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OfferLine extends StatelessWidget {
  const _OfferLine(this.label, this.bag);
  final String label;
  final Bag bag;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(width: 72, child: Text(label)),
        Expanded(child: BagChips(bag)),
      ],
    ),
  );
}

class _BuildButton extends StatelessWidget {
  const _BuildButton({required this.kind, required this.selected, required this.blocked, required this.onTap});
  final BuildKind kind;
  final bool selected;
  final String? blocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final points = switch (kind) {
      BuildKind.tunnel => '',
      BuildKind.bunker => ' · ${Rules.bunkerPoints} point',
      BuildKind.stronghold => ' · ${Rules.strongholdPoints} points',
    };
    return _ToolButton(
      icon: Look.buildIcon(kind),
      title: 'Build a ${Look.buildName(kind)}$points',
      subtitle: blocked,
      cost: Rules.cost(kind),
      selected: selected,
      onTap: blocked == null ? onTap : null,
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.title,
    this.subtitle,
    this.cost,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Bag? cost;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    return Card(
      color: selected ? Look.bronzeDark : Colors.white.withValues(alpha: on ? 0.07 : 0.03),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Icon(icon, color: on ? Colors.white : Colors.white30),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontWeight: FontWeight.w600, color: on ? null : Colors.white38),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: TextStyle(fontSize: 12, color: on ? Colors.white60 : Colors.orange.shade200),
                      ),
                  ],
                ),
              ),
              if (cost != null) BagChips(cost!, size: 14),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Trading ---------------------------------------------------------------------------------

class _TradeDialog extends StatefulWidget {
  const _TradeDialog(this.t, this.me);
  final TableCubit t;
  final int me;

  @override
  State<_TradeDialog> createState() => _TradeDialogState();
}

class _TradeDialogState extends State<_TradeDialog> {
  Resource? give;
  Resource? get;
  late int to = (widget.me + 1) % widget.t.game.playerCount;
  Bag offer = Bag();
  Bag ask = Bag();

  Game get g => widget.t.game;

  static const _heading = TextStyle(
    fontFamily: 'Cinzel',
    fontSize: 17,
    fontWeight: FontWeight.w700,
    color: Look.parchment,
  );
  static const _note = TextStyle(color: Colors.white54, fontSize: 12);

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final hand = g.players[me].hand;
    final canBank = give != null && get != null && give != get;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: Look.card(radius: 16),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('THE MARKET', style: Look.label)),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              Row(
                children: [
                  const Text('Your hand', style: _note),
                  const SizedBox(width: 10),
                  Expanded(child: BagChips(hand)),
                ],
              ),
              const SizedBox(height: 14),
              const Text('With the bank', style: _heading),
              const Text('Harbours you have a building on give a better rate.', style: _note),
              const SizedBox(height: 10),
              _row('Give', [
                for (final r in Resource.values)
                  _ResourceCard(
                    r,
                    badge: '${g.tradeRate(me, r)}:1',
                    selected: give == r,
                    enabled: hand[r] >= g.tradeRate(me, r),
                    onTap: () => setState(() => give = r),
                  ),
              ]),
              const SizedBox(height: 8),
              _row('Get', [
                for (final r in Resource.values)
                  _ResourceCard(r, selected: get == r, enabled: r != give, onTap: () => setState(() => get = r)),
              ]),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (canBank) ...[
                    Text('${g.tradeRate(me, give!)}', style: _heading),
                    const SizedBox(width: 4),
                    ResourceIcon(give!, size: 22),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(Icons.arrow_forward, size: 18, color: Look.bronze),
                    ),
                    const Text('1', style: _heading),
                    const SizedBox(width: 4),
                    ResourceIcon(get!, size: 22),
                  ] else
                    const Text('Pick what to give and what to get.', style: _note),
                  const Spacer(),
                  FilledButton(
                    onPressed: canBank
                        ? () {
                            if (widget.t.act(BankTrade(me, give!, get!)) == null) setState(() => give = get = null);
                          }
                        : null,
                    child: const Text('Trade with the bank'),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Divider(color: Look.bronzeDark, height: 1),
              ),
              const Text('Offer to a player', style: _heading),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < g.playerCount; i++)
                    if (i != me) _playerChoice(i),
                ],
              ),
              const SizedBox(height: 12),
              const Text('You give', style: _note),
              BagPicker(value: offer, max: hand, onChanged: (b) => setState(() => offer = b)),
              const SizedBox(height: 8),
              const Text('You get', style: _note),
              BagPicker(value: ask, onChanged: (b) => setState(() => ask = b)),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: offer.isEmpty && ask.isEmpty
                      ? null
                      : () {
                          if (widget.t.act(OfferTrade(me, to, offer, ask)) == null) Navigator.pop(context);
                        },
                  child: Text('Offer to ${g.players[to].name}'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(String label, List<Widget> cards) => Row(
    children: [
      SizedBox(width: 40, child: Text(label, style: _note)),
      Expanded(child: Wrap(spacing: 6, runSpacing: 6, children: cards)),
    ],
  );

  Widget _playerChoice(int i) {
    final chosen = to == i;
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: () => setState(() => to = i),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
        decoration: BoxDecoration(
          color: chosen ? Look.bronze.withValues(alpha: 0.14) : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: chosen ? Look.bronze : Colors.white12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Sigil(i, g.players[i].name, size: 28),
            const SizedBox(width: 8),
            Text(g.players[i].name),
            const SizedBox(width: 6),
            Text('${g.players[i].hand.total} cards', style: _note),
          ],
        ),
      ),
    );
  }
}

/// One resource to choose in the market: its picture, its name and (for giving) the rate.
class _ResourceCard extends StatelessWidget {
  const _ResourceCard(this.r, {required this.selected, required this.enabled, required this.onTap, this.badge});
  final Resource r;
  final bool selected, enabled;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.35,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 70,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: selected ? Look.bronze.withValues(alpha: 0.16) : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? Look.bronze : Colors.white12, width: selected ? 1.6 : 1),
            boxShadow: [if (selected) BoxShadow(color: Look.bronze.withValues(alpha: 0.3), blurRadius: 12)],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ResourceIcon(r, size: 32),
              const SizedBox(height: 2),
              Text(r.label, style: const TextStyle(fontSize: 11, color: Colors.white70)),
              if (badge != null)
                Text(
                  badge!,
                  style: const TextStyle(fontFamily: 'Cinzel', fontSize: 12, color: Look.bronze),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Players and the log ---------------------------------------------------------------------

class _Players extends StatelessWidget {
  const _Players(this.t);
  final TableCubit t;

  @override
  Widget build(BuildContext context) {
    final g = t.game;
    return Column(
      children: [
        for (var p = 0; p < g.playerCount; p++)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              border: Border.all(color: p == g.actor && !g.isOver ? Look.player(p) : Colors.transparent, width: 2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                CircleAvatar(radius: 7, backgroundColor: Look.player(p)),
                const SizedBox(width: 8),
                if (t.isBot(p))
                  const Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.smart_toy, size: 15))
                else if (t.isAway(p))
                  const Tooltip(
                    message: 'Away: a bot plays for them until they are back',
                    child: Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.wifi_off, size: 15)),
                  )
                else if (t.online != null && p == t.me)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: Text('(you)', style: TextStyle(fontSize: 12)),
                  ),
                Expanded(child: Text(g.players[p].name, overflow: TextOverflow.ellipsis)),
                Tooltip(
                  message: 'Bunkers · Strongholds · cards in hand · harbours',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _stat(Icons.cottage_outlined, g.bunkers(p)),
                      _stat(Icons.fort_outlined, g.strongholds(p)),
                      _stat(Icons.style_outlined, g.players[p].hand.total),
                      if (g.harboursOf(p).isNotEmpty) _stat(Icons.anchor, g.harboursOf(p).length),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${g.points(p)}',
                  style: const TextStyle(
                    fontFamily: 'Cinzel',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Look.parchment,
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(Icons.star, size: 16, color: Color(0xFFE3B04B)),
              ],
            ),
          ),
      ],
    );
  }
}

Widget _stat(IconData icon, int n) => Padding(
  padding: const EdgeInsets.only(left: 8),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: Colors.white38),
      const SizedBox(width: 2),
      Text('$n', style: const TextStyle(fontSize: 12, color: Colors.white70)),
    ],
  ),
);

class _Log extends StatelessWidget {
  const _Log(this.g);
  final Game g;

  @override
  Widget build(BuildContext context) {
    final lines = g.log.reversed.take(40).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('What happened', style: TextStyle(color: Colors.white60)),
        const SizedBox(height: 4),
        for (var i = 0; i < lines.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1.5),
            child: Text(lines[i], style: TextStyle(fontSize: 13, color: i == 0 ? Colors.white : Colors.white60)),
          ),
      ],
    );
  }
}

// ---- Overlays --------------------------------------------------------------------------------

class _PassCurtain extends StatelessWidget {
  const _PassCurtain(this.t);
  final TableCubit t;

  @override
  Widget build(BuildContext context) {
    final g = t.game;
    final p = g.actor;
    final name = g.players[p].name;
    final why = switch (g.phase) {
      Phase.setup => 'Time to place your Bunker.',
      _ when g.offer?.to == p && g.offer!.counters > 0 =>
        '${g.players[g.offer!.from].name} sends back a counter-offer.',
      _ when g.offer?.to == p => '${g.players[g.offer!.from].name} offers you a trade.',
      _ when g.offer?.from == p => 'Your offer has been answered.',
      _ => 'It is your turn.',
    };
    // Fully opaque: the hand on the panel behind must not show through.
    return Positioned.fill(
      child: DecoratedBox(
        decoration: const BoxDecoration(color: Look.deepSea),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: 0.35,
              child: Image.asset(
                'assets/isles/board/title.webp',
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox(),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(radius: 0.9, colors: [Color(0x9904070A), Color(0xF204070A)]),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Sigil(p, name, size: 84),
                    const SizedBox(height: 22),
                    const Text('PASS THE DEVICE TO', style: Look.label),
                    const SizedBox(height: 6),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Cinzel',
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                        color: Look.parchment,
                        shadows: [Shadow(color: Colors.black, blurRadius: 12)],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(why, style: const TextStyle(color: Colors.white70, fontSize: 16)),
                    const SizedBox(height: 28),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Color.lerp(Look.player(p), Colors.black, 0.35),
                        side: const BorderSide(color: Look.bronze),
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 18),
                      ),
                      onPressed: t.takeDevice,
                      child: Text(
                        'I am $name',
                        style: const TextStyle(fontFamily: 'Cinzel', fontSize: 18, color: Look.parchment),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GameOver extends StatelessWidget {
  const _GameOver(this.t);
  final TableCubit t;

  static const _ranks = ['I', 'II', 'III', 'IV', 'V', 'VI'];

  @override
  Widget build(BuildContext context) {
    final g = t.game;
    final order = [for (var i = 0; i < g.playerCount; i++) i]..sort((a, b) => g.points(b).compareTo(g.points(a)));
    final w = g.winner!;
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.72),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.fromLTRB(26, 28, 26, 22),
          decoration: Look.card(radius: 18, glow: 0.12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Sigil(w, g.players[w].name, size: 76),
              const SizedBox(height: 16),
              const Text('THE ISLAND IS WON', style: Look.label),
              const SizedBox(height: 4),
              Text(
                g.players[w].name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cinzel',
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: Look.parchment,
                  shadows: [Shadow(color: Look.player(w).withValues(alpha: 0.6), blurRadius: 18)],
                ),
              ),
              Text('in round ${g.round}', style: const TextStyle(color: Colors.white54)),
              const SizedBox(height: 18),
              const Divider(color: Look.bronzeDark, height: 1),
              const SizedBox(height: 10),
              for (final (i, p) in order.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 34,
                        child: Text(
                          _ranks[i],
                          style: TextStyle(fontFamily: 'Cinzel', color: i == 0 ? Look.bronze : Colors.white38),
                        ),
                      ),
                      CircleAvatar(radius: 6, backgroundColor: Look.player(p)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(g.players[p].name, overflow: TextOverflow.ellipsis)),
                      _stat(Icons.cottage_outlined, g.bunkers(p)),
                      _stat(Icons.fort_outlined, g.strongholds(p)),
                      const SizedBox(width: 12),
                      Text(
                        '${g.points(p)}',
                        style: const TextStyle(
                          fontFamily: 'Cinzel',
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                          color: Look.parchment,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Home')),
                  if (t.online == null) const SizedBox(width: 12),
                  if (t.online == null)
                    FilledButton(
                      onPressed: () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
                          builder: (_) => TableScreen(
                            config: GameConfig(
                              seed: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
                              names: g.config.names,
                            ),
                            seats: t.seats,
                          ),
                        ),
                      ),
                      child: const Text('Play again'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
