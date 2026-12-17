/// Compile-time environment configuration passed via `--dart-define-from-file`.
class EnvConfig {
  const EnvConfig._();

  static const String _urlPlaceholder = 'your_supabase_project_url_here';
  static const String _keyPlaceholder = 'your_supabase_publishable_key_here';

  /// Supabase project URL injected at compile time.
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// Supabase publishable client key injected at compile time.
  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// Returns `true` when [url] and [publishableKey] are present and non-placeholder.
  static bool isConfiguredValues({
    required String url,
    required String publishableKey,
  }) {
    final trimmedUrl = url.trim();
    final trimmedKey = publishableKey.trim();

    return trimmedUrl.isNotEmpty &&
        trimmedUrl != _urlPlaceholder &&
        trimmedKey.isNotEmpty &&
        trimmedKey != _keyPlaceholder;
  }

  /// Whether compile-time Supabase environment variables are configured.
  static bool get isConfigured => isConfiguredValues(
        url: supabaseUrl,
        publishableKey: supabasePublishableKey,
      );

  /// Validates that required Supabase environment values are provided.
  static void validate({
    String url = supabaseUrl,
    String publishableKey = supabasePublishableKey,
  }) {
    final missing = <String>[];
    final trimmedUrl = url.trim();
    final trimmedKey = publishableKey.trim();

    if (trimmedUrl.isEmpty || trimmedUrl == _urlPlaceholder) {
      missing.add('SUPABASE_URL');
    }
    if (trimmedKey.isEmpty || trimmedKey == _keyPlaceholder) {
      missing.add('SUPABASE_PUBLISHABLE_KEY');
    }

    if (missing.isNotEmpty) {
      throw StateError(
        'Missing required environment variables: ${missing.join(', ')}. '
        'Run with --dart-define-from-file=env.json.',
      );
    }
  }
}
