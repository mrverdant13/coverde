import 'package:universal_io/io.dart';

/// Whether [logCoverdeStage] writes. The CLI entry point turns this on.
///
/// Library tests call the same commands in-process. Leaving this off keeps
/// their output unchanged.
bool _stageLoggingEnabled = false;

/// Turns on flushed stage lines for this process.
void enableCoverdeStageLogging() {
  _stageLoggingEnabled = true;
}

/// Writes [stage] to stderr and flushes before returning.
///
/// macOS CI can stop while merging lcov traces and leave no error. The last
/// flushed line names the stage that did not finish.
Future<void> logCoverdeStage(String stage) async {
  if (!_stageLoggingEnabled) return;
  stderr.writeln('[coverde $pid] $stage');
  await stderr.flush();
}
