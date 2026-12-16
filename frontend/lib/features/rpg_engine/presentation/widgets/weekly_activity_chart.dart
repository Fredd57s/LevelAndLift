import 'package:flutter/material.dart';

class WeeklyActivityChart extends StatelessWidget {
  final List<int> workouts;
  const WeeklyActivityChart({super.key, required this.workouts});
  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Entrenamientos de lunes a domingo: ${workouts.join(', ')}',
      child: ExcludeSemantics(
        child: Column(
          children: [
            SizedBox(
              height: 72,
              width: double.infinity,
              child: CustomPaint(painter: _ActivityPainter(workouts)),
            ),
            const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final day in ['Lu', 'Ma', 'Mi', 'Ju', 'Vi', 'Sa', 'Do'])
                  SizedBox(
                    width: 20,
                    child: Text(
                      day,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF8A34BA),
                        fontSize: 10,
                        fontFamily: 'HomeDisplay',
                        height: 1.2,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityPainter extends CustomPainter {
  final List<int> workouts;
  _ActivityPainter(this.workouts);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    const baseline = 39.0;
    canvas.drawLine(
      Offset(0, baseline),
      Offset(size.width, baseline),
      paint
        ..color = const Color(0xFF76428D)
        ..strokeWidth = 1,
    );
    final start = (size.width - 140) / 2;
    final max = workouts.fold<int>(1, (a, b) => a > b ? a : b);
    for (var i = 0; i < 7; i++) {
      final count = i < workouts.length ? workouts[i] : 0;
      final height = count == 0 ? 8.0 : 22.0 + 27.0 * count / max;
      final center = start + i * 20 + 10;
      final top = baseline - height * .62;
      final rect = Rect.fromLTWH(center - 10, top, 20, height);
      paint.shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF9714D9), Color(0xFFD498EE)],
      ).createShader(rect);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(12)),
        paint,
      );
      paint.shader = null;
      if (count > 0) {
        final dotY = i.isEven ? top : top + height;
        canvas.drawCircle(
          Offset(center, dotY),
          3,
          paint..color = const Color(0xFFF4E3FF),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ActivityPainter oldDelegate) =>
      oldDelegate.workouts != workouts;
}
