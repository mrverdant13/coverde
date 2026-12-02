import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:readmes_resolver/example_manifest.dart';
import 'package:readmes_resolver/generate_examples.dart';
import 'package:readmes_resolver/render_example.dart';
import 'package:readmes_resolver/terminal_card.dart';
import 'package:test/test.dart';

void main() {
  test('manifest lists the published example files', () {
    final manifest = parseExampleManifest(
      File('examples.yaml').readAsStringSync(),
    );
    expect(manifest.traceModifiedAt, DateTime.utc(2026, 11, 25, 14, 57, 5));
    final names = manifest.scenarios
        .map((scenario) => p.basename(scenario.output))
        .toList();
    expect(names, hasLength(8));
    expect(names[0], 'coverde-report-console.png');
    expect(names[1], endsWith('line-numbers.png'));
    expect(names[2], endsWith('level-none.png'));
    expect(names[3], 'coverde-check-50.png');
    expect(names[4], endsWith('line-numbers-100.png'));
    expect(names[5], endsWith('none-75.png'));
    expect(names[6], 'coverde-report-lcov-html-dir.png');
    expect(names[7], 'coverde-report-lcov-html-file.png');
    expect(
      manifest.scenarios
          .where((scenario) => scenario.pubdev)
          .map((scenario) => scenario.output)
          .toSet(),
      {
        'packages/coverde_cli/doc/examples/browser/coverde-report-lcov-html-dir.png',
        'packages/coverde_cli/doc/examples/browser/coverde-report-lcov-html-file.png',
        'packages/coverde_cli/doc/examples/terminal/coverde-check-50.png',
        'packages/coverde_cli/doc/examples/terminal/coverde-report-console-file-coverage-log-level-line-numbers.png',
      },
    );
    expect(manifest.scenarios.map((scenario) => scenario.kind).toSet(), {
      ExampleKind.console,
      ExampleKind.check,
      ExampleKind.lcovHtml,
    });
  });

  test('terminal card renders the prompt and ANSI colors', () {
    final html = terminalCardHtml(
      prompt: 'coverde report console',
      ansi: '\x1B[1;32m+\x1B[34m~\x1B[91m!\x1B[92m*\x1B[31m<\x1B[0m\x1B[',
    );
    expect(html, contains('→ coverde report console'));
    expect(html, contains('font-weight:700'));
    expect(html, contains('color:#3dd68c'));
    expect(html, contains('color:#6cb6ff'));
    expect(html, contains('color:#ff7b72'));
    expect(html, contains('color:#7ee787'));
    expect(html, contains('<span style="color:#f14c4c">&lt;</span>'));
    expect(html, contains('\x1B['));
    expect(html, contains('class="red"'));
    expect(html, contains('background: transparent'));
    expect(html, contains('background: #1e1e1e'));
    expect(html, isNot(contains('#2b2b2b')));
    expect(html, isNot(contains('margin: 24px')));
  });

  test('an lcov scenario without a page is rejected', () async {
    final root = Directory.systemTemp.createTempSync('coverde_examples_page_');
    addTearDown(() => root.deleteSync(recursive: true));
    await expectLater(
      generateExamples(
        manifest: ExampleManifest(
          traceModifiedAt: DateTime.utc(2026, 11, 25, 14, 57, 5),
          owner: 'mrverdant13',
          repo: 'coverde',
          ref: 'main',
          sampleProject: 'unused',
          scenarios: [
            ExampleScenario(
              kind: ExampleKind.lcovHtml,
              prompt: 'coverde report lcov-html',
              args: const [],
              fixture: ExampleFixture.sample,
              caption: 'Directory view',
              output: 'dir.png',
              markdown: 'dir.md',
              pubdev: false,
            ),
          ],
        ),
        repoRoot: root.path,
        screenshot: ({
          required html,
          required png,
          required width,
          required height,
          terminalCard = false,
        }) async {},
      ),
      throwsFormatException,
    );
  });

  test('markdown wrappers use raw GitHub URLs', () async {
    final root = Directory.systemTemp.createTempSync('coverde_examples_test_');
    addTearDown(() => root.deleteSync(recursive: true));
    const output = 'packages/coverde_cli/doc/examples/terminal/shot.png';
    const markdown =
        'packages/coverde_cli/doc/examples/markdown/coverde-check.md';
    final manifest = ExampleManifest(
      traceModifiedAt: DateTime.utc(2026, 11, 25, 14, 57, 5),
      owner: 'mrverdant13',
      repo: 'coverde',
      ref: 'main',
      sampleProject: 'unused',
      scenarios: [
        ExampleScenario(
          kind: ExampleKind.check,
          prompt: 'coverde check 50',
          args: const ['50'],
          fixture: ExampleFixture.sample,
          caption: 'Show uncovered source',
          output: output,
          markdown: markdown,
          pubdev: true,
        ),
      ],
    );

    await generateExamples(
      manifest: manifest,
      repoRoot: root.path,
      screenshot: ({
        required html,
        required png,
        required width,
        required height,
        terminalCard = false,
      }) async {
        expect(terminalCard, isTrue);
        expect(html.readAsStringSync(), contains('→ coverde check 50'));
        png.writeAsStringSync('png');
      },
      render: (scenario) async => const RenderedExample.terminal('ok'),
    );

    expect(File(p.join(root.path, output)).readAsStringSync(), 'png');
    expect(
      File(p.join(root.path, markdown)).readAsStringSync(),
      contains(
        '![shot.png](https://raw.githubusercontent.com/mrverdant13/coverde/main/packages/coverde_cli/doc/examples/terminal/shot.png)',
      ),
    );
  });

  test('html reports are reused only for the same fixture and input', () async {
    final root = Directory.systemTemp.createTempSync('coverde_examples_cache_');
    addTearDown(() => root.deleteSync(recursive: true));
    final sample = Directory('lib/sample_project').absolute.path;
    final reports = <String, String>{};

    ExampleScenario scenario({
      required String input,
      required String page,
      required String output,
    }) {
      return ExampleScenario(
        kind: ExampleKind.lcovHtml,
        prompt: 'coverde report lcov-html',
        args: ['--input', input],
        fixture: ExampleFixture.sample,
        caption: page,
        output: output,
        markdown: 'examples.md',
        pubdev: false,
        page: page,
      );
    }

    await generateExamples(
      manifest: ExampleManifest(
        traceModifiedAt: DateTime.utc(2026, 11, 25, 14, 57, 5),
        owner: 'mrverdant13',
        repo: 'coverde',
        ref: 'main',
        sampleProject: sample,
        scenarios: [
          scenario(
            input: 'coverage/lcov.info',
            page: 'lib/index.html',
            output: 'dir.png',
          ),
          scenario(
            input: 'coverage/custom.lcov.info',
            page: 'lib/index.html',
            output: 'custom.png',
          ),
          scenario(
            input: 'coverage/lcov.info',
            page: 'lib/source_01.dart.gcov.html',
            output: 'file.png',
          ),
        ],
      ),
      repoRoot: root.path,
      screenshot: ({
        required html,
        required png,
        required width,
        required height,
        terminalCard = false,
      }) async {
        expect(terminalCard, isFalse);
        reports[p.basename(png.path)] = html.parent.parent.path;
        png.writeAsStringSync('png');
      },
    );

    expect(reports['dir.png'], reports['file.png']);
    expect(reports['dir.png'], isNot(reports['custom.png']));
  });

  test('sample project renders colored console and html output', () async {
    final sample = Directory('lib/sample_project');
    expect(sample.existsSync(), isTrue);
    final scenario = ExampleScenario(
      kind: ExampleKind.console,
      prompt: 'coverde report console',
      args: const ['--input', 'coverage/lcov.info'],
      fixture: ExampleFixture.sample,
      caption: 'Show uncovered source',
      output: 'out.png',
      markdown: 'out.md',
      pubdev: false,
    );
    final rendered = await renderExample(
      scenario: scenario,
      sampleProject: sample.path,
      traceModifiedAt: DateTime.utc(2026, 11, 25, 14, 57, 5),
    );
    switch (rendered) {
      case TerminalRenderedExample(:final ansi):
        expect(ansi, contains('source_01.dart'));
        expect(ansi, contains('\x1B['));
      case ReportRenderedExample():
        fail('expected terminal output');
    }

    final report = await renderExample(
      scenario: ExampleScenario(
        kind: ExampleKind.lcovHtml,
        prompt: 'coverde report lcov-html',
        args: const ['--input', 'coverage/lcov.info'],
        fixture: ExampleFixture.sample,
        caption: 'Directory view',
        output: 'dir.png',
        markdown: 'dir.md',
        pubdev: true,
        page: 'lib/index.html',
      ),
      sampleProject: sample.path,
      traceModifiedAt: DateTime.utc(2026, 11, 25, 14, 57, 5),
    );
    final directory = switch (report) {
      ReportRenderedExample(:final reportDirectory) => reportDirectory,
      TerminalRenderedExample() => fail('expected an HTML report'),
    };
    addTearDown(() => directory.deleteSync(recursive: true));
    final index = File(p.join(directory.path, 'lib/index.html'));
    final file = File(p.join(directory.path, 'lib/source_01.dart.gcov.html'));
    expect(index.existsSync(), isTrue);
    expect(file.existsSync(), isTrue);
    expect(index.readAsStringSync(), contains('2026-11-25'));
  });
}
