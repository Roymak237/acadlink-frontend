import 'package:flutter/foundation.dart';

/// Where the FastAPI backend lives.
///
/// Override at build/run time:
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000
///
/// On Android without an explicit override, requests try `127.0.0.1:8000`
/// first (works on a USB phone or emulator after `adb reverse tcp:8000 tcp:8000`)
/// and fall back to the Android emulator's host alias `10.0.2.2:8000`.
class AppConfig {
  static const String _fromEnv = String.fromEnvironment('API_BASE_URL');

  static List<String> get apiBaseUrls {
    if (_fromEnv.isNotEmpty) {
      return [_fromEnv.replaceAll(RegExp(r'/+$'), '')];
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return const ['http://127.0.0.1:8000', 'http://10.0.2.2:8000'];
    }
    return const ['http://localhost:8000'];
  }

  static String get apiBaseUrl => apiBaseUrls.first;
}
