import 'package:args/command_runner.dart';
import 'package:coverde/src/commands/commands.dart';
import 'package:coverde/src/coverde.dart';
import 'package:coverde/src/execution_scope/cli_execution_scope.dart';
import 'package:coverde/src/utils/utils.dart';
import 'package:logging/logging.dart' as logging;
import 'package:mason_logger/mason_logger.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';
import 'package:universal_io/io.dart';

final class _MockLogger extends Mock implements Logger {}

final class _MockPackageVersionManager extends Mock
    implements PackageVersionManager {}

final class _ProbeCommand extends Command<void> {
  _ProbeCommand(this._onRun);

  final Future<void> Function() _onRun;

  @override
  String get description => 'Probe the logger level.';

  @override
  String get name => 'probe';

  @override
  Future<void> run() => _onRun();
}

CoverdeCommandRunner _levelProbe(
  Logger logger,
  Future<void> Function() onRun, {
  PackageVersionManager? manager,
}) {
  return CoverdeCommandRunner(
    logger: logger,
    packageVersionManager: manager,
    environment: const {},
  )..addCommand(_ProbeCommand(onRun));
}

void main() {
  setUpAll(() {
    registerFallbackValue(const UnknownCliExecutionScope());
  });

  group('$CoverdeCommandRunner', () {
    late Logger logger;
    late PackageVersionManager packageVersionManager;
    late CoverdeCommandRunner cmdRunner;

    setUp(() {
      logger = _MockLogger();
      packageVersionManager = _MockPackageVersionManager();
      when(() => logger.level).thenReturn(Level.info);
      when(
        () => packageVersionManager.promptUpdate(any()),
      ).thenAnswer((_) async {});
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
        verifyNever(() => packageVersionManager.promptUpdate(any()));
      });

      test('should prompt for update quietly by default', () async {
        await cmdRunner.run(['--help']);
        verify(() => logger.level = Level.quiet).called(1);
        verify(
          () => packageVersionManager.promptUpdate(
            any(that: isA<UnknownCliExecutionScope>()),
          ),
        ).called(1);
        verifyNever(() => logger.detail(any()));
      });

      test('--verbose should prompt for update with the sink open', () async {
        await cmdRunner.run([
          '--${CoverdeCommandRunner.verboseFlagName}',
          '--help',
        ]);
        verify(() => logger.level = Level.verbose).called(1);
        verify(
          () => packageVersionManager.promptUpdate(
            any(that: isA<UnknownCliExecutionScope>()),
          ),
        ).called(1);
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
                contains('executionScope: unknown'),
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

      test(
        '--verbose restores a quiet logger when update checks are off',
        () async {
          final ownLogger = Logger(level: Level.quiet);
          final runner = _levelProbe(ownLogger, () async {
            expect(ownLogger.level, Level.verbose);
          });

          await runner.run([
            '--${CoverdeCommandRunner.verboseFlagName}',
            '--no-${CoverdeCommandRunner.updateCheckOptionName}',
            'probe',
          ]);

          expect(ownLogger.level, Level.quiet);
        },
      );

      test(
        '--verbose restores a quiet logger when the command fails',
        () async {
          final ownLogger = Logger(level: Level.quiet);
          final runner = _levelProbe(ownLogger, () async {
            expect(ownLogger.level, Level.verbose);
            throw StateError('explode');
          });

          await expectLater(
            runner.run(['--${CoverdeCommandRunner.verboseFlagName}', 'probe']),
            throwsA(isA<StateError>()),
          );
          expect(ownLogger.level, Level.quiet);
        },
      );

      test('a later --no-verbose run stays quiet', () async {
        final ownLogger = Logger(level: Level.quiet);
        var expectVerbose = true;
        final runner = _levelProbe(ownLogger, () async {
          expect(ownLogger.level, expectVerbose ? Level.verbose : Level.quiet);
        });

        await runner.run([
          '--${CoverdeCommandRunner.verboseFlagName}',
          'probe',
        ]);
        expect(ownLogger.level, Level.quiet);

        expectVerbose = false;
        await runner.run([
          '--no-${CoverdeCommandRunner.verboseFlagName}',
          'probe',
        ]);
        expect(ownLogger.level, Level.quiet);
      });

      test('a quiet update check restores the entry level', () async {
        final ownLogger = Logger(level: Level.warning);
        final manager = _MockPackageVersionManager();
        when(() => manager.promptUpdate(any())).thenAnswer((_) async {
          expect(ownLogger.level, Level.quiet);
        });
        final runner = _levelProbe(ownLogger, () async {
          expect(ownLogger.level, Level.warning);
        }, manager: manager);

        await runner.run([
          '--no-${CoverdeCommandRunner.verboseFlagName}',
          'probe',
        ]);

        expect(ownLogger.level, Level.warning);
        verify(() => manager.promptUpdate(any())).called(1);
      });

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

      test('--${CoverdeCommandRunner.versionFlagName} prints $packageVersion '
          'and checks for an update', () async {
        await cmdRunner.run(['--${CoverdeCommandRunner.versionFlagName}']);

        verifyInOrder([
          () => logger.info(packageVersion),
          () => logger.level = Level.quiet,
          () => packageVersionManager.promptUpdate(
            any(that: isA<UnknownCliExecutionScope>()),
          ),
        ]);
      });

      test(
        '--no-${CoverdeCommandRunner.updateCheckOptionName} '
        'leaves --${CoverdeCommandRunner.versionFlagName} as the version line',
        () async {
          await cmdRunner.run([
            '--${CoverdeCommandRunner.versionFlagName}',
            '--no-${CoverdeCommandRunner.updateCheckOptionName}',
          ]);

          verify(() => logger.info(packageVersion)).called(1);
          verifyNever(() => packageVersionManager.promptUpdate(any()));
          verifyNever(() => logger.level = Level.quiet);
        },
      );

      test('--${CoverdeCommandRunner.verboseFlagName} '
          '--${CoverdeCommandRunner.versionFlagName} '
          'logs the platform snapshot before the version', () async {
        await cmdRunner.run([
          '--${CoverdeCommandRunner.verboseFlagName}',
          '--${CoverdeCommandRunner.versionFlagName}',
        ]);

        verifyInOrder([
          () => logger.level = Level.verbose,
          () => logger.detail(
            any(
              that: allOf([
                contains('coverde:'),
                contains('executable:'),
                contains('executionScope: unknown'),
              ]),
            ),
          ),
          () => logger.info(packageVersion),
          () => packageVersionManager.promptUpdate(any()),
        ]);
        verifyNever(() => logger.level = Level.quiet);
      });

      test(
        '--${CoverdeCommandRunner.versionFlagName} restores a quiet logger',
        () async {
          final ownLogger = Logger(level: Level.quiet);
          final manager = _MockPackageVersionManager();
          when(() => manager.promptUpdate(any())).thenAnswer((_) async {
            expect(ownLogger.level, Level.quiet);
          });
          final runner = CoverdeCommandRunner(
            logger: ownLogger,
            packageVersionManager: manager,
            environment: const {},
          );

          await runner.run(['--${CoverdeCommandRunner.versionFlagName}']);

          expect(ownLogger.level, Level.quiet);
          verify(() => manager.promptUpdate(any())).called(1);
        },
      );

      test('${CoverdeCommandRunner.verboseEnvironmentName} '
          'applies to --${CoverdeCommandRunner.versionFlagName}', () async {
        final runner = CoverdeCommandRunner(
          logger: logger,
          packageVersionManager: packageVersionManager,
          environment: const {
            CoverdeCommandRunner.verboseEnvironmentName: 'true',
          },
        );

        await runner.run(['--${CoverdeCommandRunner.versionFlagName}']);

        verify(() => logger.level = Level.verbose).called(1);
        verify(() => logger.info(packageVersion)).called(1);
        verify(() => packageVersionManager.promptUpdate(any())).called(1);
      });

      test('an invalid ${CoverdeCommandRunner.verboseEnvironmentName} '
          'wins over --${CoverdeCommandRunner.versionFlagName}', () async {
        final runner = CoverdeCommandRunner(
          logger: logger,
          packageVersionManager: packageVersionManager,
          environment: const {
            CoverdeCommandRunner.verboseEnvironmentName: 'loud',
          },
        );

        await expectLater(
          runner.run(['--${CoverdeCommandRunner.versionFlagName}', 'check']),
          throwsA(
            isA<UsageException>().having(
              (error) => error.message,
              'message',
              contains('loud'),
            ),
          ),
        );
        verifyNever(() => logger.info(packageVersion));
        verifyNever(() => packageVersionManager.promptUpdate(any()));
      });

      test('--${CoverdeCommandRunner.versionFlagName} is not negatable', () {
        expect(cmdRunner.usage, contains('Print the current version.'));
        expect(
          cmdRunner
              .argParser
              .options[CoverdeCommandRunner.versionFlagName]!
              .negatable,
          isFalse,
        );
      });

      test('--help and --${CoverdeCommandRunner.versionFlagName} '
          'cannot be used together', () async {
        const message = '`--help` and `--version` cannot be used together.';
        await _expectUsage(cmdRunner, [
          '--help',
          '--${CoverdeCommandRunner.versionFlagName}',
        ], message);
        await _expectUsage(cmdRunner, [
          '--${CoverdeCommandRunner.versionFlagName}',
          '--help',
          'check',
        ], message);
        await _expectUsage(cmdRunner, [
          'check',
          '--help',
          '--${CoverdeCommandRunner.versionFlagName}',
        ], message);
        await _expectUsage(cmdRunner, [
          'report',
          'console',
          '--help',
          '--${CoverdeCommandRunner.versionFlagName}',
        ], message);
        verifyNever(() => logger.info(any()));
        verifyNever(() => packageVersionManager.promptUpdate(any()));
      });

      test(
        '--${CoverdeCommandRunner.versionFlagName} rejects a command',
        () async {
          const message = '`--version` cannot be used with a command.';
          var ran = false;
          final probe = _levelProbe(logger, () async {
            ran = true;
          }, manager: packageVersionManager);

          await _expectUsage(probe, [
            '--${CoverdeCommandRunner.versionFlagName}',
            'probe',
          ], message);
          expect(ran, isFalse);
          await _expectUsage(cmdRunner, [
            'check',
            '--${CoverdeCommandRunner.versionFlagName}',
          ], message);
          await _expectUsage(cmdRunner, [
            '--${CoverdeCommandRunner.versionFlagName}',
            'help',
          ], message);
          await _expectUsage(cmdRunner, [
            '--${CoverdeCommandRunner.versionFlagName}',
            'unknown',
          ], message);
          final directory = Directory.systemTemp.createTempSync(
            'coverde_version',
          );
          addTearDown(() => directory.deleteSync(recursive: true));
          final config = File('${directory.path}/coverde.yaml')
            ..writeAsStringSync('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      version:
        default: details
''');
          await _expectUsage(cmdRunner, [
            '--${CoverdeCommandRunner.versionFlagName}',
            'report',
            'custom',
            '--config',
            config.path,
            'summary',
          ], message);
          final loud = CoverdeCommandRunner(
            logger: logger,
            packageVersionManager: packageVersionManager,
            environment: const {
              CoverdeCommandRunner.verboseEnvironmentName: 'loud',
            },
          );
          await expectLater(
            loud.run([
              '--${CoverdeCommandRunner.versionFlagName}',
              'report',
              'custom',
              '--config',
              config.path,
              'summary',
            ]),
            throwsA(
              isA<UsageException>().having(
                (error) => error.message,
                'message',
                contains('loud'),
              ),
            ),
          );
          verifyNever(() => logger.info(packageVersion));
          verifyNever(() => packageVersionManager.promptUpdate(any()));
        },
      );
    });
  });
}

Future<void> _expectUsage(
  CoverdeCommandRunner runner,
  List<String> args,
  String message,
) {
  return expectLater(
    runner.run(args),
    throwsA(
      isA<UsageException>().having(
        (error) => error.message,
        'message',
        message,
      ),
    ),
  );
}
