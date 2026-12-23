import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'configures conditional Android release keystore signing from key.properties with debug fallback and gitignores signing credentials',
    () {
      final gradleContent = File('android/app/build.gradle.kts')
          .readAsStringSync();
      final gitignoreContent = File('.gitignore').readAsStringSync();

      expect(gradleContent, contains('rootProject.file("key.properties")'));
      expect(gradleContent, contains('storeFile'));
      expect(gradleContent, contains('storePassword'));
      expect(gradleContent, contains('keyAlias'));
      expect(gradleContent, contains('keyPassword'));
      expect(gradleContent, contains('create("release")'));
      expect(gradleContent, contains('signingConfigs.getByName("release")'));
      expect(gradleContent, contains('signingConfigs.getByName("debug")'));
      expect(gradleContent, contains('compileSdk = 37'));
      expect(gradleContent, contains('isCoreLibraryDesugaringEnabled = true'));
      expect(gradleContent, contains('desugar_jdk_libs:2.1.4'));

      expect(gitignoreContent, contains('android/key.properties'));
      expect(gitignoreContent, contains('*.jks'));
      expect(gitignoreContent, contains('*.keystore'));
    },
  );

  test(
    'declares required production Android permissions, optional camera feature, deep link, and safe application attributes in main AndroidManifest.xml',
    () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();

      expect(manifest, contains('android.permission.INTERNET'));
      expect(manifest, contains('android.permission.ACCESS_NETWORK_STATE'));
      expect(manifest, contains('android.permission.CAMERA'));
      expect(manifest, contains('android.permission.POST_NOTIFICATIONS'));
      expect(manifest, contains('android.hardware.camera'));
      expect(manifest, contains('android:required="false"'));
      expect(manifest, contains('android:label="HomeOS"'));
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, contains('android:scheme="io.homeos.mobile"'));
      expect(manifest, contains('android:host="reset-password"'));
      expect(manifest, isNot(contains('READ_EXTERNAL_STORAGE')));
      expect(manifest, isNot(contains('WRITE_EXTERNAL_STORAGE')));
    },
  );
}
