import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbit/features/focus/data/focus_repository.dart';
import 'package:orbit/features/focus/domain/focus_engine.dart';

final activeFocusSessionProvider = FutureProvider<ActiveFocusSession?>((ref) {
  return ref.watch(focusRepositoryProvider).getActiveSession();
});
