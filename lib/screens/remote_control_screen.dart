
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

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
  bool videoLoading = false;
  bool videoStarted = false;

  String status = 'Connected';
  String? videoError;

  int screenWidth = 1080;
  int screenHeight = 2400;

  late final Player player;
  late final VideoController videoController;

  Offset? touchStart;
  Offset? touchEnd;
  DateTime? touchStartTime;

  @override
  void initState() {
    super.initState();

    player = Player();
    videoController = VideoController(player);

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

  Future<void> startVideo() async {
    if (videoLoading || videoStarted) return;

    setState(() {
      videoLoading = true;
      videoError = null;
      status = 'Starting screen stream...';
    });

    try {
      final url = await widget.device.startVideoStream();

      await player.setVolume(0);

      final platform = player.platform;
      if (platform is! NativePlayer) {
        throw StateError('Native video player is unavailable');
      }

      await platform.setProperty('demuxer', 'lavf');

      await platform.setProperty(
        'demuxer-lavf-format',
        'h264',
      );

      await player.open(Media(url));

      if (!mounted) return;

      setState(() {
        videoStarted = true;
        status = 'Screen connected';
      });
    } catch (e) {
      await widget.device.stopVideoStream();

      if (!mounted) return;

      setState(() {
        videoError = e.toString();
        status = 'Video connection failed';
      });
    } finally {
      if (mounted) {
        setState(() => videoLoading = false);
      }
    }
  }

  Future<void> stopVideo() async {
    videoStarted = false;

    try {
      await player.stop();
    } catch (_) {}

    await widget.device.stopVideoStream();
  }

  Future<void> runCommand(String command) async {
    if (busy || !widget.device.isConnected) return;

    setState(() {
      busy = true;
      status = 'Sending...';
    });

    try {
      await widget.device.execute(command);

      if (mounted) {
        setState(() => status = 'Command sent');
      }
    } catch (e) {
      if (mounted) {
        setState(() => status = 'Error: $e');
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> sendKey(String key) async {
    await runCommand('input keyevent $key');
  }

  Offset toDevicePoint(Offset point, Size size) {
    return Offset(
      (point.dx / size.width * screenWidth)
          .clamp(0, screenWidth - 1)
          .toDouble(),
      (point.dy / size.height * screenHeight)
          .clamp(0, screenHeight - 1)
          .toDouble(),
    );
  }

  void onTouchStart(DragStartDetails details, Size size) {
    touchStart = toDevicePoint(
      details.localPosition,
      size,
    );

    touchEnd = touchStart;
    touchStartTime = DateTime.now();
  }

  void onTouchUpdate(DragUpdateDetails details, Size size) {
    touchEnd = toDevicePoint(
      details.localPosition,
      size,
    );
  }

  Future<void> onTouchEnd() async {
    final start = touchStart;
    final end = touchEnd;

    if (start == null || end == null) return;

    touchStart = null;
    touchEnd = null;

    final distance = (end - start).distance;

    final duration = DateTime.now()
        .difference(touchStartTime ?? DateTime.now())
        .inMilliseconds;

    if (distance < 25) {
      await runCommand(
        'input tap ${start.dx.round()} ${start.dy.round()}',
      );
    } else {
      await runCommand(
        'input swipe '
        '${start.dx.round()} ${start.dy.round()} '
        '${end.dx.round()} ${end.dy.round()} '
        '${duration.clamp(100, 1000)}',
      );
    }
  }

  Future<void> onTap(Offset position, Size size) async {
    final point = toDevicePoint(position, size);

    await runCommand(
      'input tap ${point.dx.round()} ${point.dy.round()}',
    );
  }

  Widget control(
    String label,
    String key, {
    IconData? icon,
  }) {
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

  Widget videoSurface() {
    return Expanded(
      child: Center(
        child: AspectRatio(
          aspectRatio: screenWidth / screenHeight,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(
                  constraints.maxWidth,
                  constraints.maxHeight,
                );

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      color: const Color(0xFF151518),
                      child: videoStarted
                          ? Video(
                              controller: videoController,
                              controls: NoVideoControls,
                              fit: BoxFit.contain,
                            )
                          : Center(
                              child: videoLoading
                                  ? const CircularProgressIndicator(
                                      color: Color(0xFFD8FF64),
                                    )
                                  : Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.phone_android,
                                          size: 48,
                                          color: Color(0xFFD8FF64),
                                        ),
                                        const SizedBox(height: 12),
                                        const Text(
                                          'ANDROID SCREEN',
                                          style: TextStyle(
                                            color: Colors.white70,
                                            letterSpacing: 2,
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        ElevatedButton(
                                          onPressed: startVideo,
                                          child: const Text(
                                            'Start streaming',
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                    ),
                    if (videoStarted)
                      GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTapUp: (details) {
                          onTap(details.localPosition, size);
                        },
                        onPanStart: (details) {
                          onTouchStart(details, size);
                        },
                        onPanUpdate: (details) {
                          onTouchUpdate(details, size);
                        },
                        onPanEnd: (_) {
                          onTouchEnd();
                        },
                      ),
                    if (videoError != null)
                      Container(
                        color: Colors.black87,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          videoError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.redAccent,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget buttonControls() {
    return Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'NAVIGATION',
            style: TextStyle(
              color: Colors.white38,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 24),
          control(
            'Up',
            'KEYCODE_DPAD_UP',
            icon: Icons.keyboard_arrow_up,
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              control(
                'Left',
                'KEYCODE_DPAD_LEFT',
                icon: Icons.keyboard_arrow_left,
              ),
              const SizedBox(width: 10),
              control('OK', 'KEYCODE_DPAD_CENTER'),
              const SizedBox(width: 10),
              control(
                'Right',
                'KEYCODE_DPAD_RIGHT',
                icon: Icons.keyboard_arrow_right,
              ),
            ],
          ),
          const SizedBox(height: 10),
          control(
            'Down',
            'KEYCODE_DPAD_DOWN',
            icon: Icons.keyboard_arrow_down,
          ),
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
        ],
      ),
    );
  }

  @override
  void dispose() {
    widget.device.stopVideoStream();
    player.dispose();
    super.dispose();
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
                  const Icon(
                    Icons.circle,
                    color: Color(0xFFD8FF64),
                    size: 9,
                  ),
                  const SizedBox(width: 9),
                  Expanded(child: Text(widget.deviceName)),
                  const Text(
                    'ONLINE',
                    style: TextStyle(
                      color: Color(0xFFD8FF64),
                    ),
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
                onSelectionChanged: (value) async {
                  final nextMode = value.first;

                  setState(() => touchMode = nextMode);

                  if (nextMode) {
                    await startVideo();
                  } else if (videoStarted) {
                    await stopVideo();
                  }
                },
              ),
              const SizedBox(height: 20),
              if (touchMode)
                videoSurface()
              else
                buttonControls(),
              const SizedBox(height: 12),
              Text(
                status,
                style: const TextStyle(
                  color: Colors.white54,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
