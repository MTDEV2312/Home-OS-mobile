import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'defines GitHub Actions release workflow with loop guard, analyze and test gate, API 37 Android APK build with secret Supabase defines, conditional keystore decode, and GitHub Release publication with APK and SHA-256',
    () {
      final workflowFile = File('.github/workflows/release-apk.yml');
      expect(workflowFile.existsSync(), isTrue);
      final workflow = workflowFile.readAsStringSync();

      // Triggers and manual bump choices
      expect(workflow, contains('push:'));
      expect(workflow, contains('- main'));
      expect(workflow, contains('workflow_dispatch:'));
      expect(workflow, contains('- auto'));
      expect(workflow, contains('- patch'));
      expect(workflow, contains('- minor'));
      expect(workflow, contains('- major'));

      // Loop guard, permissions, and concurrency
      expect(workflow, contains('chore(release):'));
      expect(workflow, contains('[skip ci]'));
      expect(workflow, contains('permissions:'));
      expect(workflow, contains('contents: write'));
      expect(workflow, contains('environment: Production'));
      expect(workflow, contains('concurrency:'));
      expect(workflow, contains('cancel-in-progress: false'));

      // Provisioning: Java 17, Flutter 3.50.1 stable, Android SDK API 37
      expect(workflow, contains("java-version: '17'"));
      expect(workflow, contains("flutter-version: '3.50.1'"));
      expect(workflow, contains("channel: 'stable'"));
      expect(workflow, contains('platforms;android-37.0'));
      expect(workflow, isNot(contains("packages: 'tools")));

      // Version bump CLI
      expect(workflow, contains('dart run tool/release_version.dart'));
      expect(workflow, contains('--write'));
      expect(workflow, contains('--github-output'));

      // Analyze and test gate strictly BEFORE release build
      final analyzeIndex = workflow.indexOf('flutter analyze');
      final testIndex = workflow.indexOf('flutter test');
      final buildIndex = workflow.indexOf('flutter build apk --release');
      expect(analyzeIndex, greaterThan(-1));
      expect(testIndex, greaterThan(analyzeIndex));
      expect(buildIndex, greaterThan(testIndex));

      // Secret-injected Supabase defines only (no hardcoded project values)
      expect(workflow, contains('secrets.SUPABASE_URL'));
      expect(workflow, contains('secrets.SUPABASE_PUBLISHABLE_KEY'));
      expect(workflow, isNot(contains('.supabase.co')));
      expect(workflow, isNot(contains('sb_publishable_')));

      // Conditional Android keystore decoding & guaranteed cleanup
      expect(workflow, contains('secrets.ANDROID_KEYSTORE_BASE64'));
      expect(workflow, contains('secrets.ANDROID_KEYSTORE_PASSWORD'));
      expect(workflow, contains('secrets.ANDROID_KEY_ALIAS'));
      expect(workflow, contains('secrets.ANDROID_KEY_PASSWORD'));
      expect(workflow, contains(r'$RUNNER_TEMP/upload-keystore.jks'));
      expect(workflow, contains('android/key.properties'));
      expect(workflow, contains('if: always()'));

      // Commit/tag/push + SHA-256 + GitHub Release
      expect(workflow, contains('--follow-tags'));
      expect(workflow, contains('sha256sum'));
      expect(workflow, contains('gh release create'));
      expect(workflow, contains('--generate-notes'));
      expect(workflow, contains('.sha256'));

      // Maintainer docs in README.md
      final readme = File('README.md').readAsStringSync();
      expect(readme, contains('SUPABASE_URL'));
      expect(readme, contains('SUPABASE_PUBLISHABLE_KEY'));
      expect(readme, contains('ANDROID_KEYSTORE_BASE64'));
      expect(readme, contains('ANDROID_KEYSTORE_PASSWORD'));
      expect(readme, contains('ANDROID_KEY_ALIAS'));
      expect(readme, contains('ANDROID_KEY_PASSWORD'));
      expect(readme, contains('workflow_dispatch'));
      expect(readme, contains('Release APK'));
      expect(readme, contains('Production'));
    },
  );
}
