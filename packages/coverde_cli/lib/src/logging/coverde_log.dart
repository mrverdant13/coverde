import 'dart:async';

import 'package:logging/logging.dart' as logging;
import 'package:mason_logger/mason_logger.dart';
import 'package:universal_io/io.dart';

/// Environment variable that enables [CoverdeLog] when `--verbose` is absent.
const verboseEnvironmentName = 'COVERDE_VERBOSE';

/// `package:logging` filter for the `coverde` logger, printed by [Logger].
///
/// The listener accepts only `coverde` records. [Logger.level] is not the
/// filter: `--verbose` opens it so [Logger.detail] can print, and a quiet
/// update check closes it again.
abstract final class CoverdeLog {
  static Logger? _logger;

  // The process keeps this listener until it exits.
  // ignore: cancel_subscriptions
  static StreamSubscription<logging.LogRecord>? _subscription;

  /// Sends later `coverde` records to [logger].
  static void attach(Logger logger) {
    logging.hierarchicalLoggingEnabled = true;
    _logger = logger;
    _subscription ??= logging.Logger('coverde').onRecord.listen(_write);
  }

  /// Shows `FINEST` records when [verbose] is true, and `INFO` otherwise.
  static void setVerbose({required bool verbose}) {
    logging.hierarchicalLoggingEnabled = true;
    logging.Logger('coverde').level = verbose
        ? logging.Level.FINEST
        : logging.Level.INFO;
  }

  /// Logs one command stage. Hidden unless verbose mode is on.
  static void stage(String name, String message) {
    logging.Logger('coverde.$name').finest(message);
  }

  /// Logs the process [Platform] snapshot. Hidden unless verbose mode is on.
  static void logPlatform() {
    logging.Logger('coverde').finest(
      [
        'executable: ${Platform.executable}',
        'executableArguments: ${Platform.executableArguments.join(' ')}',
        'localeName: ${Platform.localeName}',
        'localHostname: ${Platform.localHostname}',
        'numberOfProcessors: ${Platform.numberOfProcessors}',
        'operatingSystem: ${Platform.operatingSystem}',
        'operatingSystemVersion: ${Platform.operatingSystemVersion}',
        'packageConfig: ${Platform.packageConfig}',
        'resolvedExecutable: ${Platform.resolvedExecutable}',
        'script: ${Platform.script}',
        'version: ${Platform.version}',
      ].join('\n'),
    );
  }

  /// Reads [verboseEnvironmentName] from [environment].
  ///
  /// Empty and missing values are off. An unknown value throws
  /// [FormatException] whose message is the raw value.
  static bool verboseFromEnvironment(Map<String, String> environment) {
    final raw = environment[verboseEnvironmentName];
    if (raw == null || raw.trim().isEmpty) return false;
    return switch (raw.trim().toLowerCase()) {
      '1' || 'true' || 'yes' => true,
      '0' || 'false' || 'no' => false,
      _ => throw FormatException(raw),
    };
  }

  static void _write(logging.LogRecord record) {
    final logger = _logger;
    if (logger == null) return;
    final name = record.loggerName;
    if (name != 'coverde' && !name.startsWith('coverde.')) return;
    final message = record.level >= logging.Level.INFO
        ? record.message
        : '$name: ${record.message}';
    if (record.level >= logging.Level.SEVERE) {
      logger.err(message);
    } else if (record.level >= logging.Level.WARNING) {
      logger.warn(message);
    } else if (record.level >= logging.Level.INFO) {
      logger.info(message);
    } else {
      logger.detail(message);
    }
  }
}
