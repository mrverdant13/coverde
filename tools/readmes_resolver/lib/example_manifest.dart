import 'package:coverde/coverde.dart';
import 'package:yaml/yaml.dart';

/// Which command a scenario renders.
enum ExampleKind {
  /// `coverde report console`.
  console('console'),

  /// `coverde check`.
  check('check'),

  /// `coverde report lcov-html`.
  lcovHtml('lcov-html');

  const ExampleKind(this.identifier);

  /// Manifest value for this kind.
  final String identifier;

  /// Parses a manifest [value].
  static ExampleKind parse(String value) {
    return switch (value) {
      'console' => console,
      'check' => check,
      'lcov-html' => lcovHtml,
      _ => throw FormatException('Unknown scenario kind $value.'),
    };
  }
}

/// Which sample trace a scenario renders.
enum ExampleFixture {
  /// The sample project trace, with its real hit counts.
  sample('sample'),

  /// The sample trace, read from a directory that has no source.
  missing('missing'),

  /// The sample trace with every instrumented line marked covered.
  covered('covered');

  const ExampleFixture(this.identifier);

  /// Manifest value for this fixture.
  final String identifier;

  /// Parses a manifest [value].
  static ExampleFixture parse(String value) {
    return switch (value) {
      'sample' => sample,
      'missing' => missing,
      'covered' => covered,
      _ => throw FormatException('Unknown scenario fixture $value.'),
    };
  }
}

/// A scenario the example generator renders and screenshots.
class ExampleScenario {
  /// Creates a scenario from the manifest.
  ExampleScenario({
    required this.kind,
    required this.prompt,
    required this.args,
    required this.fixture,
    required this.caption,
    required this.output,
    required this.markdown,
    required this.pubdev,
    this.page,
  });

  /// Command this scenario renders.
  final ExampleKind kind;

  /// Command line drawn in the terminal card.
  final String prompt;

  /// CLI arguments after the command name.
  final List<String> args;

  /// Sample trace this scenario renders.
  final ExampleFixture fixture;

  /// `<details>` summary for the markdown wrapper.
  final String caption;

  /// Repo-relative PNG path.
  final String output;

  /// Repo-relative markdown wrapper path.
  final String markdown;

  /// Whether this PNG is one of the pub.dev screenshots.
  final bool pubdev;

  /// HTML page inside an lcov-html report, such as `lib/index.html`.
  final String? page;

  /// `--file-coverage-log-level` value, or the console default.
  ConsoleReportLevel get consoleLevel {
    final index = args.indexOf('--file-coverage-log-level');
    if (index == -1 || index + 1 >= args.length) {
      return ConsoleReportLevel.lineContent;
    }
    final value = args[index + 1];
    return ConsoleReportLevel.values.firstWhere(
      (level) => level.identifier == value,
      orElse: () => throw FormatException('Unknown console level $value.'),
    );
  }

  /// `--input` value, or the CLI default trace.
  String get input {
    final index = args.indexOf('--input');
    if (index == -1 || index + 1 >= args.length) return 'coverage/lcov.info';
    return args[index + 1];
  }
}

/// The example manifest.
class ExampleManifest {
  /// Creates a manifest.
  ExampleManifest({
    required this.traceModifiedAt,
    required this.owner,
    required this.repo,
    required this.ref,
    required this.sampleProject,
    required this.scenarios,
  });

  /// Instant stored on the trace so the HTML test date stays stable.
  final DateTime traceModifiedAt;

  /// GitHub owner used in raw example URLs.
  final String owner;

  /// GitHub repository used in raw example URLs.
  final String repo;

  /// Git ref used in raw example URLs.
  final String ref;

  /// Repo-relative sample project that holds the trace and source.
  final String sampleProject;

  /// Scenarios in render order.
  final List<ExampleScenario> scenarios;

  /// Raw GitHub URL for a repo-relative [path].
  String assetUrl(String path) {
    final segments = [
      owner,
      repo,
      ref,
      ...path.split('/'),
    ].map(Uri.encodeComponent).join('/');
    return 'https://raw.githubusercontent.com/$segments';
  }
}

/// Parses [source] as an example manifest.
ExampleManifest parseExampleManifest(String source) {
  final root = loadYaml(source);
  if (root is! YamlMap) {
    throw const FormatException('Example manifest root must be a map.');
  }
  final github = root['github'];
  if (github is! YamlMap) {
    throw const FormatException('Example manifest is missing github.');
  }
  final scenarios = root['scenarios'];
  if (scenarios is! YamlList) {
    throw const FormatException('Example manifest is missing scenarios.');
  }
  return ExampleManifest(
    traceModifiedAt: DateTime.parse(_string(root, 'traceModifiedAt')),
    owner: _string(github, 'owner'),
    repo: _string(github, 'repo'),
    ref: _string(github, 'ref'),
    sampleProject: _string(root, 'sampleProject'),
    scenarios: [
      for (var index = 0; index < scenarios.length; index++)
        _scenario(scenarios[index], index),
    ],
  );
}

ExampleScenario _scenario(Object? raw, int index) {
  if (raw is! YamlMap) {
    throw FormatException('Scenario $index must be a map.');
  }
  final args = raw['args'];
  if (args is! YamlList) {
    throw FormatException('Scenario $index is missing args.');
  }
  return ExampleScenario(
    kind: ExampleKind.parse(_string(raw, 'kind')),
    prompt: _string(raw, 'prompt'),
    args: [for (final arg in args) '$arg'],
    fixture: ExampleFixture.parse(_string(raw, 'fixture')),
    caption: _string(raw, 'caption'),
    output: _string(raw, 'output'),
    markdown: _string(raw, 'markdown'),
    pubdev: raw['pubdev'] == true,
    page: raw['page']?.toString(),
  );
}

String _string(YamlMap map, String key) {
  final value = map[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('Manifest field $key must be a string.');
  }
  return value;
}
