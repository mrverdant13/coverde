import 'dart:io';

import 'package:logging/logging.dart';
import 'package:pana/pana.dart';
import 'package:pub_score_checker/pub_score_checker.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    exitCode = 0;
  });

  tearDown(() {
    exitCode = 0;
    PubScoreCheckerCommand.createToolEnvironment = ToolEnvironment.create;
    PubScoreCheckerCommand.createAnalyzer = PackageAnalyzer.new;
  });

  test('exposes local and remote score commands', () {
    final check = PubScoreCheckerCommandRunner().commands['check_pub_score']!
        as CheckPubScoreCommand;

    expect(check.name, 'check_pub_score');
    expect(check.description, 'Check the pub score of a package');
    expect(check.subcommands['local'], isA<LocalCommand>());
    expect(check.subcommands['remote'], isA<RemoteCommand>());
    expect(
      check.subcommands['local']!.description,
      'Check the pub score of a package available locally.',
    );
    expect(
      check.subcommands['remote']!.description,
      'Check the pub score of a package available on Pub.dev.',
    );
  });

  test('rejects a non-numeric threshold before analysis', () async {
    await expectLater(
      _run(['--threshold', 'nope']),
      throwsA(
        isA<Exception>().having(
          (error) => error.toString(),
          'message',
          contains('Invalid threshold: <nope>'),
        ),
      ),
    );
  });

  test('fails when pana returns no report', () async {
    await expectLater(
      _run(['--threshold', '0'], summary: _summary()),
      throwsA(
        isA<Exception>().having(
          (error) => error.toString(),
          'message',
          contains('The report could not be generated.'),
        ),
      ),
    );
  });

  test('passes when every section has full points', () async {
    final analyzer = await _run(
      ['--threshold', '0'],
      summary: _summary(
        report: Report(
          sections: [
            _section(granted: 10, max: 10),
          ],
        ),
      ),
    );

    expect(analyzer!.seenDir, 'pkg');
    expect(exitCode, 0);
  });

  test('remote asks pana for the named package', () async {
    final analyzer = await _run(
      ['--threshold', '0'],
      remote: true,
      summary: _summary(
        report: Report(
          sections: [
            _section(granted: 10, max: 10),
          ],
        ),
      ),
    );

    expect(analyzer!.seenPackage, 'coverde');
    expect(exitCode, 0);
  });

  test('writes short sections and fails past the threshold', () async {
    final markdown = File(
      '${Directory.systemTemp.createTempSync('pub_score_markdown').path}/report.md',
    );
    addTearDown(() => markdown.parent.deleteSync(recursive: true));

    await _run(
      ['--threshold', '5', '--markdown-output', markdown.path],
      summary: _summary(
        report: Report(
          sections: [
            _section(granted: 10, max: 10, summary: 'all good'),
            _section(granted: 2, max: 10, summary: 'missing docs'),
          ],
        ),
      ),
    );

    expect(exitCode, 1);
    expect(markdown.readAsStringSync(), contains('missing docs'));
    expect(markdown.readAsStringSync(), isNot(contains('all good')));
  });

  test('passes when the point gap is inside the threshold', () async {
    final markdown = File(
      '${Directory.systemTemp.createTempSync('pub_score_markdown').path}/report.md',
    );
    addTearDown(() => markdown.parent.deleteSync(recursive: true));

    await _run(
      ['--threshold', '8', '--markdown-output', markdown.path],
      summary: _summary(
        report: Report(
          sections: [
            _section(granted: 2, max: 10, summary: 'missing docs'),
          ],
        ),
      ),
    );

    expect(exitCode, 0);
    expect(
      markdown.readAsStringSync(),
      '## [x] 2 / 10: Convention\nmissing docs\n',
    );
  });
}

Future<_FakeAnalyzer?> _run(
  List<String> args, {
  Summary? summary,
  bool remote = false,
}) async {
  _FakeAnalyzer? analyzer;
  PubScoreCheckerCommand.createToolEnvironment = ({
    pubCacheDir,
    pubHostedUrl,
  }) async {
    if (pubHostedUrl != defaultHostedUrl) {
      throw StateError('Unexpected pub hosted url: $pubHostedUrl');
    }
    return ToolEnvironment.fake(
      pubCacheDir: pubCacheDir,
      runtimeInfo: PanaRuntimeInfo(panaVersion: '0', sdkVersion: '0'),
    );
  };
  PubScoreCheckerCommand.createAnalyzer = (toolEnv) {
    return analyzer = _FakeAnalyzer(toolEnv, summary: summary);
  };

  await PubScoreCheckerCommandRunner().run([
    'check_pub_score',
    if (remote) 'remote' else 'local',
    if (remote) '--package-name' else '--package-path',
    if (remote) 'coverde' else 'pkg',
    ...args,
  ]);
  return analyzer;
}

Summary _summary({Report? report}) {
  return Summary(
    createdAt: DateTime.utc(2026),
    runtimeInfo: PanaRuntimeInfo(panaVersion: '0', sdkVersion: '0'),
    report: report,
  );
}

ReportSection _section({
  required int granted,
  required int max,
  String summary = 'details',
}) {
  return ReportSection(
    id: 'convention',
    title: 'Convention',
    grantedPoints: granted,
    maxPoints: max,
    summary: summary,
    status: granted == max ? ReportStatus.passed : ReportStatus.partial,
  );
}

final class _FakeAnalyzer extends PackageAnalyzer {
  _FakeAnalyzer(
    super._toolEnv, {
    required this.summary,
  });

  final Summary? summary;
  String? seenPackage;
  String? seenDir;

  @override
  Future<Summary> inspectPackage(
    String package, {
    String? version,
    InspectOptions? options,
    Logger? logger,
  }) async {
    seenPackage = package;
    return summary!;
  }

  @override
  Future<Summary> inspectDir(
    String packageDir, {
    InspectOptions? options,
    Logger? logger,
    String? projectRoot,
  }) async {
    seenDir = packageDir;
    return summary!;
  }
}
