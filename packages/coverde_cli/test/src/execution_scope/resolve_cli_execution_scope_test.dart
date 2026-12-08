import 'dart:convert';

import 'package:coverde/src/execution_scope/platform_snapshot.dart';
import 'package:coverde/src/execution_scope/resolve_cli_execution_scope.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:universal_io/io.dart';

void main() {
  group('resolveCliExecutionScope', () {
    test('pub global binstub reads the hosted lockfile', () {
      final script = p.join(
        'Library',
        'Application Support',
        'global_packages',
        'coverde',
        'bin',
        'coverde.dart-3.13.3.snapshot',
      );
      final root = p.join(
        'Library',
        'Application Support',
        'global_packages',
        'coverde',
      );

      expect(
        _resolve(script, files: {p.join(root, 'pubspec.lock'): _hostedLock()}),
        [
          'executionScope: pubGlobal',
          'launch: binstub',
          'source: hosted',
          'version: 0.5.0-dev.1',
          'url: https://pub.dev',
        ],
      );
    });

    test('pub global run reads a git lockfile', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');
      final config = p.join(root, '.dart_tool', 'package_config.json');

      expect(
        _resolve(
          script,
          packageConfig: Uri.file(config).toString(),
          files: {p.join(root, 'pubspec.lock'): _gitLock()},
        ),
        [
          'executionScope: pubGlobal',
          'launch: globalRun',
          'source: git',
          'version: 0.5.0-dev.1',
          'url: https://github.com/mrverdant13/coverde.git',
          'ref: coverde-v0.5.0-dev.1',
          'resolvedRef: d1aedbf',
          'path: .',
        ],
      );
    });

    test('a package config outside the global package is unknown', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');

      expect(
        _resolve(script, packageConfig: p.join('other', 'package_config.json')),
        ['executionScope: unknown'],
      );
    });

    test('a missing global lockfile uses the sibling pubspec', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');

      expect(
        _resolve(script, files: {p.join(root, 'pubspec.yaml'): _pubspecYaml()}),
        [
          'executionScope: pubGlobal',
          'launch: binstub',
          'version: 0.5.0-dev.1',
        ],
      );
    });

    test('a global package with no lockfile or pubspec omits the version', () {
      final script = p.join(
        'cache',
        'global_packages',
        'coverde',
        'bin',
        'coverde.dart-3.13.3.snapshot',
      );

      expect(_resolve(script), [
        'executionScope: pubGlobal',
        'launch: binstub',
      ]);
    });

    test('an unreadable lockfile falls back to the pubspec', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');

      expect(
        _resolve(
          script,
          files: {
            p.join(root, 'pubspec.lock'): 'packages: [',
            p.join(root, 'pubspec.yaml'): _pubspecYaml(),
          },
        ),
        [
          'executionScope: pubGlobal',
          'launch: binstub',
          'version: 0.5.0-dev.1',
        ],
      );
    });

    test('a lockfile without a direct main entry uses the pubspec', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');
      const missing = '''
packages:
  other:
    dependency: "direct main"
    source: hosted
    version: "1.0.0"
''';
      const transitive = '''
packages:
  coverde:
    dependency: transitive
    source: hosted
    version: "0.4.0"
''';

      for (final lock in [missing, transitive]) {
        expect(
          _resolve(
            script,
            files: {
              p.join(root, 'pubspec.lock'): lock,
              p.join(root, 'pubspec.yaml'): _pubspecYaml(),
            },
          ),
          [
            'executionScope: pubGlobal',
            'launch: binstub',
            'version: 0.5.0-dev.1',
          ],
        );
      }
    });

    test('a lockfile that is not a package map uses the pubspec', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');

      expect(
        _resolve(
          script,
          files: {
            p.join(root, 'pubspec.lock'): 'sdks:\n  dart: "3.13.3"\n',
            p.join(root, 'pubspec.yaml'): _pubspecYaml(),
          },
        ),
        [
          'executionScope: pubGlobal',
          'launch: binstub',
          'version: 0.5.0-dev.1',
        ],
      );
    });

    test('an unparsable hosted version keeps the source', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');

      expect(
        _resolve(
          script,
          files: {
            p.join(root, 'pubspec.lock'): _hostedLock(version: 'not-a-version'),
          },
        ),
        [
          'executionScope: pubGlobal',
          'launch: binstub',
          'source: hosted',
          'url: https://pub.dev',
        ],
      );
    });

    test('a missing version keeps a hosted source', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');
      const lock = '''
packages:
  coverde:
    dependency: "direct main"
    description:
      name: coverde
      url: "https://pub.dev"
    source: hosted
''';

      expect(_resolve(script, files: {p.join(root, 'pubspec.lock'): lock}), [
        'executionScope: pubGlobal',
        'launch: binstub',
        'source: hosted',
        'url: https://pub.dev',
      ]);
    });

    test('a hosted description without a url omits that line', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');
      const lock = '''
packages:
  coverde:
    dependency: "direct main"
    description: "https://pub.dev"
    source: hosted
    version: "0.5.0-dev.1"
''';

      expect(_resolve(script, files: {p.join(root, 'pubspec.lock'): lock}), [
        'executionScope: pubGlobal',
        'launch: binstub',
        'source: hosted',
        'version: 0.5.0-dev.1',
      ]);
    });

    test('a lock source that is not hosted, git, or path is omitted', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');
      const lock = '''
packages:
  coverde:
    dependency: "direct main"
    source: sdk
    version: "0.5.0-dev.1"
''';

      expect(_resolve(script, files: {p.join(root, 'pubspec.lock'): lock}), [
        'executionScope: pubGlobal',
        'launch: binstub',
        'version: 0.5.0-dev.1',
      ]);
    });

    test('a missing lock source keeps the version', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');
      const lock = '''
packages:
  coverde:
    dependency: "direct main"
    version: "0.5.0-dev.1"
''';

      expect(_resolve(script, files: {p.join(root, 'pubspec.lock'): lock}), [
        'executionScope: pubGlobal',
        'launch: binstub',
        'version: 0.5.0-dev.1',
      ]);
    });

    test('pub global can read a path source', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');
      const lock = '''
packages:
  coverde:
    dependency: "direct main"
    description:
      path: "/Users/me/coverde/."
      relative: false
    source: path
    version: "0.5.0-dev.1"
''';

      expect(_resolve(script, files: {p.join(root, 'pubspec.lock'): lock}), [
        'executionScope: pubGlobal',
        'launch: binstub',
        'source: path',
        'version: 0.5.0-dev.1',
        'path: /Users/me/coverde/.',
      ]);
    });

    test('a logged source url drops an embedded password', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');
      const hosted = '''
packages:
  coverde:
    dependency: "direct main"
    description:
      name: coverde
      url: "https://user:token@pub.example"
    source: hosted
    version: "0.5.0-dev.1"
''';
      const git = '''
packages:
  coverde:
    dependency: "direct main"
    description:
      url: "https://user:token@git.example/coverde.git"
      ref: "main"
    source: git
    version: "0.5.0-dev.1"
''';

      expect(_resolve(script, files: {p.join(root, 'pubspec.lock'): hosted}), [
        'executionScope: pubGlobal',
        'launch: binstub',
        'source: hosted',
        'version: 0.5.0-dev.1',
        'url: https://pub.example',
      ]);
      expect(_resolve(script, files: {p.join(root, 'pubspec.lock'): git}), [
        'executionScope: pubGlobal',
        'launch: binstub',
        'source: git',
        'version: 0.5.0-dev.1',
        'url: https://git.example/coverde.git',
        'ref: main',
      ]);
    });

    test('an https token is removed even without a password separator', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');
      const lock = '''
packages:
  coverde:
    dependency: "direct main"
    description:
      url: "https://ghp_example@github.com/org/repo.git"
      ref: "main"
    source: git
    version: "0.5.0-dev.1"
''';

      expect(_resolve(script, files: {p.join(root, 'pubspec.lock'): lock}), [
        'executionScope: pubGlobal',
        'launch: binstub',
        'source: git',
        'version: 0.5.0-dev.1',
        'url: https://github.com/org/repo.git',
        'ref: main',
      ]);
    });

    test('a source url that cannot be parsed omits the url line', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');
      const lock = '''
packages:
  coverde:
    dependency: "direct main"
    description:
      url: "https://user:token@[invalid/repo.git"
    source: git
    version: "0.5.0-dev.1"
''';

      expect(_resolve(script, files: {p.join(root, 'pubspec.lock'): lock}), [
        'executionScope: pubGlobal',
        'launch: binstub',
        'source: git',
        'version: 0.5.0-dev.1',
      ]);
    });

    test('a source url without a password is logged unchanged', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');

      for (final url in [
        'ssh://git@github.com/org/repo.git',
        'git@github.com:org/repo.git',
      ]) {
        final lock =
            '''
packages:
  coverde:
    dependency: "direct main"
    description:
      url: "$url"
    source: git
    version: "0.5.0-dev.1"
''';
        expect(_resolve(script, files: {p.join(root, 'pubspec.lock'): lock}), [
          'executionScope: pubGlobal',
          'launch: binstub',
          'source: git',
          'version: 0.5.0-dev.1',
          'url: $url',
        ]);
      }
    });

    test('a git source omits ref details that are absent', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');
      const lock = '''
packages:
  coverde:
    dependency: "direct main"
    description:
      url: "https://github.com/mrverdant13/coverde.git"
    source: git
    version: "0.5.0-dev.1"
''';

      expect(_resolve(script, files: {p.join(root, 'pubspec.lock'): lock}), [
        'executionScope: pubGlobal',
        'launch: binstub',
        'source: git',
        'version: 0.5.0-dev.1',
        'url: https://github.com/mrverdant13/coverde.git',
      ]);
    });

    test('dart install reads the hosted bundle lockfile', () {
      final script = p.join('install', 'bin', 'coverde');
      final bundle = p.join(
        'install',
        'app-bundles',
        'coverde',
        'hosted',
        '0.5.0-dev.1',
        'bundle',
        'bin',
        'coverde',
      );

      expect(
        _resolve(
          script,
          resolved: bundle,
          files: {
            p.join(
              'install',
              'app-bundles',
              'coverde',
              'hosted',
              '0.5.0-dev.1',
              'pubspec.lock',
            ): _hostedLock(),
          },
        ),
        [
          'executionScope: dartInstall',
          'source: hosted',
          'version: 0.5.0-dev.1',
          'url: https://pub.dev',
        ],
      );
    });

    test('dart install reads a path bundle', () {
      final script = p.join('install', 'bin', 'coverde.bat');
      final bundle = p.join(
        'install',
        'app-bundles',
        'coverde',
        'local',
        'bundle',
        'bin',
        'coverde.bat',
      );
      const lock = '''
packages:
  coverde:
    dependency: "direct main"
    description:
      path: "/Users/me/coverde/."
      relative: false
    source: path
    version: "0.0.1-dev.1"
''';

      expect(
        _resolve(
          script,
          resolved: bundle,
          files: {
            p.join(
              'install',
              'app-bundles',
              'coverde',
              'local',
              'pubspec.lock',
            ): lock,
          },
        ),
        [
          'executionScope: dartInstall',
          'source: path',
          'version: 0.0.1-dev.1',
          'path: /Users/me/coverde/.',
        ],
      );
    });

    test('dart install reads a git bundle', () {
      const sha = 'd1aedbf4497f0e71cc149df9fdb1d31361d74984';
      final script = p.join('install', 'bin', 'coverde.exe');
      final bundle = p.join(
        'install',
        'app-bundles',
        'coverde',
        'git',
        sha,
        'bundle',
        'bin',
        'coverde.exe',
      );

      expect(
        _resolve(
          script,
          resolved: bundle,
          files: {
            p.join(
              'install',
              'app-bundles',
              'coverde',
              'git',
              sha,
              'pubspec.lock',
            ): _gitLock(
              path: 'packages/coverde_cli',
              resolvedRef: sha,
            ),
          },
        ),
        [
          'executionScope: dartInstall',
          'source: git',
          'version: 0.5.0-dev.1',
          'url: https://github.com/mrverdant13/coverde.git',
          'ref: coverde-v0.5.0-dev.1',
          'resolvedRef: $sha',
          'path: packages/coverde_cli',
        ],
      );
    });

    test(
      'a bundle marker that disagrees with the lockfile drops the source',
      () {
        final script = p.join('install', 'bin', 'coverde');
        final bundle = p.join(
          'install',
          'app-bundles',
          'coverde',
          'hosted',
          '0.5.0-dev.1',
          'bundle',
          'bin',
          'coverde',
        );
        const lock = '''
packages:
  coverde:
    dependency: "direct main"
    description:
      path: "/tmp/coverde"
    source: path
    version: "0.5.0-dev.1"
''';

        expect(
          _resolve(
            script,
            resolved: bundle,
            files: {
              p.join(
                'install',
                'app-bundles',
                'coverde',
                'hosted',
                '0.5.0-dev.1',
                'pubspec.lock',
              ): lock,
            },
          ),
          ['executionScope: dartInstall', 'version: 0.5.0-dev.1'],
        );
      },
    );

    test('an install launcher whose target is not a bundle is unknown', () {
      expect(
        _resolve(
          p.join('prefix', 'install', 'bin', 'coverde'),
          resolved: p.join('a', 'b', 'c', 'd', 'bin', 'coverde'),
        ),
        ['executionScope: unknown'],
      );
    });

    test('an install launcher with a different executable name is unknown', () {
      expect(
        _resolve(
          p.join('prefix', 'install', 'bin', 'coverde'),
          resolved: p.join(
            'app-bundles',
            'coverde',
            'local',
            'bundle',
            'bin',
            'other',
          ),
        ),
        ['executionScope: unknown'],
      );
    });

    test(
      'dart run of a remote hosted executable reads the bundle lockfile',
      () {
        final script = p.join(
          'app-bundles',
          'coverde',
          'hosted',
          '0.5.0-dev.1',
          'bundle',
          'bin',
          'coverde',
        );

        expect(
          _resolve(
            script,
            files: {
              p.join(
                'app-bundles',
                'coverde',
                'hosted',
                '0.5.0-dev.1',
                'pubspec.lock',
              ): _hostedLock(),
            },
          ),
          [
            'executionScope: dartRunRemote',
            'source: hosted',
            'version: 0.5.0-dev.1',
            'url: https://pub.dev',
          ],
        );
      },
    );

    test('dart run of a remote path executable reads the bundle lockfile', () {
      final script = p.join(
        'app-bundles',
        'coverde',
        'local',
        'bundle',
        'bin',
        'coverde',
      );
      const lock = '''
packages:
  coverde:
    dependency: "direct main"
    description:
      path: "/Users/me/coverde/."
    source: path
    version: "0.0.1-dev.1"
''';

      expect(
        _resolve(
          script,
          files: {
            p.join('app-bundles', 'coverde', 'local', 'pubspec.lock'): lock,
          },
        ),
        [
          'executionScope: dartRunRemote',
          'source: path',
          'version: 0.0.1-dev.1',
          'path: /Users/me/coverde/.',
        ],
      );
    });

    test('dart run of a remote git executable reads the bundle lockfile', () {
      const sha = 'd1aedbf4497f0e71cc149df9fdb1d31361d74984';
      final script = p.join(
        'app-bundles',
        'coverde',
        'git',
        sha,
        'bundle',
        'bin',
        'coverde',
      );

      expect(
        _resolve(
          script,
          files: {
            p.join('app-bundles', 'coverde', 'git', sha, 'pubspec.lock'):
                _gitLock(resolvedRef: sha),
          },
        ),
        [
          'executionScope: dartRunRemote',
          'source: git',
          'version: 0.5.0-dev.1',
          'url: https://github.com/mrverdant13/coverde.git',
          'ref: coverde-v0.5.0-dev.1',
          'resolvedRef: $sha',
          'path: .',
        ],
      );
    });

    test('a direct script reads the sibling pubspec', () {
      final script = p.join('pkg', 'bin', 'coverde.dart');

      expect(_resolve(script, files: {_pubspecPath(script): _pubspecYaml()}), [
        'executionScope: directScript',
        'packageName: coverde',
        'version: 0.5.0-dev.1',
      ]);
    });

    test('a direct script at bin/ uses the working directory pubspec', () {
      final script = p.join('bin', 'coverde.dart');

      expect(_resolve(script, files: {_pubspecPath(script): _pubspecYaml()}), [
        'executionScope: directScript',
        'packageName: coverde',
        'version: 0.5.0-dev.1',
      ]);
    });

    test('a direct script without a pubspec omits the package details', () {
      expect(_resolve(p.join('pkg', 'bin', 'coverde.EXE')), [
        'executionScope: directScript',
      ]);
    });

    test(
      'a direct batch file with an invalid pubspec omits package details',
      () {
        final script = p.join('pkg', 'bin', 'coverde.BAT');

        expect(_resolve(script, files: {_pubspecPath(script): 'name: ['}), [
          'executionScope: directScript',
        ]);
      },
    );

    test('a direct script can omit the package name', () {
      final script = p.join('pkg', 'bin', 'coverde.dart');

      expect(
        _resolve(
          script,
          files: {_pubspecPath(script): 'version: 0.5.0-dev.1\n'},
        ),
        ['executionScope: directScript', 'version: 0.5.0-dev.1'],
      );
    });

    test('a pub bin snapshot reads a relative package root', () {
      final script = p.join(
        'consumer',
        '.dart_tool',
        'pub',
        'bin',
        'coverde',
        'coverde.dart-3.13.3.snapshot',
      );
      final config = p.join('consumer', '.dart_tool', 'package_config.json');
      final root = Uri.file(config).resolve('../').toFilePath();

      expect(
        _resolve(
          script,
          packageConfig: config,
          files: {
            config: _packageConfig(rootUri: '../'),
            p.join(root, 'pubspec.yaml'): _pubspecYaml(),
          },
        ),
        ['executionScope: pubBinSnapshot', 'version: 0.5.0-dev.1'],
      );
    });

    test('a pub bin snapshot reads a file URI package root', () {
      final script = p.join(
        'consumer',
        '.dart_tool',
        'pub',
        'bin',
        'coverde',
        'coverde.dart-3.13.3.snapshot',
      );
      final config = p.absolute(
        p.join('consumer', '.dart_tool', 'package_config.json'),
      );
      final root = p.absolute(p.join('checkouts', 'coverde'));

      expect(
        _resolve(
          script,
          packageConfig: Uri.file(config).toString(),
          files: {
            config: _packageConfig(rootUri: Uri.file(root).toString()),
            p.join(root, 'pubspec.yaml'): _pubspecYaml(version: '0.4.1'),
          },
        ),
        ['executionScope: pubBinSnapshot', 'version: 0.4.1'],
      );
    });

    test('a pub bin snapshot without a package config omits the version', () {
      final script = p.join(
        'consumer',
        '.dart_tool',
        'pub',
        'bin',
        'coverde',
        'coverde.dart-3.13.3.snapshot',
      );

      expect(_resolve(script), ['executionScope: pubBinSnapshot']);
    });

    test('a missing package config omits the pub bin version', () {
      final script = p.join(
        '.dart_tool',
        'pub',
        'bin',
        'coverde',
        'coverde.dart-3.13.3.snapshot',
      );

      expect(_resolve(script, packageConfig: 'missing.json'), [
        'executionScope: pubBinSnapshot',
      ]);
    });

    test('invalid package config JSON omits the pub bin version', () {
      final script = _pubBinScript();
      const config = 'package_config.json';

      expect(_resolve(script, packageConfig: config, files: {config: '{'}), [
        'executionScope: pubBinSnapshot',
      ]);
    });

    test('a package config that is not an object omits the version', () {
      final script = _pubBinScript();
      const config = 'package_config.json';

      expect(_resolve(script, packageConfig: config, files: {config: '[]'}), [
        'executionScope: pubBinSnapshot',
      ]);
    });

    test('a package config without a package list omits the version', () {
      final script = _pubBinScript();
      const config = 'package_config.json';

      expect(
        _resolve(
          script,
          packageConfig: config,
          files: {config: '{"packages":{}}'},
        ),
        ['executionScope: pubBinSnapshot'],
      );
    });

    test(
      'a package config that does not list the package omits the version',
      () {
        final script = _pubBinScript();
        const config = 'package_config.json';
        const body = '{"packages":[1,{"name":"other","rootUri":"../"}]}';

        expect(_resolve(script, packageConfig: config, files: {config: body}), [
          'executionScope: pubBinSnapshot',
        ]);
      },
    );

    test('a package root that is not a string omits the version', () {
      final script = _pubBinScript();
      const config = 'package_config.json';
      const body = '{"packages":[{"name":"coverde","rootUri":1}]}';

      expect(_resolve(script, packageConfig: config, files: {config: body}), [
        'executionScope: pubBinSnapshot',
      ]);
    });

    test('a file URI with an authority does not abort resolution', () {
      final root = p.join('cache', 'global_packages', 'coverde');
      final script = p.join(root, 'bin', 'coverde.dart-3.13.3.snapshot');

      final scope = Platform.isWindows
          ? 'executionScope: directScript'
          : 'executionScope: unknown';
      expect(
        _resolve(
          'coverde',
          scriptUri: Uri.parse('file://host/pkg/bin/coverde.dart'),
        ),
        [scope],
      );
      expect(
        _resolve(script, packageConfig: 'file://host/package_config.json'),
        ['executionScope: unknown'],
      );
    });

    test('an unusable package root omits the version', () {
      final script = _pubBinScript();
      const config = 'package_config.json';
      const roots = ['file:///tmp/pkg?x=1', 'file:///tmp/pkg#frag', 'http://['];

      for (final rootUri in roots) {
        final encoded = jsonEncode(rootUri);
        final body = '{"packages":[{"name":"coverde","rootUri":$encoded}]}';
        expect(_resolve(script, packageConfig: config, files: {config: body}), [
          'executionScope: pubBinSnapshot',
        ], reason: rootUri);
      }
    });

    test('a package root with an authority omits the version', () {
      final script = _pubBinScript();
      const config = 'package_config.json';
      const body =
          '{"packages":[{"name":"coverde","rootUri":"file://host/pkg"}]}';

      expect(_resolve(script, packageConfig: config, files: {config: body}), [
        'executionScope: pubBinSnapshot',
      ]);
    });

    test('a non-file package root omits the version', () {
      final script = _pubBinScript();
      const config = 'package_config.json';
      const body =
          '{"packages":[{"name":"coverde","rootUri":"https://example.com/pkg"}]}';

      expect(_resolve(script, packageConfig: config, files: {config: body}), [
        'executionScope: pubBinSnapshot',
      ]);
    });

    test('unrecognized paths stay unknown', () {
      final paths = [
        'coverde',
        p.join('a', 'b', 'c', 'd', 'e'),
        p.join('cache', 'pkg', 'bin', 'coverde.dart-3.13.3.snapshot'),
        p.join('cache', 'global_packages', 'coverde', 'bin', 'coverde'),
        p.join('proj', '.dart_tool', 'other', 'bin', 'pkg', 'file.snapshot'),
        p.join('proj', '.dart_tool', 'pub', 'other', 'pkg', 'file.snapshot'),
        p.join('proj', '.dart_tool', 'pub', 'bin', 'pkg', 'coverde.dart'),
        p.join('a', 'b', 'c', 'd', 'e', 'f'),
        p.join('root', 'pkg', 'local', 'bundle', 'bin', 'coverde'),
        p.join('a', 'b', 'c', 'bundle', 'bin', 'coverde'),
        p.join(
          'app-bundles',
          'pkg',
          'other',
          'ver',
          'bundle',
          'bin',
          'coverde',
        ),
        p.join('root', 'pkg', 'hosted', 'ver', 'bundle', 'bin', 'coverde'),
        p.join('pkg', 'bin', 'coverde'),
      ];

      for (final path in paths) {
        expect(_resolve(path), ['executionScope: unknown'], reason: path);
      }
    });

    test('a non-file script URI is unknown', () {
      for (final uri in [
        'org-dartlang-app:///coverde.dart',
        'org-dartlang-app:///bin/coverde.dart',
      ]) {
        expect(_resolve('coverde.dart', scriptUri: Uri.parse(uri)), [
          'executionScope: unknown',
        ], reason: uri);
      }
    });

    test('the default reader does not throw for this process', () {
      final lines = resolveCliExecutionScope(
        PlatformSnapshot.current(),
      ).logLines;
      expect(lines.first, startsWith('executionScope:'));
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
  _MemoryFiles(this.files);

  final Map<String, String> files;

  @override
  String? read(String path) => files[path];
}

List<String> _resolve(
  String script, {
  String? resolved,
  String? packageConfig,
  Map<String, String> files = const {},
  Uri? scriptUri,
}) {
  return resolveCliExecutionScope(
    PlatformSnapshot(
      executable: 'dart',
      executableArguments: const <String>[],
      localeName: 'en',
      localHostname: 'host',
      numberOfProcessors: 1,
      operatingSystem: 'macos',
      operatingSystemVersion: '1',
      packageConfig: packageConfig,
      resolvedExecutable: resolved ?? script,
      script: scriptUri ?? Uri.file(script),
      version: '3.13.3 (stable)',
    ),
    files: _MemoryFiles(files),
  ).logLines;
}

String _pubspecPath(String script) {
  return p.join(p.dirname(p.dirname(script)), 'pubspec.yaml');
}

String _pubBinScript() {
  return p.join(
    '.dart_tool',
    'pub',
    'bin',
    'coverde',
    'coverde.dart-3.13.3.snapshot',
  );
}

String _pubspecYaml({String name = 'coverde', String version = '0.5.0-dev.1'}) {
  return '''
name: $name
version: $version
''';
}

String _hostedLock({String version = '0.5.0-dev.1'}) {
  return '''
packages:
  coverde:
    dependency: "direct main"
    description:
      name: coverde
      url: "https://pub.dev"
    source: hosted
    version: "$version"
''';
}

String _gitLock({String path = '.', String? resolvedRef = 'd1aedbf'}) {
  final resolved = resolvedRef == null
      ? ''
      : '      resolved-ref: "$resolvedRef"\n';
  return '''
packages:
  coverde:
    dependency: "direct main"
    description:
      path: "$path"
      ref: "coverde-v0.5.0-dev.1"
      url: "https://github.com/mrverdant13/coverde.git"
$resolved    source: git
    version: "0.5.0-dev.1"
''';
}

String _packageConfig({required String rootUri}) {
  return '{"packages":[{"name":"coverde","rootUri":${jsonEncode(rootUri)}}]}';
}
