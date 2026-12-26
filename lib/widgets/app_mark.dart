import 'package:flutter/material.dart';

/// 与桌面自适应图标共用气泡和加号的轮廓，前景、背景随主题变化。
class AppMark extends StatelessWidget {
  const AppMark({Key? key, this.size = 80}) : super(key: key);
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: CustomPaint(painter: _Bubble(scheme.onPrimaryContainer)),
    );
  }
}

class _Bubble extends CustomPainter {
  const _Bubble(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 80);
    canvas.translate(-14, -14);
    final bubble = Path()
      ..moveTo(43, 31)
      ..lineTo(65, 31)
      ..cubicTo(75, 31, 81, 37, 81, 47)
      ..lineTo(81, 54)
      ..cubicTo(81, 64, 75, 70, 65, 70)
      ..lineTo(54, 70)
      ..lineTo(41, 79)
      ..quadraticBezierTo(38, 81, 38, 77)
      ..lineTo(38, 69)
      ..cubicTo(31, 67, 27, 62, 27, 54)
      ..lineTo(27, 47)
      ..cubicTo(27, 37, 33, 31, 43, 31)
      ..close();
    final plus = Path()
      ..addRRect(RRect.fromLTRBR(51, 40, 57, 61, const Radius.circular(3)))
      ..addRRect(
          RRect.fromLTRBR(43.5, 47.5, 64.5, 53.5, const Radius.circular(3)));
    canvas.drawPath(Path.combine(PathOperation.difference, bubble, plus),
        Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Bubble oldDelegate) => color != oldDelegate.color;
}
