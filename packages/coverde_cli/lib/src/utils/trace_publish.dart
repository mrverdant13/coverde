import 'dart:convert';

import 'package:coverde/src/utils/stage_log.dart';
import 'package:coverde/src/utils/trace_file_lock.dart';
import 'package:path/path.dart' as p;
import 'package:universal_io/io.dart';

/// Writes [addition] to [destination] for one concurrent writer.
///
/// Holds the trace lock, writes the whole result to a temp file in the same
/// directory, then renames that file onto [destination]. [override] replaces
/// the destination. Otherwise the addition is appended after a newline when
/// the destination already has bytes.
///
/// The rename is atomic on one filesystem. Other [publishTrace] processes
/// wait on the lock, then read the renamed file.
void publishTrace({
  required File destination,
  required String addition,
  required bool override,
}) {
  final mode = override ? 'write' : 'append';
  logCoverdeStage('transform: locking ${destination.path} mode=$mode');
  final lock = TraceFileLock.acquire(destination.path);
  try {
    logCoverdeStage('transform: locked ${destination.path}');
    final existing = !override && destination.existsSync()
        ? destination.readAsBytesSync()
        : const <int>[];
    final bytes = _composeTraceBytes(
      existing: existing,
      addition: addition,
      override: override,
    );
    final temp = File(_tempPath(destination));
    logCoverdeStage('transform: writing ${bytes.length} chars to ${temp.path}');
    temp.writeAsBytesSync(bytes, flush: true);
    logCoverdeStage(
      'transform: renaming ${temp.path} onto ${destination.path}',
    );
    try {
      temp.renameSync(destination.path);
    } on FileSystemException {
      _deleteTemp(temp);
      rethrow;
    }
    logCoverdeStage('transform: renamed ${destination.path}');
  } finally {
    logCoverdeStage('transform: unlocking ${destination.path}');
    lock.release();
    logCoverdeStage('transform: unlocked ${destination.path}');
  }
}

String _tempPath(File destination) {
  return p.join(
    destination.parent.path,
    '.${p.basename(destination.path)}.coverde-tmp',
  );
}

List<int> _composeTraceBytes({
  required List<int> existing,
  required String addition,
  required bool override,
}) {
  final additionBytes = utf8.encode(addition);
  if (override || existing.isEmpty) return additionBytes;
  return (BytesBuilder(copy: false)
        ..add(existing)
        ..addByte(0x0A)
        ..add(additionBytes))
      .takeBytes();
}

// coverage:ignore-start
void _deleteTemp(File temp) {
  try {
    if (temp.existsSync()) temp.deleteSync();
  } on FileSystemException {
    // The next publish truncates this same temp path.
  }
}
// coverage:ignore-end
