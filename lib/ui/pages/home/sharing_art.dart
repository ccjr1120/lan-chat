import 'package:flutter/material.dart';

/// 屏幕尺寸变化时按比例缩放，所有形状均在本地绘制。
class SharingArt extends StatelessWidget {
  const SharingArt({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: const FittedBox(
      child: CustomPaint(size: Size(280, 160), painter: _SharingPainter()),
    ),
  );
}

class _SharingPainter extends CustomPainter {
  const _SharingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    Paint fill(int color) => Paint()..color = Color(color);
    void rect(double x, double y, double w, double h, double r, int color) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
        fill(color),
      );
    }

    void star(double x, double y, double r) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y - r)
          ..quadraticBezierTo(x, y, x + r, y)
          ..quadraticBezierTo(x, y, x, y + r)
          ..quadraticBezierTo(x, y, x - r, y)
          ..quadraticBezierTo(x, y, x, y - r),
        fill(0xFFFFDE7A),
      );
    }

    // 纸飞机的航迹从照片背后绕过，留出前景的层次。
    final trail = Path()
      ..moveTo(72, 115)
      ..cubicTo(0, 152, 3, 48, 42, 65)
      ..cubicTo(72, 80, 7, 96, 39, 44)
      ..cubicTo(62, 8, 146, 8, 213, 49);
    final dash = Paint()
      ..color = const Color(0x99FFFFFF)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final metric in trail.computeMetrics()) {
      for (double at = 0; at < metric.length; at += 10) {
        canvas.drawPath(metric.extractPath(at, at + 4), dash);
      }
    }
    canvas.save();
    canvas.translate(134, 34);
    canvas.rotate(.21);
    rect(0, 4, 85, 102, 11, 0x3525328A);
    rect(0, 0, 85, 102, 11, 0xFFE0E8FF);
    for (var i = 0; i < 4; i++) {
      rect(15, 23 + i * 13, i == 3 ? 40 : 55, 5, 2.5, 0xFF94A9F1);
    }
    canvas.restore();

    canvas.save();
    canvas.translate(62, 51);
    canvas.rotate(-.17);
    rect(0, 6, 110, 106, 12, 0x4525328A);
    rect(0, 0, 110, 106, 12, 0xFFFFFFFF);
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(8, 8, 94, 78),
        const Radius.circular(6),
      ),
    );
    rect(8, 8, 94, 78, 6, 0xFFB5E8FF);
    canvas.drawCircle(const Offset(77, 28), 12, fill(0xFFFFCD55));
    canvas.drawPath(
      Path()
        ..moveTo(0, 75)
        ..lineTo(36, 32)
        ..lineTo(94, 90)
        ..lineTo(0, 90),
      fill(0xFF52CBA3),
    );
    canvas.drawPath(
      Path()
        ..moveTo(16, 90)
        ..lineTo(76, 49)
        ..lineTo(108, 70)
        ..lineTo(108, 90),
      fill(0xFF148C83),
    );
    canvas.restore();
    rect(40, 94, 30, 4, 2, 0xFFD5DFFA);
    canvas.restore();

    canvas.drawPath(
      Path()
        ..moveTo(185, 38)
        ..lineTo(265, 12)
        ..lineTo(240, 82)
        ..lineTo(218, 58),
      fill(0xFFFFFFFF),
    );
    canvas.drawPath(
      Path()
        ..moveTo(210, 53)
        ..lineTo(265, 12)
        ..lineTo(221, 62)
        ..lineTo(211, 75),
      fill(0xFFAEC6FF),
    );
    canvas.drawPath(
      Path()
        ..moveTo(211, 75)
        ..lineTo(221, 62)
        ..lineTo(225, 66),
      fill(0xFF809BF0),
    );
    star(55, 128, 10);
    star(159, 13, 10);
    star(236, 114, 15);
    canvas.drawCircle(const Offset(24, 24), 3, fill(0xFFA9C6FF));
    canvas.drawCircle(const Offset(207, 143), 3, fill(0xFFA9C6FF));
  }

  @override
  bool shouldRepaint(_SharingPainter oldDelegate) => false;
}
