import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:readmes_resolver/example_manifest.dart';
import 'package:readmes_resolver/render_example.dart';
import 'package:readmes_resolver/terminal_card.dart';

/// Photographs an HTML file into [png].
typedef Screenshot = Future<void> Function({
  required File html,
  required File png,
  required int width,
  required int height,
});

/// Renders every manifest scenario and writes PNGs plus markdown wrappers.
///
/// [render] and [screenshot] replace the real CLI render and Chrome for tests.
Future<void> generateExamples({
  required ExampleManifest manifest,
  required String repoRoot,
  Screenshot? screenshot,
  Future<RenderedExample> Function(ExampleScenario scenario)? render,
}) async {
  final shoot = screenshot ?? chromeScreenshot;
  final sampleProject = p.join(repoRoot, manifest.sampleProject);
  final scratch = Directory.systemTemp.createTempSync('coverde_examples_');
  final reports = <_HtmlReportKey, ReportRenderedExample>{};
  try {
    for (final scenario in manifest.scenarios) {
      final rendered = await _render(
        scenario: scenario,
        sampleProject: sampleProject,
        traceModifiedAt: manifest.traceModifiedAt,
        scratch: scratch,
        reports: reports,
        render: render,
      );
      final html = _htmlFor(scenario, rendered, scratch);
      final png = File(p.join(repoRoot, scenario.output));
      png.parent.createSync(recursive: true);
      await shoot(
        html: html,
        png: png,
        width: 960,
        height: _height(rendered),
      );
    }
    _writeMarkdown(manifest, repoRoot);
  } finally {
    if (scratch.existsSync()) scratch.deleteSync(recursive: true);
  }
}

Future<void> main(List<String> args) async {
  if (DateTime.now().timeZoneOffset != Duration.zero) {
    throw StateError(
      'docs.examples must run with TZ=UTC so the HTML report date stays '
      'stable.',
    );
  }
  final parser = ArgParser()
    ..addOption('manifest')
    ..addOption('repo-root');
  final results = parser.parse(args);
  final repoRoot = results.option('repo-root') ??
      _findRepoRoot(Directory.current.path) ??
      Directory.current.path;
  final manifestPath = results.option('manifest') ??
      p.join(repoRoot, 'tools', 'readmes_resolver', 'examples.yaml');
  final manifest = parseExampleManifest(File(manifestPath).readAsStringSync());
  await generateExamples(manifest: manifest, repoRoot: repoRoot);
}

/// Screenshots [html] with headless Chrome.
Future<void> chromeScreenshot({
  required File html,
  required File png,
  required int width,
  required int height,
}) async {
  final chrome = _chromeBinary();
  final result = await Process.run(chrome, [
    '--headless=new',
    '--disable-gpu',
    '--no-sandbox',
    '--disable-dev-shm-usage',
    '--hide-scrollbars',
    '--force-device-scale-factor=1',
    '--window-size=$width,$height',
    '--screenshot=${png.path}',
    html.absolute.uri.toString(),
  ]);
  if (result.exitCode != 0 || !png.existsSync()) {
    throw ProcessException(
      chrome,
      ['--screenshot', png.path],
      '${result.stderr}\n${result.stdout}',
      result.exitCode,
    );
  }
}

typedef _HtmlReportKey = ({ExampleFixture fixture, String input});

Future<RenderedExample> _render({
  required ExampleScenario scenario,
  required String sampleProject,
  required DateTime traceModifiedAt,
  required Directory scratch,
  required Map<_HtmlReportKey, ReportRenderedExample> reports,
  required Future<RenderedExample> Function(ExampleScenario scenario)? render,
}) async {
  if (render != null) return await render(scenario);
  if (scenario.kind != ExampleKind.lcovHtml) {
    return await renderExample(
      scenario: scenario,
      sampleProject: sampleProject,
      traceModifiedAt: traceModifiedAt,
    );
  }
  final page = scenario.page;
  if (page == null) {
    throw FormatException('${scenario.output} is missing page.');
  }
  final key = (fixture: scenario.fixture, input: scenario.input);
  final cached = reports[key];
  if (cached != null) {
    return ReportRenderedExample(
      reportDirectory: cached.reportDirectory,
      page: page,
    );
  }
  final output = Directory(p.join(scratch.path, 'lcov-${reports.length}'))
    ..createSync();
  final rendered = await renderExample(
    scenario: scenario,
    sampleProject: sampleProject,
    traceModifiedAt: traceModifiedAt,
    reportOutput: output,
  );
  switch (rendered) {
    case ReportRenderedExample():
      reports[key] = rendered;
      return rendered;
    case TerminalRenderedExample():
      throw StateError('${scenario.output} did not render an HTML report.');
  }
}

File _htmlFor(
  ExampleScenario scenario,
  RenderedExample rendered,
  Directory scratch,
) {
  switch (rendered) {
    case TerminalRenderedExample(:final ansi):
      return File(p.join(scratch.path, '${scenario.output.hashCode}.html'))
        ..writeAsStringSync(
          terminalCardHtml(prompt: scenario.prompt, ansi: ansi),
        );
    case ReportRenderedExample(:final reportDirectory, :final page):
      final file = File(p.join(reportDirectory.path, page));
      if (!file.existsSync()) {
        throw StateError('Report page ${file.path} was not generated.');
      }
      return file;
  }
}

int _height(RenderedExample rendered) {
  return switch (rendered) {
    ReportRenderedExample(:final page) =>
      page.endsWith('index.html') ? 440 : 760,
    TerminalRenderedExample(:final ansi) =>
      (180 + ('\n'.allMatches(ansi).length + 1) * 22).clamp(320, 1400),
  };
}

void _writeMarkdown(ExampleManifest manifest, String repoRoot) {
  final groups = <String, List<ExampleScenario>>{};
  for (final scenario in manifest.scenarios) {
    groups.putIfAbsent(scenario.markdown, () => []).add(scenario);
  }
  for (final MapEntry(:key, :value) in groups.entries) {
    final file = File(p.join(repoRoot, key));
    file.parent.createSync(recursive: true);
    final blocks = [
      for (final scenario in value)
        '''
<details>
<summary>${scenario.caption}</summary>

![${p.basename(scenario.output)}](${manifest.assetUrl(scenario.output)})

</details>''',
    ];
    file.writeAsStringSync('${blocks.join('\n\n').trim()}\n');
  }
}

String? _findRepoRoot(String startDirectory) {
  var current = Directory(startDirectory).absolute;
  while (true) {
    final gitType = FileSystemEntity.typeSync(p.join(current.path, '.git'));
    if (gitType != FileSystemEntityType.notFound) return current.path;
    final parent = current.parent;
    if (parent.path == current.path) return null;
    current = parent;
  }
}

String _chromeBinary() {
  const candidates = [
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    '/Applications/Chromium.app/Contents/MacOS/Chromium',
    'google-chrome',
    'google-chrome-stable',
    'chromium',
    'chromium-browser',
  ];
  for (final candidate in candidates) {
    if (candidate.contains('/') && File(candidate).existsSync()) {
      return candidate;
    }
    final found = Process.runSync('which', [candidate]);
    if (found.exitCode == 0) {
      final path = '${found.stdout}'.trim();
      if (path.isNotEmpty) return path;
    }
  }
  throw StateError(
    'Headless Chrome was not found. Install Google Chrome or Chromium.',
  );
}
