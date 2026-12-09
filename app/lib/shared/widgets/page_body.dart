import 'package:flutter/material.dart';

import '../../core/utils/responsive.dart';

/// Centres page content and caps its width on tablets / desktop.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child, this.maxWidth});

  final Widget child;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final w = maxWidth ?? context.r.maxContentWidth;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: w),
        child: child,
      ),
    );
  }
}
