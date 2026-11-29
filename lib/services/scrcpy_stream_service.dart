
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:adb_direct/adb_direct.dart';

class ScrcpyStreamService {
  final AdbConnection connection;

  AdbStream? _adbStream;
  StreamSubscription<Uint8List>? _subscription;
  HttpServer? _server;
  StreamController<Uint8List>? _videoBytes;

  String? url;

  ScrcpyStreamService(this.connection);

  Future<void> start() async {
    if (connection.isClosed) {
      throw StateError('ADB connection is closed');
    }

    await stop();

    _videoBytes = StreamController<Uint8List>();

    _server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );

    url = 'http://127.0.0.1:${_server!.port}/stream.h264';

    _server!.listen((request) async {
      if (request.uri.path != '/stream.h264') {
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
        'no-cache, no-store',
      );
      request.response.headers.set(
        HttpHeaders.connectionHeader,
        'keep-alive',
      );

      try {
        await request.response.addStream(_videoBytes!.stream);
      } catch (_) {
        request.response.abort();
      }
    });

    _adbStream = await connection.open(
      'localabstract:scrcpy',
    );

    _subscription = _adbStream!.input.listen(
      (chunk) {
        if (_videoBytes != null &&
            !_videoBytes!.isClosed) {
          _videoBytes!.add(chunk);
        }
      },
      onError: (Object error) {
        _videoBytes?.addError(error);
      },
      onDone: () {
        if (_videoBytes != null &&
            !_videoBytes!.isClosed) {
          _videoBytes!.close();
        }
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

    if (_videoBytes != null &&
        !_videoBytes!.isClosed) {
      await _videoBytes!.close();
    }
    _videoBytes = null;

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
