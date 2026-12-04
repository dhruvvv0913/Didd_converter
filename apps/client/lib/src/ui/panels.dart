import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import 'common.dart';
import 'style.dart';

/// Everything about the viewing player.
class YouPanel extends StatelessWidget {
  const YouPanel({super.key, required this.view});

  final PlayerView view;

  @override
  Widget build(BuildContext context) {
    final s = view.state;
    final me = view.me;
    final f = me.faction;
    final salvager = me.loyalty == Loyalty.salvager;
    final objective = me.objective;
    return ListView(padding: const EdgeInsets.all(12), children: [
      if (f != null)
        Card(
          child: ListTile(
            leading: Icon(Style.factionIcon(f), color: Style.player(me.id), size: 32),
            title: Text(f.label, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(Style.factionSummary(f)),
          ),
        ),
      Card(
        color: salvager ? const Color(0xFF5B1A1A) : null,
        child: ListTile(
          leading: Icon(salvager ? Icons.visibility_off : Icons.handshake),
          title: Text(salvager ? (me.exposed ? 'Exposed Salvager' : 'You are the SALVAGER') : 'You are an Islander'),
          subtitle: Text(salvager
              ? (me.exposed
                  ? 'You were exposed and can no longer win.'
                  : 'You win only if the island collapses and nobody has exposed you. Secret powers: '
                      'Scavenge ruins, Omen (+1 Severity, once per era), Rotten Pledge (once per game).')
              : 'Keep the island alive. If it survives, the Islander with the most Legacy wins; '
                  'if it collapses, the most Honor wins (unless a hidden Salvager is still at large).'),
        ),
      ),
      if (objective != null)
        Card(
          child: ListTile(
            leading: Icon(objectiveMet(s, me.id) ? Icons.check_circle : Icons.flag_outlined),
            title: Text('Secret objective: ${objective.label} (+${Rules.objectiveLegacy})'),
            subtitle: Text(objective.description),
          ),
        ),
      const SectionTitle('Resources'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: BagView(me.res, size: 22, showZero: true),
      ),
      Padding(
        padding: const EdgeInsets.all(4),
        child: Text('Storage ${me.res.basicTotal} / ${me.storageLimit}   ·   Cures ${me.cures.length}'),
      ),
      const SectionTitle('Next production'),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: BagView(productionFor(s, me.id))),
      const SectionTitle('Score'),
      Wrap(spacing: 8, runSpacing: 6, children: [
        Chip(avatar: const Icon(Icons.military_tech, size: 18), label: Text('Honor ${me.honor}')),
        Chip(
          avatar: const Icon(Icons.account_balance, size: 18),
          label: Text('Legacy ${scoreFor(s, me.id).total}'),
        ),
        Chip(
          avatar: Icon(factionGoalMet(s, me.id) ? Icons.check : Icons.close, size: 18),
          label: const Text('Faction goal'),
        ),
        if (me.infected) const Chip(avatar: Icon(Icons.coronavirus, size: 18), label: Text('Infected: −2 production')),
        Chip(
          avatar: Icon(abilityAvailable(s, me.id) ? Icons.bolt : Icons.hourglass_empty, size: 18),
          label: Text(abilityAvailable(s, me.id) ? 'Era ability ready' : 'Era ability used'),
        ),
        for (final e in me.improvements.entries) Chip(label: Text('${e.key.label} at ${e.value}')),
      ]),
    ]);
  }
}

String disasterDescription(DisasterType d) => switch (d) {
      DisasterType.flood => 'Sinks coastal tiles (cracked ones first). Buildings there are lost.',
      DisasterType.volcano => 'Lava covers tiles near the volcano and may keep flowing next round.',
      DisasterType.cyclone => 'Damages buildings along its path. Owners in its path cannot trade.',
      DisasterType.wildfire => 'Burns forests and nearby fields, damaging buildings. Forests become ash.',
      DisasterType.plague => 'Infects the busiest traders: −2 production until cured or the era ends.',
      DisasterType.drought => 'Halves Grain and Fish production for several rounds.',
      DisasterType.earthquake => 'Damages buildings on random tiles and cracks the coast.',
    };

/// This round's disaster and what it will probably do.
class CurrentDisasterCard extends StatelessWidget {
  const CurrentDisasterCard({super.key, required this.state});

  final GameState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final cur = s.current;
    if (cur == null) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.wb_twilight, size: 32),
          title: const Text('Calm skies this round'),
          subtitle: Text(s.round <= 2 ? 'The first disasters arrive in round 3. Build up while you can.' : 'No disaster strikes this round.'),
        ),
      );
    }
    final defense = ProjectType.forDisaster(cur.card.type);
    return Card(
      color: const Color(0xFF3A2226),
      child: ListTile(
        leading: Icon(Style.disasterIcon(cur.card.type), size: 32, color: Colors.orangeAccent),
        title: Text('${cur.card.type.label}, severity ${cur.card.severity}${cur.card.ominous ? ' (Ominous!)' : ''}'),
        subtitle: Text('${disasterDescription(cur.card.type)}\n'
            'Defense: ${defense.label} level ${s.projects[defense]!.pledgedLevel}. '
            'Expected: Collapse +${estimatedSeverity(s)}'
            '${chainBonus(s, cur.card.type) > 0 ? ' (chain reaction +1)' : ''}. '
            '${cur.targets.isNotEmpty ? 'Red tiles will be hit; orange ones are next in line.' : cur.card.type == DisasterType.plague ? 'It strikes players, not tiles, so nothing is marked on the map.' : 'It strikes the whole island, so nothing is marked on the map.'}'),
      ),
    );
  }
}

/// The disaster, the forecast and the seven shared projects.
class IslandPanel extends StatelessWidget {
  const IslandPanel({super.key, required this.view});

  final PlayerView view;

  @override
  Widget build(BuildContext context) {
    final s = view.state;
    final upcoming = s.schedule.entries.where((e) => e.key > s.round).toList()..sort((a, b) => a.key - b.key);
    return ListView(padding: const EdgeInsets.all(12), children: [
      CurrentDisasterCard(state: s),
      if (Rules.isTideRound(s.round))
        const Card(
          child: ListTile(
            leading: Icon(Icons.tsunami),
            title: Text('The Great Tide'),
            subtitle: Text('+1 Collapse at the end of every round unless the Sea Wall is level 2.'),
          ),
        ),
      if (s.droughtRemaining > 0)
        Card(child: ListTile(leading: const Icon(Icons.wb_sunny), title: Text('Drought: ${s.droughtRemaining} more round(s)'))),
      if (s.pendingLava != null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.volcano),
            title: Text('Lava still flowing toward ${s.pendingLava}'),
            subtitle: const Text('Lava Channels (level 1) would stop it.'),
          ),
        ),
      if (upcoming.isNotEmpty) ...[
        const SectionTitle('Forecast you have seen'),
        for (final e in upcoming)
          ListTile(
            dense: true,
            leading: Icon(Style.disasterIcon(e.value.type)),
            title: Text('Round ${e.key}: ${e.value.type.label} S${e.value.severity}${e.value.ominous ? ' (Ominous)' : ''}'),
          ),
      ],
      SectionTitle('Shared defenses',
          trailing: Text(s.observatory == null ? 'No Observatory yet' : 'Observatory: ${s.players[s.observatoryOwner!].name}')),
      for (final type in ProjectType.values)
        if (projectInPlay(s, type)) _ProjectCard(state: s, type: type),
      if (disastersInPlay(s).length < DisasterType.values.length)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            'Only ${disastersInPlay(s).map((t) => t.label).join(', ')} can strike this island: the disasters '
            'your factions profit from or fear. The other defenses are not needed (the Sea Wall always is: '
            'level 2 stops the Tide Rise).',
            style: const TextStyle(fontSize: 12, color: Colors.white60),
          ),
        ),
    ]);
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.state, required this.type});

  final GameState state;
  final ProjectType type;

  @override
  Widget build(BuildContext context) {
    final p = state.projects[type]!;
    final maxed = p.pledgedLevel >= ProjectType.maxLevel;
    final pledgers = p.pledgedBy.entries.toList()..sort((a, b) => b.value - a.value);
    final threatened = state.current != null && ProjectType.forDisaster(state.current!.card.type) == type;
    return Card(
      shape: threatened
          ? RoundedRectangleBorder(
              side: const BorderSide(color: Colors.redAccent, width: 2),
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Style.projectIcon(type)),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${type.label} · vs ${type.protects.label}', style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            for (var i = 0; i < ProjectType.maxLevel; i++)
              Icon(i < p.pledgedLevel ? Icons.star : Icons.star_border, size: 18, color: Colors.amber),
          ]),
          if (p.crumbled)
            const Text('Crumbled once: someone pledged rotten materials!', style: TextStyle(color: Colors.redAccent)),
          const SizedBox(height: 6),
          if (maxed)
            const Text('Complete.')
          else ...[
            Row(children: [
              const Text('Still needs: '),
              Expanded(child: BagView(p.pledgedRemaining, dense: true)),
            ]),
          ],
          if (pledgers.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Pledged by: ${pledgers.map((e) => '${state.players[e.key].name} ${e.value}').join(', ')}',
              style: const TextStyle(fontSize: 12, color: Colors.white60),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Everyone at the table, plus accusations and votes.
class PlayersPanel extends StatelessWidget {
  const PlayersPanel({
    super.key,
    required this.view,
    required this.handSizes,
    required this.onAccuse,
    required this.onVote,
    this.seats = const [],
  });

  final PlayerView view;

  /// Online: who is a bot and who is connected (empty offline).
  final List<SeatInfo> seats;
  final Map<int, int> handSizes;
  final ValueChanged<int> onAccuse;
  final ValueChanged<bool> onVote;

  @override
  Widget build(BuildContext context) {
    final s = view.state;
    final me = view.viewer;
    final vote = s.vote;
    return ListView(padding: const EdgeInsets.all(12), children: [
      if (vote != null)
        Card(
          color: const Color(0xFF4A3A10),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${s.players[vote.accuser].name} accuses ${s.players[vote.accused].name} of being the Salvager!',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              EvidenceList(state: s, player: vote.accused, empty: 'No public evidence against them yet.'),
              const SizedBox(height: 6),
              Text(_voteSummary(s, vote)),
              if (vote.voters.contains(me) && !vote.votes.containsKey(me))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  // Wraps onto two lines on a small phone with large text.
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton(onPressed: () => onVote(true), child: const Text('Yes, expose them')),
                    OutlinedButton(onPressed: () => onVote(false), child: const Text('No')),
                  ]),
                ),
            ]),
          ),
        ),
      for (final p in s.players)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(radius: 8, backgroundColor: Style.player(p.id)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${p.name}${p.id == me ? ' (you)' : ''} · ${p.faction?.label ?? '?'}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (p.id != me && view.validate(Accuse(me, p.id)) == null)
                  TextButton(onPressed: () => onAccuse(p.id), child: const Text('Accuse')),
              ]),
              Wrap(spacing: 6, runSpacing: 4, children: [
                _tag(Icons.military_tech, 'Honor ${p.honor}'),
                _tag(Icons.account_balance, 'Legacy ${currentLegacy(s, p.id)}'),
                _tag(Icons.style, 'Hand ${handSizes[p.id] ?? 0}'),
                _tag(Icons.home, 'Buildings ${buildingCount(s, p.id)}'),
                if (p.cures.isNotEmpty) _tag(Icons.medication, 'Cures ${p.cures.length}'),
                if (p.infected) _tag(Icons.coronavirus, 'Infected', color: Colors.lightGreenAccent),
                if (p.exposed) _tag(Icons.visibility, 'EXPOSED Salvager', color: Colors.redAccent),
                if (p.cleared) _tag(Icons.verified, 'Proven loyal', color: Colors.lightBlueAccent),
                if (p.id < seats.length)
                  switch (seats[p.id]) {
                    SeatInfo(status: SeatStatus.human, connected: true) =>
                      _tag(Icons.wifi, 'Online', color: Colors.lightGreenAccent),
                    SeatInfo(status: SeatStatus.human) => _tag(Icons.wifi_off, 'Offline: a bot steps in', color: Colors.orangeAccent),
                    _ => _tag(Icons.smart_toy, 'Bot'),
                  },
                if (s.phase == Phase.negotiate && p.ready) _tag(Icons.check, 'Ready'),
                if (s.phase == Phase.act && s.submittedActs.containsKey(p.id)) _tag(Icons.check, 'Orders in'),
                if (isTradeBlocked(s, p.id) && s.phase == Phase.negotiate) _tag(Icons.block, 'Can\'t trade'),
              ]),
              if (p.id != me && !p.exposed && !p.cleared)
                Padding(padding: const EdgeInsets.only(top: 6), child: EvidenceList(state: s, player: p.id, dense: true)),
            ]),
          ),
        ),
    ]);
  }

  Widget _tag(IconData icon, String text, {Color? color}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: color ?? Colors.white70),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: 12, color: color)),
      ]);
}

String _voteSummary(GameState s, Vote vote) {
  final yes = [for (final e in vote.votes.entries) if (e.value) s.players[e.key].name];
  final no = [for (final e in vote.votes.entries) if (!e.value) s.players[e.key].name];
  final waiting = [for (final v in vote.voters) if (!vote.votes.containsKey(v)) s.players[v].name];
  return [
    'Yes: ${yes.isEmpty ? '-' : yes.join(', ')}',
    'No: ${no.isEmpty ? '-' : no.join(', ')}',
    if (waiting.isNotEmpty) 'Still to vote: ${waiting.join(', ')}',
  ].join('\n');
}

/// The public facts for or against [player] being the Salvager (see [publicEvidence]).
class EvidenceList extends StatelessWidget {
  const EvidenceList({super.key, required this.state, required this.player, this.dense = false, this.empty});

  final GameState state;
  final int player;
  final bool dense;

  /// Shown when there is nothing to say; null shows nothing.
  final String? empty;

  @override
  Widget build(BuildContext context) {
    final items = publicEvidence(state, player);
    final size = dense ? 12.0 : 14.0;
    if (items.isEmpty) {
      final e = empty;
      return e == null ? const SizedBox.shrink() : Text(e, style: TextStyle(fontSize: size, color: Colors.white60));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final e in items)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(
              e.suspicious ? Icons.report_gmailerrorred : Icons.verified_outlined,
              size: size + 2,
              color: e.suspicious ? Colors.orangeAccent : Colors.lightBlueAccent,
            ),
            const SizedBox(width: 4),
            Expanded(child: Text(e.text, style: TextStyle(fontSize: size))),
          ]),
        ),
    ]);
  }
}

/// The match log, newest first.
class LogPanel extends StatelessWidget {
  const LogPanel({super.key, required this.view});

  final PlayerView view;

  static Color _color(String kind) => switch (kind) {
        'strike' || 'collapse' || 'damage' || 'flood' || 'volcano' || 'fire' || 'quake' || 'crumble' => Colors.redAccent,
        'tide' || 'omen' || 'chain' || 'storage' => Colors.orangeAccent,
        'trade' || 'offer' || 'market' || 'aid' => Colors.lightBlueAccent,
        'pledge' || 'project' || 'restore' => Colors.lightGreenAccent,
        'accuse' || 'vote' || 'reveal' || 'result' => Colors.amberAccent,
        _ => Colors.white70,
      };

  @override
  Widget build(BuildContext context) {
    final log = view.state.log.reversed.toList();
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: log.length,
      itemBuilder: (context, i) {
        final e = log[i];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: 'R${e.round}  ', style: const TextStyle(color: Colors.white38, fontSize: 12)),
            if (e.visibleTo != null) const TextSpan(text: '(private) ', style: TextStyle(color: Colors.purpleAccent, fontSize: 12)),
            TextSpan(text: e.text, style: TextStyle(color: _color(e.kind))),
          ])),
        );
      },
    );
  }
}

/// The public highlights of the round that just ended.
class RoundReport extends StatelessWidget {
  const RoundReport({super.key, required this.view, required this.round, this.expanded = false});

  final PlayerView view;
  final int round;

  /// Open at first (right after the strike); otherwise a one-line summary to tap open.
  final bool expanded;

  static const _kinds = {
    'strike', 'omen', 'chain', 'crumble', 'flood', 'quake', 'volcano', 'cyclone', 'fire', 'plague', 'drought',
    'damage', 'collapse', 'tide', 'thrive', 'fear', 'restore', 'project', 'scavenge', 'feeding', 'vote',
    'storage', // only your own: what your full storehouses threw away
  };

  @override
  Widget build(BuildContext context) {
    final events = [
      for (final e in view.state.log)
        if (e.round == round && _kinds.contains(e.kind)) e,
    ];
    if (events.isEmpty) return const SizedBox.shrink();
    final headline = (events.where((e) => e.kind == 'strike').firstOrNull ?? events.first).text;
    return Card(
      color: const Color(0xFF26323A),
      child: ExpansionTile(
        key: PageStorageKey('report-$round-$expanded'),
        initiallyExpanded: expanded,
        leading: const Icon(Icons.history),
        title: Text('What happened in round $round'),
        subtitle: expanded ? null : Text(headline, maxLines: 1, overflow: TextOverflow.ellipsis),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          for (final e in events)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: Text('• ${e.text}', style: TextStyle(color: LogPanel._color(e.kind))),
              ),
            ),
        ],
      ),
    );
  }
}
