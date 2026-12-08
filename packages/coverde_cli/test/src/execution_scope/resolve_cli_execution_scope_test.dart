import 'package:coverde/src/execution_scope/cli_execution_scope.dart';
import 'package:coverde/src/execution_scope/platform_snapshot.dart';
import 'package:coverde/src/execution_scope/resolve_cli_execution_scope.dart';
import 'package:test/test.dart';
import 'package:universal_io/io.dart';

void main() {
  test('every process is an unknown execution scope', () {
    final snapshot = PlatformSnapshot(
      executable: 'dart',
      executableArguments: ['run'],
      localeName: 'en',
      localHostname: 'host',
      numberOfProcessors: 1,
      operatingSystem: 'macos',
      operatingSystemVersion: '15',
      packageConfig: null,
      resolvedExecutable: 'dart',
      script: Uri(path: 'bin/coverde.dart'),
      version: '3.13.3',
    );

    final scope = resolveCliExecutionScope(snapshot);

    expect(scope, isA<UnknownCliExecutionScope>());
    expect(scope.logLines, ['executionScope: unknown']);
  });

  test('PlatformSnapshot.current reads this process', () {
    final snapshot = PlatformSnapshot.current();

    expect(snapshot.executable, Platform.executable);
    expect(snapshot.executableArguments, Platform.executableArguments);
    expect(snapshot.localeName, Platform.localeName);
    expect(snapshot.localHostname, Platform.localHostname);
    expect(snapshot.numberOfProcessors, Platform.numberOfProcessors);
    expect(snapshot.operatingSystem, Platform.operatingSystem);
    expect(snapshot.operatingSystemVersion, Platform.operatingSystemVersion);
    expect(snapshot.packageConfig, Platform.packageConfig);
    expect(snapshot.resolvedExecutable, Platform.resolvedExecutable);
    expect(snapshot.script, Platform.script);
    expect(snapshot.version, Platform.version);
  });
}
