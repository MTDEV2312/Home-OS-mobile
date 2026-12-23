import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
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

  test(
    'parses sha256sum checksums, downloads APK with progress, verifies SHA-256 integrity, and deletes tampered APK on mismatch',
    () async {
      final apkBytes = utf8.encode('fake-apk-binary-content-for-test');
      final expectedHex = sha256.convert(apkBytes).toString();
      final wrongHex = '0' * 64;

      expect(
        parseSha256Checksum('$expectedHex  home-os-mobile-v1.2.0.apk\n'),
        expectedHex,
      );
      expect(parseSha256Checksum(expectedHex.toUpperCase()), expectedHex);
      expect(parseSha256Checksum(''), isNull);
      expect(parseSha256Checksum('not-a-checksum'), isNull);
      expect(parseSha256Checksum('abcd1234'), isNull);

      final tempDir = Directory.systemTemp.createTempSync('homeos_update_test_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final validRelease = AppReleaseInfo(
        version: const SemanticVersion(1, 2, 0),
        tagName: 'v1.2.0',
        apkDownloadUrl: 'https://example.invalid/releases/v1.2.0/app.apk',
        sha256DownloadUrl:
            'https://example.invalid/releases/v1.2.0/app.apk.sha256',
      );
      final tamperedRelease = AppReleaseInfo(
        version: const SemanticVersion(1, 2, 1),
        tagName: 'v1.2.1',
        apkDownloadUrl: 'https://example.invalid/releases/v1.2.1/app.apk',
        sha256DownloadUrl:
            'https://example.invalid/releases/v1.2.1/app.apk.sha256',
      );

      final gateway = GitHubAndroidUpdateGateway(
        isAndroidOverride: true,
        cacheDirectoryProvider: () async => tempDir,
        httpClientFactory: () => _FakeHttpClient((uri) {
          if (uri.path.endsWith('v1.2.0/app.apk')) {
            final mid = apkBytes.length ~/ 2;
            return _FakeHttpResponse(
              statusCode: HttpStatus.ok,
              chunks: [apkBytes.sublist(0, mid), apkBytes.sublist(mid)],
              contentLength: apkBytes.length,
            );
          }
          if (uri.path.endsWith('v1.2.0/app.apk.sha256')) {
            final body = utf8.encode('$expectedHex  home-os-mobile-v1.2.0.apk');
            return _FakeHttpResponse(
              statusCode: HttpStatus.ok,
              chunks: [body],
              contentLength: body.length,
            );
          }
          if (uri.path.endsWith('v1.2.1/app.apk')) {
            return _FakeHttpResponse(
              statusCode: HttpStatus.ok,
              chunks: [apkBytes],
              contentLength: apkBytes.length,
            );
          }
          if (uri.path.endsWith('v1.2.1/app.apk.sha256')) {
            final body = utf8.encode('$wrongHex  home-os-mobile-v1.2.1.apk');
            return _FakeHttpResponse(
              statusCode: HttpStatus.ok,
              chunks: [body],
              contentLength: body.length,
            );
          }
          return _FakeHttpResponse(
            statusCode: HttpStatus.notFound,
            chunks: const [],
            contentLength: 0,
          );
        }),
      );

      final progress = <double?>[];
      final verifiedPath = await gateway.downloadAndVerifyApk(
        release: validRelease,
        onProgress: progress.add,
      );
      final verifiedFile = File(verifiedPath);
      expect(verifiedFile.existsSync(), isTrue);
      expect(verifiedFile.readAsBytesSync(), apkBytes);
      expect(progress, isNotEmpty);
      expect(progress.first, greaterThan(0));
      expect(progress.first, lessThan(1));
      expect(progress.last, 1.0);

      await expectLater(
        () => gateway.downloadAndVerifyApk(release: tamperedRelease),
        throwsA(
          isA<AppUpdateFailure>().having(
            (e) => e.message,
            'message',
            contains('verificación de seguridad'),
          ),
        ),
      );
      final tamperedFile = File(
        '${tempDir.path}${Platform.pathSeparator}home-os-mobile-v1.2.1.apk',
      );
      expect(tamperedFile.existsSync(), isFalse);
    },
  );

  test(
    'checks unknown-sources permission, opens permission settings, and launches Android APK installer via MethodChannel',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel(appUpdateMethodChannelName);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      var canInstallResult = true;
      var throwOnPermission = false;
      var openSettingsCalls = 0;
      var throwOnInstall = false;
      var channelCalls = 0;
      String? installedPath;

      messenger.setMockMethodCallHandler(channel, (call) async {
        channelCalls++;
        switch (call.method) {
          case 'canRequestPackageInstalls':
            if (throwOnPermission) {
              throw PlatformException(code: 'unavailable');
            }
            return canInstallResult;
          case 'openUnknownSourcesSettings':
            openSettingsCalls++;
            return null;
          case 'installApk':
            if (throwOnInstall) {
              throw PlatformException(code: 'install_failed');
            }
            installedPath = (call.arguments as Map)['filePath'] as String?;
            return null;
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final androidGateway = GitHubAndroidUpdateGateway(
        isAndroidOverride: true,
      );
      final nonAndroidGateway = GitHubAndroidUpdateGateway(
        isAndroidOverride: false,
      );

      expect(await nonAndroidGateway.canRequestPackageInstalls(), isFalse);
      expect(channelCalls, 0);

      expect(await androidGateway.canRequestPackageInstalls(), isTrue);
      canInstallResult = false;
      expect(await androidGateway.canRequestPackageInstalls(), isFalse);
      throwOnPermission = true;
      expect(await androidGateway.canRequestPackageInstalls(), isFalse);

      await androidGateway.openUnknownSourcesSettings();
      expect(openSettingsCalls, 1);

      await androidGateway.installApk('/cache/updates/home-os-mobile-v1.2.0.apk');
      expect(installedPath, '/cache/updates/home-os-mobile-v1.2.0.apk');

      throwOnInstall = true;
      await expectLater(
        () => androidGateway.installApk('/cache/updates/bad.apk'),
        throwsA(isA<AppUpdateFailure>()),
      );
    },
  );
}

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient(this._handler);

  final _FakeHttpResponse Function(Uri uri) _handler;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _FakeHttpRequest(_handler(url));

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpRequest implements HttpClientRequest {
  _FakeHttpRequest(this._response);

  final _FakeHttpResponse _response;

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  Future<HttpClientResponse> close() async => _response;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _FakeHttpResponse({
    required this.statusCode,
    required this.chunks,
    required this.contentLength,
  });

  @override
  final int statusCode;
  final List<List<int>> chunks;

  @override
  final int contentLength;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable(chunks).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
