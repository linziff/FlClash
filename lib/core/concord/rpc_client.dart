import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'errors.dart';
import 'frame_channel.dart';

/// Small JSON-RPC client used to bring up and verify the Concord transport
/// before the full typed CoreApi/provider migration is wired in.
final class ConcordRpcClient {
  final SessionFrameChannel _channel;
  final Duration timeout;
  final StreamController<Map<String, Object?>> _events =
      StreamController<Map<String, Object?>>.broadcast();
  final Map<int, _PendingCall> _pending = {};
  late final StreamSubscription<Uint8List> _frames;
  late final StreamSubscription<ChannelEvent> _channelEvents;
  Future<void>? _ready;
  int _nextId = 0;
  bool _closed = false;

  ConcordRpcClient(
    this._channel, {
    this.timeout = const Duration(seconds: 15),
  }) {
    _frames = _channel.frames.listen(_onFrame, onError: _onFrameError);
    _channelEvents = _channel.events.listen(_onChannelEvent);
  }

  Stream<Map<String, Object?>> get events => _events.stream;

  Future<void> connect() {
    if (_closed) {
      return Future.error(StateError('Concord RPC client is closed'));
    }
    return _ready ??= _connect().catchError((Object error) {
      _ready = null;
      throw error;
    });
  }

  Future<void> _connect() async {
    if (_channel.generation == null) {
      _channel.connect();
    }
    await _channel.waitUntilConnected(timeout);
    await _callRaw(
      'core.hello',
      {
        'protocol': {'min': 1, 'max': 1},
        'client': {'name': 'qndxx', 'version': '6.6.7'},
      },
      timeout,
    );
  }

  Future<Object?> call(
    String method, {
    Object? params,
    Duration? timeout,
  }) async {
    await connect();
    return _callRaw(method, params, timeout ?? this.timeout);
  }

  Future<Object?> _callRaw(
    String method,
    Object? params,
    Duration callTimeout,
  ) {
    if (_closed) {
      return Future.error(StateError('Concord RPC client is closed'));
    }
    final id = ++_nextId;
    final completer = Completer<Object?>();
    late final Timer timer;
    timer = Timer(callTimeout, () {
      final pending = _pending.remove(id);
      if (pending == null) return;
      _notify(r'$/cancel', {'id': id});
      pending.completer.completeError(
        TimeoutException('$method did not answer in $callTimeout'),
      );
    });
    _pending[id] = _PendingCall(completer, timer);
    final request = <String, Object?>{
      'jsonrpc': '2.0',
      'id': id,
      'method': method,
      if (params != null) 'params': params,
    };
    try {
      _channel.send(utf8.encode(jsonEncode(request)));
    } catch (error, stack) {
      _pending.remove(id)?.timer.cancel();
      completer.completeError(error, stack);
    }
    return completer.future;
  }

  void _notify(String method, Object? params) {
    if (_closed || _channel.generation == null) return;
    try {
      _channel.send(
        utf8.encode(
          jsonEncode({
            'jsonrpc': '2.0',
            'method': method,
            if (params != null) 'params': params,
          }),
        ),
      );
    } catch (_) {
      // A disconnect can race the timeout callback; the session is already gone.
    }
  }

  void _onFrame(Uint8List frame) {
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(frame));
    } catch (_) {
      return;
    }
    if (decoded is! Map) return;
    final message = Map<String, Object?>.from(decoded);
    final id = message['id'];
    if (id is num) {
      final pending = _pending.remove(id.toInt());
      if (pending == null) return;
      pending.timer.cancel();
      final error = message['error'];
      if (error is Map) {
        pending.completer.completeError(
          CoreMethodException.fromError(Map<String, Object?>.from(error)),
        );
      } else {
        pending.completer.complete(message['result']);
      }
      return;
    }
    if (message['method'] == r'$/event' && message['params'] is Map) {
      _events.add(Map<String, Object?>.from(message['params'] as Map));
    }
  }

  void _onFrameError(Object error, StackTrace stack) {
    _failPending(
      CoreMethodException(
        code: 'transport_error',
        message: 'Concord frame stream failed',
        details: error,
      ),
    );
  }

  void _onChannelEvent(ChannelEvent event) {
    if (event is ChannelDisconnected) {
      _ready = null;
      _failPending(
        CoreMethodException(
          code: 'transport_disconnected',
          message: 'Concord transport disconnected',
          details: event.error,
        ),
      );
    }
  }

  void _failPending(Object error) {
    final pending = _pending.values.toList();
    _pending.clear();
    for (final call in pending) {
      call.timer.cancel();
      if (!call.completer.isCompleted) {
        call.completer.completeError(error);
      }
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _ready = null;
    _failPending(
      CoreMethodException(
        code: 'transport_disconnected',
        message: 'Concord RPC client closed',
      ),
    );
    await _frames.cancel();
    await _channelEvents.cancel();
    await _events.close();
    await _channel.close();
  }
}

final class _PendingCall {
  final Completer<Object?> completer;
  final Timer timer;

  const _PendingCall(this.completer, this.timer);
}
