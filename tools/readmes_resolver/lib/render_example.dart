import 'dart:io';

import 'package:coverde/coverde.dart';
import 'package:io/ansi.dart';
import 'package:path/path.dart' as p;
import 'package:readmes_resolver/example_manifest.dart';

/// Text or an HTML report produced for one scenario.
sealed class RenderedExample {
  const RenderedExample();

  /// Terminal text, already colored.
  const factory RenderedExample.terminal(String ansi) = TerminalRenderedExample;

  /// An lcov-html directory and the page to photograph.
  const factory RenderedExample.report({
    required Directory reportDirectory,
    required String page,
  }) = ReportRenderedExample;
}

/// Colored terminal text.
final class TerminalRenderedExample extends RenderedExample {
  /// Creates terminal text.
  const TerminalRenderedExample(this.ansi);

  /// Colored terminal text.
  final String ansi;
}

/// An lcov-html directory and the page to photograph.
final class ReportRenderedExample extends RenderedExample {
  /// Creates an HTML report page.
  const ReportRenderedExample({
    required this.reportDirectory,
    required this.page,
  });

  /// Directory that holds a generated HTML report.
  final Directory reportDirectory;

  /// Page inside [reportDirectory].
  final String page;
}

/// Renders [scenario] from the sample project at [sampleProject].
Future<RenderedExample> renderExample({
  required ExampleScenario scenario,
  required String sampleProject,
  required DateTime traceModifiedAt,
  Directory? reportOutput,
}) {
  return switch (scenario.kind) {
    ExampleKind.console => _console(scenario, sampleProject),
    ExampleKind.check => _check(scenario, sampleProject),
    ExampleKind.lcovHtml => _lcov(
        scenario,
        sampleProject,
        traceModifiedAt,
        reportOutput,
      ),
  };
}

Future<RenderedExample> _console(
  ExampleScenario scenario,
  String sampleProject,
) async {
  final document = _document(
    scenario: scenario,
    sampleProject: sampleProject,
    traceModifiedAt: null,
  );
  final ansi = await overrideAnsiOutput(
    true,
    () => renderConsoleReport(
      document: document,
      sources: _RootedSourceReader(sampleProject),
      level: scenario.consoleLevel,
    ),
  );
  return RenderedExample.terminal(ansi);
}

Future<RenderedExample> _check(
  ExampleScenario scenario,
  String sampleProject,
) async {
  final document = _document(
    scenario: scenario,
    sampleProject: sampleProject,
    traceModifiedAt: null,
  );
  final sourceRoot = switch (scenario.fixture) {
    ExampleFixture.missing =>
      Directory.systemTemp.createTempSync('coverde_missing_source_'),
    ExampleFixture.sample || ExampleFixture.covered => Directory(sampleProject),
  };
  final previous = Directory.current;
  Directory.current = sourceRoot;
  try {
    final ansi = await overrideAnsiOutput(
      true,
      () => renderCheckReport(document: document),
    );
    return RenderedExample.terminal(ansi);
  } finally {
    Directory.current = previous;
    if (scenario.fixture == ExampleFixture.missing && sourceRoot.existsSync()) {
      sourceRoot.deleteSync(recursive: true);
    }
  }
}

Future<RenderedExample> _lcov(
  ExampleScenario scenario,
  String sampleProject,
  DateTime traceModifiedAt,
  Directory? reportOutput,
) async {
  final page = scenario.page;
  if (page == null) {
    throw FormatException('${scenario.output} is missing page.');
  }
  final output =
      reportOutput ?? Directory.systemTemp.createTempSync('coverde_lcov_html_');
  final document = _document(
    scenario: scenario,
    sampleProject: sampleProject,
    traceModifiedAt: traceModifiedAt,
  );
  await renderLcovHtmlReport(
    document: document,
    sources: _RootedSourceReader(sampleProject),
    output: output,
    date: traceModifiedAt,
  );
  return RenderedExample.report(reportDirectory: output, page: page);
}

CoverageDocument _document({
  required ExampleScenario scenario,
  required String sampleProject,
  required DateTime? traceModifiedAt,
}) {
  final tracePath = p.join(sampleProject, scenario.input);
  var trace = File(tracePath).readAsStringSync();
  if (scenario.fixture == ExampleFixture.covered) trace = _coverAll(trace);
  return CoverageDocument.parse(trace, traceModifiedAt: traceModifiedAt);
}

String _coverAll(String trace) {
  var covered = 0;
  final lines = [
    for (final line in trace.split('\n'))
      if (line.startsWith('DA:'))
        () {
          covered++;
          final comma = line.indexOf(',');
          return '${line.substring(0, comma)},1';
        }()
      else
        line,
  ];
  return [
    for (final line in lines)
      if (line.startsWith('LH:')) 'LH:$covered' else line,
  ].join('\n');
}

final class _RootedSourceReader implements CoverageSourceReader {
  const _RootedSourceReader(this.root);

  final String root;

  @override
  List<String>? readLines(String path) {
    final resolved = p.isAbsolute(path) ? path : p.join(root, path);
    return const FileCoverageSourceReader().readLines(resolved);
  }
}
