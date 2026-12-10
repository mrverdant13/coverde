import 'package:coverde/src/execution_scope/cli_execution_scope.dart';
import 'package:coverde/src/execution_scope/platform_snapshot.dart';
import 'package:coverde/src/execution_scope/resolve_cli_execution_scope.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:universal_io/io.dart';

void main() {
  group('resolveCliExecutionScope', () {
    test('a hosted install reads the bundle lockfile', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'hosted',
              description: {
                'name': 'coverde',
                'sha256': 'abc',
                'url': 'https://pub.dev',
              },
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: hosted',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'url: https://pub.dev',
        ],
      );
    });

    test('a git install reads the bundle lockfile', () {
      const sha = 'd1aedbf4497f0e71cc149df9fdb1d31361d74984';
      final resolved = _bundle(
        kind: 'git',
        id: [sha],
        executable: 'coverde.exe',
      );
      expect(
        _lines(
          resolved: resolved,
          script: _launcher('coverde.EXE'),
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'git',
              description: {
                'path': '.',
                'ref': 'main',
                'resolved-ref': sha,
                'url': 'https://github.com/org/repo.git',
              },
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: git',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'path: .',
          'ref: main',
          'resolved-ref: $sha',
        ],
      );
    });

    test('a git ref with a slash stays a git bundle', () {
      final resolved = _bundle(kind: 'git', id: const ['feature', 'branch']);
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'git',
              description: {
                'path': '.',
                'ref': 'feature/branch',
                'resolved-ref': 'abc',
                'url': 'https://github.com/org/repo.git',
              },
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: git',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'path: .',
          'ref: feature/branch',
          'resolved-ref: abc',
        ],
      );
    });

    test('a git ref named local stays a git bundle', () {
      final resolved = _bundle(kind: 'git', id: const ['local']);
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'git',
              description: {'url': 'https://github.com/org/repo.git'},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: git',
          'name: coverde',
          'version: 0.5.0-dev.1',
        ],
      );
    });

    test('the outermost app-bundles directory identifies the bundle', () {
      final resolved = p.joinAll([
        'install',
        'app-bundles',
        'coverde',
        'git',
        'app-bundles',
        'other',
        'hosted',
        '1.0.0',
        'bundle',
        'bin',
        'coverde',
      ]);
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'git',
              description: {'url': 'https://github.com/org/repo.git'},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: git',
          'name: coverde',
          'version: 0.5.0-dev.1',
        ],
      );
    });

    test('an earlier app-bundles directory is not the install root', () {
      final resolved = p.joinAll([
        'app-bundles',
        'other',
        'git',
        'install',
        'app-bundles',
        'coverde',
        'local',
        'bundle',
        'bin',
        'coverde',
      ]);
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'path',
              description: {'path': '/pkg', 'relative': false},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: local',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'path: /pkg',
          'relative: false',
        ],
      );
    });

    test('a path install is logged as local', () {
      final resolved = _bundle(kind: 'local', executable: 'coverde.bat');
      expect(
        _lines(
          resolved: resolved,
          script: _launcher('coverde.BAT'),
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'path',
              version: '0.0.1-dev.1',
              description: {'path': '/Users/me/coverde', 'relative': false},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: local',
          'name: coverde',
          'version: 0.0.1-dev.1',
          'path: /Users/me/coverde',
          'relative: false',
        ],
      );
    });

    test('an absolute file URI is an install launcher', () {
      final resolved = p.absolute(
        _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']),
      );
      expect(
        _lines(
          resolved: resolved,
          script: p.absolute(_launcher()),
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'hosted',
              description: {'url': 'http://pub.example'},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: hosted',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'url: http://pub.example',
        ],
      );
    });

    test('a git url is omitted', () {
      final resolved = _bundle(kind: 'git', id: const ['abc']);
      for (final url in [
        'https://user:token@git.example/secret/coverde.git',
        'https://git.example/repo.git?access_token=secret',
        'ssh://user:secret@github.com/org/repo.git',
        'git@github.com:org/repo.git',
      ]) {
        expect(
          _lines(
            resolved: resolved,
            files: {
              _sibling(resolved, 'pubspec.lock'): _lock(
                source: 'git',
                description: {'url': url},
              ),
            },
          ),
          [
            'executionScope: dart-install',
            'source: git',
            'name: coverde',
            'version: 0.5.0-dev.1',
          ],
          reason: url,
        );
      }
    });

    test('an https token is removed even without a password separator', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      const tokenUrl = 'https://ghp_example@github.com/org/repo.git';
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'hosted',
              description: {'url': tokenUrl},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: hosted',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'url: https://github.com/org/repo.git',
        ],
      );
    });

    test('a hosted url that is not http follows the credential rule', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      const cases = {
        'ssh://user:secret@github.com/org/repo.git':
            'url: ssh://github.com/org/repo.git',
        'ssh://git@github.com/org/repo.git':
            'url: ssh://git@github.com/org/repo.git',
        'git@github.com:org/repo.git': 'url: git@github.com:org/repo.git',
        'https://user:token@[invalid/repo.git': null,
      };
      for (final entry in cases.entries) {
        final lines = _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'hosted',
              description: {'url': entry.key},
            ),
          },
        );
        expect(lines, [
          'executionScope: dart-install',
          'source: hosted',
          'name: coverde',
          'version: 0.5.0-dev.1',
          ?entry.value,
        ], reason: entry.key);
      }
    });

    test('an empty description field is omitted', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'hosted',
              description: {'url': ''},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: hosted',
          'name: coverde',
          'version: 0.5.0-dev.1',
        ],
      );
    });

    test('a description that is not a map omits the detail lines', () {
      final resolved = _bundle(kind: 'local');
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): '''
packages:
  coverde:
    dependency: "direct main"
    description: hello
    source: path
    version: "0.5.0-dev.1"
''',
          },
        ),
        [
          'executionScope: dart-install',
          'source: local',
          'name: coverde',
          'version: 0.5.0-dev.1',
        ],
      );
    });

    test('a relative flag that is not a bool is omitted', () {
      final resolved = _bundle(kind: 'local');
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'path',
              description: {'path': '/Users/me/coverde', 'relative': 'no'},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: local',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'path: /Users/me/coverde',
        ],
      );
    });

    test('a directory marker that disagrees with the lockfile drops '
        'the source', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'git',
              description: {'url': 'https://pub.dev'},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'name: coverde',
          'version: 0.5.0-dev.1',
        ],
      );
    });

    test('a missing direct main entry is unknown', () {
      final resolved = _bundle(kind: 'git', id: const ['abc']);
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): '''
packages:
  coverde:
    dependency: transitive
    source: git
    version: "9.9.9"
''',
          },
        ),
        ['executionScope: unknown'],
      );
    });

    test('two direct main entries are unknown', () {
      final resolved = _bundle(kind: 'hosted', id: const ['1.0.0']);
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): '''
packages:
  coverde:
    dependency: "direct main"
    source: hosted
    version: "1.0.0"
  other:
    dependency: "direct main"
    source: hosted
    version: "2.0.0"
''',
          },
        ),
        ['executionScope: unknown'],
      );
    });

    test('a missing lockfile is unknown', () {
      expect(_lines(resolved: _bundle(kind: 'local')), [
        'executionScope: unknown',
      ]);
    });

    test('an unreadable lockfile is unknown', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      expect(
        _lines(
          resolved: resolved,
          files: {_sibling(resolved, 'pubspec.lock'): 'packages: ['},
        ),
        ['executionScope: unknown'],
      );
    });

    test('a lockfile that is not a package map is unknown', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      const locks = [
        'hello\n',
        'packages: hello\n',
        'packages:\n  coverde: hello\n',
      ];
      for (final lock in locks) {
        expect(
          _lines(
            resolved: resolved,
            files: {_sibling(resolved, 'pubspec.lock'): lock},
          ),
          ['executionScope: unknown'],
        );
      }
    });

    test('an unparsable version omits the version line', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'hosted',
              version: 'nope',
              description: {'url': 'https://pub.dev'},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: hosted',
          'name: coverde',
          'url: https://pub.dev',
        ],
      );
    });

    test('a numeric version omits the version line', () {
      final resolved = _bundle(kind: 'local');
      expect(
        _lines(
          resolved: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): '''
packages:
  coverde:
    dependency: "direct main"
    description:
      path: "/Users/me/coverde"
    source: path
    version: 1
''',
          },
        ),
        [
          'executionScope: dart-install',
          'source: local',
          'name: coverde',
          'path: /Users/me/coverde',
        ],
      );
    });

    test('a linux library script is launched from install bin', () {
      final resolved = _bundle(kind: 'local');
      final library = p.join(
        p.dirname(p.dirname(resolved)),
        'lib',
        'coverde.so',
      );
      expect(
        _lines(
          resolved: resolved,
          executable: _launcher(),
          script: library,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'path',
              description: {'path': '/pkg', 'relative': false},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: local',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'path: /pkg',
          'relative: false',
        ],
      );
    });

    test('a path command that targets the bundle is a dart install', () {
      final install = _linkedInstall();
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable: '$_pathListSeparator${install.binDirectory}',
          files: _localFiles(install.resolved),
        ),
        _localScope,
      );
    });

    test('an empty path entry is the current directory', () {
      final install = _linkedInstall();
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable: _pathListSeparator,
          currentDirectory: install.binDirectory,
          files: _localFiles(install.resolved),
        ),
        _localScope,
      );
    });

    test('a dot path entry is the current directory', () {
      final install = _linkedInstall();
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable: '.',
          currentDirectory: install.binDirectory,
          files: _localFiles(install.resolved),
        ),
        _localScope,
      );
    });

    test('the process directory is used when none is given', () {
      final install = _linkedInstall();
      final previous = Directory.current;
      Directory.current = install.binDirectory;
      addTearDown(() => Directory.current = previous);
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable: '.',
          currentDirectory: null,
          files: _localFiles(install.resolved),
        ),
        _localScope,
      );
    });

    test('a missing working directory skips a relative path entry', () {
      final install = _linkedInstall();
      final lines = IOOverrides.runZoned(
        () => _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable: '.$_pathListSeparator${install.binDirectory}',
          currentDirectory: null,
          files: _localFiles(install.resolved),
        ),
        getCurrentDirectory: () => throw const FileSystemException('gone'),
      );
      expect(lines, _localScope);
    });

    test('a missing working directory does not abort an install launcher', () {
      final resolved = _bundle(kind: 'local');
      final lines = IOOverrides.runZoned(
        () => _lines(
          resolved: resolved,
          currentDirectory: null,
          files: _localFiles(resolved),
        ),
        getCurrentDirectory: () => throw const FileSystemException('gone'),
      );
      expect(lines, _localScope);
    });

    test('a parent segment follows the filesystem', () {
      // Windows may collapse ".." before opening a directory link.
      if (Platform.isWindows) return;
      final install = _linkedInstall();
      final wrong = Directory.systemTemp.createTempSync('coverde_scope_wrong');
      addTearDown(() => wrong.deleteSync(recursive: true));
      final inner = Directory(p.join(install.binDirectory, 'inner'))
        ..createSync();
      Link(p.join(wrong.path, 'link')).createSync(inner.path);
      final decoy = File(p.join(wrong.path, 'coverde'))
        ..writeAsStringSync('nope');
      _allowExecute(decoy.path);
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable: p.join(wrong.path, 'link', '..'),
          files: _localFiles(install.resolved),
        ),
        _localScope,
      );
    });

    test('an empty path entry that is not the launcher is skipped', () {
      final install = _linkedInstall();
      final current = Directory.systemTemp.createTempSync('coverde_scope_cwd');
      addTearDown(() => current.deleteSync(recursive: true));
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable: '$_pathListSeparator${install.binDirectory}',
          currentDirectory: current.path,
          files: _localFiles(install.resolved),
        ),
        _localScope,
      );
    });

    test('a relative command that targets the bundle is a dart install', () {
      final install = _linkedInstall();
      expect(
        _lines(
          resolved: install.resolved,
          executable: './coverde',
          script: install.library,
          currentDirectory: install.binDirectory,
          files: _localFiles(install.resolved),
        ),
        _localScope,
      );
    });

    test('the first executable path entry decides the launcher', () {
      final install = _linkedInstall();
      final decoy = Directory.systemTemp.createTempSync('coverde_scope_decoy');
      addTearDown(() => decoy.deleteSync(recursive: true));
      final command = File(p.join(decoy.path, 'coverde'))
        ..writeAsStringSync('nope');
      _allowExecute(command.path);
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable:
              '${decoy.path}$_pathListSeparator${install.binDirectory}',
        ),
        ['executionScope: unknown'],
      );
    });

    test('an execute bit for another user does not hide the launcher', () {
      final install = _linkedInstall();
      final decoy = Directory.systemTemp.createTempSync('coverde_scope_other');
      addTearDown(() => decoy.deleteSync(recursive: true));
      final command = File(p.join(decoy.path, 'coverde'))
        ..writeAsStringSync('nope');
      if (!Platform.isWindows) {
        final result = Process.runSync('chmod', ['001', command.path]);
        if (result.exitCode != 0) fail('${result.stderr}');
      }
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable:
              '${decoy.path}$_pathListSeparator${install.binDirectory}',
          files: _localFiles(install.resolved),
        ),
        _localScope,
      );
    });

    test('an install launcher does not need the execute check', () {
      final resolved = _bundle(kind: 'local');
      expect(
        _lines(
          resolved: resolved,
          files: _localFiles(resolved),
          executeCommands: const ['/no/such/coverde-test'],
        ),
        _localScope,
      );
    });

    test('a missing execute check does not abort resolution', () {
      final install = _linkedInstall();
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable: install.binDirectory,
          files: _localFiles(install.resolved),
          executeCommands: const ['/no/such/coverde-test'],
        ),
        _localScope,
      );
    });

    test('the next execute check is used when the first is missing', () {
      final install = _linkedInstall();
      final checker = Platform.isWindows
          ? r'C:\Windows\System32\hostname.exe'
          : '/bin/test';
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable: install.binDirectory,
          files: _localFiles(install.resolved),
          executeCommands: ['/no/such/coverde-test', checker],
        ),
        _localScope,
      );
    });

    test('a file the shell cannot run is skipped', () {
      final install = _linkedInstall();
      final decoy = Directory.systemTemp.createTempSync('coverde_scope_mode');
      addTearDown(() => decoy.deleteSync(recursive: true));
      File(p.join(decoy.path, 'coverde')).writeAsStringSync('nope');
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable:
              '${decoy.path}$_pathListSeparator${install.binDirectory}',
          files: _localFiles(install.resolved),
        ),
        _localScope,
      );
    });

    test('a directory on the path is skipped', () {
      final install = _linkedInstall();
      final decoy = Directory.systemTemp.createTempSync('coverde_scope_dir');
      addTearDown(() => decoy.deleteSync(recursive: true));
      Directory(p.join(decoy.path, 'coverde')).createSync();
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable:
              '${decoy.path}$_pathListSeparator${install.binDirectory}',
          files: _localFiles(install.resolved),
        ),
        _localScope,
      );
    });

    test('a launcher that points elsewhere is unknown', () {
      final other = File(
        p.join(
          Directory.systemTemp.createTempSync('coverde_scope_other').path,
          'other',
        ),
      )..createSync();
      addTearDown(() => other.parent.deleteSync(recursive: true));
      _allowExecute(other.path);
      final install = _linkedInstall(linkTarget: other.path);
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable: install.binDirectory,
        ),
        ['executionScope: unknown'],
      );
    });

    test('a dangling path entry is skipped', () {
      final install = _linkedInstall();
      final decoy = Directory.systemTemp.createTempSync(
        'coverde_scope_dangling',
      );
      addTearDown(() => decoy.deleteSync(recursive: true));
      Link(
        p.join(decoy.path, 'coverde'),
      ).createSync(p.join(decoy.path, 'missing'));
      expect(
        _lines(
          resolved: install.resolved,
          script: install.library,
          pathVariable:
              '${decoy.path}$_pathListSeparator${install.binDirectory}',
          files: _localFiles(install.resolved),
        ),
        _localScope,
      );
    });

    test('a bundle path that cannot be resolved is unknown', () {
      final install = _linkedInstall();
      final missingRoot = Directory.systemTemp.createTempSync(
        'coverde_scope_missing',
      );
      addTearDown(() => missingRoot.deleteSync(recursive: true));
      expect(
        _lines(
          resolved: p.join(missingRoot.path, _bundle(kind: 'local')),
          script: install.library,
          pathVariable: install.binDirectory,
        ),
        ['executionScope: unknown'],
      );
    });

    test('an absolute command outside install bin is unknown', () {
      final install = _linkedInstall();
      final command = File(
        p.join(
          Directory.systemTemp.createTempSync('coverde_scope_abs').path,
          'coverde',
        ),
      )..createSync();
      addTearDown(() => command.parent.deleteSync(recursive: true));
      expect(
        _lines(
          resolved: install.resolved,
          executable: command.path,
          script: install.library,
        ),
        ['executionScope: unknown'],
      );
    });

    test('a relative command without a directory is unknown', () {
      final install = _linkedInstall();
      expect(
        _lines(
          resolved: install.resolved,
          executable: './coverde',
          script: install.library,
        ),
        ['executionScope: unknown'],
      );
    });

    test('a bundle executable without the install launcher', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      expect(
        _lines(
          resolved: resolved,
          script: resolved,
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'hosted',
              description: {'url': 'https://pub.dev'},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: hosted',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'url: https://pub.dev',
        ],
      );
    });

    test('a short script name still resolves the bundle', () {
      final resolved = _bundle(kind: 'local');
      expect(
        _lines(
          resolved: resolved,
          script: 'coverde',
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'path',
              description: {'path': '/pkg', 'relative': false},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: local',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'path: /pkg',
          'relative: false',
        ],
      );
    });

    test('a different executable name is unknown', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      expect(_lines(resolved: resolved, script: _launcher('other')), [
        'executionScope: unknown',
      ]);
    });

    test('an install launcher whose target is not a bundle is unknown', () {
      expect(_lines(resolved: p.join('install', 'bin', 'coverde')), [
        'executionScope: unknown',
      ]);
    });

    test('a script URI that is not a file path is unknown', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      for (final script in [
        'org-dartlang-app:///install/bin/coverde',
        'file:///install/bin/coverde?x=1',
        'file:///install/bin/coverde#frag',
      ]) {
        expect(_lines(resolved: resolved, scriptUri: Uri.parse(script)), [
          'executionScope: unknown',
        ], reason: script);
      }
    });

    test('a file URI with an authority does not abort resolution', () {
      final resolved = _bundle(kind: 'hosted', id: const ['0.5.0-dev.1']);
      expect(
        _lines(
          resolved: resolved,
          scriptUri: Uri.parse('file://host/install/bin/coverde'),
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'hosted',
              description: {'url': 'https://pub.dev'},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: hosted',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'url: https://pub.dev',
        ],
      );
    });

    test('unrecognized bundle paths stay unknown', () {
      final paths = [
        p.join('a', 'b', 'c', 'd', 'e'),
        p.join('a', 'b', 'c', 'd', 'e', 'f'),
        p.join('a', 'b', 'c', 'other', 'bin', 'coverde'),
        p.join('pkg', 'coverde', 'local', 'bundle', 'bin', 'coverde'),
        p.join('app-bundles', 'coverde', 'hosted', 'bundle', 'bin', 'coverde'),
        p.join(
          'install',
          'app-bundles',
          'coverde',
          'hosted',
          'bundle',
          'bin',
          'coverde',
        ),
        p.join(
          'install',
          'app-bundles',
          'coverde',
          'local',
          'extra',
          'bundle',
          'bin',
          'coverde',
        ),
        p.join(
          'install',
          'app-bundles',
          'coverde',
          'other',
          '1',
          'bundle',
          'bin',
          'coverde',
        ),
        p.join('app-bundles', 'coverde'),
        p.join(
          'app-bundles',
          'coverde',
          'hosted',
          '1.0.0',
          'other',
          'bin',
          'coverde',
        ),
        p.join(
          'app-bundles',
          'coverde',
          'local',
          'extra',
          'bundle',
          'bin',
          'coverde',
        ),
        p.join(
          'app-bundles',
          'coverde',
          'other',
          '1',
          'bundle',
          'bin',
          'coverde',
        ),
        p.join(
          'nope',
          'coverde',
          'hosted',
          '1.0.0',
          'bundle',
          'bin',
          'coverde',
        ),
      ];
      for (final resolved in paths) {
        expect(_lines(resolved: resolved), [
          'executionScope: unknown',
        ], reason: resolved);
      }
    });

    test('every other process is unknown', () {
      final scope = resolveCliExecutionScope(
        PlatformSnapshot(
          executable: 'dart',
          executableArguments: ['run'],
          localeName: 'en',
          localHostname: 'host',
          numberOfProcessors: 1,
          operatingSystem: 'macos',
          operatingSystemVersion: '15',
          packageConfig: null,
          resolvedExecutable: 'dart',
          script: Uri(path: 'bin/coverde.dart'),
          version: '3.13.3',
        ),
      );

      expect(scope, isA<UnknownCliExecutionScope>());
      expect(scope.logLines, ['executionScope: unknown']);
    });

    test('a hosted pub global snapshot reads the cache lockfile', () {
      final script = _globalSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {
            _globalLock(script): _lock(
              source: 'hosted',
              description: {
                'name': 'coverde',
                'sha256': 'abc',
                'url': 'https://token@pub.dev/api',
              },
            ),
          },
        ),
        [
          'executionScope: dart-pub-global-activate',
          'source: hosted',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'url: https://pub.dev/api',
        ],
      );
    });

    test('a git pub global snapshot omits the repository url', () {
      const sha = 'd1aedbf4497f0e71cc149df9fdb1d31361d74984';
      final script = _globalSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {
            _globalLock(script): _lock(
              source: 'git',
              description: {
                'path': 'packages/coverde_cli',
                'ref': 'e2e/pub-global',
                'resolved-ref': sha,
                'url': 'https://user:secret@github.com/org/repo.git',
              },
            ),
          },
        ),
        [
          'executionScope: dart-pub-global-activate',
          'source: git',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'path: packages/coverde_cli',
          'ref: e2e/pub-global',
          'resolved-ref: $sha',
        ],
      );
    });

    test('a git pub global snapshot can omit empty details', () {
      final script = _globalSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {
            _globalLock(script): _lock(
              source: 'git',
              description: {'url': 'git@github.com:org/repo.git'},
            ),
          },
        ),
        [
          'executionScope: dart-pub-global-activate',
          'source: git',
          'name: coverde',
          'version: 0.5.0-dev.1',
        ],
      );
    });

    test(
      'a hosted pub global url is omitted when the description is not a map',
      () {
        final script = _globalSnapshot();
        expect(
          _lines(
            resolved: 'dart',
            script: script,
            files: {
              _globalLock(script): '''
packages:
  coverde:
    dependency: "direct main"
    description: plain
    source: hosted
    version: "0.5.0-dev.1"
''',
            },
          ),
          [
            'executionScope: dart-pub-global-activate',
            'source: hosted',
            'name: coverde',
            'version: 0.5.0-dev.1',
          ],
        );
      },
    );

    test('an unreadable pub global version is omitted', () {
      final script = _globalSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {
            _globalLock(script): _lock(
              source: 'hosted',
              version: 'not-a-version',
            ),
          },
        ),
        [
          'executionScope: dart-pub-global-activate',
          'source: hosted',
          'name: coverde',
        ],
      );
    });

    test('a path lock source reads the global lock', () {
      final script = _globalSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {
            _globalLock(script): _lock(
              source: 'path',
              version: '1.2.3',
              description: {'path': '/pkg', 'relative': true},
            ),
          },
        ),
        [
          'executionScope: dart-pub-global-activate',
          'source: path',
          'name: coverde',
          'version: 1.2.3',
          'path: /pkg',
          'relative: true',
        ],
      );
    });

    test('a missing pub global lock is unknown', () {
      expect(_lines(resolved: 'dart', script: _globalSnapshot()), [
        'executionScope: unknown',
      ]);
    });

    test('a broken pub global lock is unknown', () {
      final script = _globalSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {_globalLock(script): 'a: ['},
        ),
        ['executionScope: unknown'],
      );
    });

    test('a dart_tool snapshot is unknown', () {
      final script = _pathSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {_pathPubspec(script): _pubspec()},
        ),
        ['executionScope: unknown'],
      );
    });

    test('a dartdev snapshot is unknown', () {
      final script = _pathSnapshot(tool: 'dartdev');
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {_pathPubspec(script): _pubspec(version: '1.2.3')},
        ),
        ['executionScope: unknown'],
      );
    });

    test('a bundle outside the data home is unknown', () {
      final resolved = p.join(
        'not-the-data-home',
        _bundle(kind: 'hosted', id: const ['9.9.9']),
      );
      expect(
        _lines(
          resolved: resolved,
          environment: const {'DART_DATA_HOME': '', 'PUB_CACHE': ''},
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'hosted',
              version: '9.9.9',
              description: {'url': 'https://pub.dev'},
            ),
          },
        ),
        ['executionScope: unknown'],
      );
    });

    test('the custom data home supplies the version', () {
      final home = p.join('custom-home');
      final resolved = p.join(
        home,
        _bundle(kind: 'hosted', id: const ['1.2.3']),
      );
      final decoy = _bundle(kind: 'hosted', id: const ['9.9.9']);
      expect(
        _lines(
          resolved: resolved,
          environment: {'DART_DATA_HOME': home, 'PUB_CACHE': ''},
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'hosted',
              version: '1.2.3',
              description: {'url': 'https://pub.dev'},
            ),
            _sibling(decoy, 'pubspec.lock'): _lock(
              source: 'hosted',
              version: '9.9.9',
              description: {'url': 'https://pub.dev'},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: hosted',
          'name: coverde',
          'version: 1.2.3',
          'url: https://pub.dev',
        ],
      );
    });

    test('a runtime image inside the bundle is a dart install', () {
      final resolved = _bundle(
        kind: 'hosted',
        id: const ['1.0.0'],
        executable: 'dartaotruntime',
      );
      expect(
        _lines(
          resolved: resolved,
          executable: _launcher(),
          files: {
            _sibling(resolved, 'pubspec.lock'): _lock(
              source: 'hosted',
              description: {'url': 'https://pub.dev'},
            ),
          },
        ),
        [
          'executionScope: dart-install',
          'source: hosted',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'url: https://pub.dev',
        ],
      );
    });

    test('a snapshot outside the configured pub cache is unknown', () {
      final script = _globalSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          environment: const {'DART_DATA_HOME': '', 'PUB_CACHE': 'other-cache'},
          files: {
            _globalLock(script): _lock(
              source: 'hosted',
              description: {'url': 'https://pub.dev'},
            ),
          },
        ),
        ['executionScope: unknown'],
      );
    });

    test('an executable argument names the pub global snapshot', () {
      final script = _globalSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: p.join('bin', 'coverde.dart'),
          executableArguments: [script],
          files: {
            _globalLock(script): _lock(
              source: 'hosted',
              description: {'url': 'https://pub.dev'},
            ),
          },
        ),
        [
          'executionScope: dart-pub-global-activate',
          'source: hosted',
          'name: coverde',
          'version: 0.5.0-dev.1',
          'url: https://pub.dev',
        ],
      );
    });

    test('a pub global entry does not need to be direct main', () {
      final script = _globalSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {
            _globalLock(script): '''
packages:
  coverde:
    dependency: transitive
    source: hosted
    description:
      url: "https://pub.dev"
    version: "1.2.3"
''',
          },
        ),
        [
          'executionScope: dart-pub-global-activate',
          'source: hosted',
          'name: coverde',
          'version: 1.2.3',
          'url: https://pub.dev',
        ],
      );
    });

    test('a symlinked pub global package is unknown', () {
      final root = Directory.systemTemp.createTempSync('coverde_scope_link');
      addTearDown(() => root.deleteSync(recursive: true));
      final real = Directory(p.join(root.path, 'real', 'coverde'))
        ..createSync(recursive: true);
      final listed = p.join(root.path, 'cache', 'global_packages');
      Directory(listed).createSync(recursive: true);
      Link(p.join(listed, 'coverde')).createSync(real.path);
      final script = p.join(listed, 'coverde', 'bin', 'coverde.snapshot');
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          environment: {
            'DART_DATA_HOME': '',
            'PUB_CACHE': p.join(root.path, 'cache'),
          },
          files: {
            _globalLock(script): _lock(
              source: 'hosted',
              description: {'url': 'https://pub.dev'},
            ),
          },
        ),
        ['executionScope: unknown'],
      );
    });

    test('a snapshot outside the pub global directories stays unknown', () {
      expect(_lines(resolved: 'dart', script: p.join('bin', 'coverde.dart')), [
        'executionScope: unknown',
      ]);
    });

    test('a script uri with a query stays unknown', () {
      expect(
        _lines(
          resolved: 'dart',
          scriptUri: Uri.parse(
            'file:///global_packages/coverde/bin/coverde.snapshot?token=1',
          ),
        ),
        ['executionScope: unknown'],
      );
    });

    test('the default reader does not throw for this process', () {
      expect(
        resolveCliExecutionScope(PlatformSnapshot.current()),
        isA<CliExecutionScope>(),
      );
    });
  });

  test('PlatformSnapshot.current reads this process', () {
    final snapshot = PlatformSnapshot.current();

    expect(snapshot.executable, Platform.executable);
    expect(snapshot.executableArguments, Platform.executableArguments);
    expect(snapshot.localeName, Platform.localeName);
    expect(snapshot.localHostname, Platform.localHostname);
    expect(snapshot.numberOfProcessors, Platform.numberOfProcessors);
    expect(snapshot.operatingSystem, Platform.operatingSystem);
    expect(snapshot.operatingSystemVersion, Platform.operatingSystemVersion);
    expect(snapshot.packageConfig, Platform.packageConfig);
    expect(snapshot.resolvedExecutable, Platform.resolvedExecutable);
    expect(snapshot.script, Platform.script);
    expect(snapshot.version, Platform.version);
  });

  test('IoExecutionScopeFiles reads a file and ignores the rest', () {
    final directory = Directory.systemTemp.createTempSync('coverde_scope');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File(p.join(directory.path, 'pubspec.lock'))
      ..writeAsStringSync('ok');
    const files = IoExecutionScopeFiles();

    expect(files.read(file.path), 'ok');
    expect(files.read(p.join(directory.path, 'missing')), isNull);
    expect(files.read(directory.path), isNull);
  });
}

final class _MemoryFiles implements ExecutionScopeFiles {
  const _MemoryFiles(this._files);

  final Map<String, String> _files;

  @override
  String? read(String path) => _files[path];
}

List<String> _lines({
  required String resolved,
  String? script,
  String? executable,
  List<String> executableArguments = const [],
  Uri? scriptUri,
  String pathVariable = '',
  String? currentDirectory = '',
  List<String>? executeCommands,
  Map<String, String>? environment,
  Map<String, String> files = const {},
}) {
  return resolveCliExecutionScope(
    PlatformSnapshot(
      executable: executable ?? 'coverde',
      executableArguments: executableArguments,
      localeName: 'en',
      localHostname: 'host',
      numberOfProcessors: 1,
      operatingSystem: 'macos',
      operatingSystemVersion: '15',
      packageConfig: null,
      resolvedExecutable: resolved,
      script: scriptUri ?? Uri.file(script ?? _launcher()),
      version: '3.13.3',
    ),
    files: _MemoryFiles(files),
    environment: environment ?? _fixtureEnvironment(resolved),
  ).logLines;
}

/// Relative fixtures sit under an empty `DART_DATA_HOME`. An absolute bundle
/// path uses the directory that contains its `install` segment.
Map<String, String> _fixtureEnvironment(String resolved) {
  return {'DART_DATA_HOME': _fixtureDataHome(resolved), 'PUB_CACHE': ''};
}

String _fixtureDataHome(String resolved) {
  final segments = p.split(p.normalize(resolved));
  for (var index = 1; index < segments.length; index++) {
    if (segments[index - 1] == 'install' && segments[index] == 'app-bundles') {
      return p.joinAll(segments.sublist(0, index - 1));
    }
  }
  return '';
}

final _localScope = [
  'executionScope: dart-install',
  'source: local',
  'name: coverde',
  'version: 0.5.0-dev.1',
  'path: /pkg',
  'relative: false',
];

Map<String, String> _localFiles(String resolved) {
  return {
    _sibling(resolved, 'pubspec.lock'): _lock(
      source: 'path',
      description: {'path': '/pkg', 'relative': false},
    ),
  };
}

String get _pathListSeparator => Platform.isWindows ? ';' : ':';

void _allowExecute(String path) {
  if (Platform.isWindows) return;
  final result = Process.runSync('chmod', ['a+x', path]);
  if (result.exitCode != 0) fail('${result.stderr}');
}

final class _LinkedInstall {
  const _LinkedInstall({
    required this.resolved,
    required this.binDirectory,
    required this.library,
  });

  final String resolved;
  final String binDirectory;
  final String library;
}

_LinkedInstall _linkedInstall({String? linkTarget}) {
  final root = Directory.systemTemp.createTempSync('coverde_scope_link');
  addTearDown(() => root.deleteSync(recursive: true));
  final resolved = p.join(root.path, _bundle(kind: 'local'));
  File(resolved).createSync(recursive: true);
  _allowExecute(resolved);
  final binDirectory = p.join(root.path, 'install', 'bin');
  Directory(binDirectory).createSync(recursive: true);
  Link(p.join(binDirectory, 'coverde')).createSync(linkTarget ?? resolved);
  return _LinkedInstall(
    resolved: resolved,
    binDirectory: binDirectory,
    library: p.join(p.dirname(p.dirname(resolved)), 'lib', 'coverde.so'),
  );
}

String _launcher([String name = 'coverde']) => p.join('install', 'bin', name);

String _globalSnapshot() {
  return p.join(
    'global_packages',
    'coverde',
    'bin',
    'coverde.dart-3.13.3.snapshot',
  );
}

String _globalLock(String script) =>
    p.join(p.dirname(p.dirname(script)), 'pubspec.lock');

String _pathSnapshot({String tool = 'pub'}) {
  return p.join(
    'pkg',
    '.dart_tool',
    tool,
    'bin',
    'coverde',
    'coverde.dart-3.10.0.snapshot',
  );
}

String _pathPubspec(String script) {
  return p.join(
    p.dirname(p.dirname(p.dirname(p.dirname(p.dirname(script))))),
    'pubspec.yaml',
  );
}

String _pubspec({String name = 'coverde', String version = '0.5.0-dev.1'}) {
  return 'name: $name\nversion: $version\n';
}

String _bundle({
  required String kind,
  List<String> id = const [],
  String executable = 'coverde',
}) {
  return p.joinAll([
    'install',
    'app-bundles',
    'coverde',
    kind,
    ...id,
    'bundle',
    'bin',
    executable,
  ]);
}

String _sibling(String bundlePath, String name) {
  return p.join(p.dirname(p.dirname(p.dirname(bundlePath))), name);
}

String _lock({
  required String source,
  String version = '0.5.0-dev.1',
  Map<String, Object> description = const {},
}) {
  final buffer = StringBuffer()
    ..writeln('packages:')
    ..writeln('  coverde:')
    ..writeln('    dependency: "direct main"');
  if (description.isNotEmpty) {
    buffer.writeln('    description:');
    for (final MapEntry(:key, :value) in description.entries) {
      final rendered = value is String ? '"$value"' : value;
      buffer.writeln('      $key: $rendered');
    }
  }
  buffer
    ..writeln('    source: $source')
    ..writeln('    version: "$version"');
  return buffer.toString();
}
