/// Online play of the new game: Quick Match with random players, private rooms with a code
/// to share, the waiting room, and then the match itself (the same table as pass & play).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Action;
import 'package:flutter/services.dart';

import '../core/prefs.dart';
import '../isles/isles.dart';
import '../online/firestore_store.dart';
import '../online/online_service.dart';
import '../online/room.dart';
import '../online/room_session.dart';
import '../online/store.dart';
import 'look.dart';
import 'table_screen.dart';

/// The one connection to the game server, made on first use.
OnlineService? _shared;

/// The link that opens the game straight into a room (web builds; elsewhere just the code).
String roomLink(String code) {
  if (!kIsWeb) return code;
  final base = Uri.base;
  return base.replace(queryParameters: {'room': code}, fragment: '').toString().replaceAll('#', '');
}

class OnlinePlayScreen extends StatefulWidget {
  const OnlinePlayScreen({super.key, this.joinCode, this.service});

  /// A code from a shared link, to join right away.
  final String? joinCode;

  /// For tests: a service with an in-memory store instead of Firebase.
  final OnlineService? service;

  @override
  State<OnlinePlayScreen> createState() => _OnlinePlayScreenState();
}

class _OnlinePlayScreenState extends State<OnlinePlayScreen> {
  final name = TextEditingController(text: Prefs.name.value);
  late final code = TextEditingController(text: widget.joinCode ?? '');
  OnlineService? service;
  String? problem;
  String? busy;
  bool ready = false;

  /// A room this device was in that may still be running.
  Room? rejoin;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  Future<void> _connect() async {
    final s = widget.service ?? _shared;
    if (s != null) {
      service = s;
    } else {
      final why = await startFirebase();
      if (!mounted) return;
      if (why != null) {
        setState(() => problem = why);
        return;
      }
      service = _shared = OnlineService(FirestoreRoomStore());
    }
    try {
      await service!.signIn();
    } on Object catch (e) {
      if (mounted) setState(() => problem = 'Could not sign in to the game server: $e');
      return;
    }
    if (!mounted) return;
    setState(() => ready = true);
    unawaited(_checkRejoin());
    if (widget.joinCode != null && name.text.trim().isNotEmpty) _join();
  }

  Future<void> _checkRejoin() async {
    final last = Prefs.islesRoom.value;
    if (last.isEmpty) return;
    try {
      final room = await service!.store.watch(last).first.timeout(const Duration(seconds: 8));
      if (!mounted) return;
      if (room != null && room.has(service!.uid!) && room.status != RoomStatus.over) {
        setState(() => rejoin = room);
      }
    } on Object {
      // no matter: the button just does not show
    }
  }

  @override
  void dispose() {
    name.dispose();
    code.dispose();
    super.dispose();
  }

  String get _name {
    final n = name.text.trim();
    return n.isEmpty ? 'Player' : (n.length > 20 ? n.substring(0, 20) : n);
  }

  Future<void> _run(String label, Future<String> Function() go) async {
    if (busy != null) return;
    Prefs.name.value = name.text.trim();
    setState(() => busy = label);
    try {
      final roomCode = await go();
      if (!mounted) return;
      Prefs.islesRoom.value = roomCode;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RoomScreen(service!, roomCode)));
      if (mounted) {
        setState(() => rejoin = null);
        unawaited(_checkRejoin());
      }
    } on RoomError catch (e) {
      _say(e.message);
    } on Object catch (e) {
      _say('Something went wrong: $e');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _quick() => _run('Finding a match…', () => service!.quickMatch(_name));
  void _create() => _run('Making a room…', () => service!.createPrivateRoom(_name));
  void _join() => _run('Joining…', () => service!.joinRoom(code.text, _name));

  @override
  Widget build(BuildContext context) {
    final r = rejoin;
    return Scaffold(
      appBar: AppBar(title: const Text('Play online'), backgroundColor: Colors.transparent),
      extendBodyBehindAppBar: true,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Look.sea, Look.deepSea],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.all(24),
                shrinkWrap: true,
                children: [
                  if (problem != null)
                    Card(
                      color: Look.panel,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(problem!, style: const TextStyle(fontSize: 16)),
                      ),
                    )
                  else if (!ready)
                    const Center(
                      child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
                    )
                  else ...[
                    TextField(
                      controller: name,
                      maxLength: 20,
                      decoration: const InputDecoration(
                        labelText: 'Your name',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.person),
                      ),
                    ),
                    if (r != null) ...[
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          backgroundColor: Colors.amber.shade700,
                        ),
                        onPressed: busy != null ? null : () => _run('Rejoining…', () async => r.code),
                        icon: const Icon(Icons.replay),
                        label: Text(
                          r.status == RoomStatus.playing ? 'Back to your match (${r.code})' : 'Back to room ${r.code}',
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    _Section(
                      title: 'Quick Match',
                      text: 'Play with random players. Bots fill the table if nobody turns up within a minute.',
                      child: FilledButton.icon(
                        key: const Key('quickMatch'),
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                        onPressed: busy != null ? null : _quick,
                        icon: const Icon(Icons.public),
                        label: const Text('Find a match', style: TextStyle(fontSize: 17)),
                      ),
                    ),
                    _Section(
                      title: 'Play with friends',
                      text: 'Make a private room and share its code, or type a friend\'s code.',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('createRoom'),
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                            onPressed: busy != null ? null : _create,
                            icon: const Icon(Icons.add_home),
                            label: const Text('Create a private room'),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const Key('codeField'),
                                  controller: code,
                                  textCapitalization: TextCapitalization.characters,
                                  maxLength: 7,
                                  onSubmitted: (_) => _join(),
                                  style: const TextStyle(letterSpacing: 3, fontWeight: FontWeight.w700),
                                  decoration: const InputDecoration(
                                    labelText: 'Room code',
                                    counterText: '',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                key: const Key('joinRoom'),
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
                                ),
                                onPressed: busy != null ? null : _join,
                                child: const Text('Join'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (busy != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            const SizedBox(width: 10),
                            Text(busy!),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.text, required this.child});
  final String title;
  final String text;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    color: Look.panel,
    margin: const EdgeInsets.only(top: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          Text(text, style: const TextStyle(color: Colors.white60)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );
}

/// A room: the waiting room until the match starts, then the match.
class RoomScreen extends StatefulWidget {
  const RoomScreen(this.service, this.code, {super.key, this.tick = const Duration(seconds: 1)});
  final OnlineService service;
  final String code;
  final Duration tick;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  late final session = RoomSession(widget.service, widget.code, tick: widget.tick);
  late final Timer _clock = Timer.periodic(const Duration(seconds: 1), (_) {
    if (mounted && session.room?.status == RoomStatus.lobby) setState(() {});
  });
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    session.addListener(_changed);
    session.start();
    _clock;
  }

  void _changed() {
    if (!mounted) return;
    final gone = session.gone;
    if (gone != null && !_leaving) {
      _leaving = true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(gone)));
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _clock.cancel();
    session.removeListener(_changed);
    session.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    final room = session.room;
    if (room != null && room.status == RoomStatus.playing) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Leave the match?'),
          content: const Text('A bot takes your seat for the rest of the match. You cannot come back to it.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Leave')),
          ],
        ),
      );
      if (ok != true) return;
    }
    _leaving = true;
    if (room != null && room.status != RoomStatus.over) {
      unawaited(session.leave().catchError((Object _) {}));
    }
    Prefs.islesRoom.value = '';
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } on RoomError catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = session.room;
    final Widget body;
    if (room == null) {
      body = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (session.endedEarly) {
      Prefs.islesRoom.value = '';
      body = _endedByHost(room);
    } else if (room.status != RoomStatus.lobby && session.game != null) {
      if (room.status == RoomStatus.over) Prefs.islesRoom.value = '';
      body = TableScreen.online(session, key: ValueKey('table-${room.seed}'));
    } else {
      body = _lobby(room);
    }
    return PopScope(
      canPop: _leaving || room?.status == RoomStatus.over,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: body,
    );
  }

  Widget _endedByHost(Room room) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Look.sea, Look.deepSea]),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.stop_circle_outlined, size: 64, color: Color(0xFFFF6B6B)),
                const SizedBox(height: 12),
                const Text('Match ended', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(
                  session.isHost ? 'You ended the match. Nobody wins.' : 'The host ended the match. Nobody wins.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('endedHome'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.home),
                  label: const Text('Back home'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _lobby(Room room) {
    final service = widget.service;
    final host = session.isHost;
    final t = service.now();
    final waited = Duration(milliseconds: (t - room.createdAt).clamp(0, 1 << 31));
    String? quickNote;
    if (!room.isPrivate) {
      final n = room.seats.length;
      if (n >= Rules.minPlayers) {
        final left = quickStartWithThree - waited;
        quickNote = left.isNegative ? 'Starting…' : 'Starting in ${left.inSeconds + 1}s unless a 4th player joins…';
      } else {
        final left = quickFillWithBots - waited;
        quickNote = left.isNegative
            ? 'Filling the table with bots…'
            : 'Looking for players… bots join in ${left.inSeconds + 1}s if nobody comes.';
      }
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(room.isPrivate ? 'Private room' : 'Quick Match'),
        leading: IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'Leave', onPressed: _leave),
        backgroundColor: Colors.transparent,
      ),
      extendBodyBehindAppBar: true,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Look.sea, Look.deepSea],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.all(24),
                shrinkWrap: true,
                children: [
                  if (room.isPrivate) ...[
                    const Text(
                      'Room code',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white60),
                    ),
                    SelectableText(
                      room.code,
                      key: const Key('roomCode'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800, letterSpacing: 8),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () => _copy(room.code, 'Code copied'),
                          icon: const Icon(Icons.copy, size: 18),
                          label: const Text('Copy code'),
                        ),
                        if (kIsWeb)
                          TextButton.icon(
                            onPressed: () => _copy(roomLink(room.code), 'Invite link copied'),
                            icon: const Icon(Icons.link, size: 18),
                            label: const Text('Copy invite link'),
                          ),
                      ],
                    ),
                    const Text(
                      'Friends tap "Play online", type this code and press Join.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white60),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 12),
                          Expanded(child: Text(quickNote!, style: const TextStyle(fontSize: 16))),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  Card(
                    color: Look.panel,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          for (var i = 0; i < Rules.maxPlayers; i++)
                            if (i < room.seats.length)
                              ListTile(
                                dense: true,
                                leading: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: Look.player(i),
                                  child: Icon(room.seats[i].bot ? Icons.smart_toy : Icons.person, size: 16),
                                ),
                                title: Text(
                                  '${room.seats[i].name}${room.seats[i].uid == service.uid ? ' (you)' : ''}',
                                  style: const TextStyle(fontSize: 16),
                                ),
                                subtitle: !room.seats[i].bot && room.seats[i].uid == room.host && room.isPrivate
                                    ? const Text('Host')
                                    : null,
                                trailing: host && room.isPrivate && i > 0
                                    ? IconButton(
                                        tooltip: 'Remove',
                                        icon: const Icon(Icons.close),
                                        onPressed: () => _try(() => service.removeSeat(room.code, i)),
                                      )
                                    : null,
                              )
                            else
                              ListTile(
                                dense: true,
                                leading: const CircleAvatar(radius: 14, backgroundColor: Colors.white10),
                                title: Text(
                                  i < Rules.minPlayers ? 'Waiting for a player…' : 'Open seat (optional)',
                                  style: const TextStyle(color: Colors.white38),
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                  if (room.isPrivate) ...[
                    const SizedBox(height: 12),
                    if (host) ...[
                      OutlinedButton.icon(
                        key: const Key('addBot'),
                        onPressed: room.seats.length >= Rules.maxPlayers
                            ? null
                            : () => _try(() => service.addBot(room.code)),
                        icon: const Icon(Icons.smart_toy),
                        label: const Text('Add a bot'),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        key: const Key('startMatch'),
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                        onPressed: room.canStart ? () => _try(() => service.startRoom(room.code)) : null,
                        child: Text(
                          room.canStart
                              ? 'Start the match (${room.seats.length} players)'
                              : 'Needs ${Rules.minPlayers - room.seats.length} more to start',
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                    ] else
                      const Text(
                        'Waiting for the host to start the match…',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70),
                      ),
                  ],
                  const SizedBox(height: 8),
                  TextButton(onPressed: _leave, child: const Text('Leave the room')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _copy(String text, String said) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(said), duration: const Duration(seconds: 2)));
  }
}
