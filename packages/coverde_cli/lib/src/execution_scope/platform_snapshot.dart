import 'package:universal_io/io.dart';

/// The process details coverde logs before it resolves an execution scope.
final class PlatformSnapshot {
  /// Creates a snapshot from the given process details.
  const PlatformSnapshot({
    required this.executable,
    required this.executableArguments,
    required this.localeName,
    required this.localHostname,
    required this.numberOfProcessors,
    required this.operatingSystem,
    required this.operatingSystemVersion,
    required this.packageConfig,
    required this.resolvedExecutable,
    required this.script,
    required this.version,
  });

  /// The snapshot of this process.
  factory PlatformSnapshot.current() {
    return PlatformSnapshot(
      executable: Platform.executable,
      executableArguments: Platform.executableArguments,
      localeName: Platform.localeName,
      localHostname: Platform.localHostname,
      numberOfProcessors: Platform.numberOfProcessors,
      operatingSystem: Platform.operatingSystem,
      operatingSystemVersion: Platform.operatingSystemVersion,
      packageConfig: Platform.packageConfig,
      resolvedExecutable: Platform.resolvedExecutable,
      script: Platform.script,
      version: Platform.version,
    );
  }

  /// [Platform.executable].
  final String executable;

  /// [Platform.executableArguments].
  final List<String> executableArguments;

  /// [Platform.localeName].
  final String localeName;

  /// [Platform.localHostname].
  final String localHostname;

  /// [Platform.numberOfProcessors].
  final int numberOfProcessors;

  /// [Platform.operatingSystem].
  final String operatingSystem;

  /// [Platform.operatingSystemVersion].
  final String operatingSystemVersion;

  /// [Platform.packageConfig].
  ///
  /// A file URI or a plain path. Null when the process has no package config.
  final String? packageConfig;

  /// [Platform.resolvedExecutable].
  final String resolvedExecutable;

  /// [Platform.script].
  final Uri script;

  /// [Platform.version], the Dart SDK version string.
  final String version;
}
