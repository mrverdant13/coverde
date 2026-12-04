// coverage:ignore-file
import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:universal_io/io.dart';

/// A held advisory lock for one trace output.
///
/// The native call is the POSIX advisory lock on macOS and Linux, and
/// `LockFileEx` on Windows. Both are released when this process exits.
final class NativeTraceLock {
  NativeTraceLock._(this._handle);

  /// Blocks until [path] can be locked exclusively.
  ///
  /// [path] must already exist. Creation is done in Dart so this open stays
  /// a two-argument call. The creation mode would be a variadic argument,
  /// and macOS arm64 would not pass it.
  factory NativeTraceLock.acquire(String path) {
    if (Platform.isWindows) {
      return NativeTraceLock._(_WindowsTraceLock.acquire(path));
    }
    return NativeTraceLock._(_PosixTraceLock.acquire(path));
  }

  final int _handle;

  /// Releases the lock and closes the descriptor.
  void release() {
    if (Platform.isWindows) {
      _WindowsTraceLock.release(_handle);
      return;
    }
    _PosixTraceLock.release(_handle);
  }
}

final class _PosixTraceLock {
  static final DynamicLibrary _library = DynamicLibrary.process();

  static final int Function(Pointer<Utf8>, int) _open = _library
      .lookupFunction<
        Int32 Function(Pointer<Utf8>, Int32),
        int Function(Pointer<Utf8>, int)
      >('open');

  static final int Function(int, int) _flock = _library
      .lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>(
        'flock',
      );

  static final int Function(int) _close = _library
      .lookupFunction<Int32 Function(Int32), int Function(int)>('close');

  static final Pointer<Int32> Function() _errnoLocation = _library
      .lookup<NativeFunction<Pointer<Int32> Function()>>(
        Platform.isMacOS ? '__error' : '__errno_location',
      )
      .asFunction();

  static const _readWrite = 2;
  static const _exclusive = 2;
  static const _unlock = 8;
  static const _interrupted = 4;

  static int get _flags {
    // Close the descriptor in a child process. macOS and Linux number this
    // flag differently.
    final closeOnExec = Platform.isMacOS ? 0x01000000 : 0x80000;
    return _readWrite | closeOnExec;
  }

  static int acquire(String path) {
    final pathPtr = path.toNativeUtf8();
    try {
      final fd = _open(pathPtr, _flags);
      if (fd < 0) {
        throw _error('open', path, _errnoLocation().value);
      }
      while (_flock(fd, _exclusive) != 0) {
        final code = _errnoLocation().value;
        if (code == _interrupted) continue;
        _close(fd);
        throw _error('lock', path, code);
      }
      return fd;
    } finally {
      calloc.free(pathPtr);
    }
  }

  static void release(int fd) {
    _flock(fd, _unlock);
    _close(fd);
  }
}

final class _WindowsTraceLock {
  static final DynamicLibrary _library = DynamicLibrary.open('kernel32.dll');

  static final int Function(
    Pointer<Utf16>,
    int,
    int,
    Pointer<Void>,
    int,
    int,
    int,
  )
  _createFile = _library
      .lookupFunction<
        IntPtr Function(
          Pointer<Utf16>,
          Uint32,
          Uint32,
          Pointer<Void>,
          Uint32,
          Uint32,
          IntPtr,
        ),
        int Function(Pointer<Utf16>, int, int, Pointer<Void>, int, int, int)
      >('CreateFileW');

  static final int Function(int, int, int, int, int, Pointer<_Overlapped>)
  _lockFile = _library
      .lookupFunction<
        Int32 Function(
          IntPtr,
          Uint32,
          Uint32,
          Uint32,
          Uint32,
          Pointer<_Overlapped>,
        ),
        int Function(int, int, int, int, int, Pointer<_Overlapped>)
      >('LockFileEx');

  static final int Function(int, int, int, int, Pointer<_Overlapped>)
  _unlockFile = _library
      .lookupFunction<
        Int32 Function(IntPtr, Uint32, Uint32, Uint32, Pointer<_Overlapped>),
        int Function(int, int, int, int, Pointer<_Overlapped>)
      >('UnlockFileEx');

  static final int Function(int) _closeHandle = _library
      .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');

  static final int Function() _lastError = _library
      .lookupFunction<Uint32 Function(), int Function()>('GetLastError');

  static const int _readWrite = 0x80000000 | 0x40000000;
  static const int _share = 1 | 2 | 4;
  static const int _openAlways = 4;
  static const int _normal = 0x80;
  static const int _invalidHandle = -1;
  static const int _exclusive = 2;

  static int acquire(String path) {
    final pathPtr = path.toNativeUtf16();
    try {
      final handle = _createFile(
        pathPtr,
        _readWrite,
        _share,
        nullptr,
        _openAlways,
        _normal,
        0,
      );
      if (handle == _invalidHandle) {
        throw _error('open', path, _lastError());
      }
      final lockError = _lockRange(handle);
      if (lockError != 0) {
        _closeHandle(handle);
        throw _error('lock', path, lockError);
      }
      return handle;
    } finally {
      calloc.free(pathPtr);
    }
  }

  static void release(int handle) {
    final overlapped = _range();
    try {
      // The reserved argument must be zero. This is not the lock call.
      _unlockFile(handle, 0, 1, 0, overlapped);
    } finally {
      calloc.free(overlapped);
    }
    _closeHandle(handle);
  }

  /// Returns zero when the lock is held, otherwise the system error code.
  ///
  /// The error is read before the range buffer is released.
  static int _lockRange(int handle) {
    final overlapped = _range();
    try {
      if (_lockFile(handle, _exclusive, 0, 1, 0, overlapped) != 0) return 0;
      return _lastError();
    } finally {
      calloc.free(overlapped);
    }
  }

  static Pointer<_Overlapped> _range() {
    final overlapped = calloc<_Overlapped>();
    overlapped.ref
      ..internal = 0
      ..internalHigh = 0
      ..offset = 0
      ..offsetHigh = 0
      ..event = nullptr;
    return overlapped;
  }
}

/// The byte range passed to `LockFileEx`. One byte at the start is enough
/// for an empty lock file.
final class _Overlapped extends Struct {
  @IntPtr()
  external int internal;

  @IntPtr()
  external int internalHigh;

  @Uint32()
  external int offset;

  @Uint32()
  external int offsetHigh;

  external Pointer<Void> event;
}

Never _error(String action, String path, int code) {
  throw FileSystemException(
    'Could not $action the trace lock ($code)',
    path,
    OSError('', code),
  );
}
