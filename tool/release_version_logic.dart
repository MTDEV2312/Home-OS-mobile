/// Semantic version bump levels supported by the release pipeline.
enum VersionBump { none, patch, minor, major }

/// Represents a Flutter `pubspec.yaml` version (`major.minor.patch+buildNumber`).
class AppVersion {
  const AppVersion({
    required this.major,
    required this.minor,
    required this.patch,
    required this.buildNumber,
  });

  final int major;
  final int minor;
  final int patch;
  final int buildNumber;

  static final RegExp _pattern = RegExp(r'^(\d+)\.(\d+)\.(\d+)\+(\d+)$');

  /// Parses a strict `major.minor.patch+buildNumber` version string.
  factory AppVersion.parse(String raw) {
    final trimmed = raw.trim();
    final match = _pattern.firstMatch(trimmed);
    if (match == null) {
      throw FormatException('Invalid version format: "$raw"');
    }
    return AppVersion(
      major: int.parse(match.group(1)!),
      minor: int.parse(match.group(2)!),
      patch: int.parse(match.group(3)!),
      buildNumber: int.parse(match.group(4)!),
    );
  }

  String get versionName => '$major.$minor.$patch';
  String get fullVersion => '$versionName+$buildNumber';
  String get tag => 'v$versionName';

  /// Returns a new [AppVersion] bumped according to [bump].
  AppVersion bump(VersionBump bump) {
    return switch (bump) {
      VersionBump.none => this,
      VersionBump.patch => AppVersion(
        major: major,
        minor: minor,
        patch: patch + 1,
        buildNumber: buildNumber + 1,
      ),
      VersionBump.minor => AppVersion(
        major: major,
        minor: minor + 1,
        patch: 0,
        buildNumber: buildNumber + 1,
      ),
      VersionBump.major => AppVersion(
        major: major + 1,
        minor: 0,
        patch: 0,
        buildNumber: buildNumber + 1,
      ),
    };
  }
}

final RegExp _breakingTypePattern = RegExp(r'^[a-zA-Z]+(\([^)]+\))?!:');
final RegExp _featTypePattern = RegExp(r'^feat(\([^)]+\))?:');
final RegExp _breakingFooterPattern = RegExp(
  r'^BREAKING[ -]CHANGE:',
  multiLine: true,
);
final RegExp _pubspecVersionLinePattern = RegExp(
  r'^version:\s*([^\r\n]+)(\r?\n)?',
  multiLine: true,
);

/// Detects the highest [VersionBump] implied by Conventional Commits messages.
VersionBump detectBumpFromCommits(Iterable<String> commits) {
  var result = VersionBump.none;

  for (final raw in commits) {
    final message = raw.trim();
    if (message.isEmpty) continue;

    final subject = message.split(RegExp(r'\r?\n')).first.trim();
    final lowerMessage = message.toLowerCase();
    if (subject.toLowerCase().startsWith('chore(release):') ||
        lowerMessage.contains('[skip ci]') ||
        lowerMessage.contains('[skip release]')) {
      continue;
    }

    if (_breakingTypePattern.hasMatch(subject) ||
        _breakingFooterPattern.hasMatch(message)) {
      return VersionBump.major;
    }

    if (_featTypePattern.hasMatch(subject)) {
      if (result.index < VersionBump.minor.index) {
        result = VersionBump.minor;
      }
      continue;
    }

    if (result == VersionBump.none) {
      result = VersionBump.patch;
    }
  }

  return result;
}

/// Resolves the final [VersionBump] from a workflow [mode] and [commits].
VersionBump resolveBump({
  required String mode,
  required Iterable<String> commits,
}) {
  return switch (mode.trim().toLowerCase()) {
    'auto' => detectBumpFromCommits(commits),
    'patch' => VersionBump.patch,
    'minor' => VersionBump.minor,
    'major' => VersionBump.major,
    _ => throw ArgumentError.value(
      mode,
      'mode',
      'Expected one of: auto, patch, minor, major',
    ),
  };
}

/// Reads the `version:` entry from [pubspecContent].
AppVersion readPubspecVersion(String pubspecContent) {
  final match = _pubspecVersionLinePattern.firstMatch(pubspecContent);
  if (match == null) {
    throw const FormatException('Missing version line in pubspec.yaml');
  }
  return AppVersion.parse(match.group(1)!);
}

/// Replaces only the `version:` line in [pubspecContent], preserving line endings.
String replacePubspecVersion(String pubspecContent, AppVersion nextVersion) {
  final match = _pubspecVersionLinePattern.firstMatch(pubspecContent);
  if (match == null) {
    throw const FormatException('Missing version line in pubspec.yaml');
  }
  final lineEnding = match.group(2) ?? '';
  return pubspecContent.replaceRange(
    match.start,
    match.end,
    'version: ${nextVersion.fullVersion}$lineEnding',
  );
}
