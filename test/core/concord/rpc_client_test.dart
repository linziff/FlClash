import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:fl_clash/core/concord/ffi_channel.dart';
import 'package:fl_clash/core/concord/rpc_client.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeConcordLibrary implements ConcordLibrary {
  late SendPort _port;

  @override
  bool initialize() => true;

  @override
  int open(SendPort port) {
    _port = port;
    return 17;
  }

  @override
  bool send(int session, Uint8List frame) {
    final request = jsonDecode(utf8.decode(frame)) as Map<String, dynamic>;
    final result = request['method'] == 'core.hello'
        ? {
            'protocol': {'version': 1},
            'limits': {'maxMessage': 1048576},
          }
        : {
            'accepted': true,
            'params': request['params'],
          };
    _port.send(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': request['id'],
            'result': result,
          }),
        ),
      ),
    );
    return true;
  }

  @override
  void close(int session) {}

  @override
  int get vmPostCObjectAddress => 0;

  @override
  bool vmAcceptsNativePost(SendPort port) => true;
}

void main() {
  test('Concord RPC opens an FFI session and exchanges JSON-RPC frames', () async {
    final channel = FfiFrameChannel(library: _FakeConcordLibrary.new);
    final client = ConcordRpcClient(channel);
    addTearDown(client.close);

    final result = await client.call(
      'config.validate',
      params: {'path': 'profile.yaml'},
    );

    expect(result, {
      'accepted': true,
      'params': {'path': 'profile.yaml'},
    });
  });
}
