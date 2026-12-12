import 'package:flutter/material.dart';

import 'theme.dart';

/// Firma compacta de la app. La hoja ocupa el lugar del cero final.
class BrandLogo extends StatelessWidget {
  final double fontSize;
  const BrandLogo({super.key, this.fontSize = 19});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'E7CH1C0',
    image: true,
    child: ExcludeSemantics(child: Row(mainAxisSize: MainAxisSize.min, children: [
      Text('E7CH1C', style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface.withOpacity(.84),
        fontSize: fontSize, fontWeight: FontWeight.w900, letterSpacing: fontSize * .09,
        height: 1,
      )),
      SizedBox(width: fontSize * .08),
      SizedBox(width: fontSize * 1.04, height: fontSize * 1.04,
        child: CustomPaint(painter: _LeafZeroPainter(color: CC.leaf))),
    ])),
  );
}

class _LeafZeroPainter extends CustomPainter {
  final Color color;
  const _LeafZeroPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color..style = PaintingStyle.fill;
    final stroke = Paint()..color = color.withOpacity(.9)..style = PaintingStyle.stroke..strokeWidth = size.width * .045..strokeCap = StrokeCap.round;
    final cx = size.width * .5;
    final base = Offset(cx, size.height * .88);
    void leaflet(Offset root, Offset tip, double width) {
      final leaf = Path()
        ..moveTo(root.dx, root.dy)
        ..quadraticBezierTo((root.dx + tip.dx) / 2 - width * .28, (root.dy + tip.dy) / 2, tip.dx, tip.dy)
        ..quadraticBezierTo((root.dx + tip.dx) / 2 + width * .28, (root.dy + tip.dy) / 2 + width * .22, root.dx, root.dy)
        ..close();
      canvas.drawPath(leaf, fill);
      canvas.drawLine(root, tip, stroke);
    }
    leaflet(base, Offset(cx, size.height * .035), size.width * .13);
    for (var i = 0; i < 3; i++) {
      final rootY = size.height * (.68 - i * .16);
      final tipY = rootY - size.height * .12;
      final reach = size.width * (.28 - i * .025);
      leaflet(Offset(cx - size.width * .015, rootY), Offset(size.width * .5 - reach, tipY), size.width * .11);
      leaflet(Offset(cx + size.width * .015, rootY), Offset(size.width * .5 + reach, tipY), size.width * .11);
    }
    canvas.drawLine(base, Offset(cx, size.height * .27), stroke);
  }

  @override
  bool shouldRepaint(covariant _LeafZeroPainter oldDelegate) => oldDelegate.color != color;
}
