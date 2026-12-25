import 'dart:io';
import 'dart:typed_data';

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

  test(
    'configures official HomeOS adaptive launcher icons and light/dark splash screens for Android and iOS',
    () {
      // Android color tokens
      final lightColors = File('android/app/src/main/res/values/colors.xml')
          .readAsStringSync();
      final darkColors =
          File('android/app/src/main/res/values-night/colors.xml')
              .readAsStringSync();
      expect(lightColors, contains('#F5F4EF'));
      expect(lightColors, contains('#181817'));
      expect(darkColors, contains('#151613'));
      expect(darkColors, contains('#F1F0E9'));

      // Adaptive + monochrome icon XML
      final adaptiveIcon = File(
        'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml',
      ).readAsStringSync();
      expect(adaptiveIcon, contains('<adaptive-icon'));
      expect(adaptiveIcon, contains('@color/ic_launcher_background'));
      expect(adaptiveIcon, contains('@drawable/ic_launcher_foreground'));
      expect(adaptiveIcon, contains('@drawable/ic_launcher_monochrome'));

      // Vector drawables
      for (final path in [
        'android/app/src/main/res/drawable/ic_launcher_foreground.xml',
        'android/app/src/main/res/drawable/ic_launcher_monochrome.xml',
        'android/app/src/main/res/drawable/splash_logo.xml',
      ]) {
        final content = File(path).readAsStringSync();
        expect(content, contains('<vector'), reason: path);
        expect(content, contains('viewportWidth="567"'), reason: path);
      }

      // Android 12+ Light/Dark splash themes
      for (final path in [
        'android/app/src/main/res/values-v31/styles.xml',
        'android/app/src/main/res/values-night-v31/styles.xml',
      ]) {
        final content = File(path).readAsStringSync();
        expect(content, contains('windowSplashScreenBackground'), reason: path);
        expect(
          content,
          contains('windowSplashScreenAnimatedIcon'),
          reason: path,
        );
      }

      // Pre-12 launch backgrounds
      for (final path in [
        'android/app/src/main/res/drawable/launch_background.xml',
        'android/app/src/main/res/drawable-v21/launch_background.xml',
      ]) {
        final content = File(path).readAsStringSync();
        expect(content, contains('@color/splash_background'), reason: path);
        expect(content, contains('@drawable/splash_logo'), reason: path);
      }

      // PNG dimensions check via PNG IHDR header
      void expectPngSize(String path, int expectedWidth, int expectedHeight) {
        final bytes = File(path).readAsBytesSync();
        expect(
          bytes.sublist(0, 8),
          [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
          reason: '$path is not a valid PNG',
        );
        final data = ByteData.sublistView(bytes);
        expect(data.getUint32(16), expectedWidth, reason: '$path width');
        expect(data.getUint32(20), expectedHeight, reason: '$path height');
      }

      expectPngSize('android/app/src/main/res/mipmap-mdpi/ic_launcher.png', 48, 48);
      expectPngSize('android/app/src/main/res/mipmap-hdpi/ic_launcher.png', 72, 72);
      expectPngSize('android/app/src/main/res/mipmap-xhdpi/ic_launcher.png', 96, 96);
      expectPngSize('android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png', 144, 144);
      expectPngSize('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png', 192, 192);
      expectPngSize('ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png', 1024, 1024);
      expectPngSize('ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@3x.png', 540, 540);
      expectPngSize('ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage-Dark@3x.png', 540, 540);
    },
  );

  test(
    'declares REQUEST_INSTALL_PACKAGES permission, dedicated AppUpdateFileProvider, and cache file paths XML for in-app APK updates',
    () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(
        manifest,
        contains('android.permission.REQUEST_INSTALL_PACKAGES'),
      );
      expect(manifest, contains('.AppUpdateFileProvider'));
      expect(manifest, contains(r'${applicationId}.update_fileprovider'));
      expect(manifest, contains('@xml/app_update_file_paths'));

      final pathsFile = File(
        'android/app/src/main/res/xml/app_update_file_paths.xml',
      );
      expect(pathsFile.existsSync(), isTrue);
      final pathsXml = pathsFile.readAsStringSync();
      expect(pathsXml, contains('<cache-path'));
      expect(pathsXml, contains('path="updates/"'));

      final providerFile = File(
        'android/app/src/main/kotlin/com/example/home_os_mobile/AppUpdateFileProvider.kt',
      );
      expect(providerFile.existsSync(), isTrue);
      expect(providerFile.readAsStringSync(), contains(': FileProvider()'));

      final mainActivity = File(
        'android/app/src/main/kotlin/com/example/home_os_mobile/MainActivity.kt',
      ).readAsStringSync();
      expect(mainActivity, contains('"getInstalledVersion"'));
      expect(mainActivity, contains('"getUpdateCacheDir"'));
      expect(mainActivity, contains('"canRequestPackageInstalls"'));
      expect(mainActivity, contains('"openUnknownSourcesSettings"'));
      expect(mainActivity, contains('"installApk"'));
    },
  );

  test(
    'declares Android boot-completed permission and scheduled notification receivers in AndroidManifest.xml',
    () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();

      expect(
        manifest,
        contains('android.permission.RECEIVE_BOOT_COMPLETED'),
      );
      expect(
        manifest,
        contains(
          'com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver',
        ),
      );
      expect(
        manifest,
        contains(
          'com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver',
        ),
      );
      expect(manifest, contains('android.intent.action.BOOT_COMPLETED'));
      expect(manifest, contains('android.intent.action.MY_PACKAGE_REPLACED'));
    },
  );

  test(
    'configures conditional Google Services plugin in Android Gradle, FCM default notification channel in AndroidManifest.xml, and gitignores google-services.json',
    () {
      final settingsGradle = File(
        'android/settings.gradle.kts',
      ).readAsStringSync();
      final appGradle = File(
        'android/app/build.gradle.kts',
      ).readAsStringSync();
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      final gitignore = File('.gitignore').readAsStringSync();

      expect(
        settingsGradle,
        contains('id("com.google.gms.google-services")'),
      );
      expect(settingsGradle, contains('apply false'));
      expect(appGradle, contains('file("google-services.json").exists()'));
      expect(
        appGradle,
        contains('apply(plugin = "com.google.gms.google-services")'),
      );
      expect(
        manifest,
        contains('com.google.firebase.messaging.default_notification_channel_id'),
      );
      expect(manifest, contains('homeos_alerts_high'));
      expect(gitignore, contains('android/app/google-services.json'));
    },
  );
}
