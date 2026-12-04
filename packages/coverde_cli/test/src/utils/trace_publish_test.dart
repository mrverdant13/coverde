import 'dart:async';
import 'dart:convert';

import 'package:coverde/src/utils/trace_file_lock.dart';
import 'package:coverde/src/utils/trace_publish.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:universal_io/io.dart';

void main() {
  group('trace publish', () {
    late Directory directory;
    final children = <_Child>[];

    setUp(() {
      directory = Directory.systemTemp.createTempSync('coverde-trace-publish-');
    });

    tearDown(() async {
      for (final child in children) {
        child.process.kill();
      }
      for (final child in children) {
        try {
          await child.process.exitCode.timeout(const Duration(seconds: 5));
        } on TimeoutException {
          child.process.kill(ProcessSignal.sigkill);
        }
      }
      children.clear();
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });

    test('creates a missing file', () {
      final destination = File(p.join(directory.path, 'out.info'));

      publishTrace(destination: destination, addition: 'Z', override: false);

      expect(destination.readAsBytesSync(), [90]);
      expect(_temp(destination).existsSync(), isFalse);
    });

    test('appends after one newline', () {
      final destination = File(p.join(directory.path, 'out.info'))
        ..writeAsBytesSync([1, 2, 3]);

      publishTrace(destination: destination, addition: 'AB', override: false);

      expect(destination.readAsBytesSync(), [1, 2, 3, 10, 65, 66]);
      expect(_temp(destination).existsSync(), isFalse);
    });

    test('replaces existing bytes', () {
      final destination = File(p.join(directory.path, 'out.info'))
        ..writeAsBytesSync([1, 2, 3]);

      publishTrace(destination: destination, addition: 'Z', override: true);

      expect(destination.readAsBytesSync(), [90]);
    });

    test('drops the temp file when rename fails and releases the lock', () {
      final destination = Directory(p.join(directory.path, 'out.info'))
        ..createSync();
      final output = File(destination.path);

      expect(
        () => publishTrace(destination: output, addition: 'Z', override: true),
        throwsA(isA<FileSystemException>()),
      );
      expect(_temp(output).existsSync(), isFalse);
      expect(
        () => publishTrace(destination: output, addition: 'Z', override: true),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('two spellings share a lock and two directories do not', () {
      final destination = File(p.join(directory.path, 'out.info'))
        ..createSync();
      final relative = p.relative(destination.path);
      final other = p.join(directory.path, 'other', 'out.info');
      Directory(p.dirname(other)).createSync();

      expect(traceLockFilePath(relative), traceLockFilePath(destination.path));
      expect(
        canonicalTracePath(destination.path),
        p.normalize(destination.resolveSymbolicLinksSync()),
      );
      expect(
        traceLockFilePath(destination.path),
        isNot(traceLockFilePath(other)),
      );
    });

    test('keeps the absolute path when the parent is missing', () {
      final missing = p.join(directory.path, 'missing', 'out.info');

      expect(canonicalTracePath(missing), p.normalize(p.absolute(missing)));
    });

    test(
      'resolves a parent link before the file exists',
      () {
        final linked = Link(p.join(directory.path, 'linked'))
          ..createSync(directory.path);
        final throughLink = p.join(linked.path, 'out.info');

        expect(
          canonicalTracePath(throughLink),
          canonicalTracePath(p.join(directory.path, 'out.info')),
        );
      },
      skip: Platform.isWindows
          ? 'Creating a directory link can require extra privileges'
          : false,
    );

    test('a second process waits for the lock and then appends', () async {
      final root = _packageRoot();
      final destination = File(p.join(directory.path, 'out.info'));
      final holder = await _start(root, ['hold', destination.path]);
      children.add(holder);
      expect(await holder.line(), 'held');
      destination.writeAsStringSync('OLD');

      final publisher = await _start(root, [
        'publish',
        destination.path,
        'NEW',
        '1',
        'append',
      ]);
      children.add(publisher);
      expect(await publisher.line(), 'locking');
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(
        publisher.lines,
        isEmpty,
        reason:
            'published while the other process held the lock'
            '\n${publisher.errors}',
      );

      await holder.process.stdin.close();
      expect(await holder.process.exitCode, 0);
      expect(await publisher.line(), 'published');
      expect(await publisher.process.exitCode, 0);
      expect(destination.readAsStringSync(), 'OLD\nNEW');
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('a lock on one output does not block a different output', () async {
      final root = _packageRoot();
      final held = File(p.join(directory.path, 'a.info'));
      final other = File(p.join(directory.path, 'b.info'));
      final holder = await _start(root, ['hold', held.path]);
      children.add(holder);
      expect(await holder.line(), 'held');

      final locker = await _start(root, ['lock', other.path]);
      children.add(locker);
      expect(await locker.line(), 'locking');
      expect(await locker.line(), 'locked');
      expect(await locker.process.exitCode, 0);
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('two processes append whole records', () async {
      final root = _packageRoot();
      final destination = File(p.join(directory.path, 'out.info'));
      final first = await _start(root, [
        'publish',
        destination.path,
        'A',
        '20000',
        'append',
      ]);
      final second = await _start(root, [
        'publish',
        destination.path,
        'B',
        '20000',
        'append',
      ]);
      children.addAll([first, second]);

      expect(await first.line(), 'locking');
      expect(await first.line(), 'published');
      expect(await second.line(), 'locking');
      expect(await second.line(), 'published');
      expect(await first.process.exitCode, 0);
      expect(await second.process.exitCode, 0);

      final text = destination.readAsStringSync();
      final a = 'A' * 20000;
      final b = 'B' * 20000;
      expect(
        text == '$a\n$b' || text == '$b\n$a',
        isTrue,
        reason: 'length ${text.length}',
      );
    }, timeout: const Timeout(Duration(seconds: 30)));
  });
}

File _temp(File destination) {
  return File(
    p.join(
      destination.parent.path,
      '.${p.basename(destination.path)}.coverde-tmp',
    ),
  );
}

Directory _packageRoot() {
  final candidates = <Directory>[Directory.current];
  var dir = Directory.current.absolute;
  while (true) {
    candidates.add(dir);
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  candidates.add(
    Directory(p.join(Directory.current.path, 'packages/coverde_cli')),
  );
  for (final candidate in candidates) {
    final helper = File(
      p.join(candidate.path, 'test/src/utils/trace_lock_process.dart'),
    );
    if (helper.existsSync()) return candidate;
  }
  fail('Could not find the coverde package from ${Directory.current.path}');
}

Future<_Child> _start(Directory root, List<String> args) async {
  final script = p.join(root.path, 'test/src/utils/trace_lock_process.dart');
  final process = await Process.start(Platform.resolvedExecutable, [
    script,
    ...args,
  ], workingDirectory: root.path);
  return _Child(process);
}

final class _Child {
  _Child(this.process) {
    process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(lines.add);
    process.stderr.transform(utf8.decoder).listen(errors.write);
  }

  final Process process;
  final lines = <String>[];
  final errors = StringBuffer();

  Future<String> line() async {
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (DateTime.now().isBefore(deadline)) {
      if (lines.isNotEmpty) return lines.removeAt(0);
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
    fail('timed out\n$errors');
  }
}
