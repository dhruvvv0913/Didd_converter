import 'package:flutter/material.dart';
import '../../core/game_core.dart';
import '../../data/datasources/session.dart';
import 'style.dart';

/// Table talk: messages to everyone, and whispers that only one other player sees.
class ChatPanel extends StatefulWidget {
  const ChatPanel({super.key, required this.session, required this.me});

  final MatchSession session;
  final int me;

  @override
  State<ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends State<ChatPanel> {
  final input = TextEditingController();
  final scroll = ScrollController();
  int? to;

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _send() {
    widget.session.sendChat(input.text, to: to);
    input.clear();
  }

  /// One-tap messages: typing on a phone in the middle of a round is slow.
  List<String> _quick() {
    // In the online lobby there is no match yet.
    final s = widget.session.hasView ? widget.session.view.state : null;
    return [
      'Anyone trading?',
      'Deal!',
      'No thanks.',
      'Thanks!',
      if (s?.current case final cur? when s!.phase == Phase.negotiate || s.phase == Phase.act)
        'Pledge to ${ProjectType.forDisaster(cur.card.type).label} this round!',
      'Who is the Salvager?',
      'Not me!',
      'Good game!',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.session.chat;
    final seats = widget.session.seatInfo;
    final humans = [
      for (var i = 0; i < seats.length; i++)
        if (i != widget.me && seats[i].status == SeatStatus.human) i,
    ];
    if (to != null && !humans.contains(to)) to = null;
    String name(int seat) => seat < seats.length ? seats[seat].name : 'Seat ${seat + 1}';
    return Column(children: [
      Expanded(
        child: lines.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No messages yet. Make a deal, warn about a flood, or call out the Salvager.',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
                ),
              )
            : ListView.builder(
                controller: scroll,
                reverse: true,
                padding: const EdgeInsets.all(12),
                itemCount: lines.length,
                itemBuilder: (context, i) {
                  final l = lines[lines.length - 1 - i];
                  final mine = l.from == widget.me;
                  final whisper = l.to == null
                      ? ''
                      : (mine ? ' to ${name(l.to!)} (whisper)' : ' (whispers to you)');
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(
                        text: '${l.name}$whisper: ',
                        style: TextStyle(fontWeight: FontWeight.bold, color: Style.player(l.from)),
                      ),
                      TextSpan(text: l.text, style: TextStyle(color: l.isWhisper ? Colors.purple.shade100 : null)),
                    ])),
                  );
                },
              ),
      ),
      const Divider(height: 1),
      SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
          children: [
            for (final q in _quick())
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ActionChip(
                  label: Text(q),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => widget.session.sendChat(q, to: to),
                ),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Row(children: [
          DropdownButton<int?>(
            value: to,
            underline: const SizedBox.shrink(),
            items: [
              const DropdownMenuItem(value: null, child: Text('All')),
              for (final h in humans) DropdownMenuItem(value: h, child: Text('To ${name(h)}')),
            ],
            onChanged: (v) => setState(() => to = v),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: input,
              maxLength: ChatLine.maxLength,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: to == null ? 'Message everyone' : 'Whisper',
                counterText: '',
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          IconButton(onPressed: _send, icon: const Icon(Icons.send), tooltip: 'Send'),
        ]),
      ),
    ]);
  }
}
