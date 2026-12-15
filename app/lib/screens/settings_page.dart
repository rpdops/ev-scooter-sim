import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../settings.dart';
import '../telemetry.dart';
import '../theme.dart';
import '../widgets/ui.dart';

class SettingsScreen extends StatefulWidget {
  final SettingsStore store;
  const SettingsScreen({super.key, required this.store});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final address = TextEditingController(text: widget.store.value.server);
  (bool, String)? result;
  bool busy = false;

  Future<void> connect() async {
    final a = address.text.trim();
    if (a.isEmpty) return setState(() => result = (false, 'Type the server address first.'));
    if (isBlocked(a)) return setState(() => result = (false, 'This page is secure, so the address must start with https.'));
    setState(() {
      busy = true;
      result = null;
    });
    try {
      final res = await http
          .get(Uri.parse('${serverUrl(a)}/api/latest'), headers: a.contains('ngrok') ? {'ngrok-skip-browser-warning': '1'} : null)
          .timeout(const Duration(seconds: 5));
      if (res.statusCode >= 400) throw Exception();
      final j = jsonDecode(res.body) as Map;
      widget.store.update((s) => s.copyWith(server: a, source: s.source == Source.sim ? Source.live : s.source));
      result = (true, j.isNotEmpty ? 'Connected.' : 'Connected. Waiting for the ${Names.hardware} to send a reading.');
    } catch (_) {
      result = (false, 'Could not reach that server. Is it running?');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  void dispose() {
    address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store.value;
    Widget section(String title, Widget child) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(title),
            const SizedBox(height: 10),
            VCard(padding: EdgeInsets.zero, child: child),
          ]),
        );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Settings', style: head(28, spacing: -0.5)),
        const SizedBox(height: 16),
        section(
          'Server',
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Server address', style: body(15)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: address,
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.go,
                    onSubmitted: (_) => connect(),
                    decoration: const InputDecoration(hintText: 'https://your-server.onrender.com'),
                  ),
                ),
                const SizedBox(width: 8),
                SecondaryButton(label: busy ? 'Connecting' : 'Connect', onPressed: busy ? null : connect),
              ]),
              if (result != null) ...[
                const SizedBox(height: 10),
                Text(result!.$2, style: body(15, color: result!.$1 ? C.green : C.amber)),
              ],
            ]),
          ),
        ),
        section(
          'Alerts',
          Column(children: [
            ToggleRow(label: 'Sound', value: s.sound, onChanged: (v) => widget.store.update((s) => s.copyWith(sound: v))),
            const Divider(height: 1, color: C.line),
            ToggleRow(label: 'Vibration', value: s.vibration, onChanged: (v) => widget.store.update((s) => s.copyWith(vibration: v))),
          ]),
        ),
        section(
          'Temperature',
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Choice<bool>(
              options: const [(false, 'Celsius', false), (true, 'Fahrenheit', false)],
              value: s.fahrenheit,
              onChanged: (v) => widget.store.update((s) => s.copyWith(fahrenheit: v)),
            ),
          ),
        ),
        Text('AI-Based EV Safety & Range Intelligence, Group 36', style: body(14, color: C.muted)),
      ]),
    );
  }
}
