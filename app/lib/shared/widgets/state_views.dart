import 'package:flutter/material.dart';

import '../../core/theme/text_styles.dart';
import '../../core/utils/responsive.dart';

/// Empty list / server error illustration + message (+ optional action).
class StateView extends StatelessWidget {
  const StateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(color: c.card, shape: BoxShape.circle, border: Border.all(color: c.border)),
            child: Icon(icon, size: 44, color: c.textSecondary),
          ),
          const SizedBox(height: 20),
          Text(title, textAlign: TextAlign.center, style: captionStyle(c.text, size: 18, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(message,
              textAlign: TextAlign.center, style: captionStyle(c.textSecondary, size: 14, weight: FontWeight.w400)),
          if (actionLabel != null) ...[
            const SizedBox(height: 20),
            FilledButton.icon(onPressed: onAction, icon: const Icon(Icons.refresh_rounded), label: Text(actionLabel!)),
          ],
        ]),
      ),
    );
  }
}
