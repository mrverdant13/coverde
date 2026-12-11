import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:pana/pana.dart';
import 'package:pub_score_checker/pub_score_checker.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    exitCode = 0;
  });

  tearDown(() {
    exitCode = 0;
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
    await _run(
      ['--threshold', '0'],
      summary: _summary(
        report: Report(
          sections: [
            _section(granted: 10, max: 10),
          ],
        ),
      ),
    );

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

Future<void> _run(List<String> args, {Summary? summary}) {
  final runner = CommandRunner<void>('pub_score_checker', 'test')
    ..addCommand(_ProbeCommand(summary));
  return runner.run(['probe', ...args]);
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

final class _ProbeCommand extends PubScoreCheckerCommand {
  _ProbeCommand(this.canned);

  final Summary? canned;

  @override
  String get description => 'Probe report handling.';

  @override
  String get name => 'probe';

  @override
  Future<void> run() {
    return report((analyzer, options) async => canned!);
  }
}
