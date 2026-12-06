import 'package:material_ui/material_ui.dart';
import 'package:units/core/theme/app_theme.dart';

/// Tile pattern of the Schulpult monogram: an "S" made of timetable cells on a
/// 5×5 grid. `1` = letter tile, `0` = background cell.
const List<List<int>> unitsLogoPattern = [
  [0, 1, 1, 1, 1],
  [1, 0, 0, 0, 0],
  [0, 1, 1, 1, 0],
  [0, 0, 0, 0, 1],
  [1, 1, 1, 1, 0],
];

/// The Schulpult app mark (rounded square with indigo → violet gradient).
class UnitsLogo extends StatelessWidget {
  const UnitsLogo({
    super.key,
    this.size = 40,
    this.showBackground = true,
    this.color,
  });

  final double size;

  /// Draws the gradient plate; without it only the tiles are painted.
  final bool showBackground;

  /// Tile color when [showBackground] is false.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Schulpult',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _UnitsLogoPainter(
            showBackground: showBackground,
            tileColor: color ?? (showBackground ? Colors.white : context.colors.accent),
          ),
        ),
      ),
    );
  }
}

class _UnitsLogoPainter extends CustomPainter {
  const _UnitsLogoPainter({
    required this.showBackground,
    required this.tileColor,
  });

  final bool showBackground;
  final Color tileColor;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final rect = Offset.zero & Size.square(s);
    if (showBackground) {
      final plate = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.26));
      canvas.drawRRect(
        plate,
        Paint()..shader = BrandColors.gradient.createShader(rect),
      );
      // Soft top highlight.
      canvas.drawRRect(
        plate,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.center,
            colors: [
              Colors.white.withValues(alpha: 0.18),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }

    final inset = showBackground ? s * 0.2 : s * 0.04;
    final area = s - inset * 2;
    const n = 5;
    final gap = area * 0.06;
    final cell = (area - gap * (n - 1)) / n;
    final radius = Radius.circular(cell * 0.28);
    final letter = Paint()..color = tileColor;
    final ghost = Paint()..color = tileColor.withValues(alpha: 0.16);

    for (var row = 0; row < n; row++) {
      for (var col = 0; col < n; col++) {
        final r = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            inset + col * (cell + gap),
            inset + row * (cell + gap),
            cell,
            cell,
          ),
          radius,
        );
        canvas.drawRRect(r, unitsLogoPattern[row][col] == 1 ? letter : ghost);
      }
    }
  }

  @override
  bool shouldRepaint(_UnitsLogoPainter oldDelegate) =>
      oldDelegate.showBackground != showBackground ||
      oldDelegate.tileColor != tileColor;
}

/// Logo with the "Schulpult" word mark next to it.
class UnitsWordmark extends StatelessWidget {
  const UnitsWordmark({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        UnitsLogo(size: size),
        SizedBox(width: size * 0.32),
        Text(
          'Schulpult',
          style: TextStyle(
            fontSize: size * 0.62,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: context.colors.textPrimary,
          ),
        ),
      ],
    );
  }
}
