import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/models/cinecut_models.dart';

/// 64-bar cinema audio waveform with live Beat ticks and highlighted Beat Drop marker.
class WaveformVisualizer extends StatelessWidget {
  final MusicAnalysis music;
  final double height;

  const WaveformVisualizer({
    super.key,
    required this.music,
    this.height = 84,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.hairline, width: 0.9),
      ),
      child: CustomPaint(
        painter: _WaveformPainter(music: music),
        size: Size.infinite,
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final MusicAnalysis music;
  const _WaveformPainter({required this.music});

  @override
  void paint(Canvas canvas, Size size) {
    final bars = music.waveform;
    if (bars.isEmpty || size.width <= 4 || size.height <= 4) return;

    final dur = music.duration <= 0.1 ? 1.0 : music.duration;
    final dropFrac = (music.dropSec / dur).clamp(0.0, 1.0);
    final dropX = dropFrac * size.width;

    // Subtle Beat grid lines in background
    final beatPaint = Paint()
      ..color = AppTheme.hairline.withValues(alpha: 0.65)
      ..strokeWidth = 0.8;
    for (final b in music.beats) {
      final bx = (b / dur).clamp(0.0, 1.0) * size.width;
      canvas.drawLine(Offset(bx, 10), Offset(bx, size.height - 6), beatPaint);
    }

    // Waveform bars
    final count = bars.length;
    final slotW = size.width / count;
    final barW = (slotW * 0.62).clamp(1.5, 5.0);
    final centerY = size.height * 0.56;
    final maxH = size.height * 0.68;

    for (var i = 0; i < count; i++) {
      final frac = i / count;
      final amp = bars[i].clamp(0.08, 1.0);
      final h = amp * maxH;
      final x = i * slotW + (slotW - barW) * 0.5;
      final isNearDrop = (frac - dropFrac).abs() < 0.06;
      final isAfterDrop = frac >= dropFrac && frac <= dropFrac + 0.35;

      final paint = Paint()
        ..color = isNearDrop
            ? AppTheme.cinemaAmber
            : isAfterDrop
                ? AppTheme.cinemaCyan.withValues(alpha: 0.88)
                : AppTheme.textSecondary.withValues(alpha: 0.68)
        ..style = PaintingStyle.fill;

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x + barW * 0.5, centerY), width: barW, height: h),
          const Radius.circular(2),
        ),
        paint,
      );
    }

    // Highlighted DROP vertical razor line + diamond marker
    final dropLinePaint = Paint()
      ..color = AppTheme.cinemaAmber
      ..strokeWidth = 1.6;
    canvas.drawLine(Offset(dropX, 4), Offset(dropX, size.height - 2), dropLinePaint);

    final diamond = Path()
      ..moveTo(dropX, 0)
      ..lineTo(dropX + 5, 5)
      ..lineTo(dropX, 10)
      ..lineTo(dropX - 5, 5)
      ..close();
    canvas.drawPath(diamond, Paint()..color = AppTheme.cinemaAmber);

    // DROP text label
    final tp = TextPainter(
      text: TextSpan(
        text: 'DROP ${music.dropSec.toStringAsFixed(1)}s',
        style: AppTheme.monoStyle(
          color: AppTheme.cinemaAmber,
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final maxLabelX = size.width > tp.width ? (size.width - tp.width) : 0.0;
    final labelX = (dropX + 8 + tp.width > size.width)
        ? safeClampDouble(dropX - tp.width - 8, 0.0, maxLabelX)
        : safeClampDouble(dropX + 8, 0.0, maxLabelX);
    tp.paint(canvas, Offset(labelX, 0));
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.music != music;
}
