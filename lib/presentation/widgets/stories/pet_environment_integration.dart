import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/stories/story_draft.dart';

/// Environment-only layers. The approved character and facial rigs stay intact.
class PetEnvironmentIntegration extends StatefulWidget {
  const PetEnvironmentIntegration({
    super.key,
    required this.pet,
    required this.child,
  });
  final StoryPet pet;
  final Widget child;

  @override
  State<PetEnvironmentIntegration> createState() =>
      _PetEnvironmentIntegrationState();
}

class _PetEnvironmentIntegrationState extends State<PetEnvironmentIntegration>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _light;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _light = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    );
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
    final visible = state == null || state == AppLifecycleState.resumed;
    if (!visible ||
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      _light.stop();
    } else if (!_light.isAnimating) {
      _light.repeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rabbit = widget.pet == StoryPet.rabbit;
    final dolphin = widget.pet == StoryPet.dolphin;
    final height = dolphin ? 288.0 : 240.0;
    final width = dolphin
        ? height * 381 / 660
        : rabbit
        ? height * 92 / 160
        : height * 130 / 150;
    return SizedBox(
      width: width,
      height: height,
      child: AnimatedBuilder(
        animation: _light,
        child: widget.child,
        builder: (context, child) {
          final phase = MediaQuery.disableAnimationsOf(context)
              ? 0.0
              : _light.value;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: PetEnvironmentPainter(widget.pet, phase),
                  ),
                ),
              ),
              Positioned.fill(
                child: Transform.translate(
                  offset: Offset(
                    0,
                    dolphin
                        ? 0
                        : rabbit
                        ? 3
                        : 7,
                  ),
                  child: child,
                ),
              ),
              if (rabbit)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: PetEnvironmentPainter(
                        widget.pet,
                        phase,
                        foreground: true,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class PetEnvironmentPainter extends CustomPainter {
  const PetEnvironmentPainter(
    this.pet,
    this.progress, {
    this.foreground = false,
  });
  final StoryPet pet;
  final double progress;
  final bool foreground;

  bool get hasGroundShadow => pet == StoryPet.rabbit || pet == StoryPet.dog;
  @override
  void paint(Canvas canvas, Size size) {
    final phase = progress * math.pi * 2;
    if (pet == StoryPet.dolphin) {
      // Reflected ocean light is behind the silhouette: no tint/filter on artwork.
      final center = Offset(
        size.width * .59,
        size.height * (.63 + .012 * math.sin(phase)),
      );
      final area = Rect.fromCenter(
        center: center,
        width: size.width * 1.7,
        height: size.height * .65,
      );
      canvas.drawOval(
        area,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Color(0xFFCFEDFF).withValues(alpha: .13 + .025 * math.sin(phase)),
              const Color(0x00CFEDFF),
            ],
          ).createShader(area),
      );
      return;
    }
    if (!hasGroundShadow) return;
    final rabbit = pet == StoryPet.rabbit;
    final baseline = size.height + (rabbit ? 0 : 2);
    if (foreground) {
      // A few low meadow blades overlap only the outer paw edges, never the face.
      for (final side in [-1, 1]) {
        for (var i = 0; i < 3; i++) {
          final x = size.width * (side < 0 ? .19 : .80) + side * i * 2;
          final sway = .7 * math.sin(phase * 6 + i);
          canvas.drawPath(
            Path()
              ..moveTo(x, baseline + 2)
              ..quadraticBezierTo(
                x + side * 1.4 + sway,
                baseline - 1.5,
                x + side * 2 + sway,
                baseline - 4 - i * .7,
              ),
            Paint()
              ..color = Color.lerp(
                const Color(0xFFA9B797),
                const Color(0xFFD0BF9F),
                i / 3,
              )!.withValues(alpha: .58)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..strokeCap = StrokeCap.round,
          );
        }
      }
      return;
    }
    final shadow = const Color(0xFF776F56);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * .50, baseline),
        width: size.width * .73,
        height: 9,
      ),
      Paint()
        ..color = shadow.withValues(alpha: .085)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    for (final x in rabbit ? [.40, .67] : [.39, .62]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * x, baseline - 1),
          width: size.width * .18,
          height: 3,
        ),
        Paint()
          ..color = shadow.withValues(alpha: .12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
      );
    }
  }

  @override
  bool shouldRepaint(PetEnvironmentPainter old) =>
      old.pet != pet ||
      old.progress != progress ||
      old.foreground != foreground;
}
