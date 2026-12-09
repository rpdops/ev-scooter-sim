import 'package:flutter/material.dart';

import '../../core/theme/text_styles.dart';
import '../../core/theme/voltra_colors.dart';
import '../../core/utils/responsive.dart';
import '../../features/telemetry/domain/entities/telemetry.dart';

/// Status → color + icon + word. Never color alone.
extension SafetyStatusUi on SafetyStatus {
  Color get color => switch (this) {
        SafetyStatus.normal => VoltraColors.normal,
        SafetyStatus.warning => VoltraColors.warning,
        SafetyStatus.critical => VoltraColors.critical,
        SafetyStatus.disconnected => VoltraColors.offline,
      };

  IconData get icon => switch (this) {
        SafetyStatus.normal => Icons.check_circle_rounded,
        SafetyStatus.warning => Icons.warning_amber_rounded,
        SafetyStatus.critical => Icons.local_fire_department_rounded,
        SafetyStatus.disconnected => Icons.cloud_off_rounded,
      };

  String get label => switch (this) {
        SafetyStatus.normal => 'NORMAL',
        SafetyStatus.warning => 'WARNING',
        SafetyStatus.critical => 'CRITICAL',
        SafetyStatus.disconnected => 'DISCONNECTED',
      };

  String line({bool charging = false, bool calibrating = false}) => switch (this) {
        SafetyStatus.normal => calibrating
            ? 'AI is warming up…'
            : (charging ? 'Charging safely' : 'Battery is operating safely'),
        SafetyStatus.warning => 'Battery temperature is rising',
        SafetyStatus.critical => 'Overheating risk — stop and check',
        SafetyStatus.disconnected => 'Reconnecting… showing last known values',
      };
}

/// Small pill: icon + word + color.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});
  final SafetyStatus status;

  @override
  Widget build(BuildContext context) {
    final c = status.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withOpacity(0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withOpacity(0.6)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(status.icon, size: 14, color: c),
        const SizedBox(width: 6),
        Text(status.label, style: captionStyle(context.vc.text, weight: FontWeight.w700, letterSpacing: 0.6)),
      ]),
    );
  }
}
