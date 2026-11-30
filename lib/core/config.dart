/// Portal configuration from `--dart-define-from-file=env/<env>.json`. No defaults.
class AppConfig {
  const AppConfig({required this.appEnv, required this.apiBaseUrl});

  factory AppConfig.fromEnvironment() {
    const appEnv = String.fromEnvironment('APP_ENV');
    const apiBaseUrl = String.fromEnvironment('API_BASE_URL');
    final missing = [if (appEnv.isEmpty) 'APP_ENV', if (apiBaseUrl.isEmpty) 'API_BASE_URL'];
    if (missing.isNotEmpty) {
      throw StateError('Missing config: ${missing.join(', ')}. Run with --dart-define-from-file=env/dev.json');
    }
    return const AppConfig(appEnv: appEnv, apiBaseUrl: apiBaseUrl);
  }

  final String appEnv;

  /// Server root without `/api/v1`.
  final String apiBaseUrl;
}
