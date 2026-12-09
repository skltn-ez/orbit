import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens [url] in the phone browser. Returns false when the URL is not
/// allowed or the platform refuses it. Never throws.
///
/// Only URLs under the Orbit GitHub repository are allowed — the check
/// runs here and again in Kotlin, so a bad link can open nothing.
class UrlOpener {
  const UrlOpener();

  static const MethodChannel _channel = MethodChannel('orbit/open_url');
  static const String _allowedPrefix = 'https://github.com/skltn-ez/orbit/';

  /// True when [url] starts with the allowed Orbit GitHub prefix.
  static bool isAllowed(String url) => url.startsWith(_allowedPrefix);

  /// Opens [url] in the browser through the platform channel.
  Future<bool> open(String url) async {
    if (!isAllowed(url)) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('open', url);
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// The app-wide URL opener. Tests override this with a fake.
final urlOpenerProvider = Provider<UrlOpener>((ref) => const UrlOpener());
