import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/text_styles.dart';
import '../../../core/theme/voltra_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../settings/presentation/providers/settings_provider.dart';
import '../../telemetry/presentation/providers/telemetry_provider.dart';

/// Sits above the router: warning banner, connection-lost pill,
/// "Back to normal" message and the full-screen critical overlay.
class AlertLayer extends StatelessWidget {
  const AlertLayer({super.key, required this.router, required this.child});

  final GoRouter router;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tp = context.watch<TelemetryProvider>();
    final st = context.watch<SettingsProvider>();
    final t = tp.latest;

    return Stack(fit: StackFit.expand, children: [
      child,

      // Top stack: warning banner / connection lost / recovered
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: SafeArea(
          child: Material(
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              // Banners stay phone-width and centred on tablets / desktop.
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                _Slide(
                  visible: tp.warningBannerVisible && !tp.criticalVisible,
                  child: t == null
                      ? const SizedBox.shrink()
                      : _WarningBanner(
                          temp: st.formatTemp(t.temperature),
                          ttc: t.timeToCritical,
                          onView: () {
                            tp.dismissBanner();
                            router.push('/details/temperature');
                          },
                          onDismiss: tp.dismissBanner,
                        ),
                ),
                _Slide(
                  visible: tp.isStale && t != null && !tp.criticalVisible,
                  child: const _Pill(
                    icon: Icons.cloud_off_rounded,
                    text: 'Connection lost · Reconnecting…',
                    color: VoltraColors.offline,
                  ),
                ),
                _Slide(
                  visible: tp.recoveredVisible,
                  child: const _Pill(
                    icon: Icons.check_circle_rounded,
                    text: 'Back to normal',
                    color: VoltraColors.normal,
                  ),
                ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),

      // Full-screen critical alert above everything
      if (tp.criticalVisible && t != null)
        Positioned.fill(
          child: _CriticalOverlay(
            temp: st.formatTemp(t.temperature, digits: 1),
            ttc: t.timeToCritical,
            onAcknowledge: tp.acknowledgeCritical,
            onViewDetails: () {
              tp.acknowledgeCritical();
              router.push('/details/temperature');
            },
          ),
        ),
    ]);
  }
}

class _Slide extends StatelessWidget {
  const _Slide({required this.visible, required this.child});
  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSize(
        duration: Duration(milliseconds: reduce ? 0 : 200),
        alignment: Alignment.topCenter,
        child: AnimatedSlide(
          duration: Duration(milliseconds: reduce ? 0 : 250),
          curve: Curves.easeOutCubic,
          offset: visible ? Offset.zero : const Offset(0, -1.2),
          child: AnimatedOpacity(
            duration: Duration(milliseconds: reduce ? 0 : 200),
            opacity: visible ? 1 : 0,
            child: visible
                ? Padding(padding: const EdgeInsets.only(bottom: 8), child: child)
                : const SizedBox(width: double.infinity),
          ),
        ),
      ),
    );
  }
}

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.temp, required this.ttc, required this.onView, required this.onDismiss});

  final String temp;
  final int? ttc;
  final VoidCallback onView;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final ttcText = ttc == null ? 'No danger expected' : (ttc == 0 ? 'Critical now' : '$ttc min to critical');
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 8),
      decoration: BoxDecoration(
        color: VoltraColors.warning,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFF1A1200), size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Battery temperature rising',
                  style: captionStyle(const Color(0xFF1A1200), size: 16, weight: FontWeight.w800, letterSpacing: 0)),
              Text('$temp · $ttcText',
                  style: captionStyle(const Color(0xFF1A1200), size: 14, weight: FontWeight.w600, letterSpacing: 0)),
            ]),
          ),
          // No `tooltip:` here: this layer sits above the Navigator, so there is
          // no Overlay ancestor and a Tooltip would throw.
          Semantics(
            button: true,
            label: 'Dismiss',
            child: IconButton(
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded, color: Color(0xFF1A1200)),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            ),
          ),
        ]),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: onView,
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF1A1200),
              minimumSize: const Size(48, 48),
            ),
            child: Text('View details', style: captionStyle(const Color(0xFF1A1200), size: 14, weight: FontWeight.w800, letterSpacing: 0)),
          ),
        ),
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.color});
  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withOpacity(0.2), c.card),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color),
      ),
      child: Row(children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: captionStyle(c.text, size: 14, weight: FontWeight.w700, letterSpacing: 0))),
      ]),
    );
  }
}

class _CriticalOverlay extends StatefulWidget {
  const _CriticalOverlay({
    required this.temp,
    required this.ttc,
    required this.onAcknowledge,
    required this.onViewDetails,
  });

  final String temp;
  final int? ttc;
  final VoidCallback onAcknowledge;
  final VoidCallback onViewDetails;

  @override
  State<_CriticalOverlay> createState() => _CriticalOverlayState();
}

class _CriticalOverlayState extends State<_CriticalOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Slow pulse (no rapid flashing). Skipped when the OS asks to reduce motion.
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = context.r;
    final ttcText = widget.ttc == null ? 'No danger expected' : (widget.ttc == 0 ? 'Critical now' : '${widget.ttc} min');
    const onRed = Colors.white;

    // PopScope blocks the system back gesture: must be acknowledged explicitly.
    return PopScope(
      canPop: false,
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [VoltraColors.criticalDeep, Color(0xFF6E1216)],
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(builder: (context, cons) {
              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: cons.maxHeight),
                  child: Padding(
                    // Content stays ≤ 560 wide and centred on big screens.
                    padding: EdgeInsets.symmetric(
                      horizontal: cons.maxWidth > 600 ? (cons.maxWidth - 560) / 2 : r.pad + 4,
                      vertical: 16,
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      ScaleTransition(
                        scale: Tween(begin: 0.94, end: 1.08).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
                        child: Container(
                          width: r.s(120),
                          height: r.s(120),
                          decoration: BoxDecoration(color: Colors.white.withOpacity(0.14), shape: BoxShape.circle),
                          child: Icon(Icons.local_fire_department_rounded, size: r.s(72), color: onRed),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text('BATTERY OVERHEATING',
                          textAlign: TextAlign.center,
                          style: captionStyle(onRed, size: r.s(26), weight: FontWeight.w900, letterSpacing: 1.2)),
                      const SizedBox(height: 12),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(widget.temp, style: numStyle(r.s(84), onRed, height: 1)),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(color: Colors.black.withOpacity(0.28), borderRadius: BorderRadius.circular(999)),
                        child: Text('Time to critical: $ttcText',
                            style: captionStyle(onRed, size: 16, weight: FontWeight.w800, letterSpacing: 0)),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                        child: Row(children: [
                          const Icon(Icons.front_hand_rounded, color: VoltraColors.criticalDeep),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Stop the scooty and disconnect the load if it is safe to do so.',
                              style: captionStyle(const Color(0xFF1A0A0B), size: 16, weight: FontWeight.w800, letterSpacing: 0),
                            ),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: widget.onAcknowledge,
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: VoltraColors.criticalDeep,
                            minimumSize: const Size.fromHeight(56),
                          ),
                          child: const Text('Acknowledge'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: widget.onViewDetails,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white, width: 2),
                            minimumSize: const Size.fromHeight(56),
                          ),
                          child: const Text('View details'),
                        ),
                      ),
                    ]),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
