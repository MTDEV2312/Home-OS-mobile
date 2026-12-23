import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Android MethodChannel name used for native app update operations.
const String appUpdateMethodChannelName = 'io.homeos.mobile/app_update';

/// Default GitHub repository owner hosting public APK releases.
const String defaultGitHubReleasesOwner = 'MTDEV2312';

/// Default GitHub repository name hosting public APK releases.
const String defaultGitHubReleasesRepo = 'Home-OS-mobile';

/// Semantic version (`major.minor.patch`) ignoring optional `v` prefix and build metadata.
class SemanticVersion implements Comparable<SemanticVersion> {
  const SemanticVersion(this.major, this.minor, this.patch);

  final int major;
  final int minor;
  final int patch;

  static final RegExp _pattern = RegExp(r'^[vV]?(\d+)\.(\d+)\.(\d+)(\+\d+)?$');

  /// Parses a strict release version string, returning `null` for prereleases or invalid text.
  static SemanticVersion? tryParse(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final match = _pattern.firstMatch(trimmed);
    if (match == null) return null;
    return SemanticVersion(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }

  String get normalized => '$major.$minor.$patch';
  String get tag => 'v$normalized';

  @override
  int compareTo(SemanticVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  bool operator >(SemanticVersion other) => compareTo(other) > 0;
  bool operator >=(SemanticVersion other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is SemanticVersion &&
            major == other.major &&
            minor == other.minor &&
            patch == other.patch;
  }

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => normalized;
}

/// Metadata for a published Android release discovered on GitHub Releases.
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.version,
    required this.tagName,
    required this.apkDownloadUrl,
    this.sha256DownloadUrl,
    this.releaseNotes,
  });

  final SemanticVersion version;
  final String tagName;
  final String apkDownloadUrl;
  final String? sha256DownloadUrl;
  final String? releaseNotes;
}

String? _httpsUrl(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
    return null;
  }
  return trimmed;
}

/// Parses a GitHub `/releases/latest` JSON payload into [AppReleaseInfo], or `null`
/// when the release is a draft, prerelease, has an invalid tag, or lacks an HTTPS APK asset.
AppReleaseInfo? parseGitHubLatestRelease(Map<String, dynamic> json) {
  if (json['draft'] == true || json['prerelease'] == true) return null;

  final tagName = (json['tag_name'] as String?)?.trim();
  final version = SemanticVersion.tryParse(tagName);
  if (tagName == null || version == null) return null;

  final assets = json['assets'];
  if (assets is! List) return null;

  String? apkUrl;
  String? sha256Url;
  for (final rawAsset in assets) {
    if (rawAsset is! Map) continue;
    final name = (rawAsset['name'] as String?)?.trim().toLowerCase() ?? '';
    final url = _httpsUrl(rawAsset['browser_download_url']);
    if (url == null) continue;
    if (name.endsWith('.apk') && apkUrl == null) {
      apkUrl = url;
    } else if (name.endsWith('.apk.sha256') && sha256Url == null) {
      sha256Url = url;
    }
  }

  if (apkUrl == null) return null;

  final rawNotes = (json['body'] as String?)?.trim();
  return AppReleaseInfo(
    version: version,
    tagName: tagName,
    apkDownloadUrl: apkUrl,
    sha256DownloadUrl: sha256Url,
    releaseNotes: rawNotes != null && rawNotes.isNotEmpty ? rawNotes : null,
  );
}

/// Error thrown during APK download, verification, or installer launch.
class AppUpdateFailure implements Exception {
  const AppUpdateFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Extracts a lowercase 64-character SHA-256 hex digest from a `sha256sum` line.
String? parseSha256Checksum(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final match = RegExp(
    r'^([a-fA-F0-9]{64})(?:\s|$)',
  ).firstMatch(trimmed);
  return match?.group(1)?.toLowerCase();
}

class _DigestCollector implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// Contract for checking installed app version and latest Android release.
abstract class AppUpdateGateway {
  bool get isAndroid;

  Future<String?> getInstalledVersion();

  Future<AppReleaseInfo?> fetchLatestRelease();

  Future<bool> canRequestPackageInstalls();

  Future<void> openUnknownSourcesSettings();

  Future<String> downloadAndVerifyApk({
    required AppReleaseInfo release,
    void Function(double? progress)? onProgress,
  });

  Future<void> installApk(String filePath);
}

/// Safe no-op default used in unrelated widget tests.
class EmptyAppUpdateGateway implements AppUpdateGateway {
  const EmptyAppUpdateGateway();

  @override
  bool get isAndroid => false;

  @override
  Future<String?> getInstalledVersion() async => null;

  @override
  Future<AppReleaseInfo?> fetchLatestRelease() async => null;

  @override
  Future<bool> canRequestPackageInstalls() async => false;

  @override
  Future<void> openUnknownSourcesSettings() async {}

  @override
  Future<String> downloadAndVerifyApk({
    required AppReleaseInfo release,
    void Function(double? progress)? onProgress,
  }) {
    throw const AppUpdateFailure('Actualizaciones no disponibles.');
  }

  @override
  Future<void> installApk(String filePath) async {}
}

/// Android implementation reading installed version via MethodChannel and querying GitHub Releases.
class GitHubAndroidUpdateGateway implements AppUpdateGateway {
  GitHubAndroidUpdateGateway({
    this.owner = defaultGitHubReleasesOwner,
    this.repo = defaultGitHubReleasesRepo,
    bool? isAndroidOverride,
    MethodChannel? methodChannel,
    HttpClient Function()? httpClientFactory,
    this.cacheDirectoryProvider,
  }) : _isAndroid = isAndroidOverride,
       _methodChannel =
           methodChannel ?? const MethodChannel(appUpdateMethodChannelName),
       _httpClientFactory = httpClientFactory ?? HttpClient.new;

  final String owner;
  final String repo;
  final bool? _isAndroid;
  final MethodChannel _methodChannel;
  final HttpClient Function() _httpClientFactory;
  final Future<Directory> Function()? cacheDirectoryProvider;

  @override
  bool get isAndroid =>
      _isAndroid ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  @override
  Future<String?> getInstalledVersion() async {
    if (!isAndroid) return null;
    try {
      final version = await _methodChannel.invokeMethod<String>(
        'getInstalledVersion',
      );
      final trimmed = version?.trim();
      return (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<AppReleaseInfo?> fetchLatestRelease() async {
    if (!isAndroid) return null;
    final client = _httpClientFactory();
    try {
      client.connectionTimeout = const Duration(seconds: 8);
      final uri = Uri.https('api.github.com', '/repos/$owner/$repo/releases/latest');
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 8));
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'HomeOS-Mobile');
      final response = await request.close().timeout(const Duration(seconds: 8));
      if (response.statusCode != HttpStatus.ok) return null;
      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      return parseGitHubLatestRelease(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    if (!isAndroid) return false;
    try {
      final allowed = await _methodChannel.invokeMethod<bool>(
        'canRequestPackageInstalls',
      );
      return allowed ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> openUnknownSourcesSettings() async {
    if (!isAndroid) return;
    try {
      await _methodChannel.invokeMethod<void>('openUnknownSourcesSettings');
    } on PlatformException {
      throw const AppUpdateFailure(
        'No se pudieron abrir los ajustes de instalación.',
      );
    } on MissingPluginException {
      throw const AppUpdateFailure(
        'No se pudieron abrir los ajustes de instalación.',
      );
    }
  }

  Future<Directory> _resolveCacheDirectory() async {
    final override = cacheDirectoryProvider;
    if (override != null) {
      return override();
    }
    final path = await _methodChannel.invokeMethod<String>('getUpdateCacheDir');
    if (path == null || path.trim().isEmpty) {
      throw const AppUpdateFailure(
        'No se pudo acceder al almacenamiento temporal.',
      );
    }
    final dir = Directory(path);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  @override
  Future<String> downloadAndVerifyApk({
    required AppReleaseInfo release,
    void Function(double? progress)? onProgress,
  }) async {
    final apkUrl = _httpsUrl(release.apkDownloadUrl);
    if (apkUrl == null) {
      throw const AppUpdateFailure('URL de descarga inválida.');
    }

    final cacheDir = await _resolveCacheDirectory();
    final targetFile = File(
      '${cacheDir.path}${Platform.pathSeparator}home-os-mobile-${release.version.tag}.apk',
    );
    final client = _httpClientFactory();
    IOSink? fileSink;

    try {
      client.connectionTimeout = const Duration(seconds: 15);
      final request = await client
          .getUrl(Uri.parse(apkUrl))
          .timeout(const Duration(seconds: 15));
      request.headers.set(HttpHeaders.userAgentHeader, 'HomeOS-Mobile');
      final response = await request
          .close()
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != HttpStatus.ok) {
        throw const AppUpdateFailure('No se pudo descargar la actualización.');
      }

      if (targetFile.existsSync()) {
        targetFile.deleteSync();
      }
      fileSink = targetFile.openWrite();
      final digestCollector = _DigestCollector();
      final hashSink = sha256.startChunkedConversion(digestCollector);

      final totalBytes = response.contentLength;
      var receivedBytes = 0;

      await for (final chunk in response.timeout(
        const Duration(seconds: 60),
      )) {
        fileSink.add(chunk);
        hashSink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes > 0) {
          onProgress?.call((receivedBytes / totalBytes).clamp(0.0, 1.0));
        } else {
          onProgress?.call(null);
        }
      }

      hashSink.close();
      await fileSink.flush();
      await fileSink.close();
      fileSink = null;

      final shaUrl = release.sha256DownloadUrl;
      if (shaUrl != null) {
        final expectedHex = await _fetchExpectedSha256(client, shaUrl);
        final actualHex = digestCollector.value?.toString().toLowerCase();
        if (expectedHex == null || actualHex != expectedHex) {
          if (targetFile.existsSync()) {
            targetFile.deleteSync();
          }
          throw const AppUpdateFailure(
            'El archivo descargado no pasó la verificación de seguridad.',
          );
        }
      }

      onProgress?.call(1.0);
      return targetFile.path;
    } on AppUpdateFailure {
      await fileSink?.close();
      if (targetFile.existsSync()) {
        targetFile.deleteSync();
      }
      rethrow;
    } catch (_) {
      await fileSink?.close();
      if (targetFile.existsSync()) {
        targetFile.deleteSync();
      }
      throw const AppUpdateFailure('No se pudo descargar la actualización.');
    } finally {
      client.close(force: true);
    }
  }

  Future<String?> _fetchExpectedSha256(HttpClient client, String rawUrl) async {
    final safeUrl = _httpsUrl(rawUrl);
    if (safeUrl == null) return null;
    try {
      final request = await client
          .getUrl(Uri.parse(safeUrl))
          .timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.userAgentHeader, 'HomeOS-Mobile');
      final response = await request
          .close()
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != HttpStatus.ok) return null;
      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 10));
      return parseSha256Checksum(body);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> installApk(String filePath) async {
    if (!isAndroid) return;
    try {
      await _methodChannel.invokeMethod<void>(
        'installApk',
        <String, Object>{'filePath': filePath},
      );
    } on PlatformException catch (error) {
      throw AppUpdateFailure(
        error.message ?? 'No se pudo abrir el instalador de Android.',
      );
    } on MissingPluginException {
      throw const AppUpdateFailure(
        'No se pudo abrir el instalador de Android.',
      );
    }
  }
}

/// Local persistence contract for remembering the last dismissed update version.
abstract class AppUpdateStore {
  String? getDismissedVersion();

  Future<void> setDismissedVersion(String version);
}

/// In-memory [AppUpdateStore] used as a safe default for tests.
class InMemoryAppUpdateStore implements AppUpdateStore {
  InMemoryAppUpdateStore([this._dismissedVersion]);

  String? _dismissedVersion;

  @override
  String? getDismissedVersion() => _dismissedVersion;

  @override
  Future<void> setDismissedVersion(String version) async {
    _dismissedVersion = version;
  }
}

/// [SharedPreferences]-backed [AppUpdateStore] persisting dismissed update versions.
class SharedPreferencesAppUpdateStore implements AppUpdateStore {
  SharedPreferencesAppUpdateStore(this._prefs);

  static const _dismissedVersionKey = 'homeos_dismissed_update_version';
  final SharedPreferences _prefs;

  @override
  String? getDismissedVersion() => _prefs.getString(_dismissedVersionKey);

  @override
  Future<void> setDismissedVersion(String version) async {
    await _prefs.setString(_dismissedVersionKey, version);
  }
}

/// Provides the active [AppUpdateGateway] implementation.
final appUpdateGatewayProvider = Provider<AppUpdateGateway>(
  (ref) => const EmptyAppUpdateGateway(),
);

/// Provides the active [AppUpdateStore] implementation.
final appUpdateStoreProvider = Provider<AppUpdateStore>(
  (ref) => InMemoryAppUpdateStore(),
);
