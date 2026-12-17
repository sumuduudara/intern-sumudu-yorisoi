import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

const dolphinGifManifestAsset =
    'assets/images/story_list/dolphin_animation/manifest.json';

class DolphinGifFrames {
  DolphinGifFrames._(this.images, this.durations, this.anchors, this.bottoms);
  final List<ui.Image> images;
  final List<int> durations;
  final List<Offset> anchors;
  final List<double> bottoms;
  int get cycleMs => durations.fold(0, (a, b) => a + b);
  int indexAt(Duration elapsed) {
    var ms = elapsed.inMilliseconds % cycleMs;
    for (var i = 0; i < durations.length; i++) {
      if (ms < durations[i]) return i;
      ms -= durations[i];
    }
    return 0;
  }

  static Future<DolphinGifFrames> load() async {
    final data = jsonDecode(
      await rootBundle.loadString(dolphinGifManifestAsset, cache: false),
    ) as Map<String, dynamic>;
    final records = data['frames'] as List;
    if (data['schemaVersion'] != 'yorisoi-dolphin-gif-v1' ||
        records.length != 12) {
      throw const FormatException('Invalid supplied Dolphin GIF metadata.');
    }
    final images = <ui.Image>[];
    final durations = <int>[];
    final anchors = <Offset>[];
    final bottoms = <double>[];
    try {
      for (final row in records) {
        final duration = row['durationMs'];
        if (duration is! int || duration <= 0) {
          throw const FormatException('Invalid GIF timing.');
        }
        final bytes = await rootBundle.load(row['asset'] as String);
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
        );
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        images.add(image);
        if (image.width != 362 || image.height != 362) {
          throw const FormatException('Invalid GIF frame size.');
        }
        durations.add(duration);
        final anchor = row['shellAnchor'] as List;
        anchors.add(
          Offset((anchor[0] as num).toDouble(), (anchor[1] as num).toDouble()),
        );
        final bottom = row['bodyClipBottom'];
        if (bottom is! num || bottom <= 0 || bottom > 362) {
          throw const FormatException('Invalid GIF body boundary.');
        }
        bottoms.add(bottom.toDouble());
      }
      return DolphinGifFrames._(images, durations, anchors, bottoms);
    } catch (_) {
      for (final image in images) {
        image.dispose();
      }
      rethrow;
    }
  }

  void dispose() {
    for (final image in images) {
      image.dispose();
    }
  }
}

/// Existing approved face stays intact, including all mouth/eyelid pixels.
/// Only the supplied GIF below the scarf replaces the body. Both layers share
/// the same rigid motion and the portrait's original breathing/floating parent.
class DolphinGifBody extends StatefulWidget {
  const DolphinGifBody({super.key, required this.portrait});
  final Widget portrait;
  @override
  State<DolphinGifBody> createState() => _DolphinGifBodyState();
}

class _DolphinGifBodyState extends State<DolphinGifBody>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  DolphinGifFrames? _frames;
  Duration _elapsed = Duration.zero, _previous = Duration.zero;
  bool _enabled = false;
  bool _loadStarted = false;
  String? _assetErrorType;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker((t) {
      _elapsed += t - _previous;
      _previous = t;
      setState(() {});
    });
  }

  Future<void> _load() async {
    try {
      final frames = await DolphinGifFrames.load();
      if (!mounted) {
        frames.dispose();
        return;
      }
      setState(() => _frames = frames);
      _sync();
    } catch (error) {
      if (mounted) {
        setState(() => _assetErrorType = error.runtimeType.toString());
      }
      // Original complete approved portrait remains available on asset failure.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _sync();
  void _sync() {
    final state = WidgetsBinding.instance.lifecycleState;
    _enabled =
        kDebugMode &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        (state == null || state == AppLifecycleState.resumed);
    if (_enabled && !_loadStarted) {
      _loadStarted = true;
      _load();
    }
    if (_enabled && _frames != null && !_ticker.isActive) {
      _previous = Duration.zero;
      _ticker.start();
    }
    if (!_enabled) _ticker.stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _frames?.dispose();
    super.dispose();
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(
      FlagProperty(
        'gifEnabled',
        value: _enabled,
        ifTrue: 'enabled',
        ifFalse: 'disabled',
      ),
    );
    properties.add(
      FlagProperty(
        'gifLoadStarted',
        value: _loadStarted,
        ifTrue: 'started',
        ifFalse: 'not started',
      ),
    );
    properties.add(IntProperty('gifFramesReady', _frames?.images.length ?? 0));
    properties.add(StringProperty('gifAssetErrorType', _assetErrorType));
  }

  @override
  Widget build(BuildContext context) {
    final frames = _frames;
    if (!kDebugMode ||
        frames == null ||
        MediaQuery.disableAnimationsOf(context)) {
      return widget.portrait;
    }
    final i = frames.indexAt(_elapsed);
    final phase = _elapsed.inMilliseconds / frames.cycleMs * 2 * math.pi;
    // Registration removes frame-to-frame scale/neck jumps. A small continuous
    // rigid float/tilt moves the existing face and GIF body together.
    return Transform.translate(
      offset: Offset(0, 3 * math.sin(phase)),
      child: Transform.rotate(
        angle: .018 * math.sin(phase),
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            CustomPaint(
              key: const Key('dolphin-gif-body'),
              painter: DolphinGifBodyPainter(frames, i),
            ),
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.transparent],
                stops: [290 / 660, 310 / 660],
              ).createShader(bounds),
              child: widget.portrait,
            ),
          ],
        ),
      ),
    );
  }
}

class DolphinGifBodyPainter extends CustomPainter {
  const DolphinGifBodyPainter(this.frames, this.index);
  final DolphinGifFrames frames;
  final int index;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 381, size.height / 660);
    // saveLayer bounds are only a hint. Explicit clipping also excludes source
    // GIF head/halo pixels that extend above the portrait's local origin.
    canvas.clipRect(const Rect.fromLTRB(-60, 270, 440, 720));
    const extent = Rect.fromLTRB(-60, 0, 440, 720);
    canvas.saveLayer(extent, Paint());
    final anchor = frames.anchors[index];
    const scale = 1.84;
    canvas.save();
    canvas.translate(250 - anchor.dx * scale, 290 - anchor.dy * scale);
    canvas.scale(scale);
    canvas.clipRect(Rect.fromLTWH(0, 0, 362, frames.bottoms[index]));
    canvas.drawImage(
      frames.images[index],
      Offset.zero,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
    canvas.drawRect(
      extent,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.white],
          stops: [270 / 660, 280 / 660],
        ).createShader(const Rect.fromLTWH(0, 0, 381, 660)),
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(DolphinGifBodyPainter old) =>
      old.frames != frames || old.index != index;
}
