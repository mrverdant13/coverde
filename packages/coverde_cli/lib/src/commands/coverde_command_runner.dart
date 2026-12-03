import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:coverde/src/commands/commands.dart';
import 'package:coverde/src/entities/entities.dart';
import 'package:coverde/src/utils/stage_log.dart';
import 'package:coverde/src/utils/utils.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:process/process.dart';

/// {@template coverde_cli.coverde_command_runner}
/// The runner for the coverde command.
/// {@endtemplate}
class CoverdeCommandRunner extends CommandRunner<void> {
  /// {@macro coverde_cli.coverde_command_runner}
  CoverdeCommandRunner({
    this.packageVersionManager,
    Logger? logger,
    ProcessManager? processManager,
  }) : logger = logger ?? Logger(), // coverage:ignore-line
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
    argParser.addOption(
      updateCheckOptionName,
      help: 'The update check mode to use.',
      allowed: UpdateCheckMode.values.map((mode) => mode.identifier),
      allowedHelp: {
        for (final mode in UpdateCheckMode.values) mode.identifier: mode.help,
      },
      defaultsTo: UpdateCheckMode.enabled.identifier,
    );
  }

  /// Option name for the update check mode.
  static const updateCheckOptionName = 'update-check';

  /// The logger for the command runner.
  final Logger logger;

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
    installReportCustomOptions(this, list);
    return super.parse(list);
  }

  @override
  Future<void> runCommand(ArgResults topLevelResults) async {
    final commandPath = _commandPath(topLevelResults);
    await logCoverdeStage('runner: running $commandPath');
    await super.runCommand(topLevelResults);
    await logCoverdeStage('runner: finished $commandPath');
    final updateCheckMode = UpdateCheckMode.values.firstWhere(
      // It is safe to look up the update check mode by identifier because the
      // allowed values are validated by the args parser.
      (mode) =>
          mode.identifier == topLevelResults.option(updateCheckOptionName),
    );
    final temporalLoggerLevel = switch (updateCheckMode) {
      UpdateCheckMode.disabled => null,
      UpdateCheckMode.enabled => Level.quiet,
      UpdateCheckMode.enabledVerbose => Level.verbose,
    };
    if (temporalLoggerLevel == null) {
      await logCoverdeStage('runner: update check disabled');
      return;
    }
    final originalLoggerLevel = logger.level;
    try {
      logger.level = temporalLoggerLevel;
      await logCoverdeStage('runner: update check starting');
      await packageVersionManager?.promptUpdate();
      await logCoverdeStage('runner: update check finished');
    } finally {
      logger.level = originalLoggerLevel;
    }
  }
}

String _commandPath(ArgResults results) {
  final names = <String>[];
  var current = results.command;
  while (current != null) {
    final name = current.name;
    if (name != null) names.add(name);
    current = current.command;
  }
  if (names.isEmpty) return '(none)';
  return names.join(' ');
}
