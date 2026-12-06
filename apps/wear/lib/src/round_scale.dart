import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Shrinks a list item near the top and bottom of a round screen so it stays
/// inside the circle (like Wear OS "scaling lazy columns").
///
/// Works at paint time from the item's position in the scroll viewport; the
/// list must not add repaint boundaries (`addRepaintBoundaries: false`) so the
/// items repaint while scrolling.
class RoundScreenScale extends SingleChildRenderObjectWidget {
  const RoundScreenScale({super.key, super.child, this.minScale = .6});

  final double minScale;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderRoundScreenScale(minScale: minScale);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderRoundScreenScale renderObject,
  ) {
    renderObject.minScale = minScale;
  }
}

class RenderRoundScreenScale extends RenderProxyBox {
  RenderRoundScreenScale({required this.minScale});

  double minScale;

  /// Scale for an item whose farthest edge is [distance] from the screen's
  /// center, on a circle of [radius], so that [width] fits the chord there.
  @visibleForTesting
  static double scaleFor({
    required double width,
    required double distance,
    required double radius,
    required double minScale,
    double margin = 6,
  }) {
    if (width <= 0) return 1;
    if (distance >= radius) return minScale;
    final chord = 2 * math.sqrt(radius * radius - distance * distance) - margin;
    return (chord / width).clamp(minScale, 1.0);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final viewport = RenderAbstractViewport.maybeOf(this);
    if (child == null || viewport is! RenderBox || !attached) {
      super.paint(context, offset);
      return;
    }
    final screen = (viewport as RenderBox).size;
    final top = localToGlobal(Offset.zero, ancestor: viewport).dy;
    final centerY = screen.height / 2;
    final distance = math.max(
      (top - centerY).abs(),
      (top + size.height - centerY).abs(),
    );
    final scale = scaleFor(
      width: size.width,
      distance: distance,
      radius: screen.shortestSide / 2,
      minScale: minScale,
    );
    if (scale > .999) {
      super.paint(context, offset);
      return;
    }
    final cx = size.width / 2;
    final cy = size.height / 2;
    final transform = Matrix4.identity()
      ..translateByDouble(cx, cy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-cx, -cy, 0, 1);
    context.pushTransform(needsCompositing, offset, transform, super.paint);
  }
}
