import 'package:path/path.dart' as p;
import 'package:universal_io/io.dart';

/// Whether [logCoverdeStage] writes. The CLI entry point turns this on.
///
/// Library tests call the same commands in-process. Leaving this off keeps
/// their output unchanged.
bool _stageLoggingEnabled = false;

/// Turns on stage lines for this process.
// coverage:ignore-start
void enableCoverdeStageLogging() {
  _stageLoggingEnabled = true;
}
// coverage:ignore-end

RandomAccessFile? _stageLog;

/// Writes [stage] to the error stream and appends it to a stage file.
///
/// The file write is flushed before this returns. The macOS merge watcher
/// prints that file if the process is still alive after the step should
/// have finished.
void logCoverdeStage(String stage) {
  if (!_stageLoggingEnabled) return;
  // coverage:ignore-start
  final line = '[coverde $pid] $stage';
  stderr.writeln(line);
  try {
    (_stageLog ??= _openStageLog())
      ..writeStringSync('$line\n')
      ..flushSync();
  } on Object {
    // The command continues when the stage file cannot be written.
  }
  // coverage:ignore-end
}

// coverage:ignore-start
RandomAccessFile _openStageLog() {
  final runnerTemp = Platform.environment['RUNNER_TEMP'];
  final directory = (runnerTemp != null && runnerTemp.isNotEmpty)
      ? runnerTemp
      : Directory.systemTemp.path;
  final path = p.join(directory, 'coverde-stage-$pid.log');
  return File(path).openSync(mode: FileMode.writeOnlyAppend);
}
// coverage:ignore-end
