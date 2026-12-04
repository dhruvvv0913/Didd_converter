import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:game_core/game_core.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'session.dart';

enum NetStatus { connecting, connected, reconnecting, closed }

typedef Connector = WebSocketChannel Function(Uri url);

/// An online seat: talks to the game server over a WebSocket and mirrors what it sends.
class NetSession extends MatchSession {
  NetSession(this.url, {Connector? connector, this.reconnectDelays = _defaultDelays, this.maxReconnectAttempts = 60})
      : _connector = connector ?? WebSocketChannel.connect;

  static const _defaultDelays = [1, 2, 3, 5, 8, 13, 20];

  final Uri url;
  final Connector _connector;

  /// Seconds to wait before each reconnect attempt; the last delay repeats.
  final List<int> reconnectDelays;

  /// Attempts before giving up (60 × 20 s ≈ 20 minutes: a phone asleep in a pocket).
  final int maxReconnectAttempts;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  final _errors = StreamController<String>.broadcast();

  NetStatus status = NetStatus.closed;
  String? code;
  int? seat;
  String? _token;
  int hostSeat = 0;
  int players = 0;

  /// Match length the host chose, shown in the lobby.
  int rounds = Rules.defaultRounds;
  List<SeatInfo> seats = const [];
  PlayerView? _view;
  final ViewAssembler _views = ViewAssembler();
  Set<int> _forecastDone = {};
  DateTime? _deadline;
  bool botPlaying = false;
  bool _waiting = false;
  bool _left = false;
  int _attempt = 0;
  Timer? _retry;
  Timer? _ping;

  /// The first problem joining (bad code, room full...). Cleared on success.
  String? joinError;

  final List<ChatLine> _chat = [];
  int _unread = 0;

  @override
  bool get hasChat => true;

  @override
  List<ChatLine> get chat => _chat;

  @override
  int get unreadChat => _unread;

  @override
  List<SeatInfo> get seatInfo => seats;

  @override
  void markChatRead() {
    if (_unread == 0) return;
    _unread = 0;
    notifyListeners();
  }

  @override
  void sendChat(String text, {int? to}) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    _send({'type': 'chat', 'text': clean, 'to': ?to});
  }

  bool get inLobby => code != null && _view == null;
  bool get inMatch => _view != null;
  bool get isHost => seat != null && seat == hostSeat;

  @override
  bool get isOnline => true;

  @override
  bool get canRestart => (_view?.state.isOver ?? false) && isHost && status == NetStatus.connected;

  @override
  void restart() {
    if (!canRestart) return;
    _waiting = true;
    _send({'type': 'restart'});
    notifyListeners();
  }

  @override
  PlayerView get view => _view!;

  @override
  bool get hasView => _view != null;

  @override
  int get viewer => seat ?? 0;

  @override
  bool get busy => _waiting || status != NetStatus.connected;

  @override
  DateTime? get deadline => _deadline;

  @override
  Stream<String> get errors => _errors.stream;

  @override
  String? get banner => switch (status) {
        NetStatus.connecting || NetStatus.reconnecting => 'Connection lost. Reconnecting…'
            '${botPlaying ? ' A bot is covering your seat.' : ''}',
        NetStatus.closed when code != null && !_left => 'Disconnected from the server.',
        _ when _left && code != null => 'This seat is no longer yours.',
        _ => botPlaying ? 'A bot played your seat while you were away.' : null,
      };

  // ---- Joining -------------------------------------------------------------------------------

  void create({
    required String name,
    required int players,
    String timers = 'normal',
    int rounds = Rules.defaultRounds,
    int? seed,
  }) =>
      _open({'type': 'create', 'name': name, 'players': players, 'timers': timers, 'rounds': rounds, 'seed': ?seed});

  void join({required String code, required String name}) =>
      _open({'type': 'join', 'code': code.trim().toUpperCase(), 'name': name});

  /// Takes back a seat after the app was closed or the page reloaded (see [SavedSeat]).
  void resume({required String code, required String token}) {
    _token = token;
    _open({'type': 'rejoin', 'code': code, 'token': token});
  }

  /// What [resume] needs, once this session holds a seat.
  String? get token => _token;

  /// The seat is gone: the player left, or the server gave it away.
  @override
  bool get seatLost => _left;

  void start() => _send({'type': 'start'});

  void _open(Map<String, Object?> hello) {
    joinError = null;
    _left = false;
    _connect(hello);
  }

  void _connect(Map<String, Object?> hello) {
    _sub?.cancel();
    _channel?.sink.close();
    status = _attempt == 0 ? NetStatus.connecting : NetStatus.reconnecting;
    notifyListeners();
    final WebSocketChannel channel;
    try {
      channel = _connector(url);
    } on Object catch (e) {
      _onClosed(error: '$e');
      return;
    }
    _channel = channel;
    _sub = channel.stream.listen(
      (data) => _onMessage(data as String),
      onDone: _onClosed,
      onError: (Object e) => _onClosed(error: '$e'),
      cancelOnError: true,
    );
    channel.ready.then((_) {
      if (_channel != channel) return;
      status = NetStatus.connected;
      _attempt = 0;
      channel.sink.add(jsonEncode({...hello, 'protocol': Protocol.version}));
      _ping?.cancel();
      _ping = Timer.periodic(const Duration(seconds: 25), (_) => _send({'type': 'ping'}));
      notifyListeners();
    }, onError: (Object e) {
      if (_channel == channel) _onClosed(error: '$e');
    });
  }

  void _onClosed({String? error}) {
    _ping?.cancel();
    if (_left || status == NetStatus.closed && _token == null) {
      status = NetStatus.closed;
      notifyListeners();
      return;
    }
    final token = _token;
    final room = code;
    if (token == null || room == null) {
      status = NetStatus.closed;
      joinError ??= 'Could not reach the server${error == null ? '' : ' ($error)'}.';
      notifyListeners();
      return;
    }
    if (_attempt >= maxReconnectAttempts) {
      status = NetStatus.closed;
      _errors.add('Could not reconnect to the server.');
      notifyListeners();
      return;
    }
    status = NetStatus.reconnecting;
    notifyListeners();
    final delay = Duration(seconds: reconnectDelays[math.min(_attempt++, reconnectDelays.length - 1)]);
    _retry?.cancel();
    _retry = Timer(delay, () => _connect({'type': 'rejoin', 'code': room, 'token': token}));
  }

  /// Drops the socket as if the network failed (tests).
  @visibleForTesting
  void debugDropConnection() => _channel?.sink.close();

  @override
  bool get canReconnect => !_left && _token != null && code != null && status != NetStatus.connected;

  /// Try to come back now: the app returned to the screen, or the player pressed Reconnect.
  @override
  void reconnect() {
    final token = _token;
    final room = code;
    if (token == null || room == null || _left || status == NetStatus.connected) return;
    _retry?.cancel();
    _attempt = 0;
    _connect({'type': 'rejoin', 'code': room, 'token': token});
  }

  void _onMessage(String text) {
    final Map<String, dynamic> msg;
    try {
      msg = jsonDecode(text) as Map<String, dynamic>;
    } on Object {
      return;
    }
    switch (msg['type']) {
      case 'joined':
        code = msg['code'] as String;
        seat = msg['seat'] as int;
        _token = msg['token'] as String;
        joinError = null;
      case 'lobby':
        hostSeat = msg['host'] as int;
        players = msg['players'] as int;
        rounds = msg['rounds'] as int? ?? Rules.defaultRounds;
        seats = _seats(msg['seats']);
      case 'view':
        final v = _views.accept(msg);
        if (v == null) {
          _send({'type': 'resync'}); // missed a log delta: ask for the whole log again
          return;
        }
        _view = v;
        if (msg['host'] case final int h) hostSeat = h;
        seats = _seats(msg['seats']);
        players = seats.length;
        _forecastDone = {for (final s in msg['forecastDone'] as List<dynamic>) s as int};
        final d = msg['deadline'] as int?;
        // Shift the server's deadline onto this device's clock (phones are not always right).
        final skew = msg['now'] is int ? DateTime.now().millisecondsSinceEpoch - (msg['now'] as int) : 0;
        _deadline = d == null ? null : DateTime.fromMillisecondsSinceEpoch(d + skew);
        botPlaying = msg['botPlaying'] as bool? ?? false;
        _waiting = false;
      case 'chat':
        final line = ChatLine.fromJson((msg['line'] as Map).cast<String, dynamic>());
        _chat.add(line);
        if (line.from != seat) _unread++;
      case 'chatHistory':
        _chat
          ..clear()
          ..addAll([
            for (final l in msg['lines'] as List<dynamic>) ChatLine.fromJson((l as Map).cast<String, dynamic>()),
          ]);
      case 'error':
        final message = msg['message'] as String;
        _waiting = false;
        if (code == null) {
          joinError = message;
          _left = true;
          _channel?.sink.close();
        } else if (message == 'That seat is no longer available.') {
          _left = true;
          _errors.add('This seat is no longer yours: the room has closed, or you left it. Start or join another game from the main menu.');
        } else {
          _errors.add(message);
        }
      default:
        return;
    }
    notifyListeners();
  }

  static List<SeatInfo> _seats(Object? raw) => [
        for (final s in raw as List<dynamic>) SeatInfo.fromJson((s as Map).cast<String, dynamic>()),
      ];

  // ---- Playing -------------------------------------------------------------------------------

  @override
  String? perform(GameAction action) {
    final v = _view;
    if (v == null) return 'The match has not started.';
    if (status != NetStatus.connected) return 'Not connected to the server.';
    final error = v.validate(action);
    if (error != null) return error;
    _waiting = true;
    _send({'type': 'action', 'action': action.toJson()});
    notifyListeners();
    return null;
  }

  @override
  void finishForecast() {
    final s = seat;
    if (s == null || _view?.state.phase != Phase.forecast) return;
    _forecastDone.add(s);
    _send({'type': 'finishForecast'});
    notifyListeners();
  }

  @override
  bool forecastFinished(int seat) => _view?.state.phase == Phase.forecast && _forecastDone.contains(seat);

  @override
  void leave() {
    _send({'type': 'leave'});
    _left = true;
    close();
  }

  void close() {
    _left = true;
    _retry?.cancel();
    _ping?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    status = NetStatus.closed;
    notifyListeners();
  }

  void _send(Map<String, Object?> msg) {
    if (status != NetStatus.connected) return;
    _channel?.sink.add(jsonEncode(msg));
  }

  @override
  void dispose() {
    close();
    unawaited(_errors.close());
    super.dispose();
  }

  /// The server address to suggest: the page's own server on the web, localhost elsewhere.
  static String defaultUrl() {
    if (kIsWeb) {
      final base = Uri.base;
      if (base.scheme.startsWith('http') && base.host.isNotEmpty) {
        final scheme = base.scheme == 'https' ? 'wss' : 'ws';
        return '$scheme://${base.host}${base.hasPort ? ':${base.port}' : ''}/ws';
      }
    }
    return 'ws://localhost:8080/ws';
  }
}

/// An online seat remembered on the device, so a reloaded page or a restarted app can take it
/// back (mobile browsers often reload tabs that were in the background).
class SavedSeat {
  SavedSeat({required this.url, required this.code, required this.token, DateTime? at}) : at = at ?? DateTime.now();

  static SavedSeat? tryParse(String text) {
    if (text.isEmpty) return null;
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      return SavedSeat(
        url: Uri.parse(j['url'] as String),
        code: j['code'] as String,
        token: j['token'] as String,
        at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
      );
    } on Object {
      return null;
    }
  }

  final Uri url;
  final String code;
  final String token;
  final DateTime at;

  /// Rooms do not outlive an evening; an old seat is not worth offering.
  bool get fresh => DateTime.now().difference(at) < const Duration(hours: 3);

  String encode() => jsonEncode({'url': '$url', 'code': code, 'token': token, 'at': at.millisecondsSinceEpoch});
}
