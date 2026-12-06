/// At most one frame in flight and at least [minInterval] between frame
/// starts. Frames that arrive while busy or too soon are **dropped, never
/// queued** (R6).
class FrameGate {
  FrameGate({
    this.minInterval = const Duration(milliseconds: 200),
    Duration Function()? clock,
  }) : _clock = clock ?? _systemClock();

  final Duration minInterval;
  final Duration Function() _clock;

  bool _busy = false;
  Duration? _lastStart;

  static Duration Function() _systemClock() {
    final sw = Stopwatch()..start();
    return () => sw.elapsed;
  }

  bool get isBusy => _busy;

  /// True when the frame is accepted; the caller must call [release].
  bool tryAcquire() {
    if (_busy) return false;
    final now = _clock();
    final last = _lastStart;
    if (last != null && now - last < minInterval) return false;
    _busy = true;
    _lastStart = now;
    return true;
  }

  void release() => _busy = false;

  /// Runs [job] if the frame is accepted, and always releases the gate
  /// afterwards, also on error. Returns `null` when the frame was dropped.
  Future<T?> run<T>(Future<T> Function() job) async {
    if (!tryAcquire()) return null;
    try {
      return await job();
    } finally {
      release();
    }
  }

  void reset() {
    _busy = false;
    _lastStart = null;
  }
}
