import 'package:flutter/foundation.dart';

/// Runtime configuration. The API base URL is supplied at build time:
///
///   flutter run --dart-define=API_BASE_URL=https://api.example.com
///
/// Without it, sensible development defaults are used:
///   * Web / desktop / iOS simulator → http://localhost:5188
///   * Android emulator            → http://10.0.2.2:5188 (the host machine)
class AppConfig {
  AppConfig._();

  static const String _defined = String.fromEnvironment('API_BASE_URL');

  /// Web builds made with --dart-define=API_SAME_ORIGIN=true call the API on the page's own origin
  /// (the bundled server in tools/serve.js forwards /api to the backend). Used for the public link.
  static const bool _sameOrigin = bool.fromEnvironment('API_SAME_ORIGIN');

  /// Server chosen in the app (phone/desktop) and saved on the device; see ServerSettings.
  static String? serverOverride;

  /// A release app with no built-in address must be told which server to use.
  static bool get needsServer => !kIsWeb && kReleaseMode && _defined.isEmpty && serverOverride == null;

  static String get apiBaseUrl {
    if (kIsWeb && _sameOrigin) return Uri.base.origin;
    if (!kIsWeb && serverOverride != null) return serverOverride!;
    if (_defined.isNotEmpty) return _defined.endsWith('/') ? _defined.substring(0, _defined.length - 1) : _defined;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:5188';
    return 'http://localhost:5188';
  }

  static const String appName = 'HR Hiring';
  static const Duration requestTimeout = Duration(seconds: 30);
}
