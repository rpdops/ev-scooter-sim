import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/text_styles.dart';
import '../../../../core/theme/voltra_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glass_background.dart';
import '../../../../shared/widgets/v_card.dart';
import '../providers/telemetry_provider.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 2000), () {
      if (mounted) context.go('/home');
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = context.r;
    final link = context.watch<TelemetryProvider>().link;
    final status = switch (link) {
      LinkState.live || LinkState.calibrating => 'Connected',
      LinkState.serverError || LinkState.disconnected => 'Server unreachable — opening offline',
      LinkState.loading => 'Connecting to battery…',
    };

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GlassBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: r.pad + 12, vertical: r.pad),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                VCard(
                  radius: 999,
                  padding: const EdgeInsets.all(26),
                  child: Image.asset(
                    'assets/images/logo.png',
                    width: r.s(88),
                    height: r.s(88),
                    errorBuilder: (_, __, ___) => Icon(
                      Icons.electric_scooter_rounded,
                      size: r.s(78),
                      color: VoltraColors.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'VOLTRA',
                  style: captionStyle(c.text, size: r.s(34), weight: FontWeight.w800, letterSpacing: 6),
                ),
                const SizedBox(height: 10),
                Text(
                  'Smart safety for your electric scooty.',
                  textAlign: TextAlign.center,
                  style: captionStyle(c.textSecondary, size: 15, weight: FontWeight.w500),
                ),
                const SizedBox(height: 36),
                SizedBox(
                  width: r.s(160),
                  child: const NeuWell(
                    radius: 6,
                    child: ClipRRect(
                      borderRadius: BorderRadius.all(Radius.circular(6)),
                      child: LinearProgressIndicator(
                        minHeight: 4,
                        backgroundColor: Colors.transparent,
                        valueColor: AlwaysStoppedAnimation(VoltraColors.accent),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(status, textAlign: TextAlign.center, style: captionStyle(c.textSecondary, size: 12)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
