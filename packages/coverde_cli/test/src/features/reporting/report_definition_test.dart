import 'package:coverde/src/features/reporting/failures/coverage_report_failure.dart';
import 'package:coverde/src/features/reporting/templates/parse_report_definitions.dart';
import 'package:coverde/src/features/reporting/templates/report_definition.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('parseReportDefinitions', () {
    test('rejects a page slot on a console report', () {
      expect(
        () => parseReportDefinitions('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    root:
      template: templates/root.liquid
      path: index.html
''', baseDirectory: '/config'),
        throwsA(
          isA<CoverageReportDefinitionFailure>().having(
            (failure) => failure.readableMessage,
            'readableMessage',
            contains('cannot set `root`'),
          ),
        ),
      );
    });

    test('resolves a console destination from the configuration directory', () {
      final reports = parseReportDefinitions('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    destination: out/summary.txt
''', baseDirectory: '/config');

      expect(
        (reports['summary']! as ConsoleReportDefinition).destination,
        p.normalize(p.join('/config', 'out/summary.txt')),
      );
    });

    test('reads numeric coverage thresholds', () {
      expect(
        parseCoverageThresholds('''
coverage:
  pkg-min: 90
  line: 80.5
reports:
  summary:
    type: console
    template: templates/summary.liquid
'''),
        {'pkg-min': 90, 'line': 80.5},
      );
      expect(parseCoverageThresholds(''), isEmpty);
      expect(parseCoverageThresholds('1\n'), isEmpty);
      expect(parseCoverageThresholds('reports: {}\n'), isEmpty);
      expect(
        () => parseCoverageThresholds('coverage: 1\n'),
        throwsA(isA<CoverageReportDefinitionFailure>()),
      );
      expect(
        () => parseCoverageThresholds('coverage:\n  1: 2\n'),
        throwsA(isA<CoverageReportDefinitionFailure>()),
      );
      expect(
        () => parseCoverageThresholds('coverage: [\n'),
        throwsA(isA<CoverageReportDefinitionFailure>()),
      );
    });

    test('keeps collapse false on a files report', () {
      final reports = parseReportDefinitions('''
reports:
  pages:
    type: files
    destination: out/
    collapse: false
    root:
      template: templates/root.liquid
      path: index.html
''', baseDirectory: '/config');

      expect(reports['pages']!.collapse, isFalse);
    });

    test('renders an asset when render is true', () {
      final reports = parseReportDefinitions('''
reports:
  pages:
    type: files
    destination: out/
    root:
      template: templates/root.liquid
      path: index.html
    assets:
      - from: assets/banner.liquid
        to: banner.txt
        render: true
''', baseDirectory: '/config');

      final assets = (reports['pages']! as FilesReportDefinition).assets;
      expect(assets.single.render, isTrue);
    });

    test('requires a destination and a slot for a files report', () {
      expect(
        () => parseReportDefinitions('''
reports:
  pages:
    type: files
    file:
      template: templates/file.liquid
      path: "{{ file.path }}.html"
''', baseDirectory: '/config'),
        throwsA(
          isA<CoverageReportDefinitionFailure>().having(
            (failure) => failure.readableMessage,
            'readableMessage',
            contains('requires `destination`'),
          ),
        ),
      );
      expect(
        () => parseReportDefinitions('''
reports:
  pages:
    type: files
    destination: coverage/
''', baseDirectory: '/config'),
        throwsA(
          isA<CoverageReportDefinitionFailure>().having(
            (failure) => failure.readableMessage,
            'readableMessage',
            contains('requires `root`, `directory`, or `file`'),
          ),
        ),
      );
    });

    test('lists defined names when the requested report is missing', () {
      final reports = parseReportDefinitions('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
''', baseDirectory: '/config');

      expect(
        () => resolveReportDefinition(
          reports: reports,
          reportName: 'missing',
          configPath: 'coverde.yaml',
        ),
        throwsA(
          isA<UnknownCoverageReportFailure>().having(
            (failure) => failure.readableMessage,
            'readableMessage',
            'Unknown report `missing` in `coverde.yaml`.\n'
                'Available reports: pages, summary.',
          ),
        ),
      );
    });

    test('reads an empty report map when reports are absent', () {
      expect(
        parseReportDefinitions(
          'coverage:\n  pkg-min: 100\n',
          baseDirectory: '.',
        ),
        isEmpty,
      );
      expect(parseReportDefinitions('', baseDirectory: '.'), isEmpty);
    });

    test('selects the only report when no name is given', () {
      final reports = parseReportDefinitions('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
''', baseDirectory: '/config');

      expect(
        resolveReportDefinition(
          reports: reports,
          reportName: null,
          configPath: 'coverde.yaml',
        ),
        isA<ConsoleReportDefinition>(),
      );
      final pages = parseReportDefinitions('''
reports:
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
    assets:
      - from: templates/report.css
        to: report.css
''', baseDirectory: '/config');
      final definition = pages['pages']! as FilesReportDefinition;
      expect(definition.assets.single.from, 'templates/report.css');
      expect(definition.assets.single.to, 'report.css');
    });

    test('rejects an ambiguous or empty report choice', () {
      expect(
        () => resolveReportDefinition(
          reports: const {},
          reportName: null,
          configPath: 'coverde.yaml',
        ),
        throwsA(
          isA<CoverageReportDefinitionFailure>().having(
            (failure) => failure.readableMessage,
            'readableMessage',
            contains('No reports are defined'),
          ),
        ),
      );
      final reports = parseReportDefinitions('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
''', baseDirectory: '/config');
      expect(
        () => resolveReportDefinition(
          reports: reports,
          reportName: null,
          configPath: 'coverde.yaml',
        ),
        throwsA(
          isA<CoverageReportDefinitionFailure>().having(
            (failure) => failure.readableMessage,
            'readableMessage',
            contains('more than one report'),
          ),
        ),
      );
    });

    test('rejects invalid report configuration', () {
      void rejects(String source, String message) {
        expect(
          () => parseReportDefinitions(source, baseDirectory: '/config'),
          throwsA(
            isA<CoverageReportDefinitionFailure>().having(
              (failure) => failure.readableMessage,
              'readableMessage',
              contains(message),
            ),
          ),
          reason: message,
        );
      }

      rejects('- just-a-list\n', 'must be a YAML map');
      rejects('reports: [summary]\n', '`reports` must be a map');
      rejects('reports:\n  ? \n', 'must be non-empty strings');
      rejects('reports:\n  summary: text\n', 'must be a map');
      rejects('reports:\n  summary: {}\n', 'missing a `type`');
      rejects('reports:\n  summary:\n    type: json\n', 'unknown type `json`');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    extra: 1
''', 'unknown key `extra`');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    destination: "  "
''', '`destination` must be a non-empty string');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    collapse: 1
''', '`collapse` must be a boolean');
      rejects('''
reports:
  pages:
    type: files
    destination: out/
    root:
      template: templates/root.liquid
      path: index.html
    assets:
      - from: a.css
        to: a.css
        render: 1
''', '`render` must be a boolean');
      rejects('''
reports:
  pages:
    type: files
    destination: coverage/
    root: index.html
''', 'slot `root` must be a map');
      rejects('''
reports:
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
      extra: true
''', 'unknown key `extra`');
      rejects('''
reports:
  pages:
    type: files
    destination: coverage/
    file:
      template: templates/file.liquid
      path: index.html
      includeSource: yes
''', '`includeSource` must be a boolean');
      rejects('''
reports:
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
    assets: report.css
''', '`assets` must be a list');
      rejects('''
reports:
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
    assets:
      - report.css
''', 'asset 1 must be a map');
      rejects('''
reports:
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
    assets:
      - from: report.css
        to: report.css
        extra: 1
''', 'unknown key `extra`');
      rejects('''
reports:
  summary:
    type: console
    template: "  "
''', 'requires `template`');
      rejects('reports: [\n', 'Invalid report configuration');
      rejects('''
reports:
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
      pages: true
''', '`pages` must be a list');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    includeSource: yes
''', '`includeSource` must be a boolean');
      rejects('''
reports:
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
      pages:
        - true
''', 'must be a map');
      rejects('''
reports:
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
      variables: []
''', '`variables` must be a map');
      rejects('''
reports:
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
      variables:
        "": name
''', '`variables` keys must be non-empty strings');
      rejects('''
reports:
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
      variables:
        sort: 1
''', '`variables.sort` must be a string');
    });

    test('keeps includeSource on a file slot', () {
      final reports = parseReportDefinitions('''
reports:
  pages:
    type: files
    destination: coverage/
    file:
      template: templates/file.liquid
      path: "{{ file.path }}.html"
      includeSource: true
''', baseDirectory: '/config');

      final definition = reports['pages']! as FilesReportDefinition;
      expect(definition.file!.includeSource, isTrue);
      expect(definition.file!.template, 'templates/file.liquid');
      expect(definition.file!.path, '{{ file.path }}.html');
    });

    test('keeps pages and variables on a root slot', () {
      final reports = parseReportDefinitions('''
reports:
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
      variables:
        sort: name
      pages:
        - path: index-sort-l.html
          variables:
            sort: line
''', baseDirectory: '/config');

      final definition = reports['pages']! as FilesReportDefinition;
      expect(definition.root!.variables, {'sort': 'name'});
      expect(definition.root!.pages, hasLength(1));
      expect(definition.root!.pages.single.path, 'index-sort-l.html');
      expect(definition.root!.pages.single.variables, {'sort': 'line'});
    });

    test('keeps includeSource on console, root, and directory reports', () {
      final reports = parseReportDefinitions('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    includeSource: true
  pages:
    type: files
    destination: coverage/
    root:
      template: templates/root.liquid
      path: index.html
      includeSource: true
    directory:
      template: templates/directory.liquid
      path: "{{ directory.path }}/index.html"
      includeSource: true
''', baseDirectory: '/config');

      final summary = reports['summary']! as ConsoleReportDefinition;
      final pages = reports['pages']! as FilesReportDefinition;
      expect(summary.includeSource, isTrue);
      expect(pages.root!.includeSource, isTrue);
      expect(pages.directory!.includeSource, isTrue);
    });

    test('names no available reports when none are defined', () {
      expect(
        () => resolveReportDefinition(
          reports: const {},
          reportName: 'missing',
          configPath: 'coverde.yaml',
        ),
        throwsA(
          isA<UnknownCoverageReportFailure>().having(
            (failure) => failure.readableMessage,
            'readableMessage',
            'Unknown report `missing` in `coverde.yaml`.\n'
                'Available reports: none.',
          ),
        ),
      );
    });
  });

  group('report options', () {
    test('reads a default and an allowed list', () {
      final reports = parseReportDefinitions('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      region:
        default: us
        allowed: [us, eu]
      title:
        default: Coverage
''', baseDirectory: '/config');

      final options = reports['summary']!.options;
      expect(options['region']!.defaultValue, 'us');
      expect(options['region']!.allowed, ['us', 'eu']);
      expect(options['title']!.defaultValue, 'Coverage');
      expect(options['title']!.allowed, isEmpty);

      final pages = parseReportDefinitions('''
reports:
  pages:
    type: files
    destination: out/
    options:
      region:
        default: us
    root:
      template: templates/root.liquid
      path: index.html
      variables:
        title: Coverage
''', baseDirectory: '/config');
      expect(pages['pages']!.options['region']!.name, 'region');
    });

    test('rejects a reserved name, a bad shape, and a variable clash', () {
      void rejects(String source, String message) {
        expect(
          () => parseReportDefinitions(source, baseDirectory: '/config'),
          throwsA(
            isA<CoverageReportDefinitionFailure>().having(
              (failure) => failure.readableMessage,
              'readableMessage',
              contains(message),
            ),
          ),
        );
      }

      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options: [region]
''', '`options` must be a map');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      "":
        default: us
''', 'keys must be non-empty strings');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      1:
        default: us
''', 'keys must be non-empty strings');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      input:
        default: coverage/lcov.info
''', 'option `input` is reserved');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      config:
        default: coverde.yaml
''', 'option `config` is reserved');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      help:
        default: details
''', 'option `help` is reserved');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      verbose:
        default: details
''', 'option `verbose` is reserved');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      no-verbose:
        default: details
''', 'option `no-verbose` is reserved');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      update-check:
        default: details
''', 'option `update-check` is reserved');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      no-update-check:
        default: details
''', 'option `no-update-check` is reserved');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      version:
        default: details
''', 'option `version` is reserved');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      "display title":
        default: us
''', 'option `display title` is not a valid flag name');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      build.label:
        default: us
''', 'option `build.label` is not a valid flag name');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      "-region":
        default: us
''', 'option `-region` is not a valid flag name');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      region: us
''', 'option `region` must be a map');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      region:
        default: us
        help: Region
''', 'unknown key `help`');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      region:
        allowed: [us]
''', 'requires `default`');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      region:
        default: us
        allowed: us
''', '`allowed` must be a list');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      region:
        default: us
        allowed: [1]
''', 'must be non-empty strings');
      rejects('''
reports:
  summary:
    type: console
    template: templates/summary.liquid
    options:
      region:
        default: mx
        allowed: [us, eu]
''', 'is not an allowed value');
      rejects('''
reports:
  pages:
    type: files
    destination: out/
    options:
      region:
        default: us
    root:
      template: templates/root.liquid
      path: index.html
      variables:
        region: us
''', 'is also a template variable');
      rejects('''
reports:
  pages:
    type: files
    destination: out/
    options:
      sort:
        default: line
    root:
      template: templates/root.liquid
      path: index.html
      pages:
        - path: index-sort-l.html
          variables:
            sort: line
''', 'is also a template variable');
    });
  });
}
