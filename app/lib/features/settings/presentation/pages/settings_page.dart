import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/text_styles.dart';
import '../../../../core/theme/voltra_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/page_body.dart';
import '../../../../shared/widgets/v_card.dart';
import '../../domain/entities/app_settings.dart';
import '../providers/settings_provider.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _addr =
      TextEditingController(text: context.read<SettingsProvider>().settings.serverAddress);

  @override
  void dispose() {
    _addr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = context.r;
    final sp = context.watch<SettingsProvider>();
    final s = sp.settings;
    final wide = r.width >= 960;

    final connectionSection = _Section('Connection', [
      _SwitchRow(
        icon: Icons.science_outlined,
        title: 'Use simulated data',
        subtitle: 'Demo feed with the Normal → Warning → Critical story',
        value: s.simulate,
        onChanged: (v) => sp.update((x) => x.copyWith(simulate: v)),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _addr,
        keyboardType: TextInputType.url,
        autocorrect: false,
        decoration: const InputDecoration(labelText: 'Server address', hintText: '192.168.1.10:8000'),
        onChanged: (v) {
          sp.resetTest();
          sp.update((x) => x.copyWith(serverAddress: v.trim()));
        },
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: sp.testState == ConnectionTest.testing ? null : sp.testConnection,
            icon: sp.testState == ConnectionTest.testing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.wifi_tethering_rounded),
            label: const Text('Test connection'),
          ),
        ),
      ]),
      if (sp.testState == ConnectionTest.success || sp.testState == ConnectionTest.failure) ...[
        const SizedBox(height: 10),
        Row(children: [
          Icon(
            sp.testState == ConnectionTest.success ? Icons.check_circle_rounded : Icons.error_rounded,
            color: sp.testState == ConnectionTest.success ? VoltraColors.normal : VoltraColors.critical,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              sp.testState == ConnectionTest.success
                  ? 'Connected to the battery server'
                  : "Couldn't reach the server. Check the address and network.",
              style: captionStyle(c.text, size: 13, weight: FontWeight.w600),
            ),
          ),
        ]),
      ],
    ]);

    final alertsSection = _Section('Alerts', [
      _SwitchRow(
        icon: Icons.notifications_active_outlined,
        title: 'Enable alerts',
        value: s.alertsEnabled,
        onChanged: (v) => sp.update((x) => x.copyWith(alertsEnabled: v)),
      ),
      _SwitchRow(
        icon: Icons.volume_up_outlined,
        title: 'Sound',
        value: s.sound,
        enabled: s.alertsEnabled,
        onChanged: (v) => sp.update((x) => x.copyWith(sound: v)),
      ),
      _SwitchRow(
        icon: Icons.vibration_rounded,
        title: 'Vibration',
        value: s.vibration,
        enabled: s.alertsEnabled,
        onChanged: (v) => sp.update((x) => x.copyWith(vibration: v)),
      ),
    ]);

    final displaySection = _Section('Display', [
      Text('Temperature unit', style: captionStyle(c.textSecondary, size: 13, weight: FontWeight.w600)),
      const SizedBox(height: 8),
      SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: false, label: Text('°C')),
          ButtonSegment(value: true, label: Text('°F')),
        ],
        selected: {s.fahrenheit},
        onSelectionChanged: (v) => sp.update((x) => x.copyWith(fahrenheit: v.first)),
        style: ButtonStyle(minimumSize: WidgetStateProperty.all(const Size(44, 44))),
      ),
      const SizedBox(height: 16),
      Text('Theme', style: captionStyle(c.textSecondary, size: 13, weight: FontWeight.w600)),
      const SizedBox(height: 8),
      SegmentedButton<AppThemeMode>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: AppThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
          ButtonSegment(value: AppThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
          ButtonSegment(value: AppThemeMode.system, label: Text('System'), icon: Icon(Icons.phone_android_rounded)),
        ],
        selected: {s.themeMode},
        onSelectionChanged: (v) => sp.update((x) => x.copyWith(themeMode: v.first)),
        style: ButtonStyle(minimumSize: WidgetStateProperty.all(const Size(48, 48))),
      ),
    ]);

    final aboutSection = _Section('About', [
      const _InfoRow('Project', 'VOLTRA · AI-Based EV Safety & Range Intelligence System'),
      const _InfoRow('App version', '1.0.0 (1)'),
      const _InfoRow('Sensor / model', 'Bi-LSTM thermal-risk model · 4-cell test pack'),
    ]);

    return SafeArea(
      bottom: false,
      child: PageBody(
        maxWidth: wide ? 1200 : 720,
        child: ListView(
          padding: EdgeInsets.fromLTRB(r.pad, 12, r.pad, 24),
          children: [
            Text('Settings', style: captionStyle(c.text, size: 24, weight: FontWeight.w800)),
            SizedBox(height: r.gap),
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(children: [connectionSection, alertsSection])),
                SizedBox(width: r.gap),
                Expanded(child: Column(children: [displaySection, aboutSection])),
              ])
            else ...[
              connectionSection,
              alertsSection,
              displaySection,
              aboutSection,
            ],
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(title.toUpperCase(),
              style: captionStyle(c.textSecondary, size: 12, weight: FontWeight.w700, letterSpacing: 1.2)),
        ),
        VCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children)),
      ]),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Row(children: [
          NeuWell(radius: 9, padding: const EdgeInsets.all(6), child: Icon(icon, color: c.textSecondary, size: 18)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: captionStyle(c.text, size: 14.5, weight: FontWeight.w600)),
              if (subtitle != null)
                Text(subtitle!, style: captionStyle(c.textSecondary, size: 12, weight: FontWeight.w400)),
            ]),
          ),
          Switch(value: value, onChanged: enabled ? onChanged : null),
        ]),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: captionStyle(c.textSecondary, size: 12, weight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(value, style: captionStyle(c.text, size: 14.5, weight: FontWeight.w500)),
      ]),
    );
  }
}
