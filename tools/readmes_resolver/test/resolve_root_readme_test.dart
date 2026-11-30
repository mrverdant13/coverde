import 'dart:io';

import 'package:readmes_resolver/resolve_root_readme.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempRoot;

  setUp(() {
    tempRoot = Directory.systemTemp.createTempSync(
      'coverde_readmes_resolver_',
    );
  });

  tearDown(() {
    if (tempRoot.existsSync()) {
      tempRoot.deleteSync(recursive: true);
    }
  });

  test('documents nested commands in registration order', () async {
    final readme = _writeReadme(tempRoot);
    final examples = _exampleDir(tempRoot, 'examples');

    await resolveRootReadme(
      readmePath: readme.path,
      exampleDirPaths: [examples.path],
      docsAssetBaseUri: _docsAssetBaseUri,
    );

    final features = _features(readme.readAsStringSync());
    expect(_headings(features), [
      'coverde optimize-tests',
      'coverde check',
      'coverde transform',
      'coverde report',
      'coverde report console',
      'coverde report lcov-html',
      'coverde report custom',
      'coverde remove',
    ]);
    expect(features, isNot(contains('## `coverde r`')));
    expect(features, isNot(contains('## `coverde rm`')));
    expect(features, isNot(contains('## `coverde value`')));
    expect(features, isNot(contains('## `coverde render`')));

    final index = features.split('\n## `').first;
    expect(
      index,
      matches(
        RegExp(
          r'^- \[\*\*.+\*\*\]\(#coverde-report\)\n'
          r'  - \[\*\*.+\*\*\]\(#coverde-report-console\)\n'
          r'  - \[\*\*.+\*\*\]\(#coverde-report-lcov-html\)\n'
          r'  - \[\*\*.+\*\*\]\(#coverde-report-custom\)\n',
          multiLine: true,
        ),
      ),
    );
  });

  test('parent section lists subcommands and omits empty arguments', () async {
    final readme = _writeReadme(tempRoot);

    await resolveRootReadme(
      readmePath: readme.path,
      exampleDirPaths: [_exampleDir(tempRoot, 'examples').path],
      docsAssetBaseUri: _docsAssetBaseUri,
    );

    final features = _features(readme.readAsStringSync());
    final report = _section(features, 'coverde report');
    final console = _section(features, 'coverde report console');
    final lcovHtml = _section(features, 'coverde report lcov-html');
    final custom = _section(features, 'coverde report custom');

    expect(report, contains('### Subcommands'));
    expect(report, isNot(contains('### Arguments')));
    expect(
      report,
      contains('[`coverde report console`](#coverde-report-console)'),
    );
    expect(
      report,
      contains('[`coverde report lcov-html`](#coverde-report-lcov-html)'),
    );
    expect(
      report,
      contains('[`coverde report custom`](#coverde-report-custom)'),
    );
    expect(report, isNot(contains('--file-coverage-log-level')));
    expect(report, isNot(contains('--medium')));
    expect(report, isNot(contains('--config')));
    expect(report, isNot(contains('--output')));

    expect(console, contains('### Arguments'));
    expect(console, contains('--input'));
    expect(console, contains('--file-coverage-log-level'));
    expect(console, isNot(contains('### Subcommands')));
    expect(console, isNot(contains('--medium')));
    expect(console, isNot(contains('--config')));

    expect(lcovHtml, contains('--input'));
    expect(lcovHtml, contains('--output'));
    expect(lcovHtml, contains('--medium'));
    expect(lcovHtml, contains('--high'));
    expect(lcovHtml, isNot(contains('--file-coverage-log-level')));
    expect(lcovHtml, isNot(contains('--config')));

    expect(custom, contains('--input'));
    expect(custom, contains('--config'));
    expect(custom, contains('`name`'));
    expect(custom, isNot(contains('--medium')));
    expect(custom, isNot(contains('--file-coverage-log-level')));
  });

  test('example files bind to the longest invocation prefix', () async {
    final readme = _writeReadme(tempRoot);
    final examples = _exampleDir(tempRoot, 'examples');
    File('${examples.path}/coverde-report-dir.png').writeAsStringSync('dir');
    File(
      '${examples.path}/coverde-report-lcov-html-dir.png',
    ).writeAsStringSync('html');
    File('${examples.path}/coverde-unknown.png').writeAsStringSync('nope');

    await resolveRootReadme(
      readmePath: readme.path,
      exampleDirPaths: [examples.path],
      docsAssetBaseUri: _docsAssetBaseUri,
    );

    final features = _features(readme.readAsStringSync());
    final report = _section(features, 'coverde report');
    final lcovHtml = _section(features, 'coverde report lcov-html');

    expect(report, contains('coverde-report-dir.png'));
    expect(report, isNot(contains('coverde-report-lcov-html-dir.png')));
    expect(lcovHtml, contains('coverde-report-lcov-html-dir.png'));
    expect(lcovHtml, isNot(contains('coverde-report-dir.png')));
    expect(features, isNot(contains('coverde-unknown.png')));
  });

  test('a markdown example suppresses sibling png inlining', () async {
    final readme = _writeReadme(tempRoot);
    final examples = _exampleDir(tempRoot, 'examples');
    File('${examples.path}/coverde-check.md').writeAsStringSync(
      'CHECK_MD_TOKEN',
    );
    File('${examples.path}/coverde-check-extra.png').writeAsStringSync('png');

    await resolveRootReadme(
      readmePath: readme.path,
      exampleDirPaths: [examples.path],
      docsAssetBaseUri: _docsAssetBaseUri,
    );

    final check = _section(
      _features(readme.readAsStringSync()),
      'coverde check',
    );
    expect(check, contains('CHECK_MD_TOKEN'));
    expect(check, isNot(contains('coverde-check-extra.png')));
  });

  test('keeps the update-check region', () async {
    final readme = _writeReadme(tempRoot);

    await resolveRootReadme(
      readmePath: readme.path,
      exampleDirPaths: [_exampleDir(tempRoot, 'examples').path],
    );

    final content = readme.readAsStringSync();
    expect(content, contains('<!-- UPDATE CHECKS -->'));
    expect(content, contains('--update-check'));
    expect(content, isNot(contains('old update checks')));
  });
}

final Uri _docsAssetBaseUri = Uri.parse(
  'https://raw.githubusercontent.com/mrverdant13/coverde/main/packages/coverde_cli',
);

File _writeReadme(Directory root) {
  return File('${root.path}/README.md')..writeAsStringSync('''
# Features
<!-- CLI FEATURES -->
old features
<!-- CLI FEATURES -->

<!-- UPDATE CHECKS -->
old update checks
<!-- UPDATE CHECKS -->
''');
}

Directory _exampleDir(Directory root, String name) {
  return Directory('${root.path}/$name')..createSync();
}

String _features(String readme) {
  const token = '<!-- CLI FEATURES -->';
  final start = readme.indexOf(token);
  final end = readme.lastIndexOf(token);
  return readme.substring(start + token.length, end).trim();
}

List<String> _headings(String features) {
  return RegExp(r'^## `([^`]+)`$', multiLine: true)
      .allMatches(features)
      .map((match) => match.group(1)!)
      .toList();
}

String _section(String features, String heading) {
  final marker = '## `$heading`';
  final start = features.indexOf(marker);
  expect(start, greaterThanOrEqualTo(0), reason: 'missing $heading');
  final rest = features.substring(start + marker.length);
  final next = rest.indexOf('\n## `');
  return next == -1 ? rest : rest.substring(0, next);
}
