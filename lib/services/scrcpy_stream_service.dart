
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:adb_direct/adb_direct.dart';

class ScrcpyStreamService {
  final AdbConnection connection;

  AdbStream? _adbStream;
  StreamSubscription<Uint8List>? _subscription;
  HttpServer? _server;
  HttpResponse? _client;

  final Completer<void> _clientReady = Completer<void>();

  ScrcpyStreamService(this.connection);

  String? url;

  Future<void> start() async {
    if (connection.isClosed) {
      throw StateError('ADB connection is closed');
    }

    await stop();

    _server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );

    url = 'http://127.0.0.1:${_server!.port}/stream';

    _server!.listen((request) async {
      if (request.uri.path != '/stream') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      request.response.statusCode = HttpStatus.ok;
      request.response.headers.set(
        HttpHeaders.contentTypeHeader,
        'video/h264',
      );
      request.response.headers.set(
        HttpHeaders.cacheControlHeader,
        'no-cache',
      );

      _client = request.response;

      if (!_clientReady.isCompleted) {
        _clientReady.complete();
      }
    });

    _adbStream = await connection.open(
      'localabstract:scrcpy',
    );

    await _clientReady.future.timeout(
      const Duration(seconds: 15),
    );

    _subscription = _adbStream!.input.listen(
      (data) {
        final client = _client;
        if (client == null) return;

        client.add(data);
      },
      onError: (Object error) {
        _client?.abort(error);
      },
      onDone: () {
        _client?.close();
      },
      cancelOnError: true,
    );
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;

    try {
      await _adbStream?.close();
    } catch (_) {}

    _adbStream = null;

    try {
      await _client?.close();
    } catch (_) {}

    _client = null;

    try {
      await _server?.close(force: true);
    } catch (_) {}

    _server = null;
    url = null;
  }

  Future<void> dispose() async {
    await stop();
  }
}
