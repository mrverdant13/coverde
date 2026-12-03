import 'package:universal_io/io.dart';

/// Whether [logCoverdeStage] writes. The CLI entry point turns this on.
///
/// Library tests call the same commands in-process. Leaving this off keeps
/// their output unchanged.
bool _stageLoggingEnabled = false;

/// Turns on flushed stage lines for this process.
// coverage:ignore-start
void enableCoverdeStageLogging() {
  _stageLoggingEnabled = true;
}
// coverage:ignore-end

/// Writes [stage] to stderr without flushing.
///
/// macOS CI stops after a merged-trace append. Flushing stderr is skipped so
/// the next run can show whether that flush is what keeps the process there.
/// The last line that reaches the log names the stage that was written.
Future<void> logCoverdeStage(String stage) async {
  if (!_stageLoggingEnabled) return;
  // coverage:ignore-start
  stderr.writeln('[coverde $pid] $stage');
  // coverage:ignore-end
}
