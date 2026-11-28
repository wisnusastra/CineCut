import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/models/cinecut_models.dart';

/// DaVinci Resolve-style compact RGB Parade & Luma IRE Histogram HUD overlay.
class LiveScopeOverlay extends StatelessWidget {
  final LiveScopeData? data;
  const LiveScopeOverlay({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Container(
      width: 148,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.hairline, width: 0.9),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                'RGB SCOPE',
                style: AppTheme.monoStyle(
                  color: AppTheme.cinemaAmber,
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Text(
                d == null ? '-- IRE' : '${d.avgIre.round()} IRE',
                style: AppTheme.monoStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 46,
            width: double.infinity,
            child: CustomPaint(painter: _ScopePainter(data: d)),
          ),
          if (d != null) ...[
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'LO ${d.loPct.toStringAsFixed(0)}%',
                  style: AppTheme.monoStyle(
                    color: d.loPct > 12 ? AppTheme.cinemaCyan : AppTheme.textMuted,
                    fontSize: 7.5,
                  ),
                ),
                Text(
                  'HI ${d.hiPct.toStringAsFixed(0)}%',
                  style: AppTheme.monoStyle(
                    color: d.hiPct > 6 ? AppTheme.cinemaRed : AppTheme.textMuted,
                    fontSize: 7.5,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ScopePainter extends CustomPainter {
  final LiveScopeData? data;
  const _ScopePainter({required this.data});

  @override
  void paint(Canvas canvas, Size size) {
    // 25 / 50 / 75 IRE reference lines
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.12)
      ..strokeWidth = 0.6;
    for (final frac in const [0.25, 0.5, 0.75]) {
      final y = size.height * frac;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final d = data;
    if (d == null || d.luma.isEmpty) return;

    void drawCurve(List<double> bins, Color color, double stroke) {
      if (bins.length < 2) return;
      final path = Path();
      final fill = Path();
      final step = size.width / (bins.length - 1);
      fill.moveTo(0, size.height);
      for (var i = 0; i < bins.length; i++) {
        final x = i * step;
        final y = size.height - (bins[i].clamp(0.0, 1.0) * (size.height - 2));
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
        fill.lineTo(x, y);
      }
      fill.lineTo(size.width, size.height);
      fill.close();
      canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.16));
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.90)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
    }

    drawCurve(d.r, const Color(0xFFFF5A5F), 1.1);
    drawCurve(d.g, const Color(0xFF45D07E), 1.1);
    drawCurve(d.b, const Color(0xFF4BA3FF), 1.1);
    drawCurve(d.luma, Colors.white.withValues(alpha: 0.85), 0.9);
  }

  @override
  bool shouldRepaint(covariant _ScopePainter oldDelegate) => oldDelegate.data != data;
}
