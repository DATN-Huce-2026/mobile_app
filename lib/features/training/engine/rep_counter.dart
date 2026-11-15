enum RepPhase { rest, moving, holding, returning }

enum RepEventKind { completed, incomplete, holdStarted, holdDone }

class RepEvent {
  const RepEvent(this.kind, {this.peakAngle, this.errors = const {}, this.durationMs = 0, this.reason});
  final RepEventKind kind;
  final double? peakAngle;
  final Set<String> errors;
  final int durationMs;
  final String? reason;
}

/// Máy trạng thái đếm rep dựa trên tiến độ biên độ (0 → 1 → 0).
/// Rep chỉ được đếm khi đạt biên độ đích (và giữ đủ [holdSeconds]).
class RepCounter {
  RepCounter({
    this.holdSeconds = 0,
    this.startThreshold = 0.2,
    this.reachThreshold = 0.92,
    this.returnThreshold = 0.15,
    this.holdTolerance = 0.12,
  });

  final int holdSeconds;
  final double startThreshold;
  final double reachThreshold;
  final double returnThreshold;
  final double holdTolerance; // cho phép tụt khi đang giữ

  RepPhase phase = RepPhase.rest;
  bool _reached = false;
  bool _reported = false;
  double _peakProgress = 0;
  double? _peakAngle;
  DateTime? _repStart;
  DateTime? _holdStart;
  final Set<String> _errors = {};

  double get peakProgress => _peakProgress;

  /// Giây còn phải giữ; null nếu không ở pha giữ.
  double? holdRemaining(DateTime now) {
    if (phase != RepPhase.holding || _holdStart == null) return null;
    final left = holdSeconds - now.difference(_holdStart!).inMilliseconds / 1000;
    return left < 0 ? 0 : left;
  }

  void reset() {
    phase = RepPhase.rest;
    _reached = false;
    _reported = false;
    _peakProgress = 0;
    _peakAngle = null;
    _repStart = null;
    _holdStart = null;
    _errors.clear();
  }

  RepEvent _finish(RepEventKind kind, DateTime now, {String? reason}) {
    _reported = true;
    return RepEvent(
      kind,
      peakAngle: _peakAngle,
      errors: {..._errors},
      durationMs: _repStart == null ? 0 : now.difference(_repStart!).inMilliseconds,
      reason: reason,
    );
  }

  RepEvent? update(double progress, double? angle, Set<String> violations, DateTime now) {
    if (phase != RepPhase.rest) {
      _errors.addAll(violations);
      if (progress > _peakProgress) {
        _peakProgress = progress;
        _peakAngle = angle;
      }
    }

    switch (phase) {
      case RepPhase.rest:
        if (progress > startThreshold) {
          reset();
          phase = RepPhase.moving;
          _repStart = now;
          _peakProgress = progress;
          _peakAngle = angle;
          _errors.addAll(violations);
        }
        return null;

      case RepPhase.moving:
        if (progress >= reachThreshold) {
          if (holdSeconds <= 0) {
            _reached = true;
            phase = RepPhase.returning;
            return null;
          }
          phase = RepPhase.holding;
          _holdStart = now;
          return const RepEvent(RepEventKind.holdStarted);
        }
        if (progress < returnThreshold) {
          phase = RepPhase.rest;
          return _finish(RepEventKind.incomplete, now, reason: 'Chưa đủ biên độ');
        }
        return null;

      case RepPhase.holding:
        final held = now.difference(_holdStart!).inMilliseconds / 1000;
        if (held >= holdSeconds) {
          _reached = true;
          phase = RepPhase.returning;
          return const RepEvent(RepEventKind.holdDone);
        }
        if (progress < reachThreshold - holdTolerance) {
          phase = RepPhase.returning;
          return _finish(RepEventKind.incomplete, now, reason: 'Giữ chưa đủ thời gian');
        }
        return null;

      case RepPhase.returning:
        if (progress < returnThreshold) {
          phase = RepPhase.rest;
          if (_reached && !_reported) return _finish(RepEventKind.completed, now);
        }
        return null;
    }
  }
}
