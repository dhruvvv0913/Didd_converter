import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:game_core/game_core.dart';

import '../net_session.dart';
import '../prefs.dart';
import 'common.dart';
import 'chat_panel.dart';
import 'game_screen.dart';
import 'style.dart';

/// Create or join a room on a game server, wait in the lobby, then play.
class OnlineScreen extends StatefulWidget {
  const OnlineScreen({super.key, this.name = '', this.connector, this.joinCode, this.autoJoin = true, this.resume});

  /// Take back this seat instead of joining or creating a room.
  final SavedSeat? resume;

  final String name;

  /// With [joinCode]: join without waiting for the player to press Join.
  final bool autoJoin;

  /// Opened from a join link: fill in this room code and join straight away.
  final String? joinCode;

  /// Overrides how sockets are opened (tests).
  final Connector? connector;

  @override
  State<OnlineScreen> createState() => _OnlineScreenState();
}

class _OnlineScreenState extends State<OnlineScreen> {
  late final urlField = TextEditingController(
    text: !kIsWeb && Prefs.serverUrl.value.isNotEmpty ? Prefs.serverUrl.value : NetSession.defaultUrl(),
  );
  late final nameField = TextEditingController(text: widget.name);
  late final codeField = TextEditingController(text: widget.joinCode ?? '');
  NetSession? net;
  bool creating = true;
  int players = 4;
  String timers = 'normal';
  int rounds = Rules.defaultRounds;

  @override
  void initState() {
    super.initState();
    if (widget.resume case final seat?) {
      creating = false;
      codeField.text = seat.code;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _resume(seat);
      });
      return;
    }
    if (widget.joinCode != null && widget.joinCode!.length == Protocol.codeLength) {
      creating = false;
      if (!widget.autoJoin) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _go();
      });
    }
  }

  @override
  void dispose() {
    net?.removeListener(_remember);
    net?.dispose();
    urlField.dispose();
    nameField.dispose();
    codeField.dispose();
    super.dispose();
  }

  void _go() {
    final url = Uri.tryParse(urlField.text.trim());
    if (url == null || !(url.scheme == 'ws' || url.scheme == 'wss')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The server address starts with ws:// or wss://')));
      return;
    }
    final name = nameField.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Type your name first: the others see it.')));
      return;
    }
    Prefs.name.value = name;
    if (!kIsWeb) Prefs.serverUrl.value = url.toString();
    final session = _newSession(url);
    _resuming = null;
    if (creating) {
      session.create(name: name, players: players, timers: timers, rounds: rounds);
    } else {
      session.join(code: codeField.text, name: name);
    }
  }

  /// The room of the saved seat being taken back, if that is what this screen is doing.
  String? _resuming;

  void _resume(SavedSeat seat) {
    _newSession(seat.url).resume(code: seat.code, token: seat.token);
    _resuming = seat.code;
  }

  NetSession _newSession(Uri url) {
    net?.removeListener(_remember);
    net?.dispose();
    final session = NetSession(url, connector: widget.connector)..addListener(_remember);
    setState(() => net = session);
    return session;
  }

  /// Keeps the seat on the device while it is ours, so a reload can take it back.
  void _remember() {
    final s = net;
    if (s == null) return;
    final saved = SavedSeat.tryParse(Prefs.onlineSeat.value);
    final code = s.code, token = s.token;
    if (s.seatLost) {
      // Left, refused or given away: forget the seat if it is the one this screen was about.
      if (saved != null && saved.code == (code ?? _resuming)) Prefs.onlineSeat.value = '';
      return;
    }
    if (code == null || token == null || (saved?.code == code && saved?.token == token)) return;
    Prefs.onlineSeat.value = SavedSeat(url: s.url, code: code, token: token).encode();
  }

  @override
  Widget build(BuildContext context) {
    final session = net;
    if (session == null) return _form(null);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (session.inMatch) return GameScreen(key: ValueKey(session), session: session);
        if (session.inLobby) return _lobby(session);
        return _form(session);
      },
    );
  }

  Widget _form(NetSession? session) {
    final theme = Theme.of(context);
    final connecting = session != null && session.joinError == null && session.status != NetStatus.closed;
    return Scaffold(
      appBar: AppBar(title: const Text('Play online')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(padding: const EdgeInsets.all(20), shrinkWrap: true, children: [
            TextField(
              controller: nameField,
              decoration: const InputDecoration(
                labelText: 'Your name',
                helperText: 'Everyone at the table sees it.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, icon: Icon(Icons.add_home), label: Text('Create a room')),
                ButtonSegment(value: false, icon: Icon(Icons.login), label: Text('Join with a code')),
              ],
              selected: {creating},
              onSelectionChanged: (v) => setState(() => creating = v.first),
            ),
            const SizedBox(height: 16),
            if (creating) ...[
              Text('Seats (bots fill any left empty)', style: theme.textTheme.titleSmall),
              const SizedBox(height: 6),
              SegmentedButton<int>(
                segments: [
                  for (var n = Rules.minPlayers; n <= Rules.maxPlayers; n++) ButtonSegment(value: n, label: Text('$n')),
                ],
                selected: {players},
                onSelectionChanged: (v) => setState(() => players = v.first),
              ),
              const SizedBox(height: 12),
              Text('Turn timers', style: theme.textTheme.titleSmall),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: [
                  for (final name in Protocol.timerPresets.keys)
                    ButtonSegment(value: name, label: Text(name[0].toUpperCase() + name.substring(1))),
                ],
                selected: {timers},
                onSelectionChanged: (v) => setState(() => timers = v.first),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Trading ${Protocol.timerPresets[timers]!['negotiate']! ~/ 60} min '
                  '${Protocol.timerPresets[timers]!['negotiate']! % 60}s, orders ${Protocol.timerPresets[timers]!['act']}s.',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ),
              const SizedBox(height: 12),
              RoundsPicker(value: rounds, onChanged: (r) => setState(() => rounds = r)),
            ] else
              TextField(
                controller: codeField,
                textCapitalization: TextCapitalization.characters,
                maxLength: Protocol.codeLength,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]'))],
                style: const TextStyle(fontSize: 24, letterSpacing: 8),
                decoration: const InputDecoration(labelText: 'Room code', border: OutlineInputBorder()),
              ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Server'),
              subtitle: Text(urlField.text, style: const TextStyle(fontSize: 12)),
              children: [
                TextField(
                  controller: urlField,
                  decoration: const InputDecoration(
                    labelText: 'Server address',
                    helperText: 'On a phone, use your computer\'s address, e.g. ws://192.168.1.5:8080/ws',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
              ],
            ),
            if (session?.joinError case final error?)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(error, style: const TextStyle(color: Colors.orangeAccent)),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: connecting ? null : _go,
              icon: connecting
                  ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(creating ? Icons.add : Icons.login),
              label: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(connecting ? 'Connecting…' : (creating ? 'Create room' : 'Join room')),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  /// A link that opens the app and joins this room, when the app is served by the game server.
  static String? _joinLink(NetSession s) {
    final code = s.code;
    if (code == null || !(s.url.scheme == 'ws' || s.url.scheme == 'wss')) return null;
    final scheme = s.url.scheme == 'wss' ? 'https' : 'http';
    return '$scheme://${s.url.authority}/?join=$code';
  }

  Widget _lobby(NetSession s) {
    final open = s.seats.where((x) => x.status == SeatStatus.open).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lobby'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Leave',
          onPressed: () {
            s.leave();
            goHome(context);
          },
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(padding: const EdgeInsets.all(20), shrinkWrap: true, children: [
            const Text('Room code', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60)),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              SelectableText(
                s.code ?? '',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(letterSpacing: 10, fontWeight: FontWeight.bold),
              ),
              IconButton(
                tooltip: 'Copy',
                icon: const Icon(Icons.copy),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: s.code ?? ''));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Room code copied')));
                },
              ),
            ]),
            const Text('Friends join with this code from "Play online".', textAlign: TextAlign.center),
            Text('${s.players} seats · ${s.rounds} rounds (${roundsLabel(s.rounds)})',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60)),
            if (_joinLink(s) case final link?)
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: link));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Join link copied')));
                },
                icon: const Icon(Icons.link),
                label: Text(link, overflow: TextOverflow.ellipsis),
              ),
            const SizedBox(height: 16),
            for (var i = 0; i < s.seats.length; i++)
              Card(
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: Style.player(i), radius: 10),
                  title: Text(
                    '${s.seats[i].name}${i == s.seat ? ' (you)' : ''}',
                    style: TextStyle(color: s.seats[i].status == SeatStatus.open ? Colors.white38 : null),
                  ),
                  trailing: switch (s.seats[i].status) {
                    SeatStatus.open => const Text('a bot will play', style: TextStyle(color: Colors.white38)),
                    SeatStatus.bot => const Icon(Icons.smart_toy),
                    SeatStatus.human => i == s.hostSeat ? const Chip(label: Text('Host')) : const Icon(Icons.person),
                  },
                ),
              ),
            const SizedBox(height: 16),
            if (s.isHost)
              FilledButton.icon(
                onPressed: s.start,
                icon: const Icon(Icons.play_arrow),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(open == 0 ? 'Start match' : 'Start with $open bot${open > 1 ? 's' : ''}'),
                ),
              )
            else
              const Text('Waiting for the host to start…', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            SizedBox(
              height: 260,
              child: Card(child: ChatPanel(session: s, me: s.seat ?? 0)),
            ),
          ]),
        ),
      ),
    );
  }
}
