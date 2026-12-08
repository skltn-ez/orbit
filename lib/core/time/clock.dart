import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A source of "now". Production returns the real current instant; tests
/// override this provider with a fixed clock so date logic is deterministic.
typedef Clock = DateTime Function();

/// The app-wide clock. Override in tests:
/// `clockProvider.overrideWithValue(() => fixedInstant)`.
final clockProvider = Provider<Clock>((ref) => DateTime.now);

/// How long until the next UTC minute boundary. Kathmandu is UTC+05:45 — a
/// whole number of minutes — so UTC minute boundaries are Kathmandu ones too.
Duration _untilNextMinute(DateTime instant) => Duration(
  milliseconds:
      Duration.millisecondsPerMinute -
      (instant.toUtc().millisecondsSinceEpoch %
          Duration.millisecondsPerMinute),
);

/// A ticking "now": emits `clock()` immediately, then again at every following
/// minute boundary, so anything that shows "now" cannot go stale while the app
/// stays open. [dispose] cancels the timer; cancelling the stream does too.
class MinuteTicker {
  MinuteTicker(this.clock) {
    _controller = StreamController<DateTime>(
      onListen: () {
        _controller.add(clock());
        _schedule();
      },
      onCancel: dispose,
    );
  }

  /// Read on every tick — never cached, so a test clock can move.
  final Clock clock;

  late final StreamController<DateTime> _controller;
  Timer? _timer;
  var _disposed = false;

  Stream<DateTime> get stream => _controller.stream;

  void _schedule() {
    _timer = Timer(_untilNextMinute(clock()), () {
      if (_disposed) return;
      _controller.add(clock());
      _schedule();
    });
  }

  /// Cancels the timer and closes the stream. Safe to call more than once.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _controller.close();
  }
}

/// A fresh [MinuteTicker] stream for callers that tie its life to their own
/// subscription (e.g. a combined stream that cancels what it listens to).
Stream<DateTime> minuteTicks(Clock clock) => MinuteTicker(clock).stream;

/// [minuteTicks] over the injected clock — the app-wide "now" that providers
/// and screens depend on instead of reading the clock once at build. The timer
/// is cancelled in `ref.onDispose`, so no tick survives the provider.
final nowTickProvider = StreamProvider<DateTime>((ref) {
  final ticker = MinuteTicker(ref.watch(clockProvider));
  ref.onDispose(ticker.dispose);
  return ticker.stream;
});
