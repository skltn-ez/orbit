import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../backup/providers/backup_providers.dart'
    show appDocumentsDirProvider;
import '../../insights/engine/insights_engine.dart'
    show InsightsPeriod, coachContext;
import '../../insights/providers/insights_providers.dart'
    show insightsSnapshotForPeriodProvider;
import '../data/coach_client.dart';
import '../data/coach_key_store.dart';
import '../data/coach_settings.dart';

/// Where the OpenRouter key is stored. Tests substitute a fake.
final coachKeyStoreProvider = Provider<CoachKeyStore>(
  (ref) => SecureStorageCoachKeyStore(),
);

/// The saved key (raw, in memory only — never logged, never persisted
/// anywhere but [CoachKeyStore]). Null when no key is saved.
final coachApiKeyProvider = AsyncNotifierProvider<CoachApiKey, String?>(
  CoachApiKey.new,
);

class CoachApiKey extends AsyncNotifier<String?> {
  @override
  Future<String?> build() => ref.watch(coachKeyStoreProvider).readKey();

  Future<void> save(String key) async {
    final trimmed = key.trim();
    await ref.read(coachKeyStoreProvider).writeKey(trimmed);
    state = AsyncData(trimmed);
  }

  Future<void> remove() async {
    await ref.read(coachKeyStoreProvider).deleteKey();
    state = const AsyncData(null);
  }
}

/// Reads/writes `coach-settings.json` (model + period + notice flag).
final coachSettingsProvider =
    AsyncNotifierProvider<CoachSettingsController, CoachSettings>(
      CoachSettingsController.new,
    );

class CoachSettingsController extends AsyncNotifier<CoachSettings> {
  CoachSettingsStore _store() {
    final dir = ref.read(appDocumentsDirProvider).requireValue;
    return CoachSettingsStore(dir);
  }

  @override
  Future<CoachSettings> build() async {
    final dir = await ref.watch(appDocumentsDirProvider.future);
    return CoachSettingsStore(dir).read();
  }

  /// Persists new settings and updates state. Named `save` — `update` is
  /// already taken by [AsyncNotifierBase].
  Future<void> save(CoachSettings settings) async {
    await _store().write(settings);
    state = AsyncData(settings);
  }
}

/// The HTTP transport — tests substitute a fake [CoachTransport].
final coachTransportProvider = Provider<CoachTransport>(
  (ref) => DartIoCoachTransport(),
);

/// The OpenRouter client. Reads the key lazily on every call.
final coachClientProvider = Provider<OpenRouterCoachClient>(
  (ref) => OpenRouterCoachClient(
    readKey: () async => ref.read(coachApiKeyProvider).value,
    transport: ref.watch(coachTransportProvider),
  ),
);

/// The chat screen's period chip — independent of the Insights tab
/// selector, seeded from [CoachSettings.period] when the screen opens.
final coachPeriodProvider = StateProvider<InsightsPeriod>(
  (ref) => InsightsPeriod.week,
);

// ---------------------------------------------------------------------------
// Chat state (in memory only — no schema change, nothing persisted)
// ---------------------------------------------------------------------------

/// One bubble in the chat.
class CoachMessage {
  const CoachMessage({required this.isUser, required this.text});

  final bool isUser;
  final String text;
}

enum CoachChatStatus { idle, sending }

class CoachChatState {
  const CoachChatState({
    this.messages = const [],
    this.status = CoachChatStatus.idle,
    this.error,
    this.noticePending = false,
  });

  final List<CoachMessage> messages;
  final CoachChatStatus status;

  /// The last failure, cleared on the next send/clear. Kept so the UI can
  /// offer Retry without losing the typed question.
  final CoachException? error;

  /// True until the first-ever send marks the privacy notice as seen.
  final bool noticePending;

  CoachChatState copyWith({
    List<CoachMessage>? messages,
    CoachChatStatus? status,
    CoachException? error,
    bool clearError = false,
    bool? noticePending,
  }) => CoachChatState(
    messages: messages ?? this.messages,
    status: status ?? this.status,
    error: clearError ? null : (error ?? this.error),
    noticePending: noticePending ?? this.noticePending,
  );
}

/// Maximum turns of history sent with each request (spec: cap last 10).
const coachHistoryLimit = 10;

/// In-memory chat controller. History is never written to disk.
class CoachChat extends StateNotifier<CoachChatState> {
  CoachChat(this.ref) : super(const CoachChatState());

  final Ref ref;

  /// The text of the last failed user message, for Retry.
  String? _retryText;

  /// Whether the one-time privacy notice still needs to be marked seen
  /// after the next successful setup (persisted in coach settings).
  bool _noticeDirty = false;

  Future<void> send(String rawText) => _send(rawText, appendUser: true);

  /// Re-sends the last failed message without duplicating its bubble.
  Future<void> retry() {
    final text = _retryText;
    if (text == null) return Future.value();
    return _send(text, appendUser: false);
  }

  Future<void> _send(String rawText, {required bool appendUser}) async {
    final text = rawText.trim();
    if (text.isEmpty || state.status == CoachChatStatus.sending) return;

    _retryText = null;
    final period = ref.read(coachPeriodProvider);
    final messages = appendUser
        ? [...state.messages, CoachMessage(isUser: true, text: text)]
        : state.messages;
    state = state.copyWith(
      messages: messages,
      status: CoachChatStatus.sending,
      clearError: true,
    );

    try {
      final snapshot = await ref.read(
        insightsSnapshotForPeriodProvider(period).future,
      );
      final settings = await ref.read(coachSettingsProvider.future);
      final contextBlock = coachContext(snapshot);

      // History = everything before this request's user message, capped.
      // The last bubble is that user message on both the fresh-send and
      // retry paths, so it is always excluded from history.
      final prior = messages.isNotEmpty &&
              messages.last.isUser &&
              messages.last.text == text
          ? messages.sublist(0, messages.length - 1)
          : messages;
      final history = [
        for (final m in prior.length <= coachHistoryLimit
            ? prior
            : prior.sublist(prior.length - coachHistoryLimit))
          CoachTurn(role: m.isUser ? 'user' : 'assistant', text: m.text),
      ];

      final reply = await ref
          .read(coachClientProvider)
          .send(
            CoachRequest(
              systemPrompt: coachSystemPrompt,
              contextBlock: contextBlock,
              history: history,
              userMessage: text,
              model: settings.model,
            ),
          );

      state = state.copyWith(
        messages: [
          ...state.messages,
          CoachMessage(isUser: false, text: reply.text),
        ],
        status: CoachChatStatus.idle,
        noticePending: false,
      );
    } on CoachException catch (error) {
      _retryText = text;
      state = state.copyWith(
        status: CoachChatStatus.idle,
        error: error,
        noticePending: false,
      );
    } catch (_) {
      // Non-coach failure (platform channel, unexpected throw) — never
      // leave the chat stuck on "sending".
      _retryText = text;
      state = state.copyWith(
        status: CoachChatStatus.idle,
        error: const CoachExceptionGeneric(
          'Something went wrong — try again.',
          'unexpected',
        ),
        noticePending: false,
      );
    }
    // First send attempt done — the privacy notice has been shown once.
    await _markNoticeSeen();
  }

  /// Persists `noticeSeen` once, after the first send attempt completes
  /// (success or failure — the user has now been told once).
  Future<void> _markNoticeSeen() async {
    if (!_noticeDirty) return;
    _noticeDirty = false;
    try {
      final settings = await ref.read(coachSettingsProvider.future);
      if (settings.noticeSeen) return;
      await ref
          .read(coachSettingsProvider.notifier)
          .save(settings.copyWith(noticeSeen: true));
    } catch (_) {
      // Best effort — the notice may show once more next launch.
    }
  }

  void clear() {
    _retryText = null;
    state = const CoachChatState(noticePending: false);
  }

  /// Called once by the chat screen: shows the privacy notice until the
  /// first send marks it seen in settings.
  Future<void> initNotice() async {
    final settings = await ref.read(coachSettingsProvider.future);
    if (!settings.noticeSeen) {
      _noticeDirty = true;
      state = state.copyWith(noticePending: true);
    }
  }
}

final coachChatProvider =
    StateNotifierProvider<CoachChat, CoachChatState>(CoachChat.new);
