import 'dart:convert';

import 'package:coverde/src/utils/trace_file_lock.dart';
import 'package:coverde/src/utils/trace_publish.dart';
import 'package:universal_io/io.dart';

/// Holds or publishes a trace so a test can start real processes.
///
/// `hold <path>` locks the trace and waits until stdin closes.
/// `lock <path>` locks the trace, reports that, and releases it.
/// `publish <path> <char> <count> <append|write>` publishes that many copies.
Future<void> main(List<String> args) async {
  final command = args[0];
  final path = args[1];
  switch (command) {
    case 'hold':
      final lock = TraceFileLock.acquire(path);
      stdout.writeln('held');
      await stdout.flush();
      await stdin.transform(utf8.decoder).join();
      lock.release();
    case 'lock':
      stdout.writeln('locking');
      await stdout.flush();
      final lock = TraceFileLock.acquire(path);
      stdout.writeln('locked');
      await stdout.flush();
      lock.release();
    case 'publish':
      stdout.writeln('locking');
      await stdout.flush();
      publishTrace(
        destination: File(path),
        addition: args[2] * int.parse(args[3]),
        override: args[4] == 'write',
      );
      stdout.writeln('published');
      await stdout.flush();
    default:
      stderr.writeln('Unknown command $command');
      exitCode = 2;
  }
}
