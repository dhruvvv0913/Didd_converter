import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/game_core.dart';
import 'session.dart';

enum NetStatus { connecting, connected, reconnecting, closed }

typedef Connector = WebSocketChannel Function(Uri url);

class NetSession extends MatchSession {
  NetSession(this.url, {Connector? connector, this.reconnectDelays = _defaultDelays, this.maxReconnectAttempts = 60})
      : _connector = connector ?? WebSocketChannel.connect;

  static const _defaultDelays = [1, 2, 3, 5, 8, 13, 20];

  final Uri url;
  final Connector _connector;
  final List<int> reconnectDelays;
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
    _send({
      'type': 'chat',
      'text': clean,
      if (to != null) 'to': to,
    });
  }

  String? get token => _token;

  static String defaultUrl() {
    if (kIsWeb) {
      final base = Uri.base;
      final scheme = base.scheme == 'https' ? 'wss' : 'ws';
      return '$scheme://${base.authority}/ws';
    }
    return 'ws://localhost:8080/ws';
  }

  bool get inLobby => code != null && _view == null && !_left;
  bool get inMatch => _view != null && !_left;
  bool get isHost => seat == hostSeat;

  @override
  PlayerView get view => _view ?? (throw StateError('Not in a match yet'));

  @override
  bool get busy => _waiting || status == NetStatus.connecting || status == NetStatus.reconnecting;

  @override
  DateTime? get deadline => _deadline;

  @override
  Stream<String> get errors => _errors.stream;

  @override
  bool get isOnline => true;

  @override
  bool get canRestart => isHost && inMatch && _view!.state.isOver;

  @override
  void restart() => _send({'type': 'restart'});

  @override
  bool get seatLost => _left || (code != null && status == NetStatus.closed && joinError != null);

  @override
  bool get canReconnect => !_left && code != null && status == NetStatus.closed;

  @override
  String? get banner => switch (status) {
        NetStatus.connecting => 'Connecting to server…',
        NetStatus.reconnecting => 'Connection lost. Reconnecting…',
        NetStatus.closed when !_left && code != null => joinError ?? 'Connection closed.',
        _ when botPlaying => 'A bot is taking turns for you while you are away.',
        _ => null,
      };

  void create({required String name, int players = 4, String timers = 'normal', int? seed}) {
    _open();
    _send({
      'type': 'create',
      'name': name,
      'players': players,
      'timers': timers,
      if (seed != null) 'seed': seed,
    });
  }

  void join({required String code, required String name}) {
    _open();
    _send({'type': 'join', 'code': code.toUpperCase(), 'name': name});
  }

  void resume({required String code, required String token}) {
    _open();
    _send({'type': 'resume', 'code': code.toUpperCase(), 'token': token});
  }

  void start() => _send({'type': 'start'});

  @override
  String? perform(GameAction action) {
    if (!inMatch || _waiting) return 'Please wait for the server.';
    final err = view.validate(action);
    if (err != null) return err;
    _waiting = true;
    notifyListeners();
    _send({'type': 'action', 'action': action.toJson()});
    return null;
  }

  @override
  void finishForecast() {
    if (!inMatch) return;
    _send({'type': 'finish_forecast'});
  }

  @override
  bool forecastFinished(int seat) => _forecastDone.contains(seat);

  @override
  void reconnect() {
    if (_left || status != NetStatus.closed) return;
    _attempt = 0;
    _openAndResume();
  }

  @override
  void leave() {
    _left = true;
    _retry?.cancel();
    _ping?.cancel();

    if (status == NetStatus.connected) _send({'type': 'leave'});
    _closeSocket();
    status = NetStatus.closed;
    notifyListeners();
  }

  @override
  void dispose() {
    leave();
    _errors.close();
    super.dispose();
  }

  void _open() {
    if (status == NetStatus.connected) return;
    _retry?.cancel();
    _left = false;
    joinError = null;
    status = NetStatus.connecting;
    notifyListeners();
    _connectSocket();
  }

  void _connectSocket() {
    try {
      _channel = _connector(url);
      status = (code != null) ? NetStatus.reconnecting : NetStatus.connecting;
      _sub = _channel!.stream.listen(_onData, onError: _onStreamError, onDone: _onStreamDone);
      _ping?.cancel();
      _ping = Timer.periodic(const Duration(seconds: 15), (_) {
        if (status == NetStatus.connected) _send({'type': 'ping'});
      });
    } on Object catch (e) {
      _handleDisconnect(e.toString());
    }
  }

  void _openAndResume() {
    _open();
    if (code != null && _token != null) {
      _send({'type': 'resume', 'code': code!, 'token': _token!});
    }
  }

  void _send(Map<String, dynamic> msg) {
    try {
      _channel?.sink.add(jsonEncode(msg));
    } on Object catch (e) {
      debugPrint('Send failed: $e');
    }
  }

  void _onData(dynamic raw) {
    final Map<String, dynamic> msg;
    try {
      msg = jsonDecode(raw as String) as Map<String, dynamic>;
    } on Object {
      return;
    }

    final type = msg['type'] as String?;
    switch (type) {
      case 'created' || 'joined' || 'resumed':
        status = NetStatus.connected;
        _attempt = 0;
        joinError = null;
        code = msg['code'] as String?;
        seat = msg['seat'] as int?;
        _token = msg['token'] as String?;
        hostSeat = msg['host'] as int? ?? 0;
        players = msg['players'] as int? ?? 0;
        _updateSeats(msg['seats'] as List<dynamic>?);
        if (msg['patch'] case final Map<String, dynamic> patch) {
          _applyPatch(patch);
        }
        notifyListeners();

      case 'lobby':
        _updateSeats(msg['seats'] as List<dynamic>?);
        hostSeat = msg['host'] as int? ?? hostSeat;
        notifyListeners();

      case 'patch' || 'view':
        _waiting = false;
        if (msg['patch'] case final Map<String, dynamic> patch) {
          _applyPatch(patch);
        } else {
          _applyPatch(msg);
        }
        notifyListeners();

      case 'chat':
        final sender = msg['from'] as int? ?? 0;
        final senderName = seats.length > sender ? seats[sender].name : 'Player ${sender + 1}';
        final text = msg['text'] as String? ?? '';
        final to = msg['to'] as int?;
        _chat.add(ChatLine(from: sender, name: senderName, text: text, at: DateTime.now(), to: to));
        if (_view == null || _view!.viewer != sender) _unread++;
        notifyListeners();

      case 'error':
        _waiting = false;
        final err = msg['message'] as String? ?? 'An error occurred';
        if (!inMatch && !inLobby) {
          joinError = err;
        }
        _errors.add(err);
        notifyListeners();

      case 'pong':
        break;
    }
  }

  void _updateSeats(List<dynamic>? raw) {
    if (raw == null) return;
    seats = [
      for (final item in raw) SeatInfo.fromJson((item as Map).cast<String, dynamic>()),
    ];
  }

  void _applyPatch(Map<String, dynamic> p) {
    final v = _views.accept(p);
    if (v != null) _view = v;
    _forecastDone = {
      for (final item in (p['forecastDone'] as List<dynamic>? ?? const [])) item as int,
    };
    if (p['deadline'] case final String iso) {
      _deadline = DateTime.tryParse(iso);
    } else {
      _deadline = null;
    }
    botPlaying = p['botPlaying'] as bool? ?? false;
  }

  void _onStreamError(Object error) {
    _handleDisconnect('Connection error');
  }

  void _onStreamDone() {
    _handleDisconnect('Connection closed');
  }

  void _handleDisconnect(String reason) {
    _closeSocket();
    _waiting = false;

    if (_left) {
      status = NetStatus.closed;
      notifyListeners();
      return;
    }

    if (code == null) {
      status = NetStatus.closed;
      joinError ??= reason;
      notifyListeners();
      return;
    }

    if (_attempt >= maxReconnectAttempts) {
      status = NetStatus.closed;
      joinError = 'Could not reconnect to the room.';
      notifyListeners();
      return;
    }

    status = NetStatus.reconnecting;
    notifyListeners();

    final delayIndex = math.min(_attempt, reconnectDelays.length - 1);
    final delay = reconnectDelays[delayIndex];
    _attempt++;

    _retry?.cancel();
    _retry = Timer(Duration(seconds: delay), _openAndResume);
  }

  void _closeSocket() {
    unawaited(_sub?.cancel());
    _sub = null;
    _ping?.cancel();
    _ping = null;
    try {
      _channel?.sink.close();
    } on Object {
    }
    _channel = null;
  }
}

class SavedSeat {
  const SavedSeat({required this.url, required this.code, required this.token, this.timestamp});

  final Uri url;
  final String code;
  final String token;
  final int? timestamp;

  bool get fresh => timestamp == null || DateTime.now().millisecondsSinceEpoch - timestamp! < 12 * 3600 * 1000;

  String encode() => jsonEncode({
        'url': url.toString(),
        'code': code,
        'token': token,
        'timestamp': timestamp ?? DateTime.now().millisecondsSinceEpoch,
      });

  static SavedSeat? tryParse(String text) {
    if (text.trim().isEmpty) return null;
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      final uri = Uri.tryParse(j['url'] as String? ?? '');
      final code = j['code'] as String?;
      final token = j['token'] as String?;
      if (uri == null || code == null || token == null) return null;
      return SavedSeat(url: uri, code: code, token: token, timestamp: j['timestamp'] as int?);
    } on Object {
      return null;
    }
  }
}
