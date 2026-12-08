import 'package:pub_semver/pub_semver.dart';

/// How this process was started, and the package source behind it.
sealed class CliExecutionScope {
  const CliExecutionScope();

  /// Verbose lines for this scope. Null details are omitted.
  List<String> get logLines;
}

/// Whether a pub global snapshot was launched by its shim or by global run.
enum PubGlobalLaunch {
  /// The global executable shim launched the snapshot directly.
  binstub,

  /// `dart pub global run` launched the snapshot.
  globalRun,
}

/// Where the running package came from.
sealed class PackageSource {
  const PackageSource({required this.version});

  /// The package version, when it parses.
  final Version? version;

  /// Verbose lines for this source. Null details are omitted.
  List<String> get logLines;
}

/// A package downloaded from a pub host.
final class HostedPackageSource extends PackageSource {
  /// Creates a hosted source.
  const HostedPackageSource({required super.version, required this.url});

  /// The pub host, such as `https://pub.dev`.
  final String? url;

  @override
  List<String> get logLines => [
    'source: hosted',
    if (version != null) 'version: $version',
    if (url != null) 'url: ${_loggedUrl(url!)}',
  ];
}

/// A package resolved from a git repository.
final class GitPackageSource extends PackageSource {
  /// Creates a git source.
  const GitPackageSource({
    required super.version,
    required this.url,
    required this.ref,
    required this.resolvedRef,
    required this.path,
  });

  /// The git repository URL.
  final String? url;

  /// The requested git ref.
  final String? ref;

  /// The commit the lockfile resolved.
  final String? resolvedRef;

  /// The package path inside the repository, including `.`.
  final String? path;

  @override
  List<String> get logLines => [
    'source: git',
    if (version != null) 'version: $version',
    if (url != null) 'url: ${_loggedUrl(url!)}',
    if (ref != null) 'ref: $ref',
    if (resolvedRef != null) 'resolvedRef: $resolvedRef',
    if (path != null) 'path: $path',
  ];
}

/// Drops a password embedded in [url]. A URL without one stays as it is.
String _loggedUrl(String url) {
  final Uri uri;
  try {
    uri = Uri.parse(url);
  } on FormatException {
    return url;
  }
  if (!uri.userInfo.contains(':')) return url;
  return uri.replace(userInfo: '').toString();
}

/// A package loaded from a directory on disk.
final class PathPackageSource extends PackageSource {
  /// Creates a path source.
  const PathPackageSource({required super.version, required this.path});

  /// The directory the lockfile records.
  final String? path;

  @override
  List<String> get logLines => [
    'source: path',
    if (version != null) 'version: $version',
    if (path != null) 'path: $path',
  ];
}

/// Started from a `dart pub global activate` shim.
final class PubGlobalCliExecutionScope extends CliExecutionScope {
  /// Creates a pub global scope.
  const PubGlobalCliExecutionScope({
    required this.launch,
    required this.source,
    required this.version,
  });

  /// How the global snapshot was launched.
  final PubGlobalLaunch launch;

  /// The lockfile source, or null when it cannot be read.
  final PackageSource? source;

  /// The version used when [source] is null.
  final Version? version;

  @override
  List<String> get logLines => [
    'executionScope: pubGlobal',
    'launch: ${switch (launch) {
      PubGlobalLaunch.binstub => 'binstub',
      PubGlobalLaunch.globalRun => 'globalRun',
    }}',
    ...?source?.logLines,
    if (source == null && version != null) 'version: $version',
  ];
}

/// Started from a `dart install` launcher.
final class DartInstallCliExecutionScope extends CliExecutionScope {
  /// Creates a dart install scope.
  const DartInstallCliExecutionScope({
    required this.source,
    required this.version,
  });

  /// The lockfile source, or null when it cannot be read.
  final PackageSource? source;

  /// The version used when [source] is null.
  final Version? version;

  @override
  List<String> get logLines => [
    'executionScope: dartInstall',
    ...?source?.logLines,
    if (source == null && version != null) 'version: $version',
  ];
}

/// Started by `dart run` of a remote package executable.
final class DartRunRemoteCliExecutionScope extends CliExecutionScope {
  /// Creates a remote `dart run` scope.
  const DartRunRemoteCliExecutionScope({
    required this.source,
    required this.version,
  });

  /// The lockfile source, or null when it cannot be read.
  final PackageSource? source;

  /// The version used when [source] is null.
  final Version? version;

  @override
  List<String> get logLines => [
    'executionScope: dartRunRemote',
    ...?source?.logLines,
    if (source == null && version != null) 'version: $version',
  ];
}

/// Started from a source file, batch file, or executable under `bin/`.
final class DirectScriptCliExecutionScope extends CliExecutionScope {
  /// Creates a direct script scope.
  const DirectScriptCliExecutionScope({
    required this.packageName,
    required this.version,
  });

  /// The `name` in the sibling `pubspec.yaml`.
  final String? packageName;

  /// The `version` in the sibling `pubspec.yaml`.
  final Version? version;

  @override
  List<String> get logLines => [
    'executionScope: directScript',
    if (packageName != null) 'packageName: $packageName',
    if (version != null) 'version: $version',
  ];
}

/// Started from a `.dart_tool/pub/bin` snapshot.
///
/// `dart run <executable>` and a path-activated global shim share this shape.
final class PubBinSnapshotCliExecutionScope extends CliExecutionScope {
  /// Creates a pub bin snapshot scope.
  const PubBinSnapshotCliExecutionScope({required this.version});

  /// The version from the package root named in the snapshot path.
  final Version? version;

  @override
  List<String> get logLines => [
    'executionScope: pubBinSnapshot',
    if (version != null) 'version: $version',
  ];
}

/// A process whose start path is not one of the recognized layouts.
final class UnknownCliExecutionScope extends CliExecutionScope {
  /// Creates an unknown scope.
  const UnknownCliExecutionScope();

  @override
  List<String> get logLines => const ['executionScope: unknown'];
}
