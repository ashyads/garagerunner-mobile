/// Where the app talks to. Same backend as the web portal.
///
/// Point a build elsewhere with
/// `--dart-define=API_BASE_URL=https://api.furrcrew.com`.
class ApiConfig {
  ApiConfig._();

  static const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://devapi.furrcrew.com',
  );
}
