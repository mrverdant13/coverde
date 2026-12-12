import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:package_data_generator/package_data_generator.dart';
import 'package:test/test.dart';

void main() {
  const output = 'lib/src/utils/package_data.dart';

  test('embeds the package name and version', () {
    expect(
      generatePackageDataSource(
        packageName: 'coverde',
        packageVersion: '1.2.3',
      ),
      '''
// ! GENERATED CODE - DO NOT MODIFY BY HAND !

/// Package name.
const packageName = 'coverde';

/// Package version.
const packageVersion = '1.2.3';
''',
    );
  });

  test('requires a non-empty output path', () {
    expect(
      () => packageDataBuilder(BuilderOptions.empty),
      throwsA(_outputMessage('The `output` option is required')),
    );
    expect(
      () => packageDataBuilder(const BuilderOptions({'output': 1})),
      throwsA(_outputMessage('The `output` option must be a string')),
    );
    expect(
      () => packageDataBuilder(const BuilderOptions({'output': ''})),
      throwsA(_outputMessage('The `output` option is not valid')),
    );
  });

  test('maps pubspec.yaml onto the configured output', () {
    final builder = packageDataBuilder(
      const BuilderOptions({'output': output}),
    );

    expect(builder.buildExtensions, {
      'pubspec.yaml': [output],
    });
  });

  test('writes package data for a versioned pubspec', () async {
    await testBuilder(
      packageDataBuilder(const BuilderOptions({'output': output})),
      {'pkg|pubspec.yaml': 'name: coverde\nversion: 1.2.3\n'},
      outputs: {
        'pkg|$output': decodedMatches(
          contains("const packageVersion = '1.2.3'"),
        ),
      },
    );
  });

  test('rejects a pubspec without a version', () async {
    final result = await testBuilder(
      packageDataBuilder(const BuilderOptions({'output': output})),
      {'pkg|pubspec.yaml': 'name: coverde\n'},
    );

    expect(result.succeeded, isFalse);
    expect(
      result.errors.join('\n'),
      contains('The `version` field is required in pubspec.yaml.'),
    );
  });
}

Matcher _outputMessage(String message) {
  return isA<Exception>().having(
    (error) => error.toString(),
    'message',
    contains(message),
  );
}
