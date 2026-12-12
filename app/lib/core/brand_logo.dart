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
    final scale = size.width / 16;
    final fill = Paint()..color = color..style = PaintingStyle.fill;
    final vein = Paint()
      ..color = const Color(0xFF4A7629)
      ..style = PaintingStyle.stroke
      ..strokeWidth = scale * .48
      ..strokeCap = StrokeCap.round;

    // Silueta reconocible de siete folíolos, con puntas y bordes serrados.
    final leaf = Path()
      ..moveTo(8, .25)
      ..lineTo(7.25, 2.45)..lineTo(6.35, 1.65)..lineTo(6.65, 4.25)
      ..lineTo(5.15, 3.05)..lineTo(5.6, 5.75)..lineTo(3.55, 4.2)
      ..lineTo(4.55, 7.1)..lineTo(1.65, 5.65)..lineTo(3.25, 8.7)
      ..lineTo(.45, 7.9)..lineTo(2.15, 10.45)..lineTo(5.25, 11.65)
      ..lineTo(7.3, 11.8)..lineTo(8, 15.7)
      ..lineTo(8.7, 11.8)..lineTo(10.75, 11.65)..lineTo(13.85, 10.45)
      ..lineTo(15.55, 7.9)..lineTo(12.75, 8.7)..lineTo(14.35, 5.65)
      ..lineTo(11.45, 7.1)..lineTo(12.45, 4.2)..lineTo(10.4, 5.75)
      ..lineTo(10.85, 3.05)..lineTo(9.35, 4.25)..lineTo(9.65, 1.65)
      ..lineTo(8.75, 2.45)..close();
    canvas.save();
    canvas.scale(scale, size.height / 16);
    canvas.drawPath(leaf, fill);
    canvas.drawLine(const Offset(8, 15.8), const Offset(8, 1.1), vein);
    canvas.drawLine(const Offset(7.5, 11.4), const Offset(3.2, 8.3), vein);
    canvas.drawLine(const Offset(7.3, 9.8), const Offset(4.6, 6.5), vein);
    canvas.drawLine(const Offset(7.4, 7.2), const Offset(5.6, 5.0), vein);
    canvas.drawLine(const Offset(8.5, 11.4), const Offset(12.8, 8.3), vein);
    canvas.drawLine(const Offset(8.7, 9.8), const Offset(11.4, 6.5), vein);
    canvas.drawLine(const Offset(8.6, 7.2), const Offset(10.4, 5.0), vein);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LeafZeroPainter oldDelegate) => oldDelegate.color != color;
}
