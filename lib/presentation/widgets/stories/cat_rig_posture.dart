import 'dart:math' as math;
import 'dart:ui';

/// Rigid torso motion, never opacity blending or a replacement Cat sprite.
/// The forepaws keep their floor anchors while the haunches rotate down and
/// the hind hocks fold. Texture scale remains constant throughout.
class CatRigPosture {
  const CatRigPosture(this.seated);
  final double seated;
  static const pivot = Offset(172, 145);
  double get bend {
    final t = ((seated - .25) / .75).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  double get angle => -37 * math.pi / 180 * bend;
  Offset get chestOffset => Offset(0, -9 * bend);
  Offset torsoPoint(Offset point) {
    final d = point - pivot, c = math.cos(angle), s = math.sin(angle);
    return pivot +
        Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c) +
        chestOffset;
  }

  Offset haunchPoint(Offset point) {
    const hip = Offset(86, 153);
    final root = torsoPoint(hip), d = point - hip, a = angle * .25;
    return root +
        Offset(
          d.dx * math.cos(a) - d.dy * math.sin(a),
          d.dx * math.sin(a) + d.dy * math.cos(a),
        );
  }

  Offset chestPoint(Offset point) => point + chestOffset;
}
