import 'package:flutter/material.dart';
import '../../core/game_core.dart';

import 'common.dart';
import 'panels.dart';
import 'style.dart';

/// Orders that can target a tile, in display order.
List<ActOrder> tileOrderCandidates(Hex h) => [
      BuildOutpost(h),
      Tunnel(h),
      RefugeeOutpost(h),
      Upgrade(h),
      BuildObservatory(h),
      BuildImprovement(Improvement.warehouse, h),
      BuildImprovement(Improvement.weatherTower, h),
      ControlledBurn(h),
    ];

bool _isAffordability(String error) =>
    error.startsWith('You cannot afford') || error.startsWith('You do not have enough Cures');

final _orderPrefix = RegExp(r'^Order \d+ \(\w+\): ');

/// Null if [order] is impossible for the viewer right now (hide it); '' if it can be
/// added to [draft]; otherwise the reason it can't be added yet.
String? orderStatus(PlayerView view, List<ActOrder> draft, ActOrder order) {
  final me = view.viewer;
  final alone = view.validate(SubmitAct(me, [order]));
  if (alone != null && !_isAffordability(alone)) return null;
  final error = view.validate(SubmitAct(me, [...draft, order]));
  if (error == null) return '';
  if (error.startsWith('You cannot afford')) {
    final left = view.me.res - draftCost(view, draft);
    return 'Short of ${left.lacking(Engine.orderCost(view.state, me, order))}';
  }
  return error.replaceFirst(_orderPrefix, '');
}

ResourceBag draftCost(PlayerView view, List<ActOrder> draft) {
  final total = ResourceBag();
  for (final o in draft) {
    total.add(Engine.orderCost(view.state, view.viewer, o));
  }
  return total;
}

String orderHint(ActOrder o) => switch (o) {
      BuildOutpost() => 'Produces 1 each round. +1 Legacy.',
      RefugeeOutpost() => 'You lost everything: start again for free.',
      Tunnel() => 'Deepminers ability: an Outpost on any free Mountain.',
      Upgrade() => 'More production and Legacy, but needs Food each era.',
      BuildObservatory() => 'See disasters 2 rounds ahead; sell or proclaim forecasts. +2 Legacy.',
      BuildImprovement(improvement: Improvement.warehouse) => 'Store up to ${Rules.warehouseStorageLimit} resources.',
      BuildImprovement() => 'Steer cyclones by up to ${Rules.weatherTowerSteerLanes} lanes.',
      ControlledBurn() => 'Ashborn ability: turn this Forest into fireproof Ashland now.',
      Restore() => 'Collapse −1 and +${Rules.restorationHonor} Honor. Only one player per round succeeds.',
      UseCure() => 'Cure your infection.',
      HospitalCure() => 'Pay ${Rules.hospitalCureFood} Food at the Hospital to cure yourself.',
      Brew() => 'Healers: brew Cures to use or trade.',
      CastOmen() => 'Secret: this round\'s disaster strikes 1 harder.',
      Contribute() || RottenPledge() => '',
    };

/// Why a queued order is worth it, in one line (shown under each order in the list, so the
/// Advisor's suggestions explain themselves).
String orderPurpose(PlayerView view, ActOrder o) {
  final s = view.state;
  switch (o) {
    case Contribute(:final project):
      if (s.current case final cur? when ProjectType.forDisaster(cur.card.type) == project) {
        return "Weakens this round's ${cur.card.type.label} if the level is finished in time.";
      }
      final next = (s.schedule.entries.where((e) => e.key > s.round && ProjectType.forDisaster(e.value.type) == project).toList()
            ..sort((a, b) => a.key - b.key))
          .firstOrNull;
      if (next != null) return 'Prepares for the ${next.value.type.label} forecast for round ${next.key}. Earns Honor.';
      final against = DisasterType.values.where((d) => ProjectType.forDisaster(d) == project).map((d) => d.label).join(' and ');
      return 'Earns Honor and readies the island for the $against.';
    case RottenPledge():
      return 'Secret: announced as a pledge, but builds nothing.';
    case BuildOutpost(:final hex):
      final r = s.tiles[hex]?.terrain.produces;
      return r == null ? orderHint(o) : 'Produces 1 ${r.label} each round. +1 Legacy.';
    default:
      return orderHint(o);
  }
}

/// Scrolls its child into view once, when it first appears.
class _ScrollIntoView extends StatefulWidget {
  const _ScrollIntoView({super.key, required this.child});

  final Widget child;

  @override
  State<_ScrollIntoView> createState() => _ScrollIntoViewState();
}

class _ScrollIntoViewState extends State<_ScrollIntoView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 250), alignment: 0.05);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The Act phase: build up a secret list of orders, then submit it.
class ActPanel extends StatelessWidget {
  const ActPanel({
    super.key,
    required this.view,
    required this.draft,
    required this.selected,
    required this.onAdd,
    required this.onRemove,
    this.onAdvise,
  });

  /// Replaces the draft with the advisor's suggestion.
  final VoidCallback? onAdvise;

  final PlayerView view;
  final List<ActOrder> draft;
  final Hex? selected;
  final ValueChanged<ActOrder> onAdd;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final s = view.state;
    final me = view.me;
    final submitted = s.submittedActs[me.id];
    if (submitted != null) {
      return ListView(padding: const EdgeInsets.all(12), children: [
        const Card(
          child: ListTile(
            leading: Icon(Icons.task_alt),
            title: Text('Your orders are in'),
            subtitle: Text('Waiting for the others. Orders resolve together, then the disaster strikes.'),
          ),
        ),
        for (final o in submitted) ListTile(dense: true, leading: const Icon(Icons.chevron_right), title: Text(orderLabel(o, s))),
        if (submitted.isEmpty) const ListTile(dense: true, title: Text('You passed this round.')),
      ]);
    }
    final cost = draftCost(view, draft);
    final left = me.res - cost;
    final h = selected;
    final tileOrders = h == null
        ? const <(ActOrder, String)>[]
        : [
            for (final o in tileOrderCandidates(h))
              if (orderStatus(view, draft, o) case final status?) (o, status),
          ];
    final general = [
      for (final o in _generalCandidates(view, left))
        if (orderStatus(view, draft, o) case final status?) (o, status),
    ];

    return ListView(padding: const EdgeInsets.all(12), children: [
      CurrentDisasterCard(state: s),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Left after your orders', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            BagView(left, showZero: true, size: 18),
            if (left.basicTotal > me.storageLimit)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Storage limit ${me.storageLimit}: the extra ${left.basicTotal - me.storageLimit} will be lost '
                  'at the end of the round. Queue more orders, such as a pledge, to use it.',
                  style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
                ),
              ),
          ]),
        ),
      ),
      SectionTitle(
        'Your orders (${draft.length})',
        trailing: onAdvise == null
            ? null
            : TextButton.icon(onPressed: onAdvise, icon: const Icon(Icons.auto_awesome, size: 16), label: const Text('Advisor')),
      ),
      if (draft.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text('No orders yet. Tap a tile on the map, or pick an order below.', style: TextStyle(color: Colors.white60)),
        ),
      for (var i = 0; i < draft.length; i++)
        ListTile(
          dense: true,
          leading: CircleAvatar(radius: 12, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
          title: Text(orderLabel(draft[i], s)),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            BagView(Engine.orderCost(s, me.id, draft[i]), dense: true, size: 14),
            if (orderPurpose(view, draft[i]) case final why when why.isNotEmpty)
              Text(why, style: const TextStyle(fontSize: 12, color: Colors.white60)),
          ]),
          trailing: IconButton(icon: const Icon(Icons.close), tooltip: 'Remove', onPressed: () => onRemove(i)),
        ),
      if (h != null) ...[
        // A new tile tapped on the map: bring its orders on screen (they sit below the fold).
        _ScrollIntoView(key: ValueKey(h), child: const SectionTitle('Selected tile')),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(tileDescription(s, h))),
        if (tileOrders.isEmpty)
          const Padding(
            padding: EdgeInsets.all(4),
            child: Text('Nothing you can build here.', style: TextStyle(color: Colors.white60)),
          ),
        for (final (o, status) in tileOrders) _OrderTile(view: view, order: o, status: status, onAdd: onAdd),
      ] else
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: Text('Tip: glowing tiles are where you can build a new Outpost. Tap one of your own buildings to upgrade it.',
              style: TextStyle(color: Colors.white60)),
        ),
      if (general.isNotEmpty) ...[
        const SectionTitle('Other orders'),
        for (final (o, status) in general) _OrderTile(view: view, order: o, status: status, onAdd: onAdd),
      ],
      const SectionTitle('Pledge to the shared defenses'),
      // This round's defense first: it is the one that changes what the strike does.
      for (final type in [
        if (s.current case final cur?) ProjectType.forDisaster(cur.card.type),
        for (final t in ProjectType.values)
          if (s.current == null || t != ProjectType.forDisaster(s.current!.card.type)) t,
      ])
        if (projectInPlay(s, type) && s.projects[type]!.pledgedLevel < ProjectType.maxLevel) _PledgeRow(view: view, type: type, left: left, onAdd: onAdd),
    ]);
  }

  static List<ActOrder> _generalCandidates(PlayerView view, ResourceBag left) {
    final grain = left[Resource.grain].clamp(0, Rules.hospitalCureFood);
    final hospitalBag = ResourceBag.of(grain: grain, fish: Rules.hospitalCureFood - grain);
    return [
      const Restore(),
      const UseCure(),
      HospitalCure(hospitalBag),
      const Brew(1),
      const Brew(2),
      const CastOmen(),
    ];
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({required this.view, required this.order, required this.status, required this.onAdd});

  final PlayerView view;
  final ActOrder order;
  final String status;
  final ValueChanged<ActOrder> onAdd;

  @override
  Widget build(BuildContext context) {
    final cost = Engine.orderCost(view.state, view.viewer, order);
    final ok = status.isEmpty;
    final hint = orderHint(order);
    return Card(
      color: order is CastOmen ? const Color(0xFF3B1E2E) : null,
      child: ListTile(
        title: Text(orderLabel(order, view.state)),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (cost.isNotEmpty) BagView(cost, dense: true, size: 14) else const Text('Free'),
          if (hint.isNotEmpty) Text(hint, style: const TextStyle(fontSize: 12)),
          if (!ok) Text(status, style: const TextStyle(fontSize: 12, color: Colors.orangeAccent)),
        ]),
        trailing: IconButton.filledTonal(
          tooltip: 'Add to your orders',
          onPressed: ok ? () => onAdd(order) : null,
          icon: const Icon(Icons.add),
        ),
      ),
    );
  }
}

class _PledgeRow extends StatelessWidget {
  const _PledgeRow({required this.view, required this.type, required this.left, required this.onAdd});

  final PlayerView view;
  final ProjectType type;
  final ResourceBag left;
  final ValueChanged<ActOrder> onAdd;

  @override
  Widget build(BuildContext context) {
    final p = view.state.projects[type]!;
    final max = _clamp(p.pledgedRemaining.minWith(left));
    final cur = view.state.current;
    final urgent = cur != null && ProjectType.forDisaster(cur.card.type) == type;
    return ListTile(
      dense: true,
      tileColor: urgent ? const Color(0xFF3A2226) : null,
      shape: urgent ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)) : null,
      leading: Icon(Style.projectIcon(type), color: urgent ? Colors.orangeAccent : null),
      title: Text('${type.label} (level ${p.pledgedLevel}, next ${p.pledgedLevel + 1})'),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        BagView(p.pledgedRemaining, dense: true, size: 14),
        if (urgent)
          Text(
            "Finish this level now to weaken this round's ${cur.card.type.label} by 1",
            style: const TextStyle(fontSize: 12, color: Colors.orangeAccent),
          ),
      ]),
      trailing: OutlinedButton(
        onPressed: max.isEmpty
            ? null
            : () async {
                final order = await showDialog<ActOrder>(
                  context: context,
                  builder: (_) => _PledgeDialog(view: view, type: type, max: max),
                );
                if (order != null) onAdd(order);
              },
        child: const Text('Pledge'),
      ),
    );
  }

  static ResourceBag _clamp(ResourceBag b) {
    final out = ResourceBag();
    for (final r in Resource.values) {
      out[r] = b[r] < 0 ? 0 : b[r];
    }
    return out;
  }
}

class _PledgeDialog extends StatefulWidget {
  const _PledgeDialog({required this.view, required this.type, required this.max});

  final PlayerView view;
  final ProjectType type;
  final ResourceBag max;

  @override
  State<_PledgeDialog> createState() => _PledgeDialogState();
}

class _PledgeDialogState extends State<_PledgeDialog> {
  late ResourceBag bag = widget.max.copy();
  bool rotten = false;

  @override
  Widget build(BuildContext context) {
    final me = widget.view.me;
    final canRot = me.isActiveSalvager && !me.rottenPledgeUsed;
    final needs = widget.view.state.projects[widget.type]!.pledgedRemaining;
    return AlertDialog(
      title: Text('Pledge to the ${widget.type.label}'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Text('Still needed: '), Flexible(child: BagView(needs, dense: true))]),
          const SizedBox(height: 12),
          BagEditor(
            value: bag,
            max: widget.max,
            resources: [for (final r in Resource.values) if (needs[r] > 0) r],
            onChanged: (ResourceBag b) => setState(() => bag = b),
          ),
          const SizedBox(height: 12),
          Text('Honor if it completes a level: ${Rules.honorValue(bag)}${bag.isEmpty ? '' : ' (+ top-contributor bonus)'}'),
          if (canRot)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: rotten,
              onChanged: (v) => setState(() => rotten = v ?? false),
              title: const Text('Rotten Pledge (Salvager, once per game)'),
              subtitle: const Text('Looks like a normal pledge, but adds nothing real. A strike may reveal it.'),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: bag.isEmpty
              ? null
              : () => Navigator.pop(context, rotten ? RottenPledge(widget.type, bag) : Contribute(widget.type, bag)),
          child: Text(rotten ? 'Pledge (rotten)' : 'Pledge'),
        ),
      ],
    );
  }
}

/// The Forecast phase: look at what is coming and use forecast abilities.
class ForecastPanel extends StatelessWidget {
  const ForecastPanel({
    super.key,
    required this.view,
    required this.perform,
    required this.gustMode,
    required this.gustFrom,
    required this.onGustMode,
    required this.done,
  });

  final PlayerView view;
  final String? Function(GameAction) perform;
  final bool gustMode;
  final Hex? gustFrom;
  final ValueChanged<bool> onGustMode;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final s = view.state;
    final me = view.viewer;
    void act(GameAction a) => showError(context, perform(a));
    final steers = [
      for (final shift in [-2, -1, 1, 2])
        if (view.validate(Steer(me, shift)) == null) shift,
    ];
    final cur = s.current;
    final canGust = cur != null &&
        cur.targets.any((from) => from.neighbors.any((to) => view.validate(Gust(me, from, to)) == null));
    final quarantineTargets = [
      for (final p in s.players)
        if (view.validate(Quarantine(me, p.id)) == null) p,
    ];
    final canProclaim = view.validate(Proclaim(me)) == null;
    final hasAbility = steers.isNotEmpty || canGust || quarantineTargets.isNotEmpty || canProclaim;

    return ListView(padding: const EdgeInsets.all(12), children: [
      CurrentDisasterCard(state: s),
      if (s.round > 1) RoundReport(view: view, round: s.round - 1, expanded: true),
      if (!hasAbility)
        const Padding(
          padding: EdgeInsets.all(8),
          child: Text('Study the map: red tiles are this round\'s targets. Press Continue when you are ready to negotiate.',
              style: TextStyle(color: Colors.white70)),
        ),
      if (steers.isNotEmpty) ...[
        const SectionTitle('Steer the cyclone'),
        Wrap(spacing: 8, children: [
          for (final shift in steers)
            OutlinedButton.icon(
              onPressed: done ? null : () => act(Steer(me, shift)),
              icon: Icon(shift < 0 ? Icons.west : Icons.east),
              label: Text('${shift.abs()} lane${shift.abs() > 1 ? 's' : ''} ${shift < 0 ? 'left' : 'right'}'),
            ),
        ]),
      ],
      if (canGust) ...[
        const SectionTitle('Gust (once per era)'),
        if (!gustMode)
          OutlinedButton.icon(
            onPressed: done ? null : () => onGustMode(true),
            icon: const Icon(Icons.air),
            label: const Text('Push a target to a neighbouring tile'),
          )
        else
          Card(
            color: const Color(0xFF1F3A4A),
            child: ListTile(
              leading: const Icon(Icons.touch_app),
              title: Text(gustFrom == null ? 'Tap a red target tile' : 'Now tap a glowing neighbour of $gustFrom'),
              trailing: TextButton(onPressed: () => onGustMode(false), child: const Text('Cancel')),
            ),
          ),
      ],
      if (quarantineTargets.isNotEmpty) ...[
        const SectionTitle('Quarantine (once per era)'),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text('The quarantined player cannot trade this round.', style: TextStyle(fontSize: 12)),
        ),
        Wrap(spacing: 8, children: [
          for (final p in quarantineTargets)
            OutlinedButton(onPressed: done ? null : () => act(Quarantine(me, p.id)), child: Text(p.name)),
        ]),
      ],
      if (canProclaim) ...[
        const SectionTitle('Observatory'),
        ListTile(
          leading: const Icon(Icons.campaign),
          title: const Text('Proclaim the forecast'),
          subtitle: const Text('Show everyone the next disasters (you could sell them instead during negotiation).'),
          trailing: OutlinedButton(onPressed: () => act(Proclaim(me)), child: const Text('Proclaim')),
        ),
      ],
    ]);
  }
}
