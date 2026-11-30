// ABOUTME: Shows planned rolling carb intake alongside its target and warning threshold.
// ABOUTME: Labels the same peak the engine uses for the gut-tolerance check.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

const _targetBandHalfWidth = 5.0;
const _plotHeight = 104.0;

class CarbCurveChart extends StatelessWidget {
  final List<CarbSample> samples;
  final double target;
  final double warningThreshold;

  const CarbCurveChart({
    super.key,
    required this.samples,
    required this.target,
    required this.warningThreshold,
  });

  @override
  Widget build(BuildContext context) {
    final peak = CarbSample.peakOf(samples);
    if (peak == null) return const SizedBox.shrink();

    final maxRate = math.max(
      peak.rollingGPerHr,
      math.max(target + _targetBandHalfWidth, warningThreshold),
    );
    final scale = (maxRate / 20).ceilToDouble() * 20;
    final peakLabel =
        'Peak ${formatCarbRate(peak.rollingGPerHr)} g/hr '
        'at ${formatElapsedClock(peak.time)}';
    final targetLabel = 'Target ${formatCarbRate(target)} ± 5 g/hr';
    final warningLabel =
        'Warning threshold ${formatCarbRate(warningThreshold)} g/hr';
    final axisStyle = BonkType.mono(size: 10).copyWith(color: BonkTokens.ink3);
    final legendStyle = BonkType.sans(
      size: 12,
    ).copyWith(color: BonkTokens.ink2);

    return Semantics(
      container: true,
      label:
          'Rolling carbs per hour. Rates use up to the last 60 minutes. '
          '$peakLabel. $targetLabel. $warningLabel.',
      child: ExcludeSemantics(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: BonkTokens.paper,
            border: Border.all(color: BonkTokens.rule),
            borderRadius: BorderRadius.circular(BonkTokens.r),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: BonkTokens.space12,
                runSpacing: BonkTokens.space4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Rolling carbs / hr',
                    style: BonkType.sans(w: FontWeight.w600),
                  ),
                  Text(peakLabel, style: legendStyle),
                ],
              ),
              const SizedBox(height: BonkTokens.space12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: _plotHeight,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(formatCarbRate(scale), style: axisStyle),
                        Text('0', style: axisStyle),
                      ],
                    ),
                  ),
                  const SizedBox(width: BonkTokens.space8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: _plotHeight,
                          child: CustomPaint(
                            painter: _CarbCurvePainter(
                              samples: samples,
                              peak: peak,
                              target: target,
                              warningThreshold: warningThreshold,
                              scale: scale,
                            ),
                          ),
                        ),
                        const SizedBox(height: BonkTokens.space4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(child: Text('00:00', style: axisStyle)),
                            Flexible(
                              child: Text(
                                formatElapsedClock(samples.last.time),
                                style: axisStyle,
                                textAlign: TextAlign.end,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: BonkTokens.space8),
              Wrap(
                spacing: BonkTokens.space16,
                runSpacing: BonkTokens.space4,
                children: [
                  _LegendItem(
                    label: targetLabel,
                    color: BonkTokens.rule,
                    style: legendStyle,
                  ),
                  _LegendItem(
                    label: warningLabel,
                    color: BonkTokens.bad,
                    style: legendStyle,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final String label;
  final Color color;
  final TextStyle style;
  const _LegendItem({
    required this.label,
    required this.color,
    required this.style,
  });

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 12, height: 3, color: color),
      const SizedBox(width: BonkTokens.space6),
      Flexible(child: Text(label, style: style)),
    ],
  );
}

class _CarbCurvePainter extends CustomPainter {
  final List<CarbSample> samples;
  final CarbSample peak;
  final double target;
  final double warningThreshold;
  final double scale;

  const _CarbCurvePainter({
    required this.samples,
    required this.peak,
    required this.target,
    required this.warningThreshold,
    required this.scale,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final duration = samples.last.time.inMicroseconds;
    if (size.isEmpty || duration <= 0) return;

    double y(double rate) => size.height * (1 - rate.clamp(0, scale) / scale);
    Offset point(CarbSample sample) => Offset(
      size.width * (sample.time.inMicroseconds / duration),
      y(sample.rollingGPerHr),
    );

    final grid = Paint()..color = BonkTokens.rule2;
    for (final fraction in [0.0, 0.5, 1.0]) {
      final height = size.height * fraction;
      canvas.drawLine(Offset(0, height), Offset(size.width, height), grid);
    }
    canvas.drawRect(
      Rect.fromLTRB(
        0,
        y(target + _targetBandHalfWidth),
        size.width,
        y(target - _targetBandHalfWidth),
      ),
      Paint()..color = BonkTokens.rule2,
    );

    final line = Path()..addPolygon(samples.map(point).toList(), false);
    final fill = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..color = BonkTokens.accent.withValues(alpha: 0.24),
    );

    final warningY = y(warningThreshold);
    final warning = Paint()
      ..color = BonkTokens.bad
      ..strokeWidth = 1.5;
    for (var x = 0.0; x < size.width; x += 9) {
      canvas.drawLine(
        Offset(x, warningY),
        Offset(math.min(x + 5, size.width), warningY),
        warning,
      );
    }

    canvas.drawPath(
      line,
      Paint()
        ..color = BonkTokens.accentInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    final peakPoint = point(peak);
    canvas.drawCircle(peakPoint, 4.5, Paint()..color = BonkTokens.paper);
    canvas.drawCircle(
      peakPoint,
      3,
      Paint()
        ..color = peak.rollingGPerHr > warningThreshold
            ? BonkTokens.bad
            : BonkTokens.accentInk,
    );
  }

  @override
  bool shouldRepaint(covariant _CarbCurvePainter oldDelegate) =>
      samples != oldDelegate.samples ||
      target != oldDelegate.target ||
      warningThreshold != oldDelegate.warningThreshold;
}
