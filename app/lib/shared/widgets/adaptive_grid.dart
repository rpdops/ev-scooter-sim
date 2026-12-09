import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Lays tiles out in as many equal columns as fit ([minTileWidth]), with equal
/// heights per row and no fixed aspect ratio, so text never overflows.
///
/// Tiles must not contain a LayoutBuilder (rows use IntrinsicHeight).
class AdaptiveGrid extends StatelessWidget {
  const AdaptiveGrid({
    super.key,
    required this.children,
    this.minTileWidth = 150,
    this.maxColumns = 4,
    this.spacing = 8,
  });

  final List<Widget> children;
  final double minTileWidth;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, cons) {
      final w = cons.maxWidth.isFinite ? cons.maxWidth : 360.0;
      var cols = ((w + spacing) / (minTileWidth + spacing)).floor();
      cols = math.max(1, math.min(cols, math.min(maxColumns, children.length)));

      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += cols) {
        final chunk = children.sublist(i, math.min(i + cols, children.length));
        rows.add(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = 0; j < chunk.length; j++) ...[
                  if (j > 0) SizedBox(width: spacing),
                  Expanded(child: chunk[j]),
                ],
              ],
            ),
          ),
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) SizedBox(height: spacing),
            rows[i],
          ],
        ],
      );
    });
  }
}

/// Side by side when there is room, stacked otherwise. Children keep their own
/// height (safe for charts, which contain a LayoutBuilder).
class AdaptiveRow extends StatelessWidget {
  const AdaptiveRow({
    super.key,
    required this.children,
    this.breakpoint = 700,
    this.spacing = 12,
  });

  final List<Widget> children;
  final double breakpoint;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, cons) {
      final wide = cons.maxWidth >= breakpoint && children.length > 1;
      if (wide) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(width: spacing),
              Expanded(child: children[i]),
            ],
          ],
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: spacing),
            children[i],
          ],
        ],
      );
    });
  }
}
