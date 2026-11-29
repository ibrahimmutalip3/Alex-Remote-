
import 'dart:async';
import 'dart:typed_data';

import 'package:adb_direct/adb_direct.dart';

class ScrcpyStreamService {
  final AdbConnection connection;

  AdbStream? _stream;
  StreamSubscription<Uint8List>? _subscription;

  final StreamController<Uint8List> _frames =
      StreamController<Uint8List>.broadcast();

  ScrcpyStreamService(this.connection);

  Stream<Uint8List> get data => _frames.stream;

  bool get isRunning => _stream != null;

  Future<void> connect() async {
    if (connection.isClosed) {
      throw StateError('ADB connection is closed');
    }

    await stop();

    _stream = await connection.open(
      'localabstract:scrcpy',
    );

    final stream = _stream!;

    _subscription = stream.input.listen(
      (chunk) {
        if (!_frames.isClosed) {
          _frames.add(chunk);
        }
      },
      onError: (Object error) {
        if (!_frames.isClosed) {
          _frames.addError(error);
        }
      },
      onDone: () {
        _stream = null;
      },
      cancelOnError: true,
    );
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;

    final stream = _stream;
    _stream = null;

    if (stream != null) {
      await stream.close();
    }
  }

  Future<void> dispose() async {
    await stop();
    await _frames.close();
  }
}
