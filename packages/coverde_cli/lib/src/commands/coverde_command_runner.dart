import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:coverde/src/commands/commands.dart';
import 'package:coverde/src/execution_scope/platform_snapshot.dart';
import 'package:coverde/src/execution_scope/resolve_cli_execution_scope.dart';
import 'package:coverde/src/utils/utils.dart';
import 'package:logging/logging.dart' as logging;
import 'package:mason_logger/mason_logger.dart';
import 'package:process/process.dart';
import 'package:universal_io/io.dart';

/// {@template coverde_cli.coverde_command_runner}
/// The runner for the coverde command.
/// {@endtemplate}
class CoverdeCommandRunner extends CommandRunner<void> {
  /// {@macro coverde_cli.coverde_command_runner}
  CoverdeCommandRunner({
    this.packageVersionManager,
    Logger? logger,
    ProcessManager? processManager,
    Map<String, String>? environment,
  }) : logger = logger ?? Logger(), // coverage:ignore-line
       environment = environment ?? Platform.environment,
       processManager = processManager ?? const LocalProcessManager(),
       super(
         packageName,
         'A CLI for optimizing test execution and manipulating coverage '
         'trace files.',
       ) {
    addCommand(OptimizeTestsCommand());
    addCommand(CheckCommand());
    addCommand(TransformCommand());
    addCommand(ReportCommand());
    addCommand(RmCommand());
    argParser
      ..addFlag(
        versionFlagName,
        negatable: false,
        help: 'Print the current version.',
      )
      ..addFlag(
        verboseFlagName,
        abbr: 'v',
        help:
            'Log the platform snapshot and the stages of the command. '
            'Also log update-check progress, warnings, and errors.',
      )
      ..addFlag(
        updateCheckOptionName,
        defaultsTo: true,
        help:
            'After the command, look for a newer release compatible with the '
            'host Dart SDK. A hosted dart install or dart pub global activate '
            'prints the install command for that scope. '
            'A custom host is checked '
            'on the recorded origin. Every other execution scope is skipped. '
            'Without --$verboseFlagName, only the update prompt is printed.',
      );
  }

  /// Flag name for printing [packageVersion].
  static const versionFlagName = 'version';

  /// Flag name for the platform snapshot and command stages.
  static const verboseFlagName = 'verbose';

  /// Environment variable that enables [verboseFlagName] when the flag is
  /// absent.
  static const verboseEnvironmentName = 'COVERDE_VERBOSE';

  /// Diagnostic logger for the runner. Commands log on its children.
  final logging.Logger log = logging.Logger('coverde');

  /// Flag name for the update check.
  static const updateCheckOptionName = 'update-check';

  /// The logger for the command runner.
  final Logger logger;

  /// The process environment. Tests pass a fixed map.
  final Map<String, String> environment;

  /// The process manager for the command runner.
  final ProcessManager processManager;

  /// The package version manager.
  final PackageVersionManager? packageVersionManager;

  /// The commands that encapsulate actual functionality.
  Iterable<CoverdeCommand> get featureCommands => {
    for (final MapEntry(:value) in super.commands.entries)
      if (value is CoverdeCommand) value,
  };

  @override
  void printUsage() {
    logger.write('$usage\n');
  }

  @override
  ArgResults parse(Iterable<String> args) {
    final list = args.toList();
    // Custom report options load before [runCommand]. Skip that load when
    // `--version` is present so a missing or invalid report cannot replace
    // the usage error. [runCommand] still checks COVERDE_VERBOSE first.
    if (!_requestsVersion(list)) {
      installReportCustomOptions(this, list);
    }
    return super.parse(list);
  }

  /// Whether [args] passes `--version` before the `--` terminator.
  bool _requestsVersion(List<String> args) {
    for (final arg in args) {
      if (arg == '--') return false;
      if (arg == '--$versionFlagName') return true;
    }
    return false;
  }

  @override
  Future<void> runCommand(ArgResults topLevelResults) async {
    final verbose = _verbose(topLevelResults);
    final checksForUpdate = topLevelResults.flag(updateCheckOptionName);
    final printsVersion = topLevelResults.flag(versionFlagName);
    if (printsVersion) {
      _rejectVersionConflicts(topLevelResults);
    }
    logging.hierarchicalLoggingEnabled = true;
    log.level = verbose ? logging.Level.FINEST : logging.Level.INFO;
    // Capture the level at the first change. A usage error can throw before
    // that and must leave the caller's logger alone.
    Level? originalLoggerLevel;
    try {
      // detail() and progress() follow mason's level. Logging already filtered.
      if (verbose) {
        originalLoggerLevel = logger.level;
        logger.level = Level.verbose;
      }
      if (printsVersion) {
        if (verbose) {
          _logPlatform();
        }
        logger.info(packageVersion);
      } else {
        if (verbose && _invokesCommand(topLevelResults)) {
          _logPlatform();
        }
        await super.runCommand(topLevelResults);
      }
      if (!checksForUpdate) return;
      final manager = packageVersionManager;
      if (manager == null) return;
      if (!verbose) {
        originalLoggerLevel = logger.level;
        logger.level = Level.quiet;
      }
      final scope = resolveCliExecutionScope(
        PlatformSnapshot.current(),
        environment: environment,
      );
      await manager.promptUpdate(scope);
    } finally {
      if (originalLoggerLevel != null) {
        logger.level = originalLoggerLevel;
      }
    }
  }

  void _rejectVersionConflicts(ArgResults results) {
    if (_requestsHelp(results)) {
      throw UsageException(
        '`--help` and `--version` cannot be used together.',
        usage,
      );
    }
    if (results.command != null || results.rest.isNotEmpty) {
      throw UsageException('`--version` cannot be used with a command.', usage);
    }
  }

  bool _requestsHelp(ArgResults results) {
    if (results.options.contains('help') && results.flag('help')) {
      return true;
    }
    final command = results.command;
    if (command == null) return false;
    return _requestsHelp(command);
  }

  bool _verbose(ArgResults results) {
    if (results.wasParsed(verboseFlagName)) {
      return results.flag(verboseFlagName);
    }
    try {
      return _verboseFromEnvironment();
    } on FormatException catch (error) {
      throw UsageException(
        '$verboseEnvironmentName must be one of true, false, yes, no, 1, 0. '
        'Received "${error.message}".',
        usage,
      );
    }
  }

  bool _verboseFromEnvironment() {
    final raw = environment[verboseEnvironmentName];
    if (raw == null || raw.trim().isEmpty) return false;
    return switch (raw.trim().toLowerCase()) {
      '1' || 'true' || 'yes' => true,
      '0' || 'false' || 'no' => false,
      _ => throw FormatException(raw),
    };
  }

  void _logPlatform() {
    final snapshot = PlatformSnapshot.current();
    final scope = resolveCliExecutionScope(snapshot);
    log.finest(
      [
        'executable: ${snapshot.executable}',
        'executableArguments: ${snapshot.executableArguments.join(' ')}',
        'localeName: ${snapshot.localeName}',
        'localHostname: ${snapshot.localHostname}',
        'numberOfProcessors: ${snapshot.numberOfProcessors}',
        'operatingSystem: ${snapshot.operatingSystem}',
        'operatingSystemVersion: ${snapshot.operatingSystemVersion}',
        'packageConfig: ${snapshot.packageConfig}',
        'resolvedExecutable: ${snapshot.resolvedExecutable}',
        'script: ${snapshot.script}',
        'version: ${snapshot.version}',
        ...scope.logLines,
      ].join('\n'),
    );
  }

  bool _invokesCommand(ArgResults results) {
    if (results.flag('help')) return false;
    final command = results.command;
    if (command == null) {
      return results.name != null && results.name != 'help';
    }
    return _invokesCommand(command);
  }
}
