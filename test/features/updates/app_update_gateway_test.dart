import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/updates/app_update_gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'parses and compares semantic versions and parses GitHub latest release with APK and optional sha256 assets while ignoring drafts, prereleases, and releases without APK',
    () {
      expect(SemanticVersion.tryParse('1.2.3')?.normalized, '1.2.3');
      expect(SemanticVersion.tryParse('v1.2.3')?.tag, 'v1.2.3');
      expect(SemanticVersion.tryParse('V2.0.1+14')?.normalized, '2.0.1');
      expect(SemanticVersion.tryParse(''), isNull);
      expect(SemanticVersion.tryParse('invalid'), isNull);
      expect(SemanticVersion.tryParse('1.2.0-rc.1'), isNull);
      expect(SemanticVersion.tryParse('1.2'), isNull);

      final v119 = SemanticVersion.tryParse('1.1.9')!;
      final v120 = SemanticVersion.tryParse('1.2.0')!;
      final v199 = SemanticVersion.tryParse('1.9.9')!;
      final v200 = SemanticVersion.tryParse('2.0.0')!;
      final v123 = SemanticVersion.tryParse('1.2.3')!;
      final v123b = SemanticVersion.tryParse('1.2.3+9')!;

      expect(v120 > v119, isTrue);
      expect(v200 > v199, isTrue);
      expect(v123 == v123b, isTrue);
      expect(v120 > v120, isFalse);

      final fullRelease = parseGitHubLatestRelease({
        'tag_name': 'v1.2.0',
        'draft': false,
        'prerelease': false,
        'body': 'Mejoras',
        'assets': [
          {
            'name': 'home-os-mobile-v1.2.0.apk',
            'browser_download_url':
                'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.2.0/home-os-mobile-v1.2.0.apk',
          },
          {
            'name': 'home-os-mobile-v1.2.0.apk.sha256',
            'browser_download_url':
                'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.2.0/home-os-mobile-v1.2.0.apk.sha256',
          },
        ],
      });

      expect(fullRelease, isNotNull);
      expect(fullRelease!.version, const SemanticVersion(1, 2, 0));
      expect(fullRelease.tagName, 'v1.2.0');
      expect(
        fullRelease.apkDownloadUrl,
        'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.2.0/home-os-mobile-v1.2.0.apk',
      );
      expect(
        fullRelease.sha256DownloadUrl,
        'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.2.0/home-os-mobile-v1.2.0.apk.sha256',
      );
      expect(fullRelease.releaseNotes, 'Mejoras');

      final apkOnlyRelease = parseGitHubLatestRelease({
        'tag_name': 'v1.3.0',
        'draft': false,
        'prerelease': false,
        'assets': [
          {
            'name': 'home-os-mobile-v1.3.0.apk',
            'browser_download_url':
                'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.3.0/home-os-mobile-v1.3.0.apk',
          },
        ],
      });
      expect(apkOnlyRelease, isNotNull);
      expect(apkOnlyRelease!.sha256DownloadUrl, isNull);

      expect(
        parseGitHubLatestRelease({
          'tag_name': 'v1.4.0',
          'draft': true,
          'prerelease': false,
          'assets': [
            {
              'name': 'home-os-mobile-v1.4.0.apk',
              'browser_download_url':
                  'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.4.0/home-os-mobile-v1.4.0.apk',
            },
          ],
        }),
        isNull,
      );

      expect(
        parseGitHubLatestRelease({
          'tag_name': 'v1.4.0',
          'draft': false,
          'prerelease': true,
          'assets': [
            {
              'name': 'home-os-mobile-v1.4.0.apk',
              'browser_download_url':
                  'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.4.0/home-os-mobile-v1.4.0.apk',
            },
          ],
        }),
        isNull,
      );

      expect(
        parseGitHubLatestRelease({
          'tag_name': 'v1.4.0',
          'draft': false,
          'prerelease': false,
          'assets': [
            {
              'name': 'notes.txt',
              'browser_download_url':
                  'https://github.com/MTDEV2312/Home-OS-mobile/releases/download/v1.4.0/notes.txt',
            },
          ],
        }),
        isNull,
      );

      expect(
        parseGitHubLatestRelease({
          'tag_name': 'v1.4.0',
          'draft': false,
          'prerelease': false,
          'assets': [
            {
              'name': 'home-os-mobile-v1.4.0.apk',
              'browser_download_url': 'http://insecure.example/app.apk',
            },
          ],
        }),
        isNull,
      );
    },
  );

  test(
    'persists dismissed version in SharedPreferences store and reads installed version via Android MethodChannel',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SharedPreferencesAppUpdateStore(prefs);

      expect(store.getDismissedVersion(), isNull);
      await store.setDismissedVersion('1.2.0');
      expect(store.getDismissedVersion(), '1.2.0');

      const channel = MethodChannel(appUpdateMethodChannelName);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var channelCalls = 0;
      var shouldThrow = false;

      messenger.setMockMethodCallHandler(channel, (call) async {
        channelCalls++;
        if (shouldThrow) {
          throw PlatformException(code: 'unavailable');
        }
        if (call.method == 'getInstalledVersion') {
          return '1.1.0';
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final androidGateway = GitHubAndroidUpdateGateway(
        isAndroidOverride: true,
      );
      expect(await androidGateway.getInstalledVersion(), '1.1.0');
      expect(channelCalls, 1);

      final nonAndroidGateway = GitHubAndroidUpdateGateway(
        isAndroidOverride: false,
      );
      expect(await nonAndroidGateway.getInstalledVersion(), isNull);
      expect(channelCalls, 1);

      shouldThrow = true;
      expect(await androidGateway.getInstalledVersion(), isNull);
      expect(channelCalls, 2);
    },
  );
}
