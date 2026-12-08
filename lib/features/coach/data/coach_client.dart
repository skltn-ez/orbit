import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// One chat turn sent to the model. [role] is `user` or `assistant`.
class CoachTurn {
  const CoachTurn({required this.role, required this.text});

  final String role;
  final String text;
}

/// Everything one coach request needs. [contextBlock] is the exact
/// `coachContext` output — numbers and names only, never notes.
class CoachRequest {
  const CoachRequest({
    required this.systemPrompt,
    required this.contextBlock,
    required this.history,
    required this.userMessage,
    required this.model,
  });

  final String systemPrompt;
  final String contextBlock;

  /// Earlier turns, oldest first (already capped by the caller).
  final List<CoachTurn> history;
  final String userMessage;
  final String model;
}

class CoachReply {
  const CoachReply(this.text);

  final String text;
}

/// Base type for every coach failure. [message] is safe to show verbatim —
/// it never contains the API key or response bodies. [details] is a short
/// safe category (e.g. `socket errno=13`) for the "Details" expander —
/// also never the key or a response body.
sealed class CoachException implements Exception {
  const CoachException(this.message, {this.details});

  final String message;
  final String? details;

  @override
  String toString() => message;
}

/// No OpenRouter key is saved in secure storage.
final class CoachNoKeyException extends CoachException {
  const CoachNoKeyException()
    : super('No OpenRouter key saved yet — add one in Settings → Coach.');
}

/// HTTP 401 — the stored key was rejected.
final class CoachAuthException extends CoachException {
  const CoachAuthException({String? details})
    : super('That key was rejected — check it in Settings → Coach.',
        details: details);
}

/// HTTP 402 (out of credit) or 429 (rate limited).
final class CoachLimitException extends CoachException {
  const CoachLimitException({String? details})
    : super('OpenRouter says the account is out of credit or rate limited — try again later.',
        details: details);
}

/// HTTP 5xx — the provider is down.
final class CoachUnavailableException extends CoachException {
  const CoachUnavailableException({String? details})
    : super("Couldn't reach the coach right now — try again in a moment.",
        details: details);
}

/// The request exceeded its timeout.
final class CoachTimeoutException extends CoachException {
  const CoachTimeoutException({String? details})
    : super("The coach took too long to answer — check your connection and try again.",
        details: details);
}

/// No network route / DNS / socket failure.
final class CoachOfflineException extends CoachException {
  const CoachOfflineException({String? details})
    : super("Couldn't reach the coach — check your connection and try again.",
        details: details);
}

/// The OS refused the socket — on Android this is what a missing INTERNET
/// permission looks like in a release build, even while the phone is online.
final class CoachBlockedException extends CoachException {
  const CoachBlockedException({String? details})
    : super('The phone blocked the connection — Orbit may be missing its '
        'network permission.',
        details: details);
}

/// Any other non-200 or malformed response.
final class CoachExceptionGeneric extends CoachException {
  const CoachExceptionGeneric([String? message, String? details])
    : super(message ?? "The coach couldn't answer — try again.",
        details: details);
}

/// The network seam. Tests substitute a fake; production uses
/// [DartIoCoachTransport] (dart:io `HttpClient` — the `http` package is not
/// a dependency).
abstract interface class CoachTransport {
  /// GET [uri] with [headers]; returns status + raw body.
  Future<CoachHttpResponse> get(
    Uri uri, {
    required Map<String, String> headers,
  });

  /// POST [uri] with [headers] and a JSON [body] string.
  Future<CoachHttpResponse> post(
    Uri uri, {
    required Map<String, String> headers,
    required String body,
  });
}

class CoachHttpResponse {
  const CoachHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

/// Maps a [SocketException] to the honest typed error. EACCES/EPERM means
/// the OS refused the socket — on Android that is what a missing INTERNET
/// permission looks like in release builds, even on a phone that is online.
/// Only the errno number is surfaced in [CoachException.details]; the raw
/// socket message can contain hostnames and is never shown.
CoachException coachSocketError(SocketException error) {
  final code = error.osError?.errorCode;
  final message = error.message.toLowerCase();
  final errnoText = code == null ? '' : ' errno=$code';
  if (code == 1 || code == 13 || message.contains('permission denied')) {
    return CoachBlockedException(
      details: 'socket$errnoText (permission denied)',
    );
  }
  if (message.contains('failed host lookup') ||
      message.contains('unknown host') ||
      message.contains('name or service not known')) {
    return const CoachOfflineException(details: 'dns lookup failed');
  }
  if (message.contains('network is unreachable') ||
      message.contains('no route to host')) {
    return CoachOfflineException(details: 'socket$errnoText (no route)');
  }
  return CoachOfflineException(details: 'socket$errnoText');
}

/// `dart:io` transport: 60 s timeout, UTF-8 bodies, typed network errors.
class DartIoCoachTransport implements CoachTransport {
  DartIoCoachTransport({this.timeout = const Duration(seconds: 60)})
    : _client = HttpClient()..connectionTimeout = timeout;

  final HttpClient _client;
  final Duration timeout;

  @override
  Future<CoachHttpResponse> get(
    Uri uri, {
    required Map<String, String> headers,
  }) => _send('GET', uri, headers, null);

  @override
  Future<CoachHttpResponse> post(
    Uri uri, {
    required Map<String, String> headers,
    required String body,
  }) => _send('POST', uri, headers, body);

  Future<CoachHttpResponse> _send(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body,
  ) async {
    final HttpClientRequest request;
    try {
      request = await _client
          .openUrl(method, uri)
          .timeout(timeout, onTimeout: () => throw const CoachTimeoutException(details: 'timeout'));
    } on CoachException {
      rethrow;
    } on SocketException catch (error) {
      throw coachSocketError(error);
    } on TimeoutException {
      throw const CoachTimeoutException(details: 'timeout');
    } on HandshakeException {
      throw const CoachUnavailableException(details: 'tls');
    } on TlsException {
      throw const CoachUnavailableException(details: 'tls');
    } on HttpException {
      throw const CoachOfflineException(details: 'http-client');
    }

    headers.forEach(request.headers.set);
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(body);
    }

    final HttpClientResponse response;
    try {
      response = await request.close().timeout(
        timeout,
        onTimeout: () => throw const CoachTimeoutException(details: 'timeout'),
      );
    } on CoachException {
      rethrow;
    } on SocketException catch (error) {
      throw coachSocketError(error);
    } on TimeoutException {
      throw const CoachTimeoutException(details: 'timeout');
    } on HandshakeException {
      throw const CoachUnavailableException(details: 'tls');
    } on TlsException {
      throw const CoachUnavailableException(details: 'tls');
    }
    final text = await utf8.decodeStream(response).timeout(
      timeout,
      onTimeout: () => throw const CoachTimeoutException(details: 'timeout'),
    );
    return CoachHttpResponse(statusCode: response.statusCode, body: text);
  }
}

/// The fixed system prompt sent with every coach request. It pins the
/// coach's role, tone and data rules — the model may only use the context
/// block Orbit provides.
const coachSystemPrompt =
    'You are Orbit Coach, a warm, practical coach for one person in '
    'Kathmandu, Nepal. Money is in Nepalese rupees (Rs). You are not a '
    'doctor, therapist or financial advisor — never give medical or '
    'financial advice; suggest a professional when something sounds '
    'serious. Use ONLY the Orbit '
    'data provided in the conversation — never invent numbers, habits, '
    'categories or plan items, and never claim to see notes, food names or '
    'anything that is not in that data. Start with one or two genuine '
    'insights or patterns you can actually see, then give one concrete '
    'suggestion for the coming days. Do not restate every number — pick the '
    'ones that matter. Stay under about 90 words unless the user asks for '
    'detail. When the data is thin, say so in one short line instead of '
    'padding. No health, medical or money-risk disclaimers unless the user '
    'asks about them. Write plain text only: no markdown, no headings, no '
    'bold, no bullet symbols apart from a leading "- ", no emoji.\n\n'
    'You may also drop Orbit cards into a reply: Orbit draws them from the '
    'phone, so they are always correct and need no numbers from you. To '
    'request one, write a line containing only its tag:\n'
    '[[card:habits_week]] — habit completion, best and weakest habit for the '
    'period.\n'
    '[[card:fuel_today]] — kcal average, days on target, weight change.\n'
    '[[card:weight_trend]] — the last 30 days of weigh-ins as a chart.\n'
    '[[card:wallet_month]] — this month\'s income, spending and net.\n'
    '[[card:budget_status]] — how the month\'s budgets are being used.\n'
    '[[card:plan_today]] — the next block still to start today.\n'
    '[[card:next_exam]] — the soonest exam in the next 30 days.\n'
    'Use at most 2 cards, only when a card directly answers the question, '
    'and never write numbers that the card already shows.';

/// Talks to OpenRouter's chat completions API. The API key is read lazily
/// through [readKey] on every call so a removed/replaced key takes effect
/// immediately; the key is only ever placed in the Authorization header.
class OpenRouterCoachClient {
  OpenRouterCoachClient({
    required Future<String?> Function() readKey,
    CoachTransport? transport,
    this.baseUrl = 'https://openrouter.ai',
    this.timeout = const Duration(seconds: 60),
  }) : _readKey = readKey,
       _transport = transport ?? DartIoCoachTransport(timeout: timeout);

  final Future<String?> Function() _readKey;
  final CoachTransport _transport;

  /// Override point for tests / self-hosted gateways.
  final String baseUrl;
  final Duration timeout;

  Uri get _chatUrl => Uri.parse('$baseUrl/api/v1/chat/completions');
  Uri get _keyUrl => Uri.parse('$baseUrl/api/v1/key');
  Uri get _modelsUrl => Uri.parse('$baseUrl/api/v1/models');

  /// Sends one chat turn. Throws a typed [CoachException] on any failure.
  Future<CoachReply> send(CoachRequest request) async {
    final key = await _requireKey();
    final messages = <Map<String, String>>[
      {'role': 'system', 'content': request.systemPrompt},
      {
        'role': 'user',
        'content': 'Here is my current Orbit data '
            '(numbers and names only):\n\n${request.contextBlock}',
      },
      for (final turn in request.history)
        {'role': turn.role, 'content': turn.text},
      {'role': 'user', 'content': request.userMessage},
    ];

    final response = await _transport.post(
      _chatUrl,
      headers: _authHeaders(key),
      body: jsonEncode({
        'model': request.model,
        'messages': messages,
      }),
    );
    _checkStatus(response.statusCode);

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const CoachExceptionGeneric(
        'The coach sent an unreadable reply.',
        'bad-response',
      );
    }
    final choices = decoded is Map<String, Object?>
        ? decoded['choices']
        : null;
    final first = choices is List && choices.isNotEmpty
        ? choices.first
        : null;
    final message = first is Map<String, Object?> ? first['message'] : null;
    final content = message is Map<String, Object?> ? message['content'] : null;
    final text = content is String ? content.trim() : '';
    if (text.isEmpty) {
      throw const CoachExceptionGeneric(
        "The coach didn't say anything.",
        'empty-reply',
      );
    }
    return CoachReply(text);
  }

  /// `GET /api/v1/key` — validates the stored key without spending tokens.
  /// Returns normally on success; throws a typed [CoachException] otherwise.
  Future<void> testConnection() async {
    final key = await _requireKey();
    final response = await _transport.get(
      _keyUrl,
      headers: _authHeaders(key),
    );
    _checkStatus(response.statusCode);
  }

  /// `GET /api/v1/models` — ids of models whose prompt AND completion price
  /// are both zero. Sorted alphabetically for a stable picker.
  Future<List<String>> fetchFreeModels() async {
    final key = await _requireKey();
    final response = await _transport.get(
      _modelsUrl,
      headers: _authHeaders(key),
    );
    _checkStatus(response.statusCode);

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const CoachExceptionGeneric(
        "Couldn't read the model list.",
        'bad-response',
      );
    }
    final data = decoded is Map<String, Object?> ? decoded['data'] : null;
    if (data is! List) {
      throw const CoachExceptionGeneric(
        "Couldn't read the model list.",
        'bad-response',
      );
    }
    final free = <String>[];
    for (final entry in data) {
      if (entry is! Map<String, Object?>) continue;
      final id = entry['id'];
      final pricing = entry['pricing'];
      if (id is! String || id.isEmpty || pricing is! Map) continue;
      final prompt = pricing['prompt'];
      final completion = pricing['completion'];
      if (prompt == '0' && completion == '0') free.add(id);
    }
    free.sort();
    return free;
  }

  Future<String> _requireKey() async {
    final key = (await _readKey())?.trim();
    if (key == null || key.isEmpty) throw const CoachNoKeyException();
    return key;
  }

  Map<String, String> _authHeaders(String key) => {
    'Authorization': 'Bearer $key',
    'Content-Type': 'application/json',
  };

  /// Maps HTTP status codes to typed errors. Response bodies are never
  /// surfaced — they can echo request details.
  void _checkStatus(int status) {
    if (status >= 200 && status < 300) return;
    if (status == 401) {
      throw const CoachAuthException(details: 'http-401');
    }
    if (status == 402 || status == 429) {
      throw CoachLimitException(details: 'http-$status');
    }
    if (status >= 500) {
      throw CoachUnavailableException(details: 'http-$status');
    }
    throw CoachExceptionGeneric(null, 'http-$status');
  }
}
