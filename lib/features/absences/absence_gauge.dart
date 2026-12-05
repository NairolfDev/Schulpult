import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:units/core/services/absence_stats.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/l10n/l10n.dart';

/// Localized explanation of the current severity level.
String absenceLevelText(AppLocalizations l10n, AbsenceSummary summary) {
  return switch (summary.severity.level) {
    AbsenceSeverityLevel.none => l10n.absencesLevelNone,
    AbsenceSeverityLevel.low => l10n.absencesLevelLow,
    AbsenceSeverityLevel.elevated => l10n.absencesLevelElevated,
    AbsenceSeverityLevel.high => l10n.absencesLevelHigh(
        math.max(0, summary.threshold - summary.unexcusedHours),
      ),
    AbsenceSeverityLevel.critical => l10n.absencesLevelCritical(summary.threshold),
  };
}

/// Ring gauge "X / 32" that turns redder with more unexcused hours.
class AbsenceGauge extends StatelessWidget {
  const AbsenceGauge({super.key, required this.summary, this.size = 120});

  final AbsenceSummary summary;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final severity = summary.severity;
    final color = severity.color;
    return Semantics(
      label: '${summary.unexcusedHours} / ${summary.threshold}',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: summary.ratio),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _GaugePainter(
              value: value,
              color: color,
              track: colors.surfaceNested,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${summary.unexcusedHours}',
                    style: tabularStyle(TextStyle(
                      fontSize: size * 0.3,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                      height: 1,
                      color: severity.level == AbsenceSeverityLevel.none
                          ? colors.textPrimary
                          : color,
                    )),
                  ),
                  Text(
                    '/ ${summary.threshold}',
                    style: tabularStyle(TextStyle(
                      fontSize: size * 0.11,
                      fontWeight: FontWeight.w600,
                      color: colors.textTertiary,
                    )),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({required this.value, required this.color, required this.track});

  final double value;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.1;
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    const start = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(rect, start, sweep, false, base);
    if (value <= 0) return;
    final fg = Paint()
      ..shader = SweepGradient(
        startAngle: start,
        endAngle: start + sweep,
        colors: [
          const Color(0xFF16A34A),
          const Color(0xFFEAB308),
          const Color(0xFFF97316),
          const Color(0xFFDC2626),
        ],
        stops: const [0, 0.4, 0.75, 1],
        transform: const GradientRotation(0),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    // Solid severity color keeps the end of the arc readable.
    final solid = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(rect, start, sweep * value, false, value > 0.98 ? solid : fg);
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// Warning banner; pulses when the limit is reached.
class AbsenceWarningBanner extends StatefulWidget {
  const AbsenceWarningBanner({
    super.key,
    required this.summary,
    this.onExcuse,
  });

  final AbsenceSummary summary;
  final VoidCallback? onExcuse;

  @override
  State<AbsenceWarningBanner> createState() => _AbsenceWarningBannerState();
}

class _AbsenceWarningBannerState extends State<AbsenceWarningBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(AbsenceWarningBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final critical = widget.summary.severity.isCritical;
    final reduceMotion = WidgetsBinding
        .instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    if (critical && !reduceMotion) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final severity = widget.summary.severity;
    if (!severity.isWarning) return const SizedBox.shrink();
    final critical = severity.isCritical;
    final color = severity.color;

    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final t = _pulse.value;
        return Container(
          decoration: BoxDecoration(
            color: critical ? color : color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppTheme.radius + 2),
            border: Border.all(color: color, width: critical ? 2 : 1),
            boxShadow: critical
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.25 + 0.35 * t),
                      blurRadius: 8 + 14 * t,
                      spreadRadius: 1 + 2 * t,
                    ),
                  ]
                : null,
          ),
          child: child,
        );
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            Icon(
              critical ? Icons.report_rounded : Icons.warning_amber_rounded,
              color: critical ? Colors.white : color,
              size: 28,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                absenceLevelText(l10n, widget.summary),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                  color: critical ? Colors.white : context.colors.textPrimary,
                ),
              ),
            ),
            if (widget.onExcuse != null) ...[
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: critical ? Colors.white : color,
                  foregroundColor: critical ? color : Colors.white,
                  minimumSize: const Size(0, 38),
                ),
                onPressed: widget.onExcuse,
                child: Text(l10n.absencesExcuseNow),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
