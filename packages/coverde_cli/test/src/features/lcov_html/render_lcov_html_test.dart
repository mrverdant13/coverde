// cspell:ignore genhtml gcov
//
// The built-in report is compared to the LCOV genhtml fixtures. Whitespace
// between tags is ignored. Text and attributes are not.
//
// The footer names coverde and this package version. The fixtures still say
// LCOV 2.0-1. That producer line is checked on its own, then aligned before
// the rest of the page is compared.
//
// Function links open the recorded FN line. genhtml 2.0-1 subtracts 2, so
// those links are aligned to the recorded line before the comparison.

import 'package:coverde/src/entities/coverage_document.dart';
import 'package:coverde/src/features/lcov_html/render_lcov_html.dart';
import 'package:coverde/src/features/reporting/reporters/coverage_source_reader.dart';
import 'package:coverde/src/utils/package_data.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:universal_io/io.dart';

void main() {
  late Directory output;

  setUp(() {
    output = Directory.systemTemp.createTempSync('coverde-lcov-html-');
  });

  tearDown(() {
    if (output.existsSync()) output.deleteSync(recursive: true);
  });

  test('rejects limits that are out of range or out of order', () {
    final document = CoverageDocument.parse(
      'SF:lib/a.dart\nDA:1,1\nLF:1\nLH:1\nend_of_record\n',
    );
    Future<void> render({num medium = 75, num high = 90}) {
      return renderLcovHtmlReport(
        document: document,
        sources: const FileCoverageSourceReader(),
        output: Directory('unused'),
        medium: medium,
        high: high,
      );
    }

    expect(() => render(medium: -1), throwsArgumentError);
    expect(() => render(medium: 101), throwsArgumentError);
    expect(() => render(high: -1), throwsArgumentError);
    expect(() => render(high: 101), throwsArgumentError);
    expect(() => render(medium: 90), throwsArgumentError);
  });

  test('built-in lcov-html matches the genhtml reference', () async {
    final packageRoot = Directory.current.path;
    final fixture = p.join(
      packageRoot,
      'test',
      'src',
      'features',
      'lcov_html',
      'fixtures',
      'genhtml',
    );
    final sources = p.join(
      packageRoot,
      'e2e',
      'suite',
      'e2e',
      'commands',
      'render',
      'fixtures',
      'project',
    );
    final trace = File(p.join(fixture, 'trace.lcov.info')).readAsStringSync();
    await renderLcovHtmlReport(
      document: CoverageDocument.parse(
        trace,
        traceModifiedAt: DateTime(2026, 11, 25),
      ),
      sources: FileCoverageSourceReader(
        open: (path) => File(p.join(sources, path)),
      ),
      output: output,
    );

    final expected = _files(
      fixture,
    ).where((path) => p.basename(path) != 'trace.lcov.info');
    final actual = _files(output.path);
    expect(actual, expected.toSet());

    for (final relative in expected) {
      final expectedFile = File(p.join(fixture, relative));
      final actualFile = File(p.join(output.path, relative));
      if (relative.endsWith('.html')) {
        final actualDom = parse(actualFile.readAsStringSync());
        final expectedDom = parse(expectedFile.readAsStringSync());
        _expectCoverdeFooter(actualDom.documentElement!);
        _expectRecordedFunctionLines(actualDom.documentElement!);
        _alignFooter(expectedDom.documentElement!);
        _alignFunctionLines(expectedDom.documentElement!);
        expect(
          _compareNodes(
            actualDom.documentElement!,
            expectedDom.documentElement!,
            'html',
          ),
          isNull,
          reason: relative,
        );
      } else {
        expect(
          actualFile.readAsBytesSync(),
          expectedFile.readAsBytesSync(),
          reason: relative,
        );
      }
    }

    // A missing break would draw every source line on one row. The genhtml
    // comparison ignores whitespace, so this checks the break itself.
    expect(
      File(p.join(output.path, 'lib', 'a.dart.gcov.html')).readAsStringSync(),
      contains('</span>\n<span id="L'),
    );
  });
}

Set<String> _files(String root) {
  return Directory(root)
      .listSync(recursive: true)
      .whereType<File>()
      .map((file) => p.relative(file.path, from: root).replaceAll(r'\', '/'))
      .toSet();
}

const _coverdeReportUrl = 'https://github.com/mrverdant13/coverde';

const _recordedFunctionLines = {'add': '1', 'unused': '8', 'greet': '1'};

void _expectCoverdeFooter(Element document) {
  final link = document.querySelector('td.versionInfo a');
  expect(link, isNotNull);
  expect(link!.text, 'coverde version $packageVersion');
  expect(link.attributes['href'], _coverdeReportUrl);
  expect(link.attributes['target'], isNull);
}

void _expectRecordedFunctionLines(Element document) {
  for (final anchor in document.querySelectorAll('td.coverFn a')) {
    final line = _recordedFunctionLines[anchor.text];
    expect(line, isNotNull, reason: anchor.text);
    expect(anchor.attributes['href'], endsWith('#L$line'));
  }
}

void _alignFunctionLines(Element document) {
  for (final anchor in document.querySelectorAll('td.coverFn a')) {
    final line = _recordedFunctionLines[anchor.text];
    final href = anchor.attributes['href'];
    if (line == null || href == null) continue;
    final hash = href.indexOf('#');
    final prefix = hash == -1 ? href : href.substring(0, hash);
    anchor.attributes['href'] = '$prefix#L$line';
  }
}

void _alignFooter(Element document) {
  final link = document.querySelector('td.versionInfo a');
  expect(link, isNotNull);
  link!.attributes['href'] = _coverdeReportUrl;
  link.attributes.remove('target');
  link.nodes
    ..clear()
    ..add(Text('coverde version $packageVersion'));
}

String? _compareNodes(Node actual, Node expected, String path) {
  if (actual is Text || expected is Text) {
    final actualText = actual is Text ? actual.text : null;
    final expectedText = expected is Text ? expected.text : null;
    if (actualText != expectedText) {
      return '$path\nactual:   ${actualText ?? actual.runtimeType}\n'
          'expected: ${expectedText ?? expected.runtimeType}';
    }
    return null;
  }
  if (actual is! Element || expected is! Element) {
    return '$path node types differ';
  }
  if (actual.localName != expected.localName) {
    return '$path <${actual.localName}> != <${expected.localName}>';
  }
  final attributeDifference = _compareAttributes(actual, expected, path);
  if (attributeDifference != null) return attributeDifference;
  final actualChildren = _significant(actual);
  final expectedChildren = _significant(expected);
  if (actualChildren.length != expectedChildren.length) {
    return '$path <${actual.localName}> has ${actualChildren.length} '
        'children, expected ${expectedChildren.length}';
  }
  for (var index = 0; index < actualChildren.length; index++) {
    final difference = _compareNodes(
      actualChildren[index],
      expectedChildren[index],
      '$path/${_step(actualChildren[index], index)}',
    );
    if (difference != null) return difference;
  }
  return null;
}

String? _compareAttributes(Element actual, Element expected, String path) {
  final actualKeys = actual.attributes.keys.map((key) => '$key').toSet();
  final expectedKeys = expected.attributes.keys.map((key) => '$key').toSet();
  if (actualKeys.length != expectedKeys.length ||
      !actualKeys.containsAll(expectedKeys)) {
    return '$path <${actual.localName}> attributes '
        '$actualKeys != $expectedKeys';
  }
  for (final key in actualKeys) {
    final actualValue = actual.attributes[key];
    final expectedValue = expected.attributes[key];
    if (actualValue != expectedValue) {
      return '$path <${actual.localName}> $key\n'
          'actual:   $actualValue\nexpected: $expectedValue';
    }
  }
  return null;
}

List<Node> _significant(Element element) {
  return [
    for (final child in element.nodes)
      if (child is Element || (child is Text && child.text.trim().isNotEmpty))
        child,
  ];
}

String _step(Node node, int index) {
  if (node is Element) return '${node.localName}[$index]';
  return 'text[$index]';
}
