import 'package:orbit/features/coach/data/coach_client.dart';
import 'package:orbit/features/coach/data/coach_key_store.dart';

/// In-memory stand-in for flutter_secure_storage (the real one needs
/// platform channels). Used by both the store tests and the widget tests.
class FakeCoachKeyStore implements CoachKeyStore {
  String? value;

  @override
  Future<String?> readKey() async => value;

  @override
  Future<void> writeKey(String key) async => value = key;

  @override
  Future<void> deleteKey() async => value = null;
}

class RecordedPost {
  RecordedPost(this.uri, this.headers, this.body);
  final Uri uri;
  final Map<String, String> headers;
  final String body;
}

class RecordedGet {
  RecordedGet(this.uri, this.headers);
  final Uri uri;
  final Map<String, String> headers;
}

/// Records every call and replays queued responses/exceptions (FIFO).
/// An [Exception] in a queue is thrown instead of returned.
class FakeCoachTransport implements CoachTransport {
  final posts = <RecordedPost>[];
  final gets = <RecordedGet>[];
  final postQueue = <Object>[];
  final getQueue = <Object>[];

  @override
  Future<CoachHttpResponse> post(
    Uri uri, {
    required Map<String, String> headers,
    required String body,
  }) async {
    posts.add(RecordedPost(uri, headers, body));
    return _next(postQueue);
  }

  @override
  Future<CoachHttpResponse> get(
    Uri uri, {
    required Map<String, String> headers,
  }) async {
    gets.add(RecordedGet(uri, headers));
    return _next(getQueue);
  }

  CoachHttpResponse _next(List<Object> queue) {
    if (queue.isEmpty) {
      return const CoachHttpResponse(
        statusCode: 200,
        body: '{"choices":[{"message":{"content":"ok"}}]}',
      );
    }
    final next = queue.removeAt(0);
    if (next is Exception) throw next;
    return next as CoachHttpResponse;
  }
}

CoachHttpResponse coachJsonResponse(int status, [String body = '{}']) =>
    CoachHttpResponse(statusCode: status, body: body);
