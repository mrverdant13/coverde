import 'dart:convert';

import 'package:coverde/src/entities/entities.dart';
import 'package:coverde/src/execution_scope/cli_execution_scope.dart';
import 'package:coverde/src/utils/utils.dart';
import 'package:http/http.dart' as http;
import 'package:io/ansi.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:test/test.dart';
import 'package:universal_io/io.dart';

final class _MockHttpClient extends Mock implements http.Client {}

final class _MockPackageVersionManagerDependencies extends Mock
    implements PackageVersionManagerDependencies {}

final class _MockLogger extends Mock implements Logger {}

final class _MockProgress extends Mock implements Progress {}

void main() {
  setUpAll(() {
    registerFallbackValue(Uri.parse(''));
  });

  group('$PackageVersionManager', () {
    late PackageVersionManagerDependencies dependencies;
    late PackageVersionManager packageVersionManager;

    setUp(() {
      dependencies = _MockPackageVersionManagerDependencies();
      packageVersionManager = PackageVersionManager(dependencies: dependencies);
    });

    test('can be instantiated', () {
      expect(packageVersionManager, isA<PackageVersionManager>());
    });

    group('getRemotePackageVersioningInfos', () {
      late http.Client httpClient;

      setUp(() {
        httpClient = _MockHttpClient();
        when(() => dependencies.httpClient).thenReturn(httpClient);
        when(() => dependencies.baseUrl).thenReturn('https://example.com');
      });

      test('throws an $UnexpectedRemotePackageVersioningInfosRetrievalFailure '
          'if the remote package info request fails', () async {
        when(
          () => httpClient.get(any()),
        ).thenThrow(Exception('Failed to get remote package info'));
        expect(
          () =>
              packageVersionManager.getRemotePackageVersioningInfos('coverde'),
          throwsA(
            isA<UnexpectedRemotePackageVersioningInfosRetrievalFailure>(),
          ),
        );
      });

      test(
        'throws an $UnexpectedRemotePackageVersioningInfosRetrievalFailure '
        'if the remote package info response is not ${HttpStatus.ok}',
        () async {
          when(
            () => httpClient.get(any()),
          ).thenAnswer((_) async => http.Response('Not Found', 404));
          expect(
            () => packageVersionManager.getRemotePackageVersioningInfos(
              'coverde',
            ),
            throwsA(
              isA<UnexpectedRemotePackageVersioningInfosRetrievalFailure>(),
            ),
          );
        },
      );

      test(
        'throws an $InvalidRemotePackageVersioningInfoMemberValueFailure '
        'if the remote package info response is not a valid JSON string',
        () async {
          when(
            () => httpClient.get(any()),
          ).thenAnswer((_) async => http.Response('{', HttpStatus.ok));
          expect(
            () => packageVersionManager.getRemotePackageVersioningInfos(
              'coverde',
            ),
            throwsA(
              isA<InvalidRemotePackageVersioningInfoMemberValueFailure>()
                  .having((failure) => failure.key, 'key', null)
                  .having(
                    (failure) => failure.hint,
                    'hint',
                    'a valid JSON string',
                  ),
            ),
          );
        },
      );

      test('throws an $InvalidRemotePackageVersioningInfoMemberTypeFailure '
          'if the remote package info response is not a '
          '${Map<String, dynamic>}', () async {
        when(
          () => httpClient.get(any()),
        ).thenAnswer((_) async => http.Response('"Not a map"', HttpStatus.ok));
        expect(
          () =>
              packageVersionManager.getRemotePackageVersioningInfos('coverde'),
          throwsA(
            isA<InvalidRemotePackageVersioningInfoMemberTypeFailure>()
                .having((failure) => failure.key, 'key', null)
                .having(
                  (failure) => failure.expectedType,
                  'expectedType',
                  Map<String, dynamic>,
                ),
          ),
        );
      });

      test('throws an $InvalidRemotePackageVersioningInfoMemberTypeFailure '
          'if the remote package info response "versions" member is not a '
          '$List', () async {
        when(() => httpClient.get(any())).thenAnswer(
          (_) async =>
              http.Response('{"versions": "Not a Map"}', HttpStatus.ok),
        );
        expect(
          () =>
              packageVersionManager.getRemotePackageVersioningInfos('coverde'),
          throwsA(
            isA<InvalidRemotePackageVersioningInfoMemberTypeFailure>()
                .having((failure) => failure.key, 'key', 'versions')
                .having(
                  (failure) => failure.expectedType,
                  'expectedType',
                  List,
                ),
          ),
        );
      });

      test('drops retracted releases and unusable entries', () async {
        when(() => httpClient.get(any())).thenAnswer(
          (_) async => http.Response(
            jsonEncode({
              'versions': [
                _release('0.1.0', '>=3.0.0 <4.0.0'),
                1,
                {'version': 123},
                {'version': 'invalid'},
                {'version': '0.2.0', 'pubspec': 'Not a Map'},
                {
                  'version': '0.3.0',
                  'pubspec': {'environment': 'Not a Map'},
                },
                {
                  'version': '0.4.0',
                  'pubspec': {
                    'environment': {'sdk': 123},
                  },
                },
                {
                  'version': '0.5.0',
                  'pubspec': {
                    'environment': {'sdk': 'invalid'},
                  },
                },
                _release('0.6.0', '>=3.0.0 <4.0.0', retracted: true),
                _release('0.7.0', '>=3.0.0 <4.0.0', retracted: 'yes'),
                _release('0.8.0', '>=3.0.0 <4.0.0'),
              ],
            }),
            HttpStatus.ok,
          ),
        );

        final infos = await packageVersionManager
            .getRemotePackageVersioningInfos('coverde');

        expect(infos, [
          PackageVersioningInfo(
            packageName: 'coverde',
            packageVersion: Version.parse('0.8.0'),
            dartVersionConstraint: VersionConstraint.parse('>=3.0.0 <4.0.0'),
          ),
          PackageVersioningInfo(
            packageName: 'coverde',
            packageVersion: Version.parse('0.1.0'),
            dartVersionConstraint: VersionConstraint.parse('>=3.0.0 <4.0.0'),
          ),
        ]);
      });

      test('requests the hosted origin when one is given', () async {
        when(() => httpClient.get(any())).thenAnswer(
          (_) async => http.Response(
            jsonEncode({'versions': <Object?>[]}),
            HttpStatus.ok,
          ),
        );

        await packageVersionManager.getRemotePackageVersioningInfos(
          'coverde',
          hostedOrigin: 'https://dart-packages.example.com',
        );

        verify(
          () => httpClient.get(
            Uri.parse('https://dart-packages.example.com/api/packages/coverde'),
          ),
        ).called(1);
      });
    });

    group('promptUpdate', () {
      late http.Client httpClient;
      late Logger logger;
      late _MockProgress progress;

      setUp(() {
        httpClient = _MockHttpClient();
        logger = _MockLogger();
        progress = _MockProgress();
        when(() => dependencies.httpClient).thenReturn(httpClient);
        when(() => dependencies.logger).thenReturn(logger);
        when(() => dependencies.baseUrl).thenReturn('https://pub.dev');
        when(() => logger.detail(any())).thenReturn(null);
        when(() => logger.warn(any())).thenReturn(null);
        when(() => logger.alert(any())).thenReturn(null);
        when(() => logger.err(any())).thenReturn(null);
        when(() => logger.write(any())).thenReturn(null);
        when(() => logger.progress(any())).thenReturn(progress);
        when(progress.cancel).thenReturn(null);
      });

      test('skips scopes that cannot take a hosted version', () async {
        final cases = [
          (
            const UnknownCliExecutionScope(),
            'No update check for execution scope unknown.',
          ),
          (
            GitDartInstallCliExecutionScope(
              name: 'coverde',
              version: Version.parse('1.0.0'),
              ref: 'main',
              resolvedRef: 'abc',
              path: '.',
            ),
            'No update check for execution scope dart-install. source: git.',
          ),
          (
            LocalDartInstallCliExecutionScope(
              name: 'coverde',
              version: Version.parse('1.0.0'),
              path: '/tmp/coverde',
              relative: false,
            ),
            'No update check for execution scope dart-install. source: local.',
          ),
          (
            DartInstallCliExecutionScope.mismatched(
              name: 'coverde',
              version: Version.parse('1.0.0'),
            ),
            'No update check for execution scope dart-install.',
          ),
          (
            GitDartPubGlobalActivateCliExecutionScope(
              name: 'coverde',
              version: Version.parse('1.0.0'),
              ref: 'main',
              resolvedRef: 'abc',
              path: '.',
            ),
            'No update check for execution scope dart-pub-global-activate. '
                'source: git.',
          ),
          (
            PathDartPubGlobalActivateCliExecutionScope(
              name: 'coverde',
              version: Version.parse('1.0.0'),
              path: '/tmp/coverde',
              relative: false,
            ),
            'No update check for execution scope dart-pub-global-activate. '
                'source: path.',
          ),
          (
            DartPubGlobalActivateCliExecutionScope.omitted(
              name: 'coverde',
              version: Version.parse('1.0.0'),
            ),
            'No update check for execution scope dart-pub-global-activate.',
          ),
        ];

        for (final (scope, message) in cases) {
          await packageVersionManager.promptUpdate(scope);
          verify(() => logger.detail(message)).called(1);
        }
        verifyNever(() => httpClient.get(any()));
      });

      test('skips a hosted install that has no package name', () async {
        await packageVersionManager.promptUpdate(
          HostedDartInstallCliExecutionScope(
            name: null,
            version: Version.parse('1.0.0'),
            url: 'https://pub.dev',
          ),
        );

        verify(() => logger.detail('The package name is missing.')).called(1);
        verifyNever(() => httpClient.get(any()));
      });

      test('skips a hosted install that has no package version', () async {
        await packageVersionManager.promptUpdate(
          const HostedDartInstallCliExecutionScope(
            name: 'coverde',
            version: null,
            url: 'https://pub.dev',
          ),
        );

        verify(
          () => logger.detail('The package version is missing.'),
        ).called(1);
        verifyNever(() => httpClient.get(any()));
      });

      test('skips a hosted URL that cannot be installed from', () async {
        for (final url in [
          null,
          'https://token@pub.dev',
          'https://pub.dev/api',
          'git://pub.dev',
        ]) {
          await packageVersionManager.promptUpdate(
            HostedDartPubGlobalActivateCliExecutionScope(
              name: 'coverde',
              version: Version.parse('1.0.0'),
              url: url,
            ),
          );
        }

        verify(() => logger.detail('The hosted URL cannot be used.')).called(4);
        verifyNever(() => httpClient.get(any()));
      });

      test('skips when the host Dart SDK version cannot be resolved', () async {
        when(() => dependencies.sdkDirectoryPath).thenReturn(null);
        await packageVersionManager.promptUpdate(_pubGlobal('1.0.0'));

        final empty = _sdkDirectory();
        when(() => dependencies.sdkDirectoryPath).thenReturn(empty);
        await packageVersionManager.promptUpdate(_pubGlobal('1.0.0'));

        final invalid = _sdkDirectory(version: 'not-a-version');
        when(() => dependencies.sdkDirectoryPath).thenReturn(invalid);
        await packageVersionManager.promptUpdate(_pubGlobal('1.0.0'));

        final unreadable = _sdkDirectory(versionFileIsDirectory: true);
        when(() => dependencies.sdkDirectoryPath).thenReturn(unreadable);
        await packageVersionManager.promptUpdate(_pubGlobal('1.0.0'));

        verify(
          () => logger.detail('The Dart SDK version could not be resolved.'),
        ).called(4);
        verifyNever(() => httpClient.get(any()));
      });

      test('skips when the SDK version file cannot be read', () async {
        when(
          () => dependencies.sdkDirectoryPath,
        ).thenReturn(_sdkDirectory(version: '3.6.0'));

        await IOOverrides.runZoned(
          () => packageVersionManager.promptUpdate(_pubGlobal('1.0.0')),
          fseGetTypeSync: (_, _) =>
              throw const FileSystemException('unreadable'),
        );

        verify(
          () => logger.detail('The Dart SDK version could not be resolved.'),
        ).called(1);
        verifyNever(() => httpClient.get(any()));
      });

      test('prompts a pub global install with the greatest compatible '
          'stable release', () async {
        final sdk = _sdkDirectory(version: '3.6.0');
        when(() => dependencies.sdkDirectoryPath).thenReturn(sdk);
        _stubVersions(httpClient, [
          _release('1.0.0+1', '>=3.0.0 <4.0.0'),
          _release('2.0.0-dev.1', '>=3.0.0 <4.0.0'),
          _release('1.4.0', '>=4.0.0 <5.0.0'),
          _release('1.5.0', '>=3.0.0 <4.0.0', retracted: true),
          _release('1.2.0', '>=3.0.0 <4.0.0'),
          _release('1.1.0', '>=3.0.0 <4.0.0'),
        ]);

        await packageVersionManager.promptUpdate(
          HostedDartPubGlobalActivateCliExecutionScope(
            name: 'coverde',
            version: Version.parse('1.0.0'),
            url: 'https://pub.dev/',
          ),
        );

        verifyInOrder([
          () => logger.detail('Dart SDK 3.6.0 at $sdk.'),
          () => logger.detail('Installed coverde 1.0.0 from https://pub.dev.'),
          () => logger.progress('Reviewing package versions...'),
          () => logger.detail(
            'A newer compatible version is available: coverde @ 1.2.0',
          ),
          () => logger.detail('Dart SDK constraint: >=3.0.0 <4.0.0'),
        ]);
        verify(
          () => logger.write(
            any(that: contains('dart pub global activate coverde 1.2.0')),
          ),
        ).called(1);
        verify(
          () =>
              httpClient.get(Uri.parse('https://pub.dev/api/packages/coverde')),
        ).called(1);
      });

      test(
        'keeps the pub global box for a pinned compatible release',
        () async {
          when(
            () => dependencies.sdkDirectoryPath,
          ).thenReturn(_sdkDirectory(version: '3.6.0'));
          _stubVersions(httpClient, [
            _release('0.2.0+2', '>=3.0.0 <4.0.0'),
            _release('0.2.0+1', '>=3.0.0 <4.0.0', retracted: true),
          ]);

          await packageVersionManager.promptUpdate(
            HostedDartPubGlobalActivateCliExecutionScope(
              name: 'coverde',
              version: Version.parse('0.2.0+1'),
              url: 'https://pub.dev:443',
            ),
          );

          verify(
            () => logger.write('''
┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓
┃                                                           ┃
┃         ${lightYellow.wrap('A new version of `coverde` is available!')}          ┃
┃                     ${lightGray.wrap('0.2.0+1')} \u2192 ${lightGreen.wrap('0.2.0+2')}                     ┃
┃  Run ${wrapWith('dart pub global activate coverde 0.2.0+2', [lightCyan, styleBold])} to update.  ┃
┃                                                           ┃
┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛
'''),
          ).called(1);
        },
      );

      test('sizes the update box to a long installed version', () async {
        final current = Version.parse('1.0.0+${'0' * 80}');
        when(
          () => dependencies.sdkDirectoryPath,
        ).thenReturn(_sdkDirectory(version: '3.6.0'));
        _stubVersions(httpClient, [_release('1.1.0', '>=3.0.0 <4.0.0')]);

        await packageVersionManager.promptUpdate(
          HostedDartPubGlobalActivateCliExecutionScope(
            name: 'coverde',
            version: current,
            url: 'https://pub.dev',
          ),
        );

        final versions = '$current \u2192 1.1.0';
        final border = '┏${'━' * (versions.length + 4)}┓';
        verify(() => logger.write(any(that: contains(border)))).called(1);
      });

      test('offers a prerelease install the greatest newer release', () async {
        when(
          () => dependencies.sdkDirectoryPath,
        ).thenReturn(_sdkDirectory(version: '3.6.0'));
        _stubVersions(httpClient, [
          _release('1.0.0', '>=3.0.0 <4.0.0'),
          _release('1.1.0-dev.1', '>=3.0.0 <4.0.0'),
        ]);

        await packageVersionManager.promptUpdate(_pubGlobal('1.0.0-dev.1'));

        verify(
          () => logger.write(
            any(that: contains('dart pub global activate coverde 1.1.0-dev.1')),
          ),
        ).called(1);
      });

      test('names the install command for the host SDK', () async {
        final cases = [
          ('3.11.0', 'dart install coverde 1.2.0'),
          ('3.12.0', 'dart install "coverde@1.2.0"'),
          ('3.12.0-149.0.dev', 'dart install coverde 1.2.0'),
        ];
        _stubVersions(httpClient, [_release('1.2.0', '>=3.0.0 <4.0.0')]);

        for (final (sdkVersion, command) in cases) {
          clearInteractions(logger);
          when(
            () => dependencies.sdkDirectoryPath,
          ).thenReturn(_sdkDirectory(version: sdkVersion));
          await packageVersionManager.promptUpdate(
            HostedDartInstallCliExecutionScope(
              name: 'coverde',
              version: Version.parse('1.0.0'),
              url: 'https://pub.dev',
            ),
          );
          verify(() => logger.write(any(that: contains(command)))).called(1);
        }
      });

      test('names a custom host in the install command', () async {
        const origin = 'https://dart-packages.example.com';
        _stubVersions(httpClient, [_release('1.2.0', '>=3.0.0 <4.0.0')]);
        final cases = [
          (
            false,
            '3.6.0',
            'dart pub global activate --hosted-url $origin coverde 1.2.0',
          ),
          (
            true,
            '3.12.0',
            'dart install "coverde@{hosted: $origin, version: 1.2.0}"',
          ),
          (true, '3.11.0', 'dart install --hosted-url $origin coverde 1.2.0'),
        ];

        for (final (dartInstall, sdkVersion, command) in cases) {
          clearInteractions(logger);
          clearInteractions(httpClient);
          when(
            () => dependencies.sdkDirectoryPath,
          ).thenReturn(_sdkDirectory(version: sdkVersion));
          await packageVersionManager.promptUpdate(
            dartInstall
                ? HostedDartInstallCliExecutionScope(
                    name: 'coverde',
                    version: Version.parse('1.0.0'),
                    url: '$origin/',
                  )
                : HostedDartPubGlobalActivateCliExecutionScope(
                    name: 'coverde',
                    version: Version.parse('1.0.0'),
                    url: '$origin:443',
                  ),
          );
          verify(() => logger.write(any(that: contains(command)))).called(1);
          verify(
            () => httpClient.get(Uri.parse('$origin/api/packages/coverde')),
          ).called(1);
        }
      });

      test('warns when no newer compatible release exists', () async {
        when(
          () => dependencies.sdkDirectoryPath,
        ).thenReturn(_sdkDirectory(version: '3.6.0'));
        _stubVersions(httpClient, [
          _release('1.0.0', '>=3.0.0 <4.0.0'),
          _release('1.1.0-dev.1', '>=3.0.0 <4.0.0'),
          _release('2.0.0', '>=4.0.0 <5.0.0'),
        ]);

        await packageVersionManager.promptUpdate(_pubGlobal('1.0.0'));

        verify(
          () => logger.warn(
            'No newer compatible version of `coverde` is available.',
          ),
        ).called(1);
        verifyNever(() => logger.write(any()));
      });

      test('alerts when the package server cannot be read', () async {
        when(
          () => dependencies.sdkDirectoryPath,
        ).thenReturn(_sdkDirectory(version: '3.6.0'));
        when(
          () => httpClient.get(any()),
        ).thenAnswer((_) async => http.Response('nope', 404));

        await packageVersionManager.promptUpdate(_pubGlobal('1.0.0'));

        verify(
          () => logger.err(
            'Unexpected remote package versioning infos retrieval failure.',
          ),
        ).called(1);
        verify(() => logger.alert('Failed to prompt update')).called(1);
        verify(progress.cancel).called(1);
      });

      test('alerts when prompting throws unexpectedly', () async {
        when(
          () => dependencies.sdkDirectoryPath,
        ).thenReturn(_sdkDirectory(version: '3.6.0'));
        _stubVersions(httpClient, [_release('1.2.0', '>=3.0.0 <4.0.0')]);
        when(() => logger.write(any())).thenThrow(StateError('boom'));

        await packageVersionManager.promptUpdate(_pubGlobal('1.0.0'));

        verify(
          () => logger.alert(
            any(that: contains('Unexpected error while prompting update.')),
          ),
        ).called(1);
        verify(() => logger.alert('Failed to prompt update')).called(1);
      });
    });
  });

  group('$PackageVersionManager$Logger', () {
    late Logger logger;

    setUp(() {
      logger = _MockLogger();
    });

    group('logRemotePackageVersioningInfosRetrievalFailure', () {
      test(
        'logs a $UnexpectedRemotePackageVersioningInfosRetrievalFailure',
        () {
          logger.logRemotePackageVersioningInfosRetrievalFailure(
            const UnexpectedRemotePackageVersioningInfosRetrievalFailure(),
          );
          verify(
            () => logger.err(
              'Unexpected remote package versioning infos retrieval failure.',
            ),
          ).called(1);
        },
      );

      group('logs a $InvalidRemotePackageVersioningInfoFailure', () {
        test('logs a $InvalidRemotePackageVersioningInfoMemberTypeFailure', () {
          logger.logRemotePackageVersioningInfosRetrievalFailure(
            const InvalidRemotePackageVersioningInfoMemberTypeFailure(
              key: 'versions',
              expectedType: List,
              value: '12345',
            ),
          );
          verify(
            () => logger.err(
              'Invalid remote package versioning info. '
              'The `versions` member is expected to be a `$List`. '
              'Actual value: `12345`.',
            ),
          ).called(1);
        });

        test(
          'logs a $InvalidRemotePackageVersioningInfoMemberValueFailure',
          () {
            logger.logRemotePackageVersioningInfosRetrievalFailure(
              const InvalidRemotePackageVersioningInfoMemberValueFailure(
                key: 'versions',
                value: '12345',
              ),
            );
            verify(
              () => logger.err(
                'Invalid remote package versioning info. '
                'The `versions` member value is '
                'invalid. '
                'Actual value: `12345`.',
              ),
            ).called(1);
            logger.logRemotePackageVersioningInfosRetrievalFailure(
              const InvalidRemotePackageVersioningInfoMemberValueFailure(
                key: 'versions',
                value: '12345',
                hint: 'a valid List',
              ),
            );
            verify(
              () => logger.err(
                'Invalid remote package versioning info. '
                'The `versions` member value is '
                'expected to be a valid List. '
                'Actual value: `12345`.',
              ),
            ).called(1);
          },
        );
      });
    });
  });
}

Map<String, Object?> _release(String version, String sdk, {Object? retracted}) {
  return {
    'version': version,
    'pubspec': {
      'environment': {'sdk': sdk},
    },
    'retracted': ?retracted,
  };
}

void _stubVersions(
  http.Client httpClient,
  List<Map<String, Object?>> versions,
) {
  when(() => (httpClient as _MockHttpClient).get(any())).thenAnswer(
    (_) async =>
        http.Response(jsonEncode({'versions': versions}), HttpStatus.ok),
  );
}

HostedDartPubGlobalActivateCliExecutionScope _pubGlobal(String version) {
  return HostedDartPubGlobalActivateCliExecutionScope(
    name: 'coverde',
    version: Version.parse(version),
    url: 'https://pub.dev',
  );
}

String _sdkDirectory({String? version, bool versionFileIsDirectory = false}) {
  final directory = Directory.systemTemp.createTempSync('coverde_sdk');
  addTearDown(() => directory.deleteSync(recursive: true));
  final versionPath = p.join(directory.path, 'version');
  if (versionFileIsDirectory) {
    Directory(versionPath).createSync();
  } else if (version != null) {
    File(versionPath).writeAsStringSync('$version\n');
  }
  return directory.path;
}
