class AppConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:9000',
  );
  static const appVersion = '0.1.0';
  static const consentVersion = 'beta-privacy-v1';
  static const maxRecordingSeconds = 30;
  static const minRecordingMilliseconds = 800;
}
