import 'package:flutter/material.dart';
import '../../core/game_core.dart';

import 'common.dart';
import 'panels.dart';
import 'style.dart';

/// The Negotiate phase: offers, gifts, the Market and Obsidian sales.
class TradePanel extends StatefulWidget {
  const TradePanel({super.key, required this.view, required this.perform});

  final PlayerView view;
  final String? Function(GameAction) perform;

  @override
  State<TradePanel> createState() => _TradePanelState();
}

class _TradePanelState extends State<TradePanel> {
  int? partner;
  ResourceBag give = ResourceBag();
  ResourceBag get = ResourceBag();
  int giveCures = 0;
  int getCures = 0;
  bool smuggle = false;
  bool forecast = false;
  Resource marketGive = Resource.timber;
  Resource marketGet = Resource.stone;
  ResourceBag obsidianGet = ResourceBag();

  static final _askMax = ResourceBag.of(timber: 6, stone: 6, grain: 6, fish: 6, coal: 6, obsidian: 2);

  /// The "Make an offer" section, scrolled to when countering.
  final _composer = GlobalKey();

  /// Starts a reply to [o]: the same deal from your side, ready to adjust (the original stays open).
  void _counter(TradeOffer o) {
    final my = view.me;
    setState(() {
      partner = o.from;
      give = o.get.minWith(my.res);
      get = o.give.minWith(_askMax);
      giveCures = o.getCures.clamp(0, my.cures.length);
      getCures = o.giveCures.clamp(0, 3);
      smuggle = false;
      forecast = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _composer.currentContext;
      if (target != null && target.mounted) {
        Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 300), alignment: 0.05);
      }
    });
  }

  PlayerView get view => widget.view;
  int get me => view.viewer;

  /// Asks the heuristic bot what it would do in this seat now, and shows it without doing it:
  /// an offer fills the form, a Market trade sets the Market, anything else is explained.
  void _suggest() {
    final s = view.state;
    final names = [for (final p in s.players) p.name];
    final idea = HeuristicBot(me, s.round * 131 + 3).decide(view);
    String message;
    switch (idea) {
      case ProposeTrade(:final to, give: final g, get: final w, :final giveCures, :final getCures):
        setState(() {
          partner = to;
          give = g.copy();
          get = w.copy();
          this.giveCures = giveCures;
          this.getCures = getCures;
          smuggle = false;
          forecast = false;
        });
        message = w.isEmpty && getCures == 0
            ? 'Suggested: a gift to ${names[to]} (Honor, and a friend). Review it, then press Give.'
            : 'Suggested: an offer to ${names[to]}. Review it, then press Propose.';
      case MarketTrade(give: final g, get: final w):
        setState(() {
          marketGive = g;
          marketGet = w;
        });
        message = 'Suggested: the Market, ${marketRateFor(s, me, g)} ${g.label} for 1 ${w.label} (set below).';
      case SellObsidian(get: final w):
        setState(() => obsidianGet = w.copy());
        message = 'Suggested: sell 1 Obsidian for $w (set below).';
      case AcceptTrade(:final offerId):
        message = "Suggested: accept ${names[s.offers.firstWhere((o) => o.id == offerId).from]}'s offer.";
      case CancelTrade(:final offerId):
        final o = s.offers.firstWhere((o) => o.id == offerId);
        message = o.from == me
            ? 'Suggested: withdraw your offer to ${names[o.to]}.'
            : "Suggested: decline ${names[o.from]}'s offer.";
      case CastVote(:final yes):
        message = 'Suggested: vote ${yes ? 'Yes' : 'No'} on the accusation.';
      case Accuse(:final target):
        message = 'The public evidence points at ${names[target]} (see the Players tab).';
      default:
        message = 'Nothing more to suggest this round. Press Done trading when you are ready.';
    }
    if (idea is ProposeTrade) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _composer.currentContext;
        if (target != null && target.mounted) {
          Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 300), alignment: 0.05);
        }
      });
    }
    showError(context, message);
  }

  /// Shown while the hand is over the storehouse limit: what is at stake, and the quickest
  /// fix (a Market trade from what you hold most of to what you hold least of).
  Widget? _overflowCard() {
    final my = view.me;
    final extra = my.res.basicTotal - my.storageLimit;
    if (extra <= 0) return null;
    // What can go without harm: at an era's end, Feeding Food is set aside first.
    final spare = my.res.copy();
    if (Rules.isEraEnd(view.state.round)) {
      var food = foodUpkeepFor(view.state, me);
      for (final r in [Resource.grain, Resource.fish]) {
        final keep = food < spare[r] ? food : spare[r];
        spare[r] -= keep;
        food -= keep;
      }
    }
    Resource? pay;
    for (final r in Resource.basics) {
      if (spare[r] < marketRateFor(view.state, me, r)) continue;
      if (pay == null || spare[r] > spare[pay]) pay = r;
    }
    final trade = pay == null
        ? null
        : MarketTrade(me, give: pay, get: Resource.basics.where((r) => r != pay).reduce((a, b) => my.res[a] <= my.res[b] ? a : b));
    final ok = trade != null && view.validate(trade) == null;
    return Card(
      key: const Key('overflow'),
      color: const Color(0xFF3D3014),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Storehouses full: $extra too many', style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            'You hold ${my.res.basicTotal} and keep ${my.storageLimit}. Whatever is still over at the end of the round '
            'is lost: give it away for Honor, trade it, spend it on orders, or use the Market.',
            style: const TextStyle(fontSize: 13, color: Colors.white70),
          ),
          if (ok)
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: FilledButton.tonal(
                  onPressed: () => _do(trade),
                  child: Text('Market: ${marketRateFor(view.state, me, trade.give)} ${trade.give.label} for 1 ${trade.get.label}'),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  bool _do(GameAction a) {
    final error = widget.perform(a);
    showError(context, error);
    return error == null;
  }

  ProposeTrade _offer() => ProposeTrade(
        me,
        to: partner ?? -1,
        give: give,
        get: get,
        giveCures: giveCures,
        getCures: getCures,
        smuggle: smuggle,
        forecast: forecast,
      );

  @override
  Widget build(BuildContext context) {
    final s = view.state;
    final my = view.me;
    final blocked = isTradeBlocked(s, me);
    final incoming = [for (final o in s.offers) if (o.to == me) o];
    final outgoing = [for (final o in s.offers) if (o.from == me) o];
    final others = [for (final p in s.players) if (p.id != me) p];
    if (partner != null && !others.any((p) => p.id == partner)) partner = null;
    final canSmuggle = my.faction == Faction.mariners && abilityAvailable(s, me);
    final ownsObservatory = s.observatoryOwner == me && upcomingCards(s).isNotEmpty;
    final rate = marketRateFor(s, me, marketGive);
    final offerError = partner == null ? 'Choose a player.' : view.validate(_offer());

    return ListView(padding: const EdgeInsets.all(12), children: [
      if (s.round > 1) RoundReport(view: view, round: s.round - 1),
      ?_overflowCard(),
      if (blocked)
        const Card(
          color: Color(0xFF4A2A10),
          child: ListTile(
            leading: Icon(Icons.block),
            title: Text('You cannot trade this round'),
            subtitle: Text('A quarantine or the cyclone in your area blocks trading. Smuggling still works for Mariners.'),
          ),
        ),
      if (incoming.isNotEmpty) ...[
        const SectionTitle('Offers to you'),
        for (final o in incoming) _OfferCard(view: view, offer: o, incoming: true, onAction: _do, onCounter: () => _counter(o)),
      ],
      if (outgoing.isNotEmpty) ...[
        const SectionTitle('Your open offers'),
        for (final o in outgoing) _OfferCard(view: view, offer: o, incoming: false, onAction: _do),
      ],
      SectionTitle('Make an offer',
          key: _composer,
          trailing: TextButton.icon(
            onPressed: _suggest,
            icon: const Icon(Icons.auto_awesome, size: 16),
            label: const Text('Suggest'),
          )),
      Wrap(spacing: 6, runSpacing: 4, children: [
        for (final p in others)
          ChoiceChip(
            avatar: CircleAvatar(backgroundColor: Style.player(p.id), radius: 6),
            label: Text('${p.name} (${view.handSizes[p.id] ?? 0})'),
            selected: partner == p.id,
            onSelected: (v) => setState(() => partner = v ? p.id : null),
          ),
      ]),
      const Padding(
        padding: EdgeInsets.only(top: 2),
        child: Text('(n) = resources they hold', style: TextStyle(fontSize: 11, color: Colors.white38)),
      ),
      const SizedBox(height: 8),
      const Text('You give'),
      BagEditor(value: give, max: my.res, showMax: true, onChanged: (ResourceBag b) => setState(() => give = b)),
      if (my.cures.isNotEmpty) _Stepper(label: 'Cures you give', value: giveCures, max: my.cures.length, onChanged: (v) => setState(() => giveCures = v)),
      const SizedBox(height: 8),
      const Text('You ask for (leave empty for a gift)'),
      BagEditor(value: get, max: _askMax, onChanged: (ResourceBag b) => setState(() => get = b)),
      _Stepper(label: 'Cures you ask for', value: getCures, max: 3, onChanged: (v) => setState(() => getCures = v)),
      if (canSmuggle)
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          value: smuggle,
          onChanged: (v) => setState(() => smuggle = v),
          title: const Text('Smuggle (Mariners, once per era)'),
          subtitle: const Text('Ignores trade blocks and stays secret.'),
        ),
      if (ownsObservatory)
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          value: forecast,
          onChanged: (v) => setState(() => forecast = v),
          title: const Text('Include your forecast'),
          subtitle: const Text('They also learn the next disasters (with Ominous flags).'),
        ),
      Row(children: [
        Expanded(
          child: Text(
            offerError ?? (get.isEmpty && getCures == 0 ? 'A gift earns Honor (up to ${Rules.aidHonorCapPerRound} a round).' : ''),
            style: TextStyle(fontSize: 12, color: offerError == null ? Colors.white60 : Colors.orangeAccent),
          ),
        ),
        FilledButton(
          onPressed: offerError != null
              ? null
              : () {
                  if (_do(_offer())) {
                    setState(() {
                      give = ResourceBag();
                      get = ResourceBag();
                      giveCures = 0;
                      getCures = 0;
                      smuggle = false;
                      forecast = false;
                    });
                  }
                },
          child: Text(get.isEmpty && getCures == 0 ? 'Give' : 'Propose'),
        ),
      ]),
      const SectionTitle('Market'),
      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('Pay $rate'),
        _ResourcePicker(value: marketGive, onChanged: (r) => setState(() => marketGive = r)),
        const Text('for 1'),
        _ResourcePicker(value: marketGet, onChanged: (r) => setState(() => marketGet = r)),
        FilledButton.tonal(
          onPressed: view.validate(MarketTrade(me, give: marketGive, get: marketGet)) == null
              ? () => _do(MarketTrade(me, give: marketGive, get: marketGet))
              : null,
          child: const Text('Trade'),
        ),
      ]),
      if (my.res[Resource.obsidian] > 0) ...[
        const SectionTitle('Sell Obsidian'),
        Text('Sell 1 Obsidian for ${Rules.obsidianSellValue} basic resources of your choice:'),
        BagEditor(
          value: obsidianGet,
          max: ResourceBag.of(timber: 2, stone: 2, grain: 2, fish: 2, coal: 2),
          resources: Resource.basics,
          onChanged: (ResourceBag b) => setState(() => obsidianGet = b),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonal(
            onPressed: view.validate(SellObsidian(me, obsidianGet)) == null
                ? () {
                    if (_do(SellObsidian(me, obsidianGet))) setState(() => obsidianGet = ResourceBag());
                  }
                : null,
            child: const Text('Sell'),
          ),
        ),
      ],
      const SizedBox(height: 24),
    ]);
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.view, required this.offer, required this.incoming, required this.onAction, this.onCounter});

  final PlayerView view;
  final TradeOffer offer;
  final bool incoming;
  final bool Function(GameAction) onAction;

  /// Incoming offers: answer with a different deal.
  final VoidCallback? onCounter;

  @override
  Widget build(BuildContext context) {
    final s = view.state;
    final o = offer;
    final me = view.viewer;
    final other = s.players[incoming ? o.from : o.to];
    // Always phrase it from the viewer's side.
    final youGet = incoming ? o.give : o.get;
    final youGive = incoming ? o.get : o.give;
    final youGetCures = incoming ? o.giveCures : o.getCures;
    final youGiveCures = incoming ? o.getCures : o.giveCures;
    final acceptError = incoming ? view.validate(AcceptTrade(me, o.id)) : null;
    // Your own offer after you spent what it gives: nobody can accept it any more.
    final stale = !incoming && (!view.me.res.covers(o.give) || view.me.cures.length < o.giveCures);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(radius: 6, backgroundColor: Style.player(other.id)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                incoming ? '${other.name} offers' : 'To ${other.name}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (o.smuggle) const Chip(label: Text('Smuggled'), visualDensity: VisualDensity.compact),
            if (o.forecast) const Chip(label: Text('+ Forecast'), visualDensity: VisualDensity.compact),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            const SizedBox(width: 70, child: Text('You get')),
            Expanded(child: _bagWithCures(youGet, youGetCures, o.forecast && incoming)),
          ]),
          Row(children: [
            const SizedBox(width: 70, child: Text('You give')),
            Expanded(child: _bagWithCures(youGive, youGiveCures, o.forecast && !incoming)),
          ]),
          if (acceptError != null)
            Text(acceptError, style: const TextStyle(fontSize: 12, color: Colors.orangeAccent)),
          if (stale)
            const Text(
              'You no longer have what this offer gives, so it cannot be accepted. Withdraw it, or get the '
              'resources back.',
              style: TextStyle(fontSize: 12, color: Colors.orangeAccent),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 8, children: [
              TextButton(
                onPressed: () => onAction(CancelTrade(me, o.id)),
                child: Text(incoming ? 'Decline' : 'Withdraw'),
              ),
              if (onCounter case final counter?) OutlinedButton(onPressed: counter, child: const Text('Counter')),
              if (incoming)
                FilledButton(
                  onPressed: acceptError == null ? () => onAction(AcceptTrade(me, o.id)) : null,
                  child: const Text('Accept'),
                ),
            ]),
          ),
        ]),
      ),
    );
  }

  static Widget _bagWithCures(ResourceBag bag, int cures, bool forecast) => Wrap(spacing: 8, children: [
        if (bag.isNotEmpty || (cures == 0 && !forecast)) BagView(bag, dense: true),
        if (cures > 0) Text('$cures Cure${cures > 1 ? 's' : ''}'),
        if (forecast) const Text('the forecast'),
      ]);
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.label, required this.value, required this.max, required this.onChanged});

  final String label;
  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(children: [
        const Icon(Icons.medication, size: 16),
        const SizedBox(width: 6),
        Text(label),
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: value > 0 ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove, size: 16),
        ),
        Text('$value'),
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add, size: 16),
        ),
      ]);
}

class _ResourcePicker extends StatelessWidget {
  const _ResourcePicker({required this.value, required this.onChanged});

  final Resource value;
  final ValueChanged<Resource> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButton<Resource>(
        value: value,
        isDense: true,
        onChanged: (r) {
          if (r != null) onChanged(r);
        },
        items: [
          for (final r in Resource.basics)
            DropdownMenuItem(
              value: r,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Style.resourceIcon(r), size: 16, color: Style.resourceColor(r)),
                const SizedBox(width: 4),
                Text(r.label),
              ]),
            ),
        ],
      );
}
