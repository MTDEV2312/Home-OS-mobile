import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/config/env_config.dart';

void main() {
  group('EnvConfig', () {
    test('returns false and throws StateError when values are empty', () {
      expect(
        EnvConfig.isConfiguredValues(url: '', publishableKey: ''),
        isFalse,
      );

      expect(
        () => EnvConfig.validate(url: '', publishableKey: ''),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('SUPABASE_URL'),
              contains('SUPABASE_PUBLISHABLE_KEY'),
              contains('--dart-define-from-file=env.json'),
            ),
          ),
        ),
      );
    });

    test('returns false and throws StateError when values are placeholders', () {
      expect(
        EnvConfig.isConfiguredValues(
          url: 'your_supabase_project_url_here',
          publishableKey: 'your_supabase_publishable_key_here',
        ),
        isFalse,
      );

      expect(
        () => EnvConfig.validate(
          url: 'your_supabase_project_url_here',
          publishableKey: 'your_supabase_publishable_key_here',
        ),
        throwsStateError,
      );
    });

    test('returns true and does not throw when valid values are provided', () {
      expect(
        EnvConfig.isConfiguredValues(
          url: 'test_project_endpoint',
          publishableKey: 'test_publishable_token',
        ),
        isTrue,
      );

      expect(
        () => EnvConfig.validate(
          url: 'test_project_endpoint',
          publishableKey: 'test_publishable_token',
        ),
        returnsNormally,
      );
    });
  });
}
