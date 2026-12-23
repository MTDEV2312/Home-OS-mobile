import 'dart:convert';
import 'dart:io';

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

/// Contract for checking installed app version and latest Android release.
abstract class AppUpdateGateway {
  bool get isAndroid;

  Future<String?> getInstalledVersion();

  Future<AppReleaseInfo?> fetchLatestRelease();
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
}

/// Android implementation reading installed version via MethodChannel and querying GitHub Releases.
class GitHubAndroidUpdateGateway implements AppUpdateGateway {
  GitHubAndroidUpdateGateway({
    this.owner = defaultGitHubReleasesOwner,
    this.repo = defaultGitHubReleasesRepo,
    bool? isAndroidOverride,
    MethodChannel? methodChannel,
    HttpClient Function()? httpClientFactory,
  }) : _isAndroid = isAndroidOverride,
       _methodChannel =
           methodChannel ?? const MethodChannel(appUpdateMethodChannelName),
       _httpClientFactory = httpClientFactory ?? HttpClient.new;

  final String owner;
  final String repo;
  final bool? _isAndroid;
  final MethodChannel _methodChannel;
  final HttpClient Function() _httpClientFactory;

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
