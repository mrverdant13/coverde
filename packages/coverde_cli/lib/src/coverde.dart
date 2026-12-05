import 'dart:async';

import 'package:coverde/coverde.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart' as logging;
import 'package:mason_logger/mason_logger.dart';

/// The command invocation function that provides test execution optimization
/// and coverage trace file manipulation.
Future<void> coverde({
  required List<String> args,
  required Logger logger,
  required String globalLockFilePath,
  required String pubApiBaseUrl,
  required http.Client httpClient,
  required String rawDartVersion,
}) async {
  listenToCoverdeLog(logger);
  try {
    final packageVersionManagerDependencies = PackageVersionManagerDependencies(
      logger: logger,
      httpClient: httpClient,
      globalLockFilePath: globalLockFilePath,
      baseUrl: pubApiBaseUrl,
      rawDartVersion: rawDartVersion,
    );
    await CoverdeCommandRunner(
      packageVersionManager: PackageVersionManager(
        dependencies: packageVersionManagerDependencies,
      ),
      logger: logger,
    ).run(args);
  } finally {
    await _coverdeLogSubscription?.cancel();
    _coverdeLogSubscription = null;
    _coverdeLogSink = null;
  }
}

Logger? _coverdeLogSink;

StreamSubscription<logging.LogRecord>? _coverdeLogSubscription;

/// Prints records from the `coverde` logger through [logger].
///
/// A later call keeps the listener and prints through the new [logger].
void listenToCoverdeLog(Logger logger) {
  logging.hierarchicalLoggingEnabled = true;
  _coverdeLogSink = logger;
  _coverdeLogSubscription ??= logging.Logger(
    'coverde',
  ).onRecord.listen(_writeCoverdeLog);
}

void _writeCoverdeLog(logging.LogRecord record) {
  final logger = _coverdeLogSink;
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
