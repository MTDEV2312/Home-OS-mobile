import 'dart:io';

import 'release_version_logic.dart';

const String _commitDelimiter = '---COMMIT---';

void main(List<String> args) {
  var pubspecPath = 'pubspec.yaml';
  var mode = 'auto';
  String? commitsFilePath;
  String? githubOutputPath;
  var writeChanges = false;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    switch (arg) {
      case '--pubspec':
        pubspecPath = _requireValue(args, ++i, '--pubspec');
      case '--mode':
        mode = _requireValue(args, ++i, '--mode');
      case '--commits-file':
        commitsFilePath = _requireValue(args, ++i, '--commits-file');
      case '--github-output':
        githubOutputPath = _requireValue(args, ++i, '--github-output');
      case '--write':
        writeChanges = true;
      default:
        stderr.writeln('Unknown argument: $arg');
        exitCode = 64;
        return;
    }
  }

  final pubspecFile = File(pubspecPath);
  if (!pubspecFile.existsSync()) {
    stderr.writeln('Pubspec file not found: $pubspecPath');
    exitCode = 66;
    return;
  }

  final commits = _loadCommits(commitsFilePath);
  final pubspecContent = pubspecFile.readAsStringSync();
  final current = readPubspecVersion(pubspecContent);
  final bump = resolveBump(mode: mode, commits: commits);
  final shouldRelease = bump != VersionBump.none;
  final next = current.bump(bump);

  if (writeChanges && shouldRelease) {
    final updated = replacePubspecVersion(pubspecContent, next);
    pubspecFile.writeAsStringSync(updated);
  }

  final outputs = <String, String>{
    'should_release': shouldRelease ? 'true' : 'false',
    'bump': bump.name,
    'version': next.versionName,
    'build_number': '${next.buildNumber}',
    'full_version': next.fullVersion,
    'tag': next.tag,
  };

  if (githubOutputPath != null && githubOutputPath.isNotEmpty) {
    final outputFile = File(githubOutputPath);
    final buffer = StringBuffer();
    for (final entry in outputs.entries) {
      buffer.writeln('${entry.key}=${entry.value}');
    }
    outputFile.writeAsStringSync(buffer.toString(), mode: FileMode.append);
  }

  for (final entry in outputs.entries) {
    stdout.writeln('${entry.key}=${entry.value}');
  }
}

String _requireValue(List<String> args, int index, String flag) {
  if (index >= args.length) {
    throw ArgumentError('Missing value for $flag');
  }
  return args[index];
}

List<String> _loadCommits(String? commitsFilePath) {
  if (commitsFilePath == null || commitsFilePath.isEmpty) {
    return const [];
  }
  final file = File(commitsFilePath);
  if (!file.existsSync()) {
    return const [];
  }
  final raw = file.readAsStringSync();
  if (raw.trim().isEmpty) {
    return const [];
  }
  if (raw.contains(_commitDelimiter)) {
    return raw
        .split(_commitDelimiter)
        .map((entry) => entry.trim())
        .where((entry) => entry.isNotEmpty)
        .toList();
  }
  return raw
      .split(RegExp(r'\r?\n'))
      .map((entry) => entry.trim())
      .where((entry) => entry.isNotEmpty)
      .toList();
}
