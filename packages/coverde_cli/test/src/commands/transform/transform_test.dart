// cspell:ignore FILETIME rstrtmgr
import 'dart:async';
import 'dart:convert' show Encoding, utf8;

import 'package:coverde/src/commands/commands.dart';
import 'package:coverde/src/entities/entities.dart';
import 'package:coverde/src/utils/utils.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:universal_io/io.dart';

final class _MockLogger extends Mock implements Logger {}

final class _MockPackageVersionManager extends Mock
    implements PackageVersionManager {}

final class _FakeCoverdeCommandRunner extends CoverdeCommandRunner {
  _FakeCoverdeCommandRunner({
    required super.logger,
    required super.packageVersionManager,
  });

  @override
  Future<void> run(Iterable<String> args) {
    return super.run([
      ...args,
      '''--${CoverdeCommandRunner.updateCheckOptionName}=${UpdateCheckMode.disabled.identifier}''',
    ]);
  }
}

void main() {
  group('$TransformCommand', () {
    late Logger logger;
    late PackageVersionManager packageVersionManager;
    late CoverdeCommandRunner cmdRunner;

    setUp(() {
      logger = _MockLogger();
      packageVersionManager = _MockPackageVersionManager();
      when(() => packageVersionManager.logger).thenReturn(logger);
      cmdRunner = _FakeCoverdeCommandRunner(
        logger: logger,
        packageVersionManager: packageVersionManager,
      );
    });

    tearDown(() {
      verifyNoMoreInteractions(logger);
    });

    test('description | returns transform command description', () {
      const expected = '''
Transform a coverage trace file.

Apply a sequence of transformations to the coverage data.
The coverage data is taken from the INPUT_LCOV_FILE file and written to the OUTPUT_LCOV_FILE file.

Presets can be defined in coverde.yaml under the `transformations` key.''';

      final result = TransformCommand().description;

      expect(result.trim(), expected.trim());
    });

    test('name | returns "transform"', () {
      expect(TransformCommand().name, 'transform');
    });

    test('takesArguments | returns false', () {
      expect(TransformCommand().takesArguments, isFalse);
    });

    group('run', () {
      test('a file with no line rate misses a coverage comparison', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-functions-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final input = File(p.join(directory.path, 'lcov.info'))
          ..writeAsStringSync('''
SF:lib/fn.dart
FN:1,main
FNDA:1,main
end_of_record
SF:lib/lines.dart
DA:1,1
end_of_record
''');
        final kept = File(p.join(directory.path, 'kept.info'));
        final skipped = File(p.join(directory.path, 'skipped.info'));

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          input.path,
          '--${TransformCommand.outputOption}',
          kept.path,
          '--${TransformCommand.transformationsOption}',
          'keep-by-coverage=gte|0',
        ]);
        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          input.path,
          '--${TransformCommand.outputOption}',
          skipped.path,
          '--${TransformCommand.transformationsOption}',
          'skip-by-coverage=gte|0',
        ]);

        expect(kept.readAsStringSync(), contains('SF:lib/lines.dart'));
        expect(kept.readAsStringSync(), isNot(contains('SF:lib/fn.dart')));
        expect(skipped.readAsStringSync(), contains('SF:lib/fn.dart'));
        expect(
          skipped.readAsStringSync(),
          isNot(contains('SF:lib/lines.dart')),
        );
      });

      test(
        '--${TransformCommand.explainFlag} | prints resolved steps and exits '
        'without modifying files',
        () async {
          final directory = Directory.systemTemp.createTempSync(
            'coverde-transform-test-',
          );
          addTearDown(() => directory.deleteSync(recursive: true));
          final inputPath = p.join(directory.path, 'coverage.info');
          File(inputPath)
            ..createSync()
            ..writeAsStringSync('''
SF:lib/foo.dart
DA:1,1
LF:1
LH:1
end_of_record
''');

          await cmdRunner.run([
            'transform',
            '--${TransformCommand.inputOption}',
            inputPath,
            '--${TransformCommand.explainFlag}',
            '--${TransformCommand.transformationsOption}',
            'keep-by-regex=lib/.*',
            '--${TransformCommand.transformationsOption}',
            'skip-by-glob=**/*.g.dart',
          ]);

          verify(
            () => logger.info('1. keep-by-regex pattern=lib/.*'),
          ).called(1);
          verify(
            () => logger.info('2. skip-by-glob pattern=**/*.g.dart'),
          ).called(1);
          expect(
            File(p.join(directory.path, 'transformed.info')).existsSync(),
            isFalse,
          );
        },
      );

      test('--${TransformCommand.explainFlag} with preset '
          '| prints steps with preset chain suffix', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final configPath = p.join(directory.path, 'coverde.yaml');
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(
            'SF:lib/foo.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record',
          );
        File(configPath)
          ..createSync()
          ..writeAsStringSync('''
transformations:
  my-preset:
    - type: keep-by-regex
      regex: "lib/.*"
''');

        await IOOverrides.runZoned(() async {
          await cmdRunner.run([
            'transform',
            '--${TransformCommand.inputOption}',
            inputPath,
            '--${TransformCommand.explainFlag}',
            '--${TransformCommand.transformationsOption}',
            'preset=my-preset',
          ]);
        }, getCurrentDirectory: () => directory);

        verify(
          () => logger.info(
            '1. keep-by-regex pattern=lib/.*   (from preset my-preset)',
          ),
        ).called(1);
      });

      test('--${TransformCommand.inputOption}=<file> '
          '--${TransformCommand.outputOption}=<file> '
          '--${TransformCommand.transformationsOption}=keep-by-regex=<regex> '
          '| keeps only files matching regex', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        const keptPath = 'lib/src/foo.dart';
        const skippedPath = 'test/foo_test.dart';
        const inputContent =
            '''
SF:$keptPath
DA:1,1
LF:1
LH:1
end_of_record
SF:$skippedPath
DA:1,1
LF:1
LH:1
end_of_record
''';
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(inputContent);

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          inputPath,
          '--${TransformCommand.outputOption}',
          outputPath,
          '--${TransformCommand.transformationsOption}',
          r'keep-by-regex=lib[/\\\\].*',
        ]);

        final outContent = File(outputPath).readAsStringSync();
        expect(outContent, contains('SF:$keptPath'));
        expect(outContent, isNot(contains('SF:$skippedPath')));
      });

      test('--${TransformCommand.inputOption}=<file> '
          '--${TransformCommand.outputOption}=<file> '
          '--${TransformCommand.transformationsOption}=skip-by-regex=<regex> '
          '| skips files matching regex', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        const keptPath = 'lib/foo.dart';
        const skippedPath = 'test/bar_test.dart';
        const inputContent =
            '''
SF:$keptPath
DA:1,1
LF:1
LH:1
end_of_record
SF:$skippedPath
DA:1,1
LF:1
LH:1
end_of_record
''';
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(inputContent);

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          inputPath,
          '--${TransformCommand.outputOption}',
          outputPath,
          '--${TransformCommand.transformationsOption}',
          r'skip-by-regex=test[/\\\\].*',
        ]);

        final outContent = File(outputPath).readAsStringSync();
        expect(outContent, contains('SF:$keptPath'));
        expect(outContent, isNot(contains('SF:$skippedPath')));
      });

      test('--${TransformCommand.inputOption}=<file> '
          '--${TransformCommand.outputOption}=<file> '
          '--${TransformCommand.transformationsOption}=keep-by-glob=<glob> '
          '| keeps only files matching glob', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        const keptPath = 'lib/foo.dart';
        const skippedPath = 'bin/bar.dart';
        const inputContent =
            '''
SF:$keptPath
DA:1,1
LF:1
LH:1
end_of_record
SF:$skippedPath
DA:1,1
LF:1
LH:1
end_of_record
''';
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(inputContent);

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          inputPath,
          '--${TransformCommand.outputOption}',
          outputPath,
          '--${TransformCommand.transformationsOption}',
          'keep-by-glob=lib/*.dart',
        ]);

        final outContent = File(outputPath).readAsStringSync();
        expect(outContent, contains('SF:$keptPath'));
        expect(outContent, isNot(contains('SF:$skippedPath')));
      });

      test('--${TransformCommand.inputOption}=<file> '
          '--${TransformCommand.outputOption}=<file> '
          '--${TransformCommand.transformationsOption}=keep-by-glob=<glob> '
          '| matches a backslash coverage path', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        File(inputPath).writeAsStringSync(
          'SF:lib\\app.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record\n'
          'SF:bin\\bar.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record\n',
        );

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          inputPath,
          '--${TransformCommand.outputOption}',
          outputPath,
          '--${TransformCommand.transformationsOption}',
          'keep-by-glob=lib/*.dart',
        ]);

        final outContent = File(outputPath).readAsStringSync();
        expect(outContent, contains(r'SF:lib\app.dart'));
        expect(outContent, isNot(contains(r'SF:bin\bar.dart')));
      });

      test('--${TransformCommand.inputOption}=<file> '
          '--${TransformCommand.outputOption}=<file> '
          '--${TransformCommand.transformationsOption}=skip-by-glob=<glob> '
          '| skips files matching glob', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        const keptPath = 'lib/foo.dart';
        const skippedPath = 'lib/foo.g.dart';
        const inputContent =
            '''
SF:$keptPath
DA:1,1
LF:1
LH:1
end_of_record
SF:$skippedPath
DA:1,1
LF:1
LH:1
end_of_record
''';
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(inputContent);

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          inputPath,
          '--${TransformCommand.outputOption}',
          outputPath,
          '--${TransformCommand.transformationsOption}',
          'skip-by-glob=**/*.g.dart',
        ]);

        final outContent = File(outputPath).readAsStringSync();
        expect(outContent, contains('SF:$keptPath'));
        expect(outContent, isNot(contains('SF:$skippedPath')));
      });

      test('--${TransformCommand.inputOption}=<file> '
          '--${TransformCommand.outputOption}=<file> '
          // Long CLI option usage
          // ignore: lines_longer_than_80_chars
          '--${TransformCommand.transformationsOption}=keep-by-coverage=<comparison> '
          '| keeps only files matching coverage comparison', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        const keptPath = 'lib/foo.dart';
        const skippedPath = 'lib/bar.dart';
        const inputContent =
            '''
SF:$keptPath
DA:1,1
DA:2,2
LF:2
LH:2
end_of_record
SF:$skippedPath
DA:1,1
DA:2,0
LF:2
LH:1
end_of_record
          ''';
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(inputContent);

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          inputPath,
          '--${TransformCommand.outputOption}',
          outputPath,
          '--${TransformCommand.transformationsOption}',
          'keep-by-coverage=gte|75',
        ]);

        final outContent = File(outputPath).readAsStringSync();
        expect(outContent, contains('SF:$keptPath'));
        expect(outContent, isNot(contains('SF:$skippedPath')));
      });

      test('--${TransformCommand.inputOption}=<file> '
          '--${TransformCommand.outputOption}=<file> '
          // Long CLI option usage
          // ignore: lines_longer_than_80_chars
          '--${TransformCommand.transformationsOption}=skip-by-coverage=<comparison> '
          '| skips files matching coverage comparison', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        const keptPath = 'lib/foo.dart';
        const skippedPath = 'lib/bar.dart';
        const inputContent =
            '''
SF:$keptPath
DA:1,1
DA:2,2
LF:2
LH:2
end_of_record
SF:$skippedPath
DA:1,1
DA:2,0
LF:2
LH:1
end_of_record
          ''';
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(inputContent);

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          inputPath,
          '--${TransformCommand.outputOption}',
          outputPath,
          '--${TransformCommand.transformationsOption}',
          'skip-by-coverage=lt|75',
        ]);

        final outContent = File(outputPath).readAsStringSync();
        expect(outContent, contains('SF:$keptPath'));
        expect(outContent, isNot(contains('SF:$skippedPath')));
      });

      test('--${TransformCommand.inputOption}=<file> '
          '--${TransformCommand.outputOption}=<file> '
          '--${TransformCommand.transformationsOption}=relative=<base-path> '
          '| rewrites paths to be relative to base path', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        final absolutePath = p.joinAll([directory.path, 'lib', 'foo.dart']);
        final inputContent =
            '''
SF:$absolutePath
DA:1,1
LF:1
LH:1
end_of_record
''';
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(inputContent);

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          inputPath,
          '--${TransformCommand.outputOption}',
          outputPath,
          '--${TransformCommand.transformationsOption}',
          'relative=${directory.path}',
        ]);

        final outContent = File(outputPath).readAsStringSync();
        expect(outContent, contains('lib'));
        expect(outContent, contains('foo.dart'));
        expect(outContent, isNot(contains(directory.path)));
      });

      test('--${TransformCommand.transformationsOption}=keep-by-regex '
          '| writes a source path with its own root', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        File(inputPath).writeAsStringSync(
          'SF:lib\\app.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record\n',
        );

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          inputPath,
          '--${TransformCommand.outputOption}',
          outputPath,
          '--${TransformCommand.transformationsOption}',
          'keep-by-regex=app',
        ]);

        expect(
          File(outputPath).readAsStringSync(),
          contains(r'SF:lib\app.dart'),
        );
      });

      test(
        '--${TransformCommand.transformationsOption}=relative=<base-path> '
        '| fails when the coverage path cannot be resolved on this host',
        () async {
          final directory = Directory.systemTemp.createTempSync(
            'coverde-transform-test-',
          );
          addTearDown(() => directory.deleteSync(recursive: true));
          final inputPath = p.join(directory.path, 'in.info');
          final sourcePath = Platform.isWindows ? '/abs/a.dart' : 'C:/a.dart';
          File(inputPath).writeAsStringSync(
            'SF:$sourcePath\nDA:1,1\nLF:1\nLH:1\nend_of_record\n',
          );

          final action = cmdRunner.run([
            'transform',
            '--${TransformCommand.inputOption}',
            inputPath,
            '--${TransformCommand.outputOption}',
            p.join(directory.path, 'out.info'),
            '--${TransformCommand.transformationsOption}',
            'relative=${directory.path}',
          ]);

          expect(
            action,
            throwsA(
              isA<CoverdeTransformUnresolvedCoveragePathFailure>().having(
                (failure) => failure.readableMessage,
                'readableMessage',
                contains('cannot be resolved on this operating system'),
              ),
            ),
          );
        },
      );

      test('--${TransformCommand.modeOption}=w '
          '| overrides output file content', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        const existingContent = '''
SF:existing.dart
DA:1,1
LF:1
LH:1
end_of_record
''';
        const newContent = '''
SF:new.dart
DA:1,1
LF:1
LH:1
end_of_record
''';
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(newContent);
        File(outputPath)
          ..createSync()
          ..writeAsStringSync(existingContent);

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          inputPath,
          '--${TransformCommand.outputOption}',
          outputPath,
          '--${TransformCommand.modeOption}',
          'w',
        ]);

        expect(File(outputPath).readAsStringSync(), newContent.trim());
      });

      test('--${TransformCommand.modeOption}=a '
          '| appends to output file content', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        const existingContent = '''
SF:existing.dart
DA:1,1
LF:1
LH:1
end_of_record
''';
        const newContent = '''
SF:new.dart
DA:1,1
LF:1
LH:1
end_of_record
''';
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(newContent);
        File(outputPath)
          ..createSync()
          ..writeAsStringSync(existingContent);

        await cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          inputPath,
          '--${TransformCommand.outputOption}',
          outputPath,
          '--${TransformCommand.modeOption}',
          'a',
        ]);

        expect(
          File(outputPath).readAsStringSync(),
          '$existingContent\n${newContent.trim()}',
        );
      });

      test('when coverde.yaml is invalid '
          '| throws $CoverdeTransformInvalidConfigFileFailure', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final configPath = p.join(directory.path, 'coverde.yaml');
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(
            'SF:lib/foo.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record',
          );
        File(configPath)
          ..createSync()
          ..writeAsStringSync('invalid: [');

        await IOOverrides.runZoned(() async {
          Future<void> action() => cmdRunner.run([
            'transform',
            '--${TransformCommand.inputOption}',
            inputPath,
          ]);

          expect(
            action,
            throwsA(isA<CoverdeTransformInvalidConfigFileFailure>()),
          );
        }, getCurrentDirectory: () => directory);
      });

      test('| throws $CoverdeTransformFileReadFailure '
          'when reading coverde.yaml fails', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final inputFile = File(inputPath)
          ..createSync()
          ..writeAsStringSync(
            'SF:lib/foo.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record',
          );
        final configPath = p.join(directory.path, 'coverde.yaml');
        File(configPath).createSync();

        await IOOverrides.runZoned(
          () async {
            Future<void> action() => cmdRunner.run([
              'transform',
              '--${TransformCommand.inputOption}',
              inputPath,
            ]);

            expect(
              action,
              throwsA(
                isA<CoverdeTransformFileReadFailure>().having(
                  (e) => e.filePath,
                  'filePath',
                  configPath,
                ),
              ),
            );
          },
          getCurrentDirectory: () => directory,
          createFile: (filePath) {
            if (filePath.endsWith('coverde.yaml') ||
                p.normalize(filePath) == p.normalize(configPath)) {
              return _TransformTestFile(
                path: filePath,
                readAsStringSync: () =>
                    throw FileSystemException('Cannot read config', filePath),
              );
            }
            if (p.normalize(filePath) == p.normalize(inputPath)) {
              return inputFile;
            }
            throw UnsupportedError(
              'This file $filePath should not be opened in this test',
            );
          },
        );
      });

      test('--${TransformCommand.inputOption}=<absent_file> '
          '| throws $CoverdeTransformTraceFileNotFoundFailure', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final absentPath = p.join(directory.path, 'absent.info');
        expect(File(absentPath).existsSync(), isFalse);

        Future<void> action() => cmdRunner.run([
          'transform',
          '--${TransformCommand.inputOption}',
          absentPath,
        ]);

        expect(
          action,
          throwsA(
            isA<CoverdeTransformTraceFileNotFoundFailure>().having(
              (e) => e.traceFilePath,
              'traceFilePath',
              p.absolute(absentPath),
            ),
          ),
        );
      });

      test(
        '--${TransformCommand.transformationsOption}=<invalid_regex> '
        '| throws $CoverdeTransformInvalidTransformCliOptionFailure',
        () async {
          final directory = Directory.systemTemp.createTempSync(
            'coverde-transform-test-',
          );
          addTearDown(() => directory.deleteSync(recursive: true));
          final inputPath = p.join(directory.path, 'in.info');
          File(inputPath)
            ..createSync()
            ..writeAsStringSync(
              'SF:lib/foo.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record',
            );
          const invalidRegex = '[invalid';

          Future<void> action() => cmdRunner.run([
            'transform',
            '--${TransformCommand.inputOption}',
            inputPath,
            '--${TransformCommand.transformationsOption}',
            'keep-by-regex=$invalidRegex',
          ]);

          expect(
            action,
            throwsA(isA<CoverdeTransformInvalidTransformCliOptionFailure>()),
          );
        },
      );

      test('--${TransformCommand.inputOption}=<file> '
          '--${TransformCommand.outputOption}=<file> '
          '--${TransformCommand.transformationsOption}=preset=<name> '
          '| expands preset from coverde.yaml and applies steps', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        final configPath = p.join(directory.path, 'coverde.yaml');
        const configYaml = r'''
transformations:
  my-preset:
    - type: keep-by-regex
      regex: "lib[/\\\\].*"
    - type: skip-by-glob
      glob: "**/*.g.dart"
''';
        const inputContent = '''
SF:lib/foo.dart
DA:1,1
LF:1
LH:1
end_of_record
SF:test/foo_test.dart
DA:1,1
LF:1
LH:1
end_of_record
SF:lib/bar.g.dart
DA:1,1
LF:1
LH:1
end_of_record
''';
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(inputContent);
        File(configPath)
          ..createSync()
          ..writeAsStringSync(configYaml);

        await IOOverrides.runZoned(() async {
          await cmdRunner.run([
            'transform',
            '--${TransformCommand.inputOption}',
            inputPath,
            '--${TransformCommand.outputOption}',
            outputPath,
            '--${TransformCommand.transformationsOption}',
            'preset=my-preset',
          ]);
        }, getCurrentDirectory: () => directory);

        final outContent = File(outputPath).readAsStringSync();
        expect(outContent, contains('lib/foo.dart'));
        expect(outContent, isNot(contains('test/foo_test.dart')));
        expect(outContent, isNot(contains('bar.g.dart')));
      });

      test('--${TransformCommand.explainFlag} '
          '--${TransformCommand.transformationsOption}=preset '
          '| prints the authored file and nested preset', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final sharedDir = Directory(p.join(directory.path, 'shared'))
          ..createSync();
        final sharedConfig = File(p.join(sharedDir.path, 'coverde.yaml'))
          ..writeAsStringSync('''
transformations:
  outer:
    - type: preset
      name: inner
  inner:
    - type: skip-by-glob
      glob: "**/*.g.dart"
''');
        final inputPath = p.join(directory.path, 'in.info');
        final sharedRelative = '${p.basename(sharedDir.path)}/coverde.yaml';
        File(inputPath).writeAsStringSync(
          'SF:lib/foo.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record',
        );

        await IOOverrides.runZoned(() async {
          await cmdRunner.run([
            'transform',
            '--${TransformCommand.inputOption}',
            inputPath,
            '--${TransformCommand.explainFlag}',
            '--${TransformCommand.transformationsOption}',
            'preset={file: $sharedRelative, name: outer}',
          ]);
        }, getCurrentDirectory: () => directory);

        verify(
          () => logger.info(
            '1. skip-by-glob pattern=**/*.g.dart   '
            '(from preset outer in shared/coverde.yaml → inner)',
          ),
        ).called(1);
        expect(sharedConfig.existsSync(), isTrue);
      });

      test('--${TransformCommand.transformationsOption}=preset '
          '| applies steps from the external preset', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final configPath = p.join(directory.path, 'shared.yaml');
        final inputPath = p.join(directory.path, 'in.info');
        final outputPath = p.join(directory.path, 'out.info');
        File(configPath).writeAsStringSync(r'''
transformations:
  ci-workflow:
    - type: keep-by-regex
      regex: "lib[/\\\\].*"
    - type: skip-by-glob
      glob: "**/*.g.dart"
''');
        const inputContent = '''
SF:lib/foo.dart
DA:1,1
LF:1
LH:1
end_of_record
SF:test/foo_test.dart
DA:1,1
LF:1
LH:1
end_of_record
SF:lib/bar.g.dart
DA:1,1
LF:1
LH:1
end_of_record
''';
        File(inputPath).writeAsStringSync(inputContent);
        final quotedPath = "'${configPath.replaceAll("'", "''")}'";

        await IOOverrides.runZoned(() async {
          await cmdRunner.run([
            'transform',
            '--${TransformCommand.inputOption}',
            inputPath,
            '--${TransformCommand.outputOption}',
            outputPath,
            '--${TransformCommand.transformationsOption}',
            'preset={file: $quotedPath, name: ci-workflow}',
          ]);
        }, getCurrentDirectory: () => directory);

        final outContent = File(outputPath).readAsStringSync();
        expect(outContent, contains('lib/foo.dart'));
        expect(outContent, isNot(contains('test/foo_test.dart')));
        expect(outContent, isNot(contains('bar.g.dart')));
      });

      test(
        '--${TransformCommand.transformationsOption}=preset=<name> '
        '| resolves an external preset relative to the file that cites it',
        () async {
          final directory = Directory.systemTemp.createTempSync(
            'coverde-transform-test-',
          );
          addTearDown(() => directory.deleteSync(recursive: true));
          final appDir = Directory(p.join(directory.path, 'packages', 'app'))
            ..createSync(recursive: true);
          final sharedDir = Directory(
            p.join(directory.path, 'packages', 'shared', 'nested'),
          )..createSync(recursive: true);
          File(p.join(appDir.path, 'coverde.yaml')).writeAsStringSync('''
transformations:
  local:
    - type: preset
      file: ../shared/coverde.yaml
      name: mid
''');
          File(
            p.join(directory.path, 'packages', 'shared', 'coverde.yaml'),
          ).writeAsStringSync('''
transformations:
  mid:
    - type: preset
      file: nested/coverde.yaml
      name: leaf
''');
          File(p.join(sharedDir.path, 'coverde.yaml')).writeAsStringSync('''
transformations:
  leaf:
    - type: skip-by-glob
      glob: "**/*.g.dart"
''');
          final inputPath = p.join(appDir.path, 'in.info');
          File(inputPath).writeAsStringSync(
            'SF:lib/foo.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record',
          );

          await IOOverrides.runZoned(() async {
            await cmdRunner.run([
              'transform',
              '--${TransformCommand.inputOption}',
              inputPath,
              '--${TransformCommand.explainFlag}',
              '--${TransformCommand.transformationsOption}',
              'preset=local',
            ]);
          }, getCurrentDirectory: () => appDir);

          verify(
            () => logger.info(
              '1. skip-by-glob pattern=**/*.g.dart   '
              '(from preset local → mid in ../shared/coverde.yaml → '
              'leaf in nested/coverde.yaml)',
            ),
          ).called(1);
        },
      );

      test('--${TransformCommand.transformationsOption}=preset '
          '| throws $CoverdeTransformExternalPresetFileNotFoundFailure '
          'when the file is missing', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final missingPath = p.join(directory.path, 'missing.yaml');

        await IOOverrides.runZoned(() async {
          Future<void> action() => cmdRunner.run([
            'transform',
            '--${TransformCommand.explainFlag}',
            '--${TransformCommand.transformationsOption}',
            'preset={file: missing.yaml, name: ci-workflow}',
          ]);

          expect(
            action,
            throwsA(
              isA<CoverdeTransformExternalPresetFileNotFoundFailure>().having(
                (failure) => failure.filePath,
                'filePath',
                p.normalize(missingPath),
              ),
            ),
          );
        }, getCurrentDirectory: () => directory);
      });

      test('--${TransformCommand.transformationsOption}=preset '
          '| throws $CoverdeTransformFileReadFailure '
          'when the external file cannot be read', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final configPath = p.join(directory.path, 'shared.yaml');
        File(configPath).writeAsStringSync('''
transformations:
  ci-workflow:
    - type: skip-by-glob
      glob: "**/*.g.dart"
''');

        await IOOverrides.runZoned(
          () async {
            Future<void> action() => cmdRunner.run([
              'transform',
              '--${TransformCommand.explainFlag}',
              '--${TransformCommand.transformationsOption}',
              'preset={file: shared.yaml, name: ci-workflow}',
            ]);

            expect(
              action,
              throwsA(
                isA<CoverdeTransformFileReadFailure>().having(
                  (failure) => failure.filePath,
                  'filePath',
                  p.normalize(configPath),
                ),
              ),
            );
          },
          getCurrentDirectory: () => directory,
          createFile: (filePath) {
            if (p.normalize(filePath) == p.normalize(configPath)) {
              return _TransformTestFile(
                path: filePath,
                readAsStringSync: () => throw FileSystemException(
                  'Cannot read external config',
                  filePath,
                ),
              );
            }
            throw UnsupportedError(
              'This file $filePath should not be opened in this test',
            );
          },
        );
      });

      test('--${TransformCommand.transformationsOption}=preset '
          '| throws $CoverdeTransformInvalidConfigFileFailure '
          'when the external file is invalid', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final configPath = p.join(directory.path, 'shared.yaml');
        File(configPath).writeAsStringSync('transformations: [');

        await IOOverrides.runZoned(() async {
          Future<void> action() => cmdRunner.run([
            'transform',
            '--${TransformCommand.explainFlag}',
            '--${TransformCommand.transformationsOption}',
            'preset={file: shared.yaml, name: ci-workflow}',
          ]);

          expect(
            action,
            throwsA(
              isA<CoverdeTransformInvalidConfigFileFailure>().having(
                (failure) => failure.configPath,
                'configPath',
                p.normalize(configPath),
              ),
            ),
          );
        }, getCurrentDirectory: () => directory);
      });

      test('--${TransformCommand.transformationsOption}=preset '
          '| throws $CoverdeTransformUnknownExternalPresetFailure '
          'when the preset name is missing', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        File(p.join(directory.path, 'shared.yaml')).writeAsStringSync('''
transformations:
  other:
    - type: skip-by-glob
      glob: "**/*.g.dart"
''');

        await IOOverrides.runZoned(() async {
          Future<void> action() => cmdRunner.run([
            'transform',
            '--${TransformCommand.explainFlag}',
            '--${TransformCommand.transformationsOption}',
            'preset={file: shared.yaml, name: missing}',
          ]);

          expect(
            action,
            throwsA(
              isA<CoverdeTransformUnknownExternalPresetFailure>()
                  .having(
                    (failure) => failure.presetName,
                    'presetName',
                    'missing',
                  )
                  .having(
                    (failure) => failure.filePath,
                    'filePath',
                    'shared.yaml',
                  )
                  .having(
                    (failure) => failure.availablePresets,
                    'availablePresets',
                    ['other'],
                  ),
            ),
          );
        }, getCurrentDirectory: () => directory);
      });

      test('--${TransformCommand.transformationsOption}=preset '
          '| throws $CoverdeTransformExternalPresetCycleFailure '
          'when external presets form a cycle', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final aDir = Directory(p.join(directory.path, 'a'))..createSync();
        final bDir = Directory(p.join(directory.path, 'b'))..createSync();
        File(p.join(aDir.path, 'coverde.yaml')).writeAsStringSync('''
transformations:
  a-preset:
    - type: preset
      file: ../b/coverde.yaml
      name: b-preset
''');
        File(p.join(bDir.path, 'coverde.yaml')).writeAsStringSync('''
transformations:
  b-preset:
    - type: preset
      file: ../a/coverde.yaml
      name: a-preset
''');

        await IOOverrides.runZoned(() async {
          Future<void> action() => cmdRunner.run([
            'transform',
            '--${TransformCommand.explainFlag}',
            '--${TransformCommand.transformationsOption}',
            'preset={file: ../b/coverde.yaml, name: b-preset}',
          ]);

          expect(
            action,
            throwsA(
              isA<CoverdeTransformExternalPresetCycleFailure>()
                  .having((failure) => failure.cycle, 'cycle', [
                    'b-preset in ../b/coverde.yaml',
                    'a-preset in ../a/coverde.yaml',
                    'b-preset in ../b/coverde.yaml',
                  ]),
            ),
          );
        }, getCurrentDirectory: () => aDir);
      });

      test('--${TransformCommand.transformationsOption}=preset '
          '| throws $CoverdeTransformExternalPresetCycleFailure '
          'when a directory symlink repeats the same preset', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final real = Directory(p.join(directory.path, 'real'))..createSync();
        File(p.join(real.path, 'coverde.yaml')).writeAsStringSync('''
transformations:
  loop:
    - type: preset
      file: via/coverde.yaml
      name: loop
''');
        try {
          Link(p.join(real.path, 'via')).createSync(real.path);
        } on FileSystemException {
          markTestSkipped('Directory symlinks are unavailable.');
        }

        await IOOverrides.runZoned(() async {
          Future<void> action() => cmdRunner.run([
            'transform',
            '--${TransformCommand.explainFlag}',
            '--${TransformCommand.transformationsOption}',
            'preset={file: coverde.yaml, name: loop}',
          ]);

          expect(
            action,
            throwsA(
              isA<CoverdeTransformExternalPresetCycleFailure>().having(
                (failure) => failure.cycle,
                'cycle',
                ['loop in coverde.yaml', 'loop in via/coverde.yaml'],
              ),
            ),
          );
        }, getCurrentDirectory: () => real);
      });

      test('--${TransformCommand.transformationsOption}=preset '
          '| throws $CoverdeTransformFileReadFailure '
          'when the external file links cannot be resolved', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final configPath = p.join(directory.path, 'shared.yaml');
        File(configPath).writeAsStringSync('''
transformations:
  ci-workflow:
    - type: skip-by-glob
      glob: "**/*.g.dart"
''');

        await IOOverrides.runZoned(
          () async {
            Future<void> action() => cmdRunner.run([
              'transform',
              '--${TransformCommand.explainFlag}',
              '--${TransformCommand.transformationsOption}',
              'preset={file: shared.yaml, name: ci-workflow}',
            ]);

            expect(
              action,
              throwsA(
                isA<CoverdeTransformFileReadFailure>().having(
                  (failure) => failure.filePath,
                  'filePath',
                  p.normalize(configPath),
                ),
              ),
            );
          },
          getCurrentDirectory: () => directory,
          createFile: (filePath) {
            if (p.normalize(filePath) == p.normalize(configPath)) {
              return _TransformTestFile(
                path: filePath,
                resolveSymbolicLinksSync: () => throw FileSystemException(
                  'Cannot resolve external config',
                  filePath,
                ),
              );
            }
            throw UnsupportedError(
              'This file $filePath should not be opened in this test',
            );
          },
        );
      });

      test(
        '--${TransformCommand.transformationsOption}=<unsupported> '
        '| throws $CoverdeTransformInvalidTransformCliOptionFailure',
        () async {
          final directory = Directory.systemTemp.createTempSync(
            'coverde-transform-test-',
          );
          addTearDown(() => directory.deleteSync(recursive: true));
          final inputPath = p.join(directory.path, 'in.info');
          File(inputPath)
            ..createSync()
            ..writeAsStringSync(
              'SF:lib/foo.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record',
            );

          Future<void> action() => cmdRunner.run([
            'transform',
            '--${TransformCommand.inputOption}',
            inputPath,
            '--${TransformCommand.transformationsOption}',
            'unknown=value',
          ]);

          expect(
            action,
            throwsA(isA<CoverdeTransformInvalidTransformCliOptionFailure>()),
          );
        },
      );

      test('--${TransformCommand.inputOption}=<trace_file> '
          '--${TransformCommand.outputOption}=<output_file> '
          '| throws $CoverdeTransformDirectoryCreateFailure '
          'when output directory creation fails', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        File(inputPath)
          ..createSync()
          ..writeAsStringSync(
            'SF:lib/foo.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record',
          );
        final outputPath = p.join(directory.path, 'out.info');

        await IOOverrides.runZoned(() async {
          Future<void> action() => cmdRunner.run([
            'transform',
            '--${TransformCommand.inputOption}',
            inputPath,
            '--${TransformCommand.outputOption}',
            outputPath,
          ]);

          expect(
            action,
            throwsA(
              isA<CoverdeTransformDirectoryCreateFailure>().having(
                (e) => e.directoryPath,
                'directoryPath',
                p.dirname(outputPath),
              ),
            ),
          );
        }, createDirectory: (path) => _TransformTestDirectory(path: path));
      });

      test('--${TransformCommand.inputOption}=<trace_file> '
          '--${TransformCommand.outputOption}=<output_file> '
          '| throws $CoverdeTransformFileWriteFailure '
          'when output file write fails', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        final inputFile = File(inputPath)
          ..createSync()
          ..writeAsStringSync(
            'SF:lib/foo.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record',
          );
        final outputPath = p.join(directory.path, 'out.info');

        await IOOverrides.runZoned(
          () async {
            Future<void> action() => cmdRunner.run([
              'transform',
              '--${TransformCommand.inputOption}',
              inputPath,
              '--${TransformCommand.outputOption}',
              outputPath,
            ]);

            expect(
              action,
              throwsA(
                isA<CoverdeTransformFileWriteFailure>().having(
                  (e) => e.filePath,
                  'filePath',
                  outputPath,
                ),
              ),
            );
          },
          getCurrentDirectory: () => directory,
          createFile: (filePath) {
            if (p.basename(filePath) == 'in.info') return inputFile;
            if (p.basename(filePath) == 'out.info') {
              return _TransformTestFile(
                path: filePath,
                open: () => Future<RandomAccessFile>.error(
                  FileSystemException('Fake file write error', filePath),
                ),
              );
            }
            // The SF path is the source path. This test does not open it.
            if (filePath.contains('foo.dart')) {
              return _TransformTestFile(path: filePath);
            }
            throw UnsupportedError(
              'This file $filePath should not be opened in this test',
            );
          },
        );
      });

      test('--${TransformCommand.inputOption}=<trace_file> '
          '| throws $CoverdeTransformFileReadFailure '
          'when trace file read fails', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde-transform-test-',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final inputPath = p.join(directory.path, 'in.info');
        File(inputPath).createSync();
        final outputPath = p.join(directory.path, 'out.info');
        final outputFile = File(outputPath);

        await IOOverrides.runZoned(
          () async {
            Future<void> action() => cmdRunner.run([
              'transform',
              '--${TransformCommand.inputOption}',
              inputPath,
              '--${TransformCommand.outputOption}',
              outputPath,
            ]);

            expect(
              action,
              throwsA(
                isA<CoverdeTransformFileReadFailure>().having(
                  (e) => e.filePath,
                  'filePath',
                  inputPath,
                ),
              ),
            );
          },
          getCurrentDirectory: () => directory,
          createFile: (path) {
            if (p.basename(path) == 'in.info') {
              return _TransformTestFile(
                path: path,
                openRead: ([start, end]) => Stream<List<int>>.error(
                  FileSystemException('Fake file read error', path),
                ),
              );
            }
            if (p.basename(path) == 'out.info') return outputFile;
            throw UnsupportedError(
              'This file $path should not be opened in this test',
            );
          },
        );
      });
    });
  });

  group('$TransformCommand', () {
    group('run', () {
      test('concurrent transforms wait on the output lock, '
          'then append after release', () async {
        // coverage.merge appends one transform per package into one trace.
        final root = Directory.systemTemp.createTempSync(
          'coverde-transform-lock-',
        );
        final handles = <_MergeHandle>[];
        addTearDown(() async {
          for (final handle in handles) {
            handle.process.kill();
          }
          for (final handle in handles) {
            try {
              await handle.process.exitCode.timeout(const Duration(seconds: 5));
            } on TimeoutException {
              // The process was killed and did not report an exit code.
            }
          }
          if (root.existsSync()) root.deleteSync(recursive: true);
        });

        final script = _coverdeScript();
        final prepared = _prepareMerge(root);
        final outputPath = p.join(root.path, 'merged.lcov.info');
        final program = p.join(
          root.path,
          Platform.isWindows ? 'coverde.exe' : 'coverde',
        );
        final compile = await Process.run(Platform.resolvedExecutable, [
          'compile',
          'exe',
          script,
          '-o',
          program,
        ], workingDirectory: p.dirname(p.dirname(script)));
        expect(
          compile.exitCode,
          0,
          reason: _mergeOutput(compile.stdout, compile.stderr),
        );

        final soloWatch = Stopwatch()..start();
        final solo = await Process.run(
          program,
          _mergeArgs(
            input: prepared.commands.first.input,
            output: p.join(root.path, 'warmup.lcov.info'),
            transformations: prepared.commands.first.transformations,
          ),
          workingDirectory: root.path,
        );
        soloWatch.stop();
        expect(
          solo.exitCode,
          0,
          reason: _mergeOutput(solo.stdout, solo.stderr),
        );

        // Each child blocks when it opens the file.
        // Release once all of them have.
        final guard = await File(outputPath).open(mode: FileMode.writeOnly);
        try {
          await guard.lock(FileLock.blockingExclusive);
          final exitedPids = <int>{};
          Future<void> failIfWrote() async {
            // Same handle as the lock. A second open would drop it.
            final length = await guard.length();
            if (exitedPids.isEmpty && length == 0) return;
            final details = [
              for (final handle in handles)
                if (exitedPids.contains(handle.process.pid))
                  (await _describeMerge(handle)).text,
            ];
            fail(
              'A transform wrote or finished while the output lock was '
              'held.\n'
              'File length: $length.\n'
              '${details.join('\n')}',
            );
          }

          try {
            await Future.wait([
              for (final command in prepared.commands)
                _startMerge(
                  program: program,
                  root: root,
                  command: command,
                  outputPath: outputPath,
                  handles: handles,
                  exitedPids: exitedPids,
                ),
            ]);
            final childPids = handles
                .map((handle) => handle.process.pid)
                .toSet();
            final budget = _mergeHoldFor(soloWatch.elapsed);
            final wait = Stopwatch()..start();
            while (true) {
              await failIfWrote();
              final openPids = Platform.isLinux
                  ? _linuxPidsWithFile(childPids, outputPath)
                  : await _pidsWithOutputOpen(childPids, outputPath);
              if (childPids.every(openPids.contains)) {
                // The scan can outlive the length read above.
                await failIfWrote();
                break;
              }
              if (wait.elapsed >= budget) {
                fail(
                  'A transform did not open the output file while the lock '
                  'was held.\n'
                  'Open: ${openPids.length} of ${childPids.length}.',
                );
              }
              await Future<void>.delayed(const Duration(milliseconds: 100));
            }
          } finally {
            await guard.unlock();
          }
        } finally {
          await guard.close();
        }

        final results = await Future.wait(handles.map(_describeMerge));
        for (final result in results) {
          expect(result.exitCode, 0, reason: result.text);
        }

        final merged = File(outputPath).readAsStringSync();
        final CoverageDocument document;
        try {
          document = CoverageDocument.parse(merged);
        } on CoverageTraceFormatFailure catch (failure) {
          fail('${failure.readableMessage}\n$merged');
        }
        expect({
          for (final file in document.files)
            file.path: [
              for (final line in file.lines) (line.number, line.hits),
            ],
        }, prepared.expected);
      }, timeout: const Timeout(Duration(minutes: 3)));
    });
  });
}

final class _TransformTestDirectory extends Fake implements Directory {
  _TransformTestDirectory({required this.path});

  @override
  final String path;

  @override
  void createSync({bool recursive = false}) {
    throw FileSystemException('Fake directory creation error', path);
  }
}

final class _TransformTestFile extends Fake implements File {
  _TransformTestFile({
    required this.path,
    Future<RandomAccessFile> Function()? open,
    Stream<List<int>> Function([int? start, int? end])? openRead,
    String Function()? readAsStringSync,
    String Function()? resolveSymbolicLinksSync,
  }) : _open = open,
       _openRead = openRead,
       _readAsStringSync = readAsStringSync,
       _resolveSymbolicLinksSync = resolveSymbolicLinksSync;

  final Future<RandomAccessFile> Function()? _open;
  final Stream<List<int>> Function([int? start, int? end])? _openRead;
  final String Function()? _readAsStringSync;
  final String Function()? _resolveSymbolicLinksSync;

  @override
  final String path;

  @override
  Directory get parent => Directory(p.dirname(path));

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) {
    if (_open case final cb?) return cb();
    throw UnimplementedError();
  }

  @override
  Stream<List<int>> openRead([int? start, int? end]) {
    if (_openRead case final cb?) return cb(start, end);
    throw UnimplementedError();
  }

  @override
  String readAsStringSync({Encoding encoding = utf8}) {
    final cb = _readAsStringSync;
    if (cb != null) return cb();
    throw UnimplementedError();
  }

  @override
  String resolveSymbolicLinksSync() {
    final cb = _resolveSymbolicLinksSync;
    if (cb != null) return cb();
    return path;
  }
}

typedef _MergeCommand = ({String input, List<String> transformations});

typedef _MergeHandle = ({
  Process process,
  Future<String> stdout,
  Future<String> stderr,
});

typedef _MergePrepared = ({
  List<_MergeCommand> commands,
  Map<String, List<(int, int)>> expected,
});

_MergePrepared _prepareMerge(Directory root) {
  final commands = <_MergeCommand>[];
  final expected = <String, List<(int, int)>>{};
  final rootPath = root.path;

  void add({
    required String input,
    required List<String> transformations,
    required String relativeTo,
    required List<({String path, List<int> hits, bool kept})> records,
  }) {
    final file = File(p.join(rootPath, input));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      [
        for (final record in records) _mergeRecord(record.path, record.hits),
      ].join('\n'),
    );
    commands.add((input: file.path, transformations: transformations));
    for (final record in records) {
      if (!record.kept) continue;
      expected[p.relative(record.path, from: relativeTo)] = [
        for (var i = 0; i < record.hits.length; i++) (i + 1, record.hits[i]),
      ];
    }
  }

  add(
    input: 'one/lcov.info',
    transformations: ['relative=$rootPath'],
    relativeTo: rootPath,
    records: [
      (
        path: p.join(rootPath, 'one', 'lib', 'alpha.dart'),
        hits: [1, 0, 2, 0, 3],
        kept: true,
      ),
      (
        path: p.join(rootPath, 'one', 'lib', 'beta.dart'),
        hits: [4, 4, 0, 1],
        kept: true,
      ),
    ],
  );
  add(
    input: 'two/lcov.info',
    transformations: ['relative=$rootPath', 'skip-by-glob=**/*.g.dart'],
    relativeTo: rootPath,
    records: [
      (
        path: p.join(rootPath, 'two', 'lib', 'kept.dart'),
        hits: [1, 1, 1, 0, 2, 0],
        kept: true,
      ),
      (
        path: p.join(rootPath, 'two', 'lib', 'skipped.g.dart'),
        hits: [9, 9, 9],
        kept: false,
      ),
    ],
  );
  add(
    input: 'three/lcov.info',
    transformations: ['keep-by-coverage=gte|100', 'relative=$rootPath'],
    relativeTo: rootPath,
    records: [
      (
        path: p.join(rootPath, 'three', 'lib', 'partial.dart'),
        hits: [0, 0, 1, 0],
        kept: false,
      ),
      (
        path: p.join(rootPath, 'three', 'lib', 'full.dart'),
        hits: [1, 1, 1, 1],
        kept: true,
      ),
    ],
  );
  final four = p.join(rootPath, 'four');
  add(
    input: 'four/lcov.info',
    transformations: ['relative=$four'],
    relativeTo: four,
    records: [
      (
        path: p.join(four, 'lib', 'gamma.dart'),
        hits: [2, 0, 5, 1, 0, 8],
        kept: true,
      ),
      (path: p.join(four, 'lib', 'delta.dart'), hits: [3, 3, 0, 7], kept: true),
    ],
  );

  return (commands: commands, expected: expected);
}

String _mergeRecord(String sourcePath, List<int> hits) {
  final covered = hits.where((hit) => hit > 0).length;
  return [
    'SF:$sourcePath',
    for (var i = 0; i < hits.length; i++) 'DA:${i + 1},${hits[i]}',
    'LF:${hits.length}',
    'LH:$covered',
    'end_of_record',
  ].join('\n');
}

List<String> _mergeArgs({
  required String input,
  required String output,
  required List<String> transformations,
}) {
  final updateCheck =
      '${CoverdeCommandRunner.updateCheckOptionName}='
      '${UpdateCheckMode.disabled.identifier}';
  return [
    '--$updateCheck',
    TransformCommand().name,
    '--${TransformCommand.inputOption}',
    input,
    '--${TransformCommand.outputOption}',
    output,
    '--${TransformCommand.modeOption}',
    TransformCommand.modeAppend,
    for (final step in transformations) ...[
      '--${TransformCommand.transformationsOption}',
      step,
    ],
  ];
}

Future<_MergeHandle> _startMerge({
  required String program,
  required Directory root,
  required _MergeCommand command,
  required String outputPath,
  required List<_MergeHandle> handles,
  required Set<int> exitedPids,
}) async {
  final process = await Process.start(
    program,
    _mergeArgs(
      input: command.input,
      output: outputPath,
      transformations: command.transformations,
    ),
    workingDirectory: root.path,
  );
  unawaited(process.exitCode.then((_) => exitedPids.add(process.pid)));
  final handle = (
    process: process,
    stdout: process.stdout.transform(utf8.decoder).join(),
    stderr: process.stderr.transform(utf8.decoder).join(),
  );
  handles.add(handle);
  return handle;
}

// How long a child may take to open the output file.
Duration _mergeHoldFor(Duration solo) {
  final scaled = solo * 4;
  if (scaled < const Duration(seconds: 15)) {
    return const Duration(seconds: 15);
  }
  if (scaled > const Duration(seconds: 30)) {
    return const Duration(seconds: 30);
  }
  return scaled;
}

Future<Set<int>> _pidsWithOutputOpen(Set<int> pids, String outputPath) {
  if (Platform.isWindows) return _windowsPidsWithFile(pids, outputPath);
  return _macPidsWithFile(pids, outputPath);
}

Set<int> _linuxPidsWithFile(Set<int> pids, String outputPath) {
  final resolved = _resolvedPath(outputPath);
  final found = <int>{};
  for (final pid in pids) {
    final fdDir = Directory('/proc/$pid/fd');
    if (!fdDir.existsSync()) continue;
    for (final entry in fdDir.listSync()) {
      String target;
      try {
        target = Link(entry.path).targetSync();
      } on FileSystemException {
        continue;
      }
      if (_sameOpenPath(target, outputPath, resolved)) {
        found.add(pid);
        break;
      }
    }
  }
  return found;
}

Future<Set<int>> _macPidsWithFile(Set<int> pids, String outputPath) async {
  final result = await Process.run('/usr/sbin/lsof', [
    '-n',
    '-P',
    '-p',
    pids.join(','),
    '-Fn',
  ]);
  return _pidsFromLsof(result.stdout.toString(), pids, outputPath);
}

Set<int> _pidsFromLsof(String stdout, Set<int> pids, String outputPath) {
  final resolved = _resolvedPath(outputPath);
  final found = <int>{};
  int? pid;
  for (final line in stdout.split('\n')) {
    if (line.startsWith('p')) {
      pid = int.tryParse(line.substring(1));
      continue;
    }
    if (pid == null || !line.startsWith('n') || !pids.contains(pid)) continue;
    if (_sameOpenPath(line.substring(1), outputPath, resolved)) {
      found.add(pid);
    }
  }
  return found;
}

Future<Set<int>> _windowsPidsWithFile(Set<int> pids, String outputPath) async {
  final script = File(p.join(p.dirname(outputPath), 'who_has_file.ps1'));
  if (!script.existsSync()) script.writeAsStringSync(_whoHasFilePs1);
  final result = await Process.run('powershell', [
    '-NoProfile',
    '-ExecutionPolicy',
    'Bypass',
    '-File',
    script.path,
    outputPath,
  ]);
  if (result.exitCode != 0) {
    fail(
      'Could not list processes that have the output file open.\n'
      '${_mergeOutput(result.stdout, result.stderr)}',
    );
  }
  final found = <int>{};
  for (final line in result.stdout.toString().split('\n')) {
    final pid = int.tryParse(line.trim());
    if (pid != null && pids.contains(pid)) found.add(pid);
  }
  return found;
}

String _resolvedPath(String path) {
  try {
    return File(path).resolveSymbolicLinksSync();
  } on FileSystemException {
    return p.normalize(path);
  }
}

bool _sameOpenPath(String candidate, String outputPath, String resolvedOutput) {
  final normalized = p.normalize(candidate);
  if (normalized == p.normalize(outputPath) || normalized == resolvedOutput) {
    return true;
  }
  try {
    return File(candidate).resolveSymbolicLinksSync() == resolvedOutput;
  } on FileSystemException {
    return false;
  }
}

const _whoHasFilePs1 = r'''
param([Parameter(Mandatory = $true)][string]$Path)
$source = @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class WhoHasFile {
  [StructLayout(LayoutKind.Sequential)]
  struct UniqueProcess {
    public int ProcessId;
    public System.Runtime.InteropServices.ComTypes.FILETIME Start;
  }
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  struct ProcessInfo {
    public UniqueProcess Process;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)]
    public string AppName;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)]
    public string Service;
    public int AppType;
    public uint AppStatus;
    public uint SessionId;
    [MarshalAs(UnmanagedType.Bool)]
    public bool Restartable;
  }
  [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)]
  static extern int RmStartSession(out uint handle, int flags, StringBuilder key);
  [DllImport("rstrtmgr.dll")]
  static extern int RmEndSession(uint handle);
  [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)]
  static extern int RmRegisterResources(uint handle, uint fileCount, string[] files, uint appCount, IntPtr apps, uint serviceCount, string[] services);
  [DllImport("rstrtmgr.dll")]
  static extern int RmGetList(uint handle, out uint needed, ref uint count, [In, Out] ProcessInfo[] infos, ref uint reasons);
  public static string Pids(string path) {
    var key = new StringBuilder(64);
    uint handle;
    if (RmStartSession(out handle, 0, key) != 0) return "";
    try {
      if (RmRegisterResources(handle, 1, new[] { path }, 0, IntPtr.Zero, 0, null) != 0) return "";
      uint needed;
      uint count = 1;
      uint reasons = 0;
      var infos = new ProcessInfo[1];
      var rc = RmGetList(handle, out needed, ref count, infos, ref reasons);
      if (rc == 234) {
        infos = new ProcessInfo[needed];
        count = needed;
        rc = RmGetList(handle, out needed, ref count, infos, ref reasons);
      }
      if (rc != 0) return "";
      var ids = new string[count];
      for (var i = 0; i < count; i++) ids[i] = infos[i].Process.ProcessId.ToString();
      return string.Join("\n", ids);
    } finally {
      RmEndSession(handle);
    }
  }
}
"@
Add-Type -TypeDefinition $source -Language CSharp
[WhoHasFile]::Pids($Path)
''';

Future<({int exitCode, String text})> _describeMerge(
  _MergeHandle handle,
) async {
  final exitCode = await handle.process.exitCode;
  return (
    exitCode: exitCode,
    text: _mergeOutput(await handle.stdout, await handle.stderr),
  );
}

String _mergeOutput(Object? stdout, Object? stderr) {
  final out = stdout?.toString() ?? '';
  final err = stderr?.toString() ?? '';
  return [
    if (out.isNotEmpty) out.trim(),
    if (err.isNotEmpty) err.trim(),
  ].join('\n');
}

String _coverdeScript() {
  final candidates = [
    p.join(Directory.current.path, 'bin', 'coverde.dart'),
    p.join(
      Directory.current.path,
      'packages',
      'coverde_cli',
      'bin',
      'coverde.dart',
    ),
  ];
  for (final candidate in candidates) {
    if (File(candidate).existsSync()) return p.normalize(candidate);
  }
  fail('Could not find bin/coverde.dart from ${Directory.current.path}.');
}
