
import 'dart:io';

import 'package:adb_direct/adb_direct.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'direct_adb_key_manager.dart';
import 'scrcpy_stream_service.dart';

class RemoteDeviceService {
  final DirectAdbKeyManager _keyManager =
      DirectAdbKeyManager();

  AdbConnection? _connection;
  ScrcpyStreamService? _videoStream;

  bool get isConnected =>
      _connection != null && !_connection!.isClosed;

  Future<bool> pair({
    required String host,
    required int pairingPort,
    required String code,
  }) async {
    final key = await _keyManager.loadOrCreate();

    try {
      await AdbPairing.pair(
        host,
        pairingPort,
        code: code,
        key: key,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> connect({
    required String host,
    required int port,
  }) async {
    await disconnect();

    final key = await _keyManager.loadOrCreate();

    try {
      _connection = await AdbConnection.connect(
        host,
        port,
        key: key,
      );
      return true;
    } catch (_) {
      _connection = null;
      return false;
    }
  }

  Future<String> execute(String command) async {
    final connection = _connection;

    if (connection == null || connection.isClosed) {
      throw StateError('Device is not connected');
    }

    final result = await connection.shell.run(command);
    return result.stdoutText;
  }

  Future<void> startScrcpy() async {
    final connection = _connection;

    if (connection == null || connection.isClosed) {
      throw StateError('Device is not connected');
    }

    final data = await rootBundle.load(
      'assets/scrcpy-server.jar',
    );

    final directory = await getTemporaryDirectory();
    final localFile = File(
      '${directory.path}/scrcpy-server.jar',
    );

    await localFile.writeAsBytes(
      data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      ),
      flush: true,
    );

    await connection.sync.pushFile(
      localFile,
      '/data/local/tmp/scrcpy-server.jar',
    );

    await connection.shell.run(
      'CLASSPATH=/data/local/tmp/scrcpy-server.jar '
      'app_process / com.genymobile.scrcpy.Server 4.0 '
      'tunnel_forward=true '
      'audio=false '
      'control=false '
      'cleanup=false '
      'raw_stream=true '
      'max_size=1280 '
      '> /dev/null 2>&1 &',
    );
  }

  Future<String> startVideoStream() async {
    final connection = _connection;

    if (connection == null || connection.isClosed) {
      throw StateError('Device is not connected');
    }

    await stopVideoStream();

    final stream = ScrcpyStreamService(connection);
    _videoStream = stream;

    try {
      // Сначала создаём ADB forward
      final url = await stream.start();

      // Затем запускаем scrcpy
      await startScrcpy();

      // Ждём запуска сервера на Android
      await Future.delayed(
        const Duration(milliseconds: 700),
      );

      return url;
    } catch (_) {
      _videoStream = null;
      await stream.dispose();
      rethrow;
    }
  }

  Future<void> stopVideoStream() async {
    final stream = _videoStream;
    _videoStream = null;

    await stream?.dispose();

    if (isConnected) {
      try {
        await stopScrcpy();
      } catch (_) {}
    }
  }

  Future<void> stopScrcpy() async {
    if (!isConnected) return;

    await execute(
      "pkill -f 'com.genymobile.scrcpy.Server'",
    );
  }

  Future<void> disconnect() async {
    final connection = _connection;

    await _videoStream?.dispose();
    _videoStream = null;

    _connection = null;

    if (connection != null && !connection.isClosed) {
      try {
        await connection.shell.run(
          "pkill -f 'com.genymobile.scrcpy.Server'",
        );
      } catch (_) {}

      await connection.close();
    }
  }
}
