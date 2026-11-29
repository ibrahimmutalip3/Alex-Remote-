
import 'package:flutter/material.dart';
import '../services/remote_device_service.dart';

class RemoteControlScreen extends StatefulWidget {
  final RemoteDeviceService device;
  final String deviceName;

  const RemoteControlScreen({
    super.key,
    required this.device,
    required this.deviceName,
  });

  @override
  State<RemoteControlScreen> createState() =>
      _RemoteControlScreenState();
}

class _RemoteControlScreenState
    extends State<RemoteControlScreen> {
  bool busy = false;
  bool touchMode = false;
  String status = 'Connected';

  int screenWidth = 1080;
  int screenHeight = 2400;

  Offset? touchStart;
  Offset? touchCurrent;
  DateTime? touchStartTime;

  @override
  void initState() {
    super.initState();
    loadScreenSize();
  }

  Future<void> loadScreenSize() async {
    try {
      final result = await widget.device.execute('wm size');
      final match = RegExp(r'(\d+)x(\d+)').firstMatch(result);
      if (match != null && mounted) {
        setState(() {
          screenWidth = int.parse(match.group(1)!);
          screenHeight = int.parse(match.group(2)!);
        });
      }
    } catch (_) {}
  }

  Future<void> runCommand(String command) async {
    if (busy) return;
    setState(() {
      busy = true;
      status = 'Sending...';
    });

    try {
      await widget.device.execute(command);
      if (mounted) setState(() => status = 'Command sent');
    } catch (e) {
      if (mounted) setState(() => status = 'Error: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> sendKey(String key) async {
    await runCommand('input keyevent $key');
  }

  Offset toDevicePoint(Offset point, Size size) {
    return Offset(
      (point.dx / size.width * screenWidth)
          .clamp(0, screenWidth - 1),
      (point.dy / size.height * screenHeight)
          .clamp(0, screenHeight - 1),
    );
  }

  void onTouchStart(DragStartDetails details, Size size) {
    touchStart = toDevicePoint(details.localPosition, size);
    touchCurrent = touchStart;
    touchStartTime = DateTime.now();
  }

  void onTouchUpdate(DragUpdateDetails details, Size size) {
    touchCurrent = toDevicePoint(details.localPosition, size);
  }

  Future<void> onTouchEnd() async {
    if (touchStart == null || touchCurrent == null) return;

    final start = touchStart!;
    final end = touchCurrent!;
    final distance = (end - start).distance;
    final duration = DateTime.now()
        .difference(touchStartTime ?? DateTime.now())
        .inMilliseconds;

    touchStart = null;
    touchCurrent = null;

    if (distance < 25) {
      if (duration > 600) {
        await runCommand(
          'input swipe ${start.dx.round()} ${start.dy.round()} '
          '${start.dx.round()} ${start.dy.round()} 900',
        );
      } else {
        await runCommand(
          'input tap ${start.dx.round()} ${start.dy.round()}',
        );
      }
    } else {
      await runCommand(
        'input swipe ${start.dx.round()} ${start.dy.round()} '
        '${end.dx.round()} ${end.dy.round()} '
        '${duration.clamp(100, 1000)}',
      );
    }
  }

  Widget control(String label, String key,
      {IconData? icon}) {
    return SizedBox(
      width: 72,
      height: 64,
      child: ElevatedButton(
        onPressed: busy ? null : () => sendKey(key),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF202023),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          padding: EdgeInsets.zero,
        ),
        child: icon == null
            ? Text(label)
            : Icon(icon, size: 27),
      ),
    );
  }

  Widget touchSurface() {
    return Expanded(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(
            constraints.maxWidth,
            constraints.maxHeight,
          );

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) => onTouchStart(d, size),
            onPanUpdate: (d) => onTouchUpdate(d, size),
            onPanEnd: (_) => onTouchEnd(),
            onTapDown: (d) {
              touchStart = toDevicePoint(d.localPosition, size);
              touchCurrent = touchStart;
              touchStartTime = DateTime.now();
            },
            onTapUp: (_) => onTouchEnd(),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFF151518),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: const Color(0xFFD8FF64).withOpacity(0.35),
                ),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.touch_app,
                      size: 48, color: Color(0xFFD8FF64)),
                  SizedBox(height: 14),
                  Text(
                    'TOUCH CONTROL',
                    style: TextStyle(
                      color: Colors.white,
                      letterSpacing: 2,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Tap • Swipe • Hold',
                    style: TextStyle(color: Colors.white54),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.deviceName),
        actions: [
          IconButton(
            icon: const Icon(Icons.link_off),
            onPressed: () async {
              await widget.device.disconnect();
              if (mounted) {
                Navigator.popUntil(
                  context,
                  (route) => route.isFirst,
                );
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.circle,
                      color: Color(0xFFD8FF64), size: 9),
                  const SizedBox(width: 9),
                  Expanded(child: Text(widget.deviceName)),
                  const Text(
                    'ONLINE',
                    style: TextStyle(color: Color(0xFFD8FF64)),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('Buttons'),
                    icon: Icon(Icons.gamepad),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('Touch'),
                    icon: Icon(Icons.touch_app),
                  ),
                ],
                selected: {touchMode},
                onSelectionChanged: (value) {
                  setState(() => touchMode = value.first);
                },
              ),
              const SizedBox(height: 20),
              if (touchMode) ...[
                touchSurface(),
              ] else ...[
                const Spacer(),
                const Text(
                  'NAVIGATION',
                  style: TextStyle(
                    color: Colors.white38,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 24),
                control('Up', 'KEYCODE_DPAD_UP',
                    icon: Icons.keyboard_arrow_up),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    control('Left', 'KEYCODE_DPAD_LEFT',
                        icon: Icons.keyboard_arrow_left),
                    const SizedBox(width: 10),
                    control('OK', 'KEYCODE_DPAD_CENTER'),
                    const SizedBox(width: 10),
                    control('Right', 'KEYCODE_DPAD_RIGHT',
                        icon: Icons.keyboard_arrow_right),
                  ],
                ),
                const SizedBox(height: 10),
                control('Down', 'KEYCODE_DPAD_DOWN',
                    icon: Icons.keyboard_arrow_down),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    control('Back', 'KEYCODE_BACK'),
                    control('Home', 'KEYCODE_HOME'),
                    control('Recent', 'KEYCODE_APP_SWITCH'),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    control('Vol −', 'KEYCODE_VOLUME_DOWN'),
                    control('Vol +', 'KEYCODE_VOLUME_UP'),
                    control('Power', 'KEYCODE_POWER'),
                  ],
                ),
                const Spacer(),
              ],
              Text(status,
                  style: const TextStyle(color: Colors.white54)),
            ],
          ),
        ),
      ),
    );
  }
}
