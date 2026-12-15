import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/history.dart';
import 'screens/home.dart';
import 'screens/settings_page.dart';
import 'screens/trip.dart';
import 'settings.dart';
import 'telemetry.dart';
import 'theme.dart';
import 'widgets/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await SettingsStore.load();
  final tele = Telemetry(store);
  tele.loadRides();
  runApp(VoltraApp(store: store, tele: tele));
}

class VoltraApp extends StatelessWidget {
  final SettingsStore store;
  final Telemetry tele;
  const VoltraApp({super.key, required this.store, required this.tele});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'VOLTRA',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: Shell(store: store, tele: tele),
      );
}

enum Screen { home, trip, history, settings }

const _nav = [(Screen.home, 'home', 'Home'), (Screen.trip, 'route', 'Trip'), (Screen.history, 'history', 'History'), (Screen.settings, 'settings', 'Settings')];

class Shell extends StatefulWidget {
  final SettingsStore store;
  final Telemetry tele;
  const Shell({super.key, required this.store, required this.tele});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  Screen screen = Screen.home;
  final scroll = ScrollController();

  void go(Screen s) {
    setState(() => screen = s);
    widget.tele.closePopup();
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void toTop() {
    if (scroll.hasClients) scroll.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([widget.store, widget.tele]),
        builder: (context, _) => _build(context),
      );

  Widget _build(BuildContext context) {
    final settings = widget.store.value, tele = widget.tele;
    final link = tele.link, latest = tele.latest, popup = tele.popup;
    final width = MediaQuery.sizeOf(context).width;
    final desk = width >= 1000, wide = width >= 700;

    final ride = tele.rides.where((r) => r.id == tele.playing.id).firstOrNull?.name;
    final matlab = settings.source == Source.matlab && link == Link.live;
    final badge = matlab
        ? '${Names.model} live'
        : link == Link.live
            ? '${Names.hardware} live'
            : link == Link.sim
                ? 'Simulated'
                : link == Link.offline
                    ? 'Offline'
                    : 'Connecting';
    final badgeColor = matlab || link == Link.sim ? C.blue : link == Link.live ? C.green : C.muted;
    final feedNote = matlab ? latest?.ride : link == Link.sim ? '${ride ?? ''}${tele.playing.speed > 1 ? ', ${tele.playing.speed.round()}× speed' : ''}' : null;
    final battery = matlab
        ? '${Names.model} live'
        : link == Link.live
            ? '${Names.hardware} live'
            : link == Link.sim
                ? 'a saved ride'
                : null;

    final feed = Row(mainAxisSize: MainAxisSize.min, children: [
      if (feedNote != null && feedNote.isNotEmpty && wide)
        Flexible(
          child: Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Text(feedNote, style: body(13, color: C.muted), overflow: TextOverflow.ellipsis, textAlign: TextAlign.right),
          ),
        ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: badgeColor == C.muted ? C.surface : badgeColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: badgeColor == C.muted ? C.line : badgeColor.withValues(alpha: 0.25)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [dot(badgeColor), const SizedBox(width: 7), Text(badge, style: head(13, color: badgeColor))]),
      ),
    ]);
    final sources = Choice<Source>(
      framed: true,
      options: [
        (Source.live, Names.hardware, tele.sendingHardware),
        (Source.matlab, Names.scooter, tele.sendingMatlab),
        (Source.sim, 'Saved rides', false),
      ],
      value: settings.source,
      onChanged: (s) => widget.store.update((v) => v.copyWith(source: s)),
    );
    final top = wide
        ? Row(children: [
            if (!desk) ...[const Brand(), const SizedBox(width: 14)],
            SizedBox(width: 3 * 124, child: sources),
            const SizedBox(width: 14),
            Expanded(child: Align(alignment: Alignment.centerRight, child: feed)),
          ])
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [const Brand(), const Spacer(), feed]),
            const SizedBox(height: 14),
            sources,
          ]);

    final page = switch (screen) {
      Screen.home => HomeScreen(tele: tele, settings: settings, onSimulate: () => widget.store.update((s) => s.copyWith(source: Source.sim)), toTop: toTop),
      Screen.history => HistoryScreen(
          tele: tele,
          settings: settings,
          onPlay: (id) {
            widget.store.update((s) => s.copyWith(source: Source.sim));
            tele.play(id, speed: 5);
            go(Screen.home);
          }),
      Screen.settings => SettingsScreen(store: widget.store),
      Screen.trip => const SizedBox.shrink(),
    };

    // Trip stays alive behind the other tabs, so a ride keeps going on Home.
    final trip = Offstage(
      offstage: screen != Screen.trip,
      child: TickerMode(enabled: screen == Screen.trip, child: TripScreen(tele: tele, store: widget.store, battery: battery)),
    );

    final content = SingleChildScrollView(
      controller: scroll,
      padding: EdgeInsets.fromLTRB(desk ? 32 : 16, desk ? 22 : 18, desk ? 32 : 16, desk ? 40 : 112),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            top,
            const SizedBox(height: 16),
            if (screen != Screen.trip) page,
            trip,
          ]),
        ),
      ),
    );

    final rail = Container(
      width: 104,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
      decoration: const BoxDecoration(color: Color(0xCC0D1319), border: Border(right: BorderSide(color: C.line))),
      child: Column(children: [
        const Brand(showName: false, size: 46),
        const SizedBox(height: 26),
        for (final (s, icon, label) in _nav) ...[_NavButton(icon: icon, label: label, on: screen == s, onTap: () => go(s), height: 66), const SizedBox(height: 8)],
      ]),
    );
    final bottomBar = Positioned(
      left: 12,
      right: 12,
      bottom: 12 + MediaQuery.paddingOf(context).bottom,
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: const Color(0xF0141D25),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0x1AFFFFFF)),
          boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 35, offset: Offset(0, 12))],
        ),
        child: Row(children: [
          for (final (s, icon, label) in _nav) Expanded(child: _NavButton(icon: icon, label: label, on: screen == s, onTap: () => go(s), height: 56)),
        ]),
      ),
    );

    final unit = settings.unit;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(center: Alignment(-0.76, -0.6), radius: 0.9, colors: [Color(0x1251EF89), Color(0x00090D11)]),
          ),
          child: SafeArea(
            bottom: false,
            child: Stack(children: [
              if (desk) Row(children: [rail, Expanded(child: content)]) else content,
              if (!desk) bottomBar,
              if (popup?.level == Level.warning && latest != null && screen != Screen.home)
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: _Banner(
                        title: copy[popup!.reason]!.title,
                        text: '${showTemp(latest.temp, settings.fahrenheit)} $unit${latest.toCritical != null && latest.toCritical! > 0 ? ', critical in ${formatLeft(latest.toCritical)}' : ''}',
                        onDismiss: tele.closePopup,
                      ),
                    ),
                  ),
                ),
              if (popup?.level == Level.critical && latest != null)
                Positioned.fill(
                  child: CriticalAlert(
                    event: popup!,
                    temp: showTemp(latest.temp, settings.fahrenheit),
                    unit: unit,
                    offline: link == Link.offline,
                    onClose: tele.closePopup,
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final String icon, label;
  final bool on;
  final VoidCallback onTap;
  final double height;
  const _NavButton({required this.icon, required this.label, required this.on, required this.onTap, required this.height});
  @override
  Widget build(BuildContext context) => Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? const Color(0x1751EF89) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: SizedBox(
              height: height,
              width: double.infinity,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                VIcon(icon, size: 21, color: on ? C.green : C.muted),
                const SizedBox(height: 4),
                Text(label, style: body(height > 60 ? 13 : 12, weight: FontWeight.w600, color: on ? C.green : C.muted)),
              ]),
            ),
          ),
        ),
      );
}

class _Banner extends StatelessWidget {
  final String title, text;
  final VoidCallback onDismiss;
  const _Banner({required this.title, required this.text, required this.onDismiss});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 300),
        builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, -20 * (1 - v)), child: child)),
        child: Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
            decoration: BoxDecoration(
              color: C.amber,
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 30, offset: Offset(0, 14))],
            ),
            child: Row(children: [
              const VIcon('alert', color: Color(0xFF1A1204)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: body(15, weight: FontWeight.w700, color: const Color(0xFF1A1204))),
                  Text(text, style: body(14, color: const Color(0xFF1A1204))),
                ]),
              ),
              Material(
                color: const Color(0xFF1A1204),
                borderRadius: BorderRadius.circular(11),
                child: InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: onDismiss,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    child: Text('Dismiss', style: body(14, weight: FontWeight.w600, color: Colors.white)),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
}

/// Full-screen alert when the battery is critical.
class CriticalAlert extends StatefulWidget {
  final AlertEvent event;
  final String temp, unit;
  final bool offline;
  final VoidCallback onClose;
  const CriticalAlert({super.key, required this.event, required this.temp, required this.unit, required this.offline, required this.onClose});
  @override
  State<CriticalAlert> createState() => _CriticalAlertState();
}

class _CriticalAlertState extends State<CriticalAlert> with SingleTickerProviderStateMixin {
  late final beat = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat(reverse: true);

  @override
  void dispose() {
    beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2A0D11), Color(0xFF0B0B0E)], stops: [0, 0.65]),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Center(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedBuilder(
                animation: beat,
                builder: (_, child) => Opacity(opacity: 1 - beat.value * 0.35, child: Transform.scale(scale: 1 + beat.value * 0.03, child: child)),
                child: Container(
                  width: 100,
                  height: 100,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: C.red, shape: BoxShape.circle),
                  child: const VIcon('alert', size: 46),
                ),
              ),
              const SizedBox(height: 16),
              Text(copy[widget.event.reason]!.title,
                  textAlign: TextAlign.center, style: head((w * 0.08).clamp(34, 52), weight: FontWeight.w700, spacing: -1, height: 1)),
              const SizedBox(height: 16),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: widget.temp, style: head((w * 0.16).clamp(64, 104), weight: FontWeight.w700, spacing: -3, height: 1)),
                  TextSpan(text: ' ${widget.unit}', style: head((w * 0.064).clamp(26, 42), color: C.red)),
                ]),
              ),
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(children: [
                  if (widget.offline) ...[
                    Text('Connection lost. This is the last reading.', textAlign: TextAlign.center, style: body(17, color: C.amber)),
                    const SizedBox(height: 16),
                  ],
                  Text('Stop the scooter. If it is safe, switch it off and move away from it.',
                      textAlign: TextAlign.center, style: body(17, color: const Color(0xFFE3D5D6))),
                  if (widget.event.simulated) ...[
                    const SizedBox(height: 16),
                    Text('This is a simulated ride.', textAlign: TextAlign.center, style: body(17, color: C.blue)),
                  ],
                ]),
              ),
              const SizedBox(height: 30),
              SizedBox(
                width: 340,
                child: Material(
                  color: C.red,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: widget.onClose,
                    child: Container(
                      height: 54,
                      alignment: Alignment.center,
                      child: Text('I understand', style: body(16, weight: FontWeight.w700, color: const Color(0xFF200608))),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
