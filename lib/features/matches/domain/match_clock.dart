import 'live_match_models.dart';

/// O relógio visível usa tempo monotônico. UTC só reconstrói a âncora ao reabrir.
final class MatchClock {
  MatchClock({required this.wallNow, required this.monotonicMs});
  final DateTime Function() wallNow;
  final int Function() monotonicMs;
  int _base = 0, _tick = 0;
  bool running = false;
  int get elapsedMs =>
      (_base + (running ? monotonicMs() - _tick : 0)).clamp(0, maxMatchMs);
  void restore(int elapsed, DateTime anchor, bool active) {
    _base =
        (elapsed + (active ? wallNow().difference(anchor).inMilliseconds : 0))
            .clamp(0, maxMatchMs);
    _tick = monotonicMs();
    running = active;
  }

  void setRunning(bool active) {
    _base = elapsedMs;
    _tick = monotonicMs();
    running = active;
  }

  Map<String, dynamic> toMap() => {
    'tempoMs': elapsedMs,
    'ancora': wallNow().millisecondsSinceEpoch,
    'rodando': running,
  };
}
