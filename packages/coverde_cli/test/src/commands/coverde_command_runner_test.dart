import 'package:args/command_runner.dart';
import 'package:coverde/src/commands/commands.dart';
import 'package:coverde/src/coverde.dart';
import 'package:coverde/src/utils/utils.dart';
import 'package:logging/logging.dart' as logging;
import 'package:mason_logger/mason_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';
import 'package:universal_io/io.dart';

final class _MockLogger extends Mock implements Logger {}

final class _MockPackageVersionManager extends Mock
    implements PackageVersionManager {}

void main() {
  group('$CoverdeCommandRunner', () {
    late Logger logger;
    late PackageVersionManager packageVersionManager;
    late CoverdeCommandRunner cmdRunner;

    setUp(() {
      logger = _MockLogger();
      packageVersionManager = _MockPackageVersionManager();
      when(() => logger.level).thenReturn(Level.info);
      when(() => packageVersionManager.promptUpdate()).thenAnswer((_) async {});
      when(() => packageVersionManager.logger).thenReturn(logger);
      listenToCoverdeLog(logger);
      cmdRunner = CoverdeCommandRunner(
        logger: logger,
        packageVersionManager: packageVersionManager,
        environment: const {},
      );
    });

    test('featureCommands', () {
      expect(
        cmdRunner.featureCommands,
        containsAll([
          isA<OptimizeTestsCommand>(),
          isA<CheckCommand>(),
          isA<TransformCommand>(),
          isA<ReportCommand>(),
          isA<RmCommand>(),
        ]),
      );
    });

    test('prints severe, warning, and info records', () {
      logging.Logger('coverde')
        ..level = logging.Level.INFO
        ..severe('boom')
        ..warning('careful')
        ..info('note');

      verify(() => logger.err('boom')).called(1);
      verify(() => logger.warn('careful')).called(1);
      verify(() => logger.info('note')).called(1);
    });

    group('run', () {
      test('--no-${CoverdeCommandRunner.updateCheckOptionName} '
          'should not prompt for update', () async {
        await cmdRunner.run([
          '--no-${CoverdeCommandRunner.updateCheckOptionName}',
          '--help',
        ]);
        verifyNever(() => packageVersionManager.promptUpdate());
      });

      test('should prompt for update quietly by default', () async {
        await cmdRunner.run(['--help']);
        verify(() => logger.level = Level.quiet).called(1);
        verify(() => packageVersionManager.promptUpdate()).called(1);
        verifyNever(() => logger.detail(any()));
      });

      test('--verbose should prompt for update with the sink open', () async {
        await cmdRunner.run([
          '--${CoverdeCommandRunner.verboseFlagName}',
          '--help',
        ]);
        verify(() => logger.level = Level.verbose).called(1);
        verify(() => packageVersionManager.promptUpdate()).called(1);
        verifyNever(() => logger.detail(any()));
      });

      test('--verbose logs the platform snapshot and command stages', () async {
        final directory = Directory.systemTemp.createTempSync(
          'coverde_verbose',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        final file = File('${directory.path}/note.txt')..writeAsStringSync('x');

        await cmdRunner.run([
          '--${CoverdeCommandRunner.verboseFlagName}',
          '--no-${CoverdeCommandRunner.updateCheckOptionName}',
          'rm',
          file.path,
        ]);

        verify(
          () => logger.detail(
            any(
              that: allOf([
                contains('coverde:'),
                contains('executable:'),
                contains('executableArguments:'),
                contains('localeName:'),
                contains('localHostname:'),
                contains('numberOfProcessors:'),
                contains('operatingSystem:'),
                contains('operatingSystemVersion:'),
                contains('packageConfig:'),
                contains('resolvedExecutable:'),
                contains('script:'),
                contains('version:'),
              ]),
            ),
          ),
        ).called(1);
        verify(
          () => logger.detail(
            any(that: contains('coverde.remove: Processing 1 path(s).')),
          ),
        ).called(1);
      });

      test(
        '${CoverdeCommandRunner.verboseEnvironmentName} enables verbose output',
        () async {
          final runner = CoverdeCommandRunner(
            logger: logger,
            packageVersionManager: packageVersionManager,
            environment: const {
              CoverdeCommandRunner.verboseEnvironmentName: 'true',
            },
          );

          await runner.run(['--help']);

          verify(() => logger.level = Level.verbose).called(1);
          verifyNever(() => logger.detail(any()));
        },
      );

      test(
        '--no-verbose overrides ${CoverdeCommandRunner.verboseEnvironmentName}',
        () async {
          final runner = CoverdeCommandRunner(
            logger: logger,
            packageVersionManager: packageVersionManager,
            environment: const {
              CoverdeCommandRunner.verboseEnvironmentName: 'yes',
            },
          );

          await runner.run([
            '--no-${CoverdeCommandRunner.verboseFlagName}',
            '--help',
          ]);

          verify(() => logger.level = Level.quiet).called(1);
          verifyNever(() => logger.level = Level.verbose);
          verifyNever(() => logger.detail(any()));
        },
      );

      test('an invalid ${CoverdeCommandRunner.verboseEnvironmentName} '
          'is a usage error', () {
        final runner = CoverdeCommandRunner(
          logger: logger,
          packageVersionManager: packageVersionManager,
          environment: const {
            CoverdeCommandRunner.verboseEnvironmentName: 'loud',
          },
        );

        expect(
          () => runner.run(['--help']),
          throwsA(
            isA<UsageException>().having(
              (error) => error.message,
              'message',
              contains('loud'),
            ),
          ),
        );
      });
    });
  });
}
