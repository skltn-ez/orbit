import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A source of "now". Production returns the real current instant; tests
/// override this provider with a fixed clock so date logic is deterministic.
typedef Clock = DateTime Function();

/// The app-wide clock. Override in tests:
/// `clockProvider.overrideWithValue(() => fixedInstant)`.
final clockProvider = Provider<Clock>((ref) => DateTime.now);
