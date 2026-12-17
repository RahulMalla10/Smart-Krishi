import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    required this.enableAnalytics,
    required this.enableCrashReporting,
  });

  final String apiBaseUrl;
  final bool enableAnalytics;
  final bool enableCrashReporting;

  static Future<AppConfig> load() async {
    await dotenv.load(fileName: '.env.client');

    const compileTimeApiUrl = String.fromEnvironment('API_BASE_URL');
    final configuredApiUrl = compileTimeApiUrl.isNotEmpty
        ? compileTimeApiUrl
        : dotenv.env['API_BASE_URL'];

    return AppConfig(
      apiBaseUrl: configuredApiUrl?.isNotEmpty == true
          ? configuredApiUrl!
          : _defaultApiBaseUrl,
      enableAnalytics: dotenv.env['ENABLE_ANALYTICS'] == 'true',
      enableCrashReporting: dotenv.env['ENABLE_CRASH_REPORTING'] == 'true',
    );
  }

  static String get _defaultApiBaseUrl {
    if (kIsWeb) return 'http://127.0.0.1:8000';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'http://10.0.2.2:8000',
      _ => 'http://127.0.0.1:8000',
    };
  }
}
