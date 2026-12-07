import 'package:pub_semver/pub_semver.dart';
import 'package:test/test.dart';

import '../prepare_package_release.dart';

final _semverPolicy = AutoVersionBumpPolicy(
  major: {'feat!', 'fix!', 'build!'},
  minor: {'feat'},
  patch: {'fix'},
  buildNumber: {'docs', 'refactor', 'perf', 'style', 'test', 'build'},
);

final _zeroMajorPolicy = AutoVersionBumpPolicy(
  major: {},
  minor: {'feat!', 'fix!'},
  patch: {'feat', 'fix'},
  buildNumber: {
    'docs',
    'refactor',
    'perf',
    'style',
    'test',
    'build',
    'chore',
  },
);

const _channels = {
  'dev': '2.2.1-dev.1',
  'beta': '2.3.0-beta.1',
  'alpha': '2.2.1-alpha.2',
  'rc': '2.2.1-rc.1',
};

void main() {
  group('resolveReleaseVersion', () {
    test('stable and suffix cases', () {
      final cases = <_Case>[
        _Case('A1', commits: ['fix'], version: '2.2.1'),
        _Case('A2', commits: ['feat', 'fix'], version: '2.3.0'),
        _Case('A3', commits: ['fix!'], version: '3.0.0'),
        _Case('A4', commits: ['build!'], version: '3.0.0'),
        _Case('A5', commits: ['docs'], version: '2.2.0+1'),
        _Case('A6', commits: ['style'], version: '2.2.0+1'),
        _Case('A7', commits: ['fix', 'feat', 'docs'], version: '2.3.0'),
        _Case('A8', failure: ResolveReleaseFailure.noCommits),
        _Case('A9', stable: '2.2.0+4', commits: ['docs'], version: '2.2.0+5'),
        _Case('A10', stable: '2.2.0+4', commits: ['fix'], version: '2.2.1'),
        _Case(
          'A11',
          stable: '0.4.0',
          commits: ['feat', 'fix'],
          policy: _zeroMajorPolicy,
          pres: const {},
          version: '0.4.1',
        ),
        _Case(
          'A12',
          stable: '0.4.0',
          commits: ['feat!'],
          policy: _zeroMajorPolicy,
          pres: const {},
          version: '0.5.0',
        ),
        _Case(
          'A13',
          stable: '0.4.0',
          commits: ['chore!'],
          policy: _zeroMajorPolicy,
          pres: const {},
          version: '0.4.0+1',
        ),
        _Case(
          'A14',
          stable: '0.4.0',
          commits: ['style'],
          policy: _zeroMajorPolicy,
          pres: const {},
          version: '0.4.0+1',
        ),
        _Case('B1', commits: ['fix'], pre: 'alpha', version: '2.2.1-alpha.3'),
        _Case(
          'B2',
          commits: ['feat', 'fix'],
          pre: 'alpha',
          version: '2.3.0-alpha.1',
        ),
        _Case('B3', commits: ['fix!'], pre: 'alpha', version: '3.0.0-alpha.1'),
        _Case(
          'B4',
          commits: ['docs'],
          pre: 'alpha',
          failure: ResolveReleaseFailure.buildPrerelease,
        ),
        _Case('B5', pre: 'alpha', failure: ResolveReleaseFailure.noCommits),
        _Case('B6', commits: ['fix'], pre: 'gamma', version: '2.2.1-gamma.1'),
        _Case('B7', commits: ['feat'], pre: 'gamma', version: '2.3.0-gamma.1'),
        _Case('B8', commits: ['fix!'], pre: 'gamma', version: '3.0.0-gamma.1'),
        _Case(
          'B9',
          commits: ['docs'],
          pre: 'gamma',
          failure: ResolveReleaseFailure.buildPrerelease,
        ),
        _Case('B10', commits: ['fix'], pre: 'dev', version: '2.2.1-dev.2'),
        _Case('B11', commits: ['feat'], pre: 'beta', version: '2.3.0-beta.2'),
        _Case(
          'B12',
          commits: ['fix'],
          pre: 'beta',
          failure: ResolveReleaseFailure.notGreater,
        ),
        _Case('B13', commits: ['fix'], pre: 'rc', version: '2.2.1-rc.2'),
        _Case('B14', commits: ['feat'], pre: 'rc', version: '2.3.0-rc.1'),
        _Case(
          'B15',
          commits: ['fix'],
          pre: 'alpha',
          pres: const {'alpha': '2.2.1-alpha.9'},
          version: '2.2.1-alpha.10',
        ),
        _Case(
          'B16',
          commits: ['fix'],
          pre: 'alpha',
          pres: const {'alpha': '2.2.1-alpha.2+5'},
          version: '2.2.1-alpha.3',
        ),
        _Case(
          'B17',
          stable: '0.4.0',
          commits: ['feat'],
          pre: 'dev',
          policy: _zeroMajorPolicy,
          pres: const {'dev': '0.4.1-dev.1'},
          version: '0.4.1-dev.2',
        ),
        _Case(
          'B18',
          stable: '0.4.0',
          commits: ['feat!'],
          pre: 'dev',
          policy: _zeroMajorPolicy,
          pres: const {'dev': '0.4.1-dev.1'},
          version: '0.5.0-dev.1',
        ),
        _Case('E1', commits: ['feat'], pre: 'dev', version: '2.3.0-dev.1'),
        _Case('E2', commits: ['fix!'], pre: 'dev', version: '3.0.0-dev.1'),
        _Case('E3', commits: ['fix!'], pre: 'beta', version: '3.0.0-beta.1'),
        _Case(
          'E4',
          commits: ['build!'],
          pre: 'alpha',
          version: '3.0.0-alpha.1',
        ),
        _Case('E5', commits: ['ci'], failure: ResolveReleaseFailure.noCommits),
        _Case('E6', commits: ['fix', 'ci'], version: '2.2.1'),
        _Case(
          'E7',
          stable: '0.4.0',
          commits: ['docs'],
          pre: 'dev',
          policy: _zeroMajorPolicy,
          pres: const {'dev': '0.4.1-dev.1'},
          failure: ResolveReleaseFailure.buildPrerelease,
        ),
        _Case('E8', breakingFooter: 'fix', version: '3.0.0'),
        _Case(
          'D1',
          commits: ['fix'],
          pre: '',
          failure: ResolveReleaseFailure.badIdentifier,
        ),
        _Case(
          'D2',
          commits: ['fix'],
          pre: '1',
          failure: ResolveReleaseFailure.badIdentifier,
        ),
        _Case(
          'D3',
          commits: ['fix'],
          pre: 'dev.1',
          failure: ResolveReleaseFailure.badIdentifier,
        ),
        _Case(
          'D4',
          commits: ['fix'],
          pres: const {'alpha': '2.1.0-alpha.1'},
          failure: ResolveReleaseFailure.invalidAnchors,
        ),
        _Case(
          'D5',
          commits: ['fix'],
          pres: const {'alpha': '2.2.0-alpha.1'},
          failure: ResolveReleaseFailure.invalidAnchors,
        ),
        _Case(
          'D6',
          commits: ['fix'],
          pres: const {'dev': '2.2.1-alpha.1'},
          failure: ResolveReleaseFailure.invalidAnchors,
        ),
        _Case(
          'D7',
          commits: ['fix'],
          pres: const {'alpha': '2.2.1-alpha'},
          failure: ResolveReleaseFailure.invalidAnchors,
        ),
        _Case(
          'D8',
          commits: ['fix'],
          pres: const {'alpha': '2.2.1-alpha.01'},
          failure: ResolveReleaseFailure.invalidAnchors,
        ),
        _Case('D10', commits: ['style!'], version: '2.2.0+1'),
      ];

      for (final testCase in cases) {
        final result = resolveReleaseVersion(
          latestStableVersion: testCase.stable,
          preReleaseVersionsBySuffix: testCase.pres ?? _channels,
          commits: testCase.parsedCommits(),
          policy: testCase.policy ?? _semverPolicy,
          preReleaseSuffix: testCase.pre,
        );

        expect(result.failure, testCase.failure, reason: testCase.name);
        expect(
          result.version,
          testCase.version == null ? isNull : Version.parse(testCase.version!),
          reason: testCase.name,
        );
      }
    });

    test('D9 rejects a token listed in two bump sets', () {
      expect(
        () => AutoVersionBumpPolicy(
          major: {},
          minor: {'feat'},
          patch: {'feat'},
          buildNumber: {'docs'},
        ),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            contains('listed in both'),
          ),
        ),
      );
    });
  });

  group('groupReleaseChannels', () {
    test('keeps the highest well-formed head for each suffix', () {
      final channels = groupReleaseChannels([
        (tag: 'pkg-v2.2.0', version: Version.parse('2.2.0')),
        (tag: 'pkg-v2.2.1-alpha', version: Version.parse('2.2.1-alpha')),
        (tag: 'pkg-v2.2.1-alpha.1', version: Version.parse('2.2.1-alpha.1')),
        (tag: 'pkg-v2.2.1-alpha.2', version: Version.parse('2.2.1-alpha.2')),
        (tag: 'pkg-v2.3.0-beta.1', version: Version.parse('2.3.0-beta.1')),
        (tag: 'pkg-v2.2.1-beta.1', version: Version.parse('2.2.1-beta.1')),
        (tag: 'pkg-v2.1.0-dev.4', version: Version.parse('2.1.0-dev.4')),
        (tag: 'pkg-v2.2.1-alpha.01', version: Version.parse('2.2.1-alpha.01')),
      ]);

      expect(channels.stableVersion, Version.parse('2.2.0'));
      expect(
        channels.preReleases['alpha']!.version,
        Version.parse('2.2.1-alpha.2'),
      );
      expect(
        channels.preReleases['beta']!.version,
        Version.parse('2.3.0-beta.1'),
      );
      expect(channels.preReleases.containsKey('dev'), isFalse);
    });

    test('has no stable channel when every tag is a prerelease', () {
      final channels = groupReleaseChannels([
        (tag: 'pkg-v0.0.1-dev.2', version: Version.parse('0.0.1-dev.2')),
      ]);

      expect(channels.stableTag, isNull);
      expect(channels.preReleases, isEmpty);
    });
  });
}

class _Case {
  _Case(
    this.name, {
    this.stable = '2.2.0',
    this.commits = const [],
    this.pre,
    this.policy,
    this.pres,
    this.version,
    this.failure,
    this.breakingFooter,
  });

  final String name;
  final String stable;
  final List<String> commits;
  final String? pre;
  final AutoVersionBumpPolicy? policy;
  final Map<String, String>? pres;
  final String? version;
  final ResolveReleaseFailure? failure;
  final String? breakingFooter;

  List<ConventionalCommit> parsedCommits() {
    final subjects = breakingFooter == null ? commits : [breakingFooter!];
    return [
      for (final subject in subjects)
        if (subject == breakingFooter && !subject.endsWith('!'))
          ConventionalCommit(
            type: subject,
            scopes: const ['pkg'],
            description: subject,
            subject: '$subject(pkg): $subject',
            isBreakingChange: false,
            body: 'BREAKING CHANGE: removed.',
          )
        else
          ConventionalCommit(
            type: subject.endsWith('!')
                ? subject.substring(0, subject.length - 1)
                : subject,
            scopes: const ['pkg'],
            description: subject,
            subject: '$subject(pkg): $subject',
            isBreakingChange: subject.endsWith('!'),
          ),
    ];
  }
}
