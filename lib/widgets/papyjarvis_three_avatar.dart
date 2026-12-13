import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Android WebView host for the procedural three.js avatar. Other platforms
/// retain the bundled portrait so the visual mode remains available there.
class PapyJarvisThreeAvatar extends StatefulWidget {
  const PapyJarvisThreeAvatar({
    required this.phase,
    required this.color,
    required this.tiltX,
    required this.tiltY,
    super.key,
  });

  final String phase;
  final Color color;
  final double tiltX;
  final double tiltY;

  @override
  State<PapyJarvisThreeAvatar> createState() => _PapyJarvisThreeAvatarState();
}

class _PapyJarvisThreeAvatarState extends State<PapyJarvisThreeAvatar> {
  MethodChannel? _channel;
  bool get _usesAndroidWebView =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void didUpdateWidget(covariant PapyJarvisThreeAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phase != widget.phase) {
      _send('setPhase', {'phase': widget.phase});
    }
    if (oldWidget.color.toARGB32() != widget.color.toARGB32()) {
      _send('setColor', {'color': _cssColor(widget.color)});
    }
    if (oldWidget.tiltX != widget.tiltX || oldWidget.tiltY != widget.tiltY) {
      _send('setTilt', {'x': widget.tiltX, 'y': widget.tiltY});
    }
  }

  void _onPlatformViewCreated(int id) {
    _channel = MethodChannel('com.papyjarvis/avatar/$id');
    _send('setPhase', {'phase': widget.phase});
    _send('setColor', {'color': _cssColor(widget.color)});
    _send('setTilt', {'x': widget.tiltX, 'y': widget.tiltY});
  }

  void _send(String method, Map<String, Object> arguments) {
    final channel = _channel;
    if (channel == null) return;
    channel.invokeMethod<void>(method, arguments).catchError((Object _) {});
  }

  String _cssColor(Color color) =>
      '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';

  @override
  Widget build(BuildContext context) {
    if (_usesAndroidWebView) {
      return AndroidView(
        viewType: 'com.papyjarvis/avatar',
        onPlatformViewCreated: _onPlatformViewCreated,
        hitTestBehavior: PlatformViewHitTestBehavior.opaque,
        creationParams: const <String, Object>{},
        creationParamsCodec: const StandardMessageCodec(),
      );
    }
    return Image.asset(
      'assets/images/papyjarvis_live_avatar.jpg',
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => Image.asset(
        'assets/images/papyjarvis_male_hologram.png',
        fit: BoxFit.contain,
      ),
    );
  }
}
