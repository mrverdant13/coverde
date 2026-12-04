import 'package:coverde/src/utils/trace_file_lock_native.dart';
import 'package:path/path.dart' as p;
import 'package:universal_io/io.dart';

/// An exclusive lock for one trace output path.
///
/// The lock file is in the system temp directory, named from the canonical
/// output path. Renaming the trace does not move this file, so two processes
/// still wait on the same lock. A cancelled process releases it on exit.
///
/// Two spellings of one output share a lock. The same file name in two
/// directories does not.
final class TraceFileLock {
  TraceFileLock._(this._native);

  /// Blocks until the lock for [tracePath] is held.
  ///
  /// Throws [FileSystemException] when the lock cannot be taken.
  factory TraceFileLock.acquire(String tracePath) {
    final lockPath = traceLockFilePath(tracePath);
    File(lockPath).createSync(recursive: true);
    return TraceFileLock._(NativeTraceLock.acquire(lockPath));
  }

  final NativeTraceLock _native;

  /// Releases the lock.
  void release() => _native.release();
}

/// The temp lock file that guards [tracePath].
String traceLockFilePath(String tracePath) {
  final canonical = canonicalTracePath(tracePath);
  final hash = _lockHash(canonical).toRadixString(16).padLeft(16, '0');
  return p.join(Directory.systemTemp.path, 'coverde-trace-$hash.lock');
}

/// Absolute path of [tracePath] with links resolved.
///
/// When the file is not there yet, the parent directory is resolved and the
/// file name is kept. Two processes that both create the file then use the
/// same path.
String canonicalTracePath(String tracePath) {
  final absolute = p.normalize(p.absolute(tracePath));
  try {
    return p.normalize(File(absolute).resolveSymbolicLinksSync());
  } on FileSystemException {
    final parent = Directory(p.dirname(absolute));
    try {
      final resolvedParent = p.normalize(parent.resolveSymbolicLinksSync());
      return p.normalize(p.join(resolvedParent, p.basename(absolute)));
    } on FileSystemException {
      return absolute;
    }
  }
}

/// Stable 64-bit hash used only to name a lock file.
///
/// A collision makes two different outputs wait on each other. It does not
/// let two writers of the same output skip the lock.
int _lockHash(String value) {
  // This basis does not fit in a JavaScript number. The CLI does not run
  // there. The mask below keeps the hash at 64 bits.
  // ignore: avoid_js_rounded_ints
  var hash = 0xcbf29ce484222325;
  for (final unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return hash;
}
