import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/release_version_logic.dart';

void main() {
  test(
    'computes next semantic version and incremental build number from Conventional Commits or explicit manual bump and updates pubspec version line',
    () {
      // Parse & bump
      final current = AppVersion.parse('1.0.0+1');
      expect(current.major, 1);
      expect(current.minor, 0);
      expect(current.patch, 0);
      expect(current.buildNumber, 1);
      expect(current.versionName, '1.0.0');
      expect(current.fullVersion, '1.0.0+1');
      expect(current.tag, 'v1.0.0');

      expect(current.bump(VersionBump.none).fullVersion, '1.0.0+1');
      expect(current.bump(VersionBump.patch).fullVersion, '1.0.1+2');
      expect(current.bump(VersionBump.minor).fullVersion, '1.1.0+2');
      expect(current.bump(VersionBump.major).fullVersion, '2.0.0+2');
      expect(current.bump(VersionBump.minor).tag, 'v1.1.0');

      expect(
        () => AppVersion.parse('invalid-version'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AppVersion.parse('1.2.3'),
        throwsA(isA<FormatException>()),
      );

      // Conventional Commits detection
      expect(detectBumpFromCommits(const []), VersionBump.none);
      expect(
        detectBumpFromCommits(const [
          'chore(release): v1.0.1 [skip ci]',
          'docs: update readme [skip release]',
        ]),
        VersionBump.none,
      );
      expect(
        detectBumpFromCommits(const ['fix: resolve overflow']),
        VersionBump.patch,
      );
      expect(
        detectBumpFromCommits(const [
          'fix: bug',
          'feat(tasks): add detail sheet',
        ]),
        VersionBump.minor,
      );
      expect(
        detectBumpFromCommits(const [
          'feat: x',
          'feat!: drop old api',
        ]),
        VersionBump.major,
      );
      expect(
        detectBumpFromCommits(const [
          'fix: x\n\nBREAKING CHANGE: schema updated',
        ]),
        VersionBump.major,
      );
      expect(
        detectBumpFromCommits(const [
          'chore: clean up formatting',
        ]),
        VersionBump.patch,
      );

      // resolveBump
      expect(
        resolveBump(mode: 'auto', commits: const ['fix: typo']),
        VersionBump.patch,
      );
      expect(
        resolveBump(
          mode: 'auto',
          commits: const ['chore(release): v1.0.1 [skip ci]'],
        ),
        VersionBump.none,
      );
      expect(
        resolveBump(mode: 'patch', commits: const []),
        VersionBump.patch,
      );
      expect(
        resolveBump(mode: 'minor', commits: const ['fix: tiny']),
        VersionBump.minor,
      );
      expect(
        resolveBump(mode: 'major', commits: const ['feat: small']),
        VersionBump.major,
      );
      expect(
        () => resolveBump(mode: 'unknown', commits: const []),
        throwsA(isA<ArgumentError>()),
      );

      // pubspec read & replace preserving LF and CRLF line endings
      const lfPubspec =
          'name: home_os_mobile\n'
          'version: 1.0.0+1\n'
          'environment:\n'
          '  sdk: ^3.14.0\n';
      expect(readPubspecVersion(lfPubspec).fullVersion, '1.0.0+1');
      final bumped = current.bump(VersionBump.minor);
      expect(
        replacePubspecVersion(lfPubspec, bumped),
        'name: home_os_mobile\n'
        'version: 1.1.0+2\n'
        'environment:\n'
        '  sdk: ^3.14.0\n',
      );

      const crlfPubspec =
          'name: home_os_mobile\r\n'
          'version: 1.0.0+1\r\n'
          'environment:\r\n'
          '  sdk: ^3.14.0\r\n';
      expect(readPubspecVersion(crlfPubspec).fullVersion, '1.0.0+1');
      expect(
        replacePubspecVersion(crlfPubspec, current.bump(VersionBump.patch)),
        'name: home_os_mobile\r\n'
        'version: 1.0.1+2\r\n'
        'environment:\r\n'
        '  sdk: ^3.14.0\r\n',
      );
    },
  );

  test(
    'skips release in auto mode when no app-relevant commits exist and still allows explicit manual bumps',
    () {
      final tempDir = Directory.systemTemp.createTempSync(
        'release_version_cli_test_',
      );
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final pubspecFile = File('${tempDir.path}/pubspec.yaml')
        ..writeAsStringSync('name: home_os_mobile\nversion: 1.1.0+2\n');
      final commitsFile = File('${tempDir.path}/commits.txt')
        ..writeAsStringSync('');
      final outAutoEmpty = File('${tempDir.path}/out_auto_empty.txt');
      final outManualPatch = File('${tempDir.path}/out_manual_patch.txt');
      final outAutoApp = File('${tempDir.path}/out_auto_app.txt');

      ProcessResult runCli({
        required String mode,
        required File outputFile,
      }) {
        return Process.runSync(
          'dart',
          [
            'tool/release_version.dart',
            '--pubspec',
            pubspecFile.path,
            '--mode',
            mode,
            '--commits-file',
            commitsFile.path,
            '--write',
            '--github-output',
            outputFile.path,
          ],
          runInShell: Platform.isWindows,
        );
      }

      // 1. Auto mode with empty filtered commits skips release
      final autoEmptyResult = runCli(mode: 'auto', outputFile: outAutoEmpty);
      expect(autoEmptyResult.exitCode, 0, reason: '${autoEmptyResult.stderr}');
      final autoEmptyOutput = outAutoEmpty.readAsStringSync();
      expect(autoEmptyOutput, contains('should_release=false'));
      expect(autoEmptyOutput, contains('bump=none'));
      expect(pubspecFile.readAsStringSync(), contains('version: 1.1.0+2'));

      // 2. Manual explicit bump still releases even with empty filtered commits
      final manualResult = runCli(mode: 'patch', outputFile: outManualPatch);
      expect(manualResult.exitCode, 0, reason: '${manualResult.stderr}');
      final manualOutput = outManualPatch.readAsStringSync();
      expect(manualOutput, contains('should_release=true'));
      expect(manualOutput, contains('bump=patch'));
      expect(manualOutput, contains('version=1.1.1'));
      expect(manualOutput, contains('build_number=3'));
      expect(manualOutput, contains('tag=v1.1.1'));
      expect(pubspecFile.readAsStringSync(), contains('version: 1.1.1+3'));

      // 3. Auto mode with a filtered app commit releases
      commitsFile.writeAsStringSync(
        'fix(updates): handle offline state\n---COMMIT---\n',
      );
      final autoAppResult = runCli(mode: 'auto', outputFile: outAutoApp);
      expect(autoAppResult.exitCode, 0, reason: '${autoAppResult.stderr}');
      final autoAppOutput = outAutoApp.readAsStringSync();
      expect(autoAppOutput, contains('should_release=true'));
      expect(autoAppOutput, contains('bump=patch'));
      expect(autoAppOutput, contains('tag=v1.1.2'));
      expect(pubspecFile.readAsStringSync(), contains('version: 1.1.2+4'));
    },
  );
}
