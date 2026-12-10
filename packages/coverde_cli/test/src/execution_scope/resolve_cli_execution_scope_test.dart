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

    test('a pub lock whose sdks field is a list is unknown', () {
      final script = _globalSnapshot();
      final lock = _lock(
        source: 'hosted',
        description: {'url': 'https://pub.dev'},
      );
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {_globalLock(script): 'sdks: []\n$lock'},
        ),
        ['executionScope: unknown'],
      );
    });

    test('a pub lock whose sdks field is a map still resolves', () {
      final script = _globalSnapshot();
      final lock = _lock(
        source: 'hosted',
        description: {'url': 'https://pub.dev'},
      );
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {
            _globalLock(script): 'sdks:\n  dart: ">=3.0.0 <4.0.0"\n$lock',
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

    test('an unreadable pub global version is unknown', () {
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
        ['executionScope: unknown'],
      );
    });

    test('a pub source other than hosted, git, or path omits the source', () {
      final script = _globalSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {_globalLock(script): _lock(source: 'sdk')},
        ),
        [
          'executionScope: dart-pub-global-activate',
          'name: coverde',
          'version: 0.5.0-dev.1',
        ],
      );
    });

    test('a path pub global lock without a directory omits the source', () {
      final script = _globalSnapshot();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          files: {
            _globalLock(script): _lock(
              source: 'path',
              description: {'relative': true},
            ),
          },
        ),
        [
          'executionScope: dart-pub-global-activate',
          'name: coverde',
          'version: 0.5.0-dev.1',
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

    test('a Windows data home matches a bundle in another case', () {
      if (!Platform.isWindows) return;
      final resolved = p.join(r'C:\Data', _bundle(kind: 'local'));
      expect(
        _lines(
          resolved: resolved,
          environment: {'DART_DATA_HOME': r'c:\data', 'PUB_CACHE': ''},
          files: _localFiles(resolved),
        ),
        _localScope,
      );
    });

    test('an absolute data home matches a relative bundle', () {
      final parent = Directory.systemTemp.createTempSync('coverde_scope_abs');
      addTearDown(() => parent.deleteSync(recursive: true));
      final canonical = Directory(parent.resolveSymbolicLinksSync());
      final previous = Directory.current;
      Directory.current = canonical.path;
      addTearDown(() => Directory.current = previous);
      final resolved = p.join('custom-home', _bundle(kind: 'local'));
      expect(
        _lines(
          resolved: resolved,
          environment: {
            'DART_DATA_HOME': p.join(canonical.path, 'custom-home'),
            'PUB_CACHE': '',
          },
          files: _localFiles(p.join(canonical.path, resolved)),
        ),
        _localScope,
      );
    });

    test('a relative data home matches an absolute bundle', () {
      final parent = Directory.systemTemp.createTempSync('coverde_scope_rel');
      addTearDown(() => parent.deleteSync(recursive: true));
      final canonical = Directory(parent.resolveSymbolicLinksSync());
      final previous = Directory.current;
      Directory.current = canonical.path;
      addTearDown(() => Directory.current = previous);
      final resolved = p.join(
        canonical.path,
        'custom-home',
        _bundle(kind: 'local'),
      );
      expect(
        _lines(
          resolved: resolved,
          environment: const {'DART_DATA_HOME': 'custom-home', 'PUB_CACHE': ''},
          files: _localFiles(resolved),
        ),
        _localScope,
      );
    });

    test('a data home that contains app-bundles keeps its own bundle', () {
      final home = p.join(
        'custom',
        'install',
        'app-bundles',
        'other',
        'git',
        'ref',
      );
      final resolved = p.join(home, _bundle(kind: 'local'));
      expect(
        _lines(
          resolved: resolved,
          environment: {'DART_DATA_HOME': home, 'PUB_CACHE': ''},
          files: _localFiles(resolved),
        ),
        _localScope,
      );
    });

    test('a canonical executable matches a linked data home', () {
      final root = Directory.systemTemp.createTempSync('coverde_scope_home');
      addTearDown(() => root.deleteSync(recursive: true));
      final real = Directory(p.join(root.path, 'real', 'install'))
        ..createSync(recursive: true);
      final link = Link(p.join(root.path, 'link'))
        ..createSync(p.dirname(real.path));
      final requested = p.join(p.dirname(real.path), _bundle(kind: 'local'));
      File(requested).createSync(recursive: true);
      final resolved = File(requested).resolveSymbolicLinksSync();
      expect(
        _lines(
          resolved: resolved,
          environment: {'DART_DATA_HOME': link.path, 'PUB_CACHE': ''},
          files: _localFiles(resolved),
        ),
        _localScope,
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

    test('the home directory supplies the pub cache', () {
      final home = Directory.systemTemp.createTempSync('coverde_scope_home');
      addTearDown(() => home.deleteSync(recursive: true));
      final script = p.join(home.path, '.pub-cache', _globalSnapshot());
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          windows: false,
          environment: {'DART_DATA_HOME': '', 'HOME': home.path},
          files: {_globalLock(script): _hostedLock()},
        ),
        _hostedPubScope,
      );
    });

    test('an empty home directory leaves the pub cache unknown', () {
      expect(
        _lines(
          resolved: 'dart',
          script: _globalSnapshot(),
          windows: false,
          environment: const {'DART_DATA_HOME': '', 'HOME': ''},
        ),
        ['executionScope: unknown'],
      );
    });

    test('a missing home directory leaves the pub cache unknown', () {
      expect(
        _lines(
          resolved: 'dart',
          script: _globalSnapshot(),
          windows: false,
          environment: const {'DART_DATA_HOME': ''},
        ),
        ['executionScope: unknown'],
      );
    });

    test('the Windows app data directory supplies the pub cache', () {
      final local = Directory.systemTemp.createTempSync('coverde_scope_local');
      addTearDown(() => local.deleteSync(recursive: true));
      final script = p.join(local.path, 'Pub', 'Cache', _globalSnapshot());
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          windows: true,
          environment: {'DART_DATA_HOME': '', 'LOCALAPPDATA': local.path},
          files: {_globalLock(script): _hostedLock()},
        ),
        _hostedPubScope,
      );
    });

    test(
      'an empty Windows app data directory leaves the pub cache unknown',
      () {
        expect(
          _lines(
            resolved: 'dart',
            script: _globalSnapshot(),
            windows: true,
            environment: const {'DART_DATA_HOME': '', 'LOCALAPPDATA': ''},
          ),
          ['executionScope: unknown'],
        );
      },
    );

    test(
      'a missing Windows app data directory leaves the pub cache unknown',
      () {
        expect(
          _lines(
            resolved: 'dart',
            script: _globalSnapshot(),
            windows: true,
            environment: const {'DART_DATA_HOME': ''},
          ),
          ['executionScope: unknown'],
        );
      },
    );

    test('a package directory that cannot be stated is unknown', () {
      final script = _globalSnapshot();
      final lines = IOOverrides.runZoned(
        () => _lines(
          resolved: 'dart',
          script: script,
          files: {_globalLock(script): _hostedLock()},
        ),
        fseGetTypeSync: (path, _) => throw FileSystemException('denied', path),
      );
      expect(lines, ['executionScope: unknown']);
    });

    test('a nonempty pub cache supplies the snapshot', () {
      final cache = p.join('custom-cache');
      final script = p.join(cache, _globalSnapshot());
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          environment: {'DART_DATA_HOME': '', 'PUB_CACHE': cache},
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

    test('a snapshot symlink that leaves the pub cache is unknown', () {
      final root = Directory.systemTemp.createTempSync('coverde_scope_out');
      addTearDown(() => root.deleteSync(recursive: true));
      final bin = Directory(
        p.join(root.path, 'cache', 'global_packages', 'coverde', 'bin'),
      )..createSync(recursive: true);
      final outside = File(p.join(root.path, 'outside.snapshot'))
        ..writeAsStringSync('nope');
      final script = p.join(bin.path, 'coverde.snapshot');
      Link(script).createSync(outside.path);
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

    test('a canonical snapshot matches a linked pub cache', () {
      final root = Directory.systemTemp.createTempSync('coverde_scope_cache');
      addTearDown(() => root.deleteSync(recursive: true));
      final real = Directory(p.join(root.path, 'real'))..createSync();
      final link = Link(p.join(root.path, 'link'))..createSync(real.path);
      final requested = p.join(real.path, _globalSnapshot());
      File(requested).createSync(recursive: true);
      final script = File(requested).resolveSymbolicLinksSync();
      expect(
        _lines(
          resolved: 'dart',
          script: script,
          environment: {'DART_DATA_HOME': '', 'PUB_CACHE': link.path},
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
    final linked = Link(p.join(directory.path, 'linked.lock'))
      ..createSync(file.path);
    expect(files.read(linked.path), 'ok');
    expect(
      IOOverrides.runZoned(
        () => files.read(file.path),
        fseGetTypeSync: (path, _) => throw FileSystemException('denied', path),
      ),
      isNull,
    );
    if (!Platform.isWindows) {
      final pipe = p.join(directory.path, 'pipe.lock');
      final result = Process.runSync('mkfifo', [pipe]);
      if (result.exitCode != 0) fail('${result.stderr}');
      expect(files.read(pipe), isNull);
    }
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
  Map<String, String>? environment,
  Map<String, String> files = const {},
  bool? windows,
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
    windows: windows,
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

const _hostedPubScope = [
  'executionScope: dart-pub-global-activate',
  'source: hosted',
  'name: coverde',
  'version: 0.5.0-dev.1',
  'url: https://pub.dev',
];

String _hostedLock() =>
    _lock(source: 'hosted', description: {'url': 'https://pub.dev'});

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
