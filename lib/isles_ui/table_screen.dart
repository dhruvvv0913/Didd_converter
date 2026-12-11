/// A match of the new game on one device: solo against bots, or pass & play.
library;

import 'dart:async';

import 'package:flutter/material.dart' hide Action;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/prefs.dart';
import '../isles/isles.dart';
import '../online/room_session.dart';
import 'board.dart';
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
    return Padding(
      padding: const EdgeInsets.all(8),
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
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE53935)),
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
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 12),
          if (t.online != null && !g.isOver) _TurnTimer(t),
          Expanded(child: _EventChip(g)),
          if (!g.isOver && (t.online == null || (t.online!.isHost && !t.online!.endedEarly)))
            IconButton(
              key: const Key('endMatch'),
              tooltip: 'End match',
              icon: const Icon(Icons.stop_circle_outlined, color: Color(0xFFFF6B6B)),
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
      decoration: BoxDecoration(color: Look.panel.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(14)),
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
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          if (g.dice case (final a, final b)) _Dice(a, b),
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
        return [
          _Hint('${g.players[o.from].name} offers you a trade.'),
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
    child: Text(text, style: const TextStyle(color: Colors.tealAccent)),
  );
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

class _Dice extends StatelessWidget {
  const _Dice(this.a, this.b);
  final int a, b;

  @override
  Widget build(BuildContext context) {
    Widget die(int n) => Container(
      width: 30,
      height: 30,
      margin: const EdgeInsets.only(left: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: const Color(0xFFF5ECD7), borderRadius: BorderRadius.circular(6)),
      child: Text(
        '$n',
        style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w800, fontSize: 16),
      ),
    );
    final sum = a + b;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        die(a),
        die(b),
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Text(
            '= $sum',
            style: TextStyle(fontWeight: FontWeight.w700, color: sum == 7 ? Colors.white54 : null),
          ),
        ),
      ],
    );
  }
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
      color: selected ? Colors.teal.shade800 : Colors.white.withValues(alpha: on ? 0.07 : 0.03),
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

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final hand = g.players[me].hand;
    Widget pick(Resource r, bool selected, bool enabled, VoidCallback onTap, String label) => ChoiceChip(
      selected: selected,
      onSelected: enabled ? (_) => setState(onTap) : null,
      avatar: Icon(Look.resourceIcon(r), size: 16, color: Look.resource(r)),
      label: Text(label),
    );
    return AlertDialog(
      title: const Text('Trade'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('With the bank', style: TextStyle(fontWeight: FontWeight.w700)),
              const Text(
                'Harbours you have a building on give a better rate.',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
              const SizedBox(height: 8),
              const Text('Give'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in Resource.values)
                    pick(
                      r,
                      give == r,
                      hand[r] >= g.tradeRate(me, r),
                      () => give = r,
                      '${g.tradeRate(me, r)} ${r.label}',
                    ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('Get'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in Resource.values) pick(r, get == r, r != give, () => get = r, '1 ${r.label}'),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: give != null && get != null && give != get
                      ? () {
                          if (widget.t.act(BankTrade(me, give!, get!)) == null) setState(() => give = get = null);
                        }
                      : null,
                  child: const Text('Trade with the bank'),
                ),
              ),
              const Divider(height: 28),
              const Text('Offer to a player', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  for (var i = 0; i < g.playerCount; i++)
                    if (i != me)
                      ChoiceChip(
                        selected: to == i,
                        onSelected: (_) => setState(() => to = i),
                        avatar: CircleAvatar(backgroundColor: Look.player(i), radius: 6),
                        label: Text('${g.players[i].name} (${g.players[i].hand.total} cards)'),
                      ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('You give'),
              BagPicker(value: offer, max: hand, onChanged: (b) => setState(() => offer = b)),
              const SizedBox(height: 8),
              const Text('You get'),
              BagPicker(value: ask, onChanged: (b) => setState(() => ask = b)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        FilledButton(
          onPressed: offer.isEmpty && ask.isEmpty
              ? null
              : () {
                  if (widget.t.act(OfferTrade(me, to, offer, ask)) == null) Navigator.pop(context);
                },
          child: Text('Offer to ${g.players[to].name}'),
        ),
      ],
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
                Flexible(
                  flex: 2,
                  child: Tooltip(
                    message: 'Bunkers · Strongholds · cards in hand · harbours',
                    child: Text(
                      '${g.bunkers(p)}B ${g.strongholds(p)}S · ${g.players[p].hand.total} cards'
                      '${g.harboursOf(p).isEmpty ? '' : ' · ${g.harboursOf(p).length}⚓'}',
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 12, color: Colors.white60),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text('${g.points(p)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const Icon(Icons.star, size: 16, color: Colors.amber),
              ],
            ),
          ),
      ],
    );
  }
}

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
      _ when g.offer?.to == p => '${g.players[g.offer!.from].name} offers you a trade.',
      _ when g.offer?.from == p => 'Your offer has been answered.',
      _ => 'It is your turn.',
    };
    return Positioned.fill(
      child: Container(
        color: Look.deepSea.withValues(alpha: 0.96),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.phone_android, size: 56, color: Look.player(p)),
            const SizedBox(height: 12),
            Text('Pass the device to $name', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(why, style: const TextStyle(color: Colors.white70, fontSize: 16)),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Look.player(p),
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
              ),
              onPressed: t.takeDevice,
              child: Text('I am $name', style: const TextStyle(fontSize: 18, color: Colors.white)),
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

  @override
  Widget build(BuildContext context) {
    final g = t.game;
    final order = [for (var i = 0; i < g.playerCount; i++) i]..sort((a, b) => g.points(b).compareTo(g.points(a)));
    final w = g.winner!;
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.7),
        alignment: Alignment.center,
        child: Card(
          color: Look.panel,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.emoji_events, size: 56, color: Look.player(w)),
                  Text('${g.players[w].name} wins!', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  Text('in round ${g.round}', style: const TextStyle(color: Colors.white60)),
                  const SizedBox(height: 16),
                  for (final p in order)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          CircleAvatar(radius: 7, backgroundColor: Look.player(p)),
                          const SizedBox(width: 8),
                          Expanded(child: Text(g.players[p].name)),
                          Text(
                            '${g.bunkers(p)} Bunkers, ${g.strongholds(p)} Strongholds   ',
                            style: const TextStyle(color: Colors.white60, fontSize: 12),
                          ),
                          Text('${g.points(p)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),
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
        ),
      ),
    );
  }
}
