import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/thresholds.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/entities/telemetry.dart';
import '../../domain/usecases/telemetry_usecases.dart';

enum LinkState { loading, calibrating, live, disconnected, serverError }

/// Owns the live feed, the rolling sample buffer, link health and
/// alert events (warning banner, critical overlay, recovery message).
class TelemetryProvider extends ChangeNotifier {
  TelemetryProvider({
    required WatchTelemetry watch,
    required RunDemo runDemo,
    required SettingsProvider settings,
  })  : _watch = watch,
        _runDemo = runDemo,
        _settings = settings {
    _lastSimulate = settings.settings.simulate;
    _lastAddress = settings.settings.serverAddress;
    settings.addListener(_onSettings);
    _watchdog = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _connect();
  }

  static const int maxSamples = 900; // 15 min @ 1 Hz

  final WatchTelemetry _watch;
  final RunDemo _runDemo;
  final SettingsProvider _settings;

  StreamSubscription<Telemetry>? _sub;
  Timer? _watchdog;
  Timer? _bannerTimer;
  Timer? _recoveredTimer;

  bool _lastSimulate = true;
  String _lastAddress = '';

  Telemetry? latest;
  final List<Telemetry> samples = [];
  List<Telemetry>? _frozen;
  LinkState link = LinkState.loading;
  bool paused = false;

  DateTime? _connectStarted;
  DateTime? _firstSampleAt;
  DateTime? _lastSampleAt;

  // ---- alert state ----
  bool warningBannerVisible = false;
  bool criticalVisible = false;
  bool recoveredVisible = false;
  SafetyStatus? _prev;
  DateTime? _lastWarnAt;
  DateTime? _lastCritAt;

  // ---- derived ----
  SafetyStatus get status {
    if (link == LinkState.disconnected || link == LinkState.serverError) {
      return SafetyStatus.disconnected;
    }
    return latest?.status ?? SafetyStatus.normal;
  }

  bool get isLoading => link == LinkState.loading && latest == null;
  bool get isCalibrating => link == LinkState.calibrating;
  bool get isStale => link == LinkState.disconnected || link == LinkState.serverError;
  bool get hasError => link == LinkState.serverError && latest == null;
  bool get isDemoAvailable => _settings.settings.simulate;

  List<Telemetry> window(Duration d) {
    final src = _frozen ?? samples;
    if (src.isEmpty) return const [];
    final cutoff = src.last.timestamp.subtract(d);
    return src.where((s) => !s.timestamp.isBefore(cutoff)).toList();
  }

  // ---- connection ----
  void _onSettings() {
    final s = _settings.settings;
    if (s.simulate != _lastSimulate || s.serverAddress != _lastAddress) {
      _lastSimulate = s.simulate;
      _lastAddress = s.serverAddress;
      samples.clear();
      latest = null;
      _connect();
    }
  }

  void _connect() {
    _sub?.cancel();
    link = LinkState.loading;
    _firstSampleAt = null;
    _lastSampleAt = null;
    _connectStarted = DateTime.now();
    _sub = _watch(
            simulate: _settings.settings.simulate,
            address: _settings.settings.serverAddress)
        .listen(_onSample, onError: _onError);
    notifyListeners();
  }

  void retry() {
    samples.clear();
    latest = null;
    _connect();
  }

  void _onError(Object _) {
    // Never swap in demo data here. One missed poll is fine: after a few
    // seconds without a reading, _tick() marks the link as disconnected.
    if (latest != null) return;
    link = LinkState.serverError;
    notifyListeners();
  }

  void _onSample(Telemetry t) {
    final now = DateTime.now();
    _lastSampleAt = now;
    _firstSampleAt ??= now;
    latest = t;
    samples.add(t);
    if (samples.length > maxSamples) samples.removeAt(0);

    final calib = _settings.settings.simulate ? Thresholds.calibrationDemo : Thresholds.calibrationReal;
    link = now.difference(_firstSampleAt!) < calib ? LinkState.calibrating : LinkState.live;

    if (link == LinkState.live) _handleAlerts(t);
    notifyListeners();
  }

  void _tick() {
    final now = DateTime.now();
    var changed = false;
    if (_lastSampleAt != null &&
        now.difference(_lastSampleAt!) > Thresholds.disconnectAfter &&
        (link == LinkState.live || link == LinkState.calibrating)) {
      link = LinkState.disconnected;
      changed = true;
    } else if (_lastSampleAt == null &&
        link == LinkState.loading &&
        _connectStarted != null &&
        now.difference(_connectStarted!) > const Duration(seconds: 6)) {
      link = LinkState.serverError;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  // ---- alerts ----
  bool _cooled(DateTime? last) => last == null || DateTime.now().difference(last) > Thresholds.alertCooldown;

  void _handleAlerts(Telemetry t) {
    final prev = _prev;
    _prev = t.status;
    if (!_settings.settings.alertsEnabled) return;

    if (t.status == SafetyStatus.critical && prev != SafetyStatus.critical) {
      if (_cooled(_lastCritAt)) {
        _lastCritAt = DateTime.now();
        criticalVisible = true;
        warningBannerVisible = false;
        _feedback(strong: true);
      }
    } else if (t.status == SafetyStatus.warning && prev == SafetyStatus.normal) {
      if (_cooled(_lastWarnAt)) {
        _lastWarnAt = DateTime.now();
        warningBannerVisible = true;
        _feedback(strong: false);
        _bannerTimer?.cancel();
        _bannerTimer = Timer(const Duration(seconds: 12), dismissBanner);
      }
    } else if (t.status == SafetyStatus.normal &&
        (prev == SafetyStatus.warning || prev == SafetyStatus.critical)) {
      criticalVisible = false;
      warningBannerVisible = false;
      recoveredVisible = true;
      _recoveredTimer?.cancel();
      _recoveredTimer = Timer(const Duration(seconds: 5), () {
        recoveredVisible = false;
        notifyListeners();
      });
    }
  }

  void _feedback({required bool strong}) {
    final s = _settings.settings;
    if (s.vibration) {
      strong ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact();
    }
    if (s.sound) SystemSound.play(SystemSoundType.alert);
  }

  void dismissBanner() {
    warningBannerVisible = false;
    notifyListeners();
  }

  void acknowledgeCritical() {
    criticalVisible = false;
    notifyListeners();
  }

  // ---- controls ----
  void togglePause() {
    paused = !paused;
    _frozen = paused ? List.of(samples) : null;
    notifyListeners();
  }

  void runDemo() => _runDemo();

  @override
  void dispose() {
    _settings.removeListener(_onSettings);
    _sub?.cancel();
    _watchdog?.cancel();
    _bannerTimer?.cancel();
    _recoveredTimer?.cancel();
    super.dispose();
  }
}
