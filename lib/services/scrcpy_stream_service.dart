
import 'package:adb_direct/adb_direct.dart';

class ScrcpyStreamService {
  final AdbConnection connection;

  AdbForward? _forward;
  String? url;

  ScrcpyStreamService(this.connection);

  bool get isRunning => _forward != null;

  Future<String> start() async {
    if (connection.isClosed) {
      throw StateError('ADB connection is closed');
    }

    await stop();

    _forward = await connection.forward(
      'localabstract:scrcpy',
    );

    url = 'tcp://127.0.0.1:${_forward!.port}';

    return url!;
  }

  Future<void> stop() async {
    await _forward?.close();
    _forward = null;
    url = null;
  }

  Future<void> dispose() async {
    await stop();
  }
}
