import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../development/speech_envelope.dart';
import 'cat_action_mouth.dart';
import 'cat_rig_posture.dart';

const catRigSourceAsset =
    'assets/images/story_list/cat_animation/walking/walk_right_01.png';
const catRigSize = Size(288, 240);
const catRigAnchor = Offset(144, 220);
const catRigHeight = 186.0;
const catRigStridePixels = 26.0;
const catRigStance = .72;
const catYarnContact = Duration(milliseconds: 1550);
const catYarnPushEnd = Duration(milliseconds: 1700);
const catStandTransition = Duration(milliseconds: 1500);
const catSitTransition = Duration(milliseconds: 1500);
const catPlantFeetDuration = Duration(milliseconds: 500);
const catGaitReadyDuration = Duration(milliseconds: 350);

enum CatLeg { farHind, farFront, nearHind, nearFront }

class CatLegSpec {
  const CatLegSpec(
    this.root,
    this.sole,
    this.bounds,
    this.phase,
    this.bend, {
    this.joint,
  });
  final Offset root, sole;
  final Rect bounds;
  final double phase, bend;
  final Offset? joint;
  Offset get sourceJoint => joint ?? Offset.lerp(root, sole, .48)!;
}

const catLegSpecs = {
  CatLeg.farHind: CatLegSpec(
    Offset(110, 168),
    Offset(116, 211),
    Rect.fromLTRB(86, 158, 138, 218),
    .5,
    -1,
    joint: Offset(108, 188),
  ),
  CatLeg.farFront: CatLegSpec(
    Offset(196, 170),
    Offset(211, 211),
    Rect.fromLTRB(181, 154, 235, 218),
    .75,
    1,
  ),
  CatLeg.nearHind: CatLegSpec(
    Offset(86, 153),
    Offset(61, 207),
    Rect.fromLTRB(42, 138, 126, 216),
    0,
    -1,
    joint: Offset(80, 176),
  ),
  CatLeg.nearFront: CatLegSpec(
    Offset(171, 161),
    Offset(178, 220),
    Rect.fromLTRB(140, 148, 204, 229),
    .25,
    1,
  ),
};

/// A lateral four-beat walk. During stance the foot's backwards travel is
/// exactly the body's forwards ground distance, keeping its WORLD contact fixed.
Offset catGroundedFoot(CatLeg leg, double cycles, {bool walking = true}) {
  final spec = catLegSpecs[leg]!;
  if (!walking) return Offset(spec.root.dx, 220);
  final p = (cycles - spec.phase) % 1;
  final half = catRigStridePixels * catRigStance / 2;
  if (p < catRigStance) {
    return Offset(spec.root.dx + half - catRigStridePixels * p, 220);
  }
  final t = (p - catRigStance) / (1 - catRigStance);
  final ease = t * t * (3 - 2 * t);
  return Offset(
    spec.root.dx - half + 2 * half * ease,
    220 - 8 * math.sin(math.pi * t),
  );
}

Offset _mix(Offset a, Offset b, double t) => Offset.lerp(a, b, t.clamp(0, 1))!;
double _ease(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// Lift, extend, push and retract the sole toward the calibrated contact pose.
/// The skin solver positions its visible toe on the ball's near surface.
Offset catYarnPaw(
  Duration elapsed,
  Offset contactSole, {
  Offset rest = const Offset(171, 220),
}) {
  final ms = elapsed.inMilliseconds;
  const lifted = Offset(181, 190);
  if (ms < 650) return rest;
  if (ms < 1100) return _mix(rest, lifted, _ease((ms - 650) / 450));
  if (ms < catYarnContact.inMilliseconds) {
    return _mix(lifted, contactSole, _ease((ms - 1100) / 450));
  }
  if (ms < catYarnPushEnd.inMilliseconds) return contactSole;
  if (ms < 2300) return _mix(contactSole, rest, _ease((ms - 1700) / 600));
  return rest;
}

/// Gentle continuous neck aim: no whole-character up/down PNG swaps.
double catRigGazeAngle(Duration elapsed) {
  final ms = elapsed.inMilliseconds;
  if (ms < 800) return -.10 * _ease(ms / 800);
  if (ms < 1400) return -.10;
  if (ms < 2300) return -.10 + .22 * _ease((ms - 1400) / 900);
  return .12 * (1 - _ease((ms - 2300) / 900));
}

const catFrontToe = Offset(193, 212);

/// Source-to-rig skin mapping used by both the mesh and contact calibration.
Offset catSkinPoint(
  CatLeg leg,
  Offset sole,
  double bob,
  Offset sourcePoint, {
  double seated = 0,
}) {
  final spec = catLegSpecs[leg]!;
  final posture = CatRigPosture(seated);
  final hind = leg == CatLeg.nearHind || leg == CatLeg.farHind;
  Offset attached(Offset p) =>
      (hind ? posture.torsoPoint(p) : posture.chestPoint(p)) + Offset(0, bob);
  final root = attached(spec.root);
  final originalJoint = spec.sourceJoint;
  final standJoint = _mix(root, sole, .48) + Offset(spec.bend * 5, 0);
  // A seated Cat folds the thigh forward ABOVE the hock. Keeping the old
  // standing knee below the hip rotated the broad thigh through the floor.
  final seatJoint =
      root +
      Offset(
        leg == CatLeg.nearHind ? 26 : 18,
        leg == CatLeg.nearHind ? -5 : -4,
      );
  final knee = hind
      ? Offset.lerp(standJoint, seatJoint, posture.bend)!
      : standJoint;
  final total = (sourcePoint.dy - spec.root.dy) / (spec.sole.dy - spec.root.dy);
  Offset bone(
    Offset srcA,
    Offset srcB,
    Offset a,
    Offset b, {
    required bool lower,
  }) {
    final t = (sourcePoint.dy - srcA.dy) / (srcB.dy - srcA.dy);
    final originalX = srcA.dx + (srcB.dx - srcA.dx) * t;
    var center = Offset.lerp(a, b, t)!;
    if (hind && lower) {
      center -= Offset(
        0,
        9 * posture.bend * math.sin(math.pi * t.clamp(0.0, 1.0)),
      );
    }
    final originalDirection = srcB - srcA, direction = b - a;
    var rotation =
        math.atan2(direction.dy, direction.dx) -
        math.atan2(originalDirection.dy, originalDirection.dx);
    rotation *= 1 - _ease((total - .65) / .35);
    final dx = sourcePoint.dx - originalX;
    return center + Offset(dx * math.cos(rotation), dx * math.sin(rotation));
  }

  final upper = bone(spec.root, originalJoint, root, knee, lower: false);
  final lower = bone(originalJoint, spec.sole, knee, sole, lower: true);
  // Smooth bone weights across the joint. A hard switch between the two
  // rotations opened/creased the fur along an entire mesh row at the knee.
  final jointWeight = _ease((sourcePoint.dy - originalJoint.dy + 8) / 16);
  final skinned = Offset.lerp(upper, lower, jointWeight)!;
  final rootLock = _ease(total / .20);
  // Proximal fur shares the rigid torso/chest transform; the fold is below
  // the overlapping hip/shoulder socket, never an alpha gap at the root.
  final lock = rootLock;
  return Offset.lerp(attached(sourcePoint), skinned, lock)!;
}

/// Position the original visible toe pixel on the ball surface, accounting for
/// limb bending, rather than guessing a fixed toe radius beside the sole.
Offset catContactSole(Offset edge, double bob) {
  var sole = edge + const Offset(-17, 6);
  for (var i = 0; i < 8; i++) {
    final error = edge - catSkinPoint(CatLeg.nearFront, sole, bob, catFrontToe);
    sole += error;
    if (error.distance < .001) break;
  }
  return sole;
}

/// Runtime scissors only: all textures are original PNG pixels. No generated
/// replacement head, recoloring, on-disk image editing or whole-body pose swaps.
class CatRigArt {
  CatRigArt(
    this.source,
    this.body,
    this.chest,
    this.head,
    this.tail,
    this.legs,
  );
  final ui.Image source, body, chest, head, tail;
  final Map<CatLeg, ui.Image> legs;
  static Future<CatRigArt> prepare(ui.Image source) async {
    Future<ui.Image> cut(List<Offset> points) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final mask = Path()..addPolygon(points, true);
      canvas.clipPath(mask, doAntiAlias: true);
      canvas.drawImage(source, Offset.zero, Paint());
      final picture = recorder.endRecording();
      final result = await picture.toImage(288, 240);
      picture.dispose();
      return result;
    }

    final allocated = <ui.Image>[];
    Future<ui.Image> part(List<Offset> p) async {
      final image = await cut(p);
      allocated.add(image);
      return image;
    }

    try {
      // Generous root overlaps and complete source silhouettes. No polygon
      // cuts through a paw or discards the underside of the abdomen.
      final tail = await part(const [
        Offset(20, 25),
        Offset(77, 25),
        Offset(98, 75),
        Offset(98, 96),
        Offset(125, 110),
        Offset(123, 142),
        Offset(89, 142),
        Offset(60, 115),
        Offset(47, 87),
        Offset(20, 80),
      ]);
      final legs = <CatLeg, ui.Image>{
        CatLeg.farHind: await part(const [
          Offset(88, 158),
          Offset(134, 158),
          Offset(136, 185),
          Offset(128, 193),
          Offset(138, 217),
          Offset(99, 218),
          Offset(87, 195),
        ]),
        CatLeg.farFront: await part(const [
          Offset(181, 154),
          Offset(218, 154),
          Offset(220, 179),
          Offset(235, 194),
          Offset(235, 217),
          Offset(201, 219),
          Offset(181, 197),
        ]),
        CatLeg.nearHind: await part(const [
          Offset(50, 138),
          Offset(118, 138),
          Offset(118, 165),
          Offset(104, 178),
          Offset(88, 190),
          Offset(78, 209),
          Offset(58, 214),
          Offset(42, 210),
          Offset(43, 185),
        ]),
        CatLeg.nearFront: await part(const [
          Offset(147, 150),
          Offset(197, 152),
          Offset(197, 175),
          Offset(188, 190),
          Offset(194, 204),
          Offset(198, 216),
          Offset(190, 226),
          Offset(162, 226),
          Offset(152, 210),
          Offset(146, 185),
        ]),
      };
      final body = await part(const [
        Offset(57, 155),
        Offset(61, 126),
        Offset(81, 103),
        Offset(114, 97),
        Offset(143, 103),
        Offset(164, 115),
        Offset(176, 135),
        Offset(178, 163),
        Offset(170, 186),
        Offset(140, 186),
        Offset(111, 175),
        Offset(100, 176),
        Offset(83, 176),
        Offset(65, 168),
      ]);
      final chest = await part(const [
        Offset(140, 125),
        Offset(173, 123),
        Offset(236, 132),
        Offset(237, 171),
        Offset(193, 178),
        Offset(146, 176),
      ]);
      final head = await part(const [
        Offset(145, 139),
        Offset(145, 104),
        Offset(151, 63),
        Offset(154, 20),
        Offset(249, 20),
        Offset(254, 68),
        Offset(274, 89),
        Offset(274, 140),
        Offset(252, 155),
        Offset(211, 158),
        Offset(173, 148),
      ]);
      return CatRigArt(source, body, chest, head, tail, legs);
    } catch (_) {
      for (final image in allocated) {
        image.dispose();
      }
      rethrow;
    }
  }

  void dispose() {
    body.dispose();
    chest.dispose();
    head.dispose();
    tail.dispose();
    for (final image in legs.values) {
      image.dispose();
    }
    // Source is owned by the caller.
  }
}

class CatGroundedRigPainter extends CustomPainter {
  const CatGroundedRigPainter({
    required this.art,
    required this.cycles,
    required this.seconds,
    required this.mouth,
    this.walking = false,
    this.interactionTime,
    this.ballEdge,
    this.headAngle = 0,
    this.audible = false,
    this.reduced = false,
    this.gaitBlend = 1,
    this.seated = 0,
  });
  final CatRigArt art;
  final double cycles, seconds, headAngle, gaitBlend, seated;
  final MouthState mouth;
  final bool walking, audible, reduced;
  final Duration? interactionTime;
  final Offset? ballEdge;

  double get bodyBob => reduced
      ? 0
      : walking
      ? -.65 * math.cos(cycles * math.pi * 4)
      : .35 * math.sin(seconds * math.pi / 3);
  Offset get pawTip => catSkinPoint(
    CatLeg.nearFront,
    foot(CatLeg.nearFront),
    bodyBob,
    catFrontToe,
    seated: seated,
  );

  Offset foot(CatLeg leg) {
    final ground = catGroundedFoot(leg, cycles);
    final hind = leg == CatLeg.nearHind || leg == CatLeg.farHind;
    var planted = Offset(ground.dx, 220);
    if (hind) {
      final start = leg == CatLeg.nearHind ? 0.0 : .12;
      final end = leg == CatLeg.nearHind ? .18 : .30;
      final t = ((seated - start) / (end - start)).clamp(0.0, 1.0);
      final x =
          ground.dx +
          ((leg == CatLeg.nearHind ? 102.0 : 137.0) - ground.dx) * _ease(t);
      planted = Offset(x, 220 - 5 * math.sin(math.pi * t));
    }
    if (leg == CatLeg.nearFront &&
        interactionTime != null &&
        ballEdge != null) {
      return catYarnPaw(
        interactionTime!,
        catContactSole(ballEdge!, bodyBob),
        rest: planted,
      );
    }
    return Offset(planted.dx, planted.dy + (ground.dy - 220) * gaitBlend);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 288, size.height / 240);
    final bob = bodyBob;
    for (final leg in [CatLeg.farHind, CatLeg.farFront, CatLeg.nearHind]) {
      _leg(canvas, leg, foot(leg), bob);
    }
    final posture = CatRigPosture(seated);
    canvas.save();
    canvas.translate(0, bob + posture.chestOffset.dy);
    canvas.translate(CatRigPosture.pivot.dx, CatRigPosture.pivot.dy);
    canvas.rotate(posture.angle);
    canvas.translate(-CatRigPosture.pivot.dx, -CatRigPosture.pivot.dy);
    canvas.save();
    canvas.translate(96, 119);
    canvas.rotate(
      (reduced ? 0 : .025 * math.sin(seconds * .85)) - .10 * seated,
    );
    canvas.translate(-96, -119);
    canvas.drawImage(art.tail, Offset.zero, Paint());
    canvas.restore();
    canvas.drawImage(art.body, Offset.zero, Paint());
    canvas.restore();
    // The rounded thigh remains in front of folded hind limbs. Reuse the
    // original hip fur at constant scale; no erased rectangular joint patches.
    canvas.save();
    canvas.transform(_haunchMatrix(posture, bob));
    canvas.clipPath(Path()..addOval(const Rect.fromLTWH(60, 126, 60, 48)));
    canvas.drawImage(art.source, Offset.zero, Paint());
    canvas.restore();
    _leg(canvas, CatLeg.nearFront, foot(CatLeg.nearFront), bob);
    canvas.save();
    canvas.translate(0, bob + posture.chestOffset.dy);
    canvas.drawImage(art.chest, Offset.zero, Paint());
    canvas.save();
    canvas.translate(185, 132);
    canvas.rotate(headAngle);
    canvas.translate(-185, -132);
    canvas.drawImage(art.head, Offset.zero, Paint());
    CatActionMouthPainter(
      art.source,
      audible ? mouth : MouthState.closed,
      const Offset(246, 112),
    ).paint(canvas, catRigSize);
    final blink = reduced
        ? 0.0
        : (1 - ((seconds % 5.7 - 5.1).abs() / .11)).clamp(0.0, 1.0);
    if (blink > 0) {
      const eye = Rect.fromLTWH(222, 81, 22, 29);
      canvas.save();
      canvas.clipPath(Path()..addOval(eye));
      canvas.drawImageRect(
        art.source,
        const Rect.fromLTWH(215, 127, 30, 15),
        Rect.fromLTWH(eye.left, eye.top, eye.width, eye.height * blink),
        Paint(),
      );
      canvas.drawArc(
        Rect.fromLTWH(223, 91, 18, 12),
        .2,
        math.pi - .4,
        false,
        Paint()
          ..color = const Color(0xFF815B49)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      canvas.restore();
    }
    canvas.restore();
    canvas.restore();
    canvas.restore();
  }

  Float64List _haunchMatrix(CatRigPosture pose, double bob) {
    final origin = pose.haunchPoint(Offset.zero) + Offset(0, bob);
    final a = pose.angle * .25, c = math.cos(a), s = math.sin(a);
    return Float64List.fromList([
      c,
      s,
      0,
      0,
      -s,
      c,
      0,
      0,
      0,
      0,
      1,
      0,
      origin.dx,
      origin.dy,
      0,
      1,
    ]);
  }

  void _leg(Canvas canvas, CatLeg leg, Offset sole, double bob) {
    final spec = catLegSpecs[leg]!;
    canvas.save();
    // Render the complete limb texture. Its proximal fur is covered by the
    // torso/chest in normal depth order, never erased by a moving clip mask.
    const rows = 14, columns = 4;
    final points = <Offset>[], textures = <Offset>[];
    for (var row = 0; row <= rows; row++) {
      final y = spec.bounds.top + spec.bounds.height * row / rows;
      for (var col = 0; col <= columns; col++) {
        final x = spec.bounds.left + spec.bounds.width * col / columns;
        points.add(catSkinPoint(leg, sole, bob, Offset(x, y), seated: seated));
        textures.add(Offset(x, y));
      }
    }
    final indices = <int>[];
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < columns; col++) {
        final a = row * (columns + 1) + col, b = a + columns + 1;
        indices.addAll([a, b, a + 1, a + 1, b, b + 1]);
      }
    }
    final vertices = ui.Vertices(
      ui.VertexMode.triangles,
      points,
      textureCoordinates: textures,
      indices: indices,
    );
    canvas.drawVertices(
      vertices,
      BlendMode.srcOver,
      Paint()
        ..shader = ui.ImageShader(
          art.legs[leg]!,
          TileMode.clamp,
          TileMode.clamp,
          Float64List.fromList([
            1,
            0,
            0,
            0,
            0,
            1,
            0,
            0,
            0,
            0,
            1,
            0,
            0,
            0,
            0,
            1,
          ]),
          filterQuality: FilterQuality.medium,
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(CatGroundedRigPainter old) =>
      art != old.art ||
      cycles != old.cycles ||
      seconds != old.seconds ||
      mouth != old.mouth ||
      walking != old.walking ||
      interactionTime != old.interactionTime ||
      ballEdge != old.ballEdge ||
      headAngle != old.headAngle ||
      audible != old.audible ||
      reduced != old.reduced ||
      gaitBlend != old.gaitBlend ||
      seated != old.seated;
}
