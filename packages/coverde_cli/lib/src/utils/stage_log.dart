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

/// Writes [stage] to the error stream. Does not flush.
///
/// The CLI uses this to name the step reached before a macOS merge hang.
void logCoverdeStage(String stage) {
  if (!_stageLoggingEnabled) return;
  // coverage:ignore-start
  stderr.writeln('[coverde $pid] $stage');
  // coverage:ignore-end
}
