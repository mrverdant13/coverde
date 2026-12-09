import 'package:pub_semver/pub_semver.dart';

/// How this process was started.
sealed class CliExecutionScope {
  const CliExecutionScope();

  /// Verbose lines for this scope. Null details are omitted.
  List<String> get logLines;
}

/// Started from a `dart install` executable.
///
/// The subclasses are the directory sources. A lockfile that does not agree
/// with that directory has no source subclass.
sealed class DartInstallCliExecutionScope extends CliExecutionScope {
  /// Creates a dart install scope.
  const DartInstallCliExecutionScope({
    required this.name,
    required this.version,
  });

  /// A dart install whose lockfile source does not match its directory.
  const factory DartInstallCliExecutionScope.mismatched({
    required String? name,
    required Version? version,
  }) = _MismatchedDartInstallCliExecutionScope;

  /// The package name.
  final String? name;

  /// The package version, when it parses.
  final Version? version;

  String? get _source => null;

  List<String> get _details => const [];

  @override
  List<String> get logLines => [
    'executionScope: dart-install',
    if (_source case final source?) 'source: $source',
    if (name != null) 'name: $name',
    if (version != null) 'version: $version',
    ..._details,
  ];
}

/// A package downloaded from a pub host.
final class HostedDartInstallCliExecutionScope
    extends DartInstallCliExecutionScope {
  /// Creates a hosted dart install scope.
  const HostedDartInstallCliExecutionScope({
    required super.name,
    required super.version,
    required this.url,
  });

  /// The pub host, such as `https://pub.dev`.
  final String? url;

  @override
  String? get _source => 'hosted';

  @override
  List<String> get _details => [
    if (_loggedUrl(url) case final logged?) 'url: $logged',
  ];
}

/// A package resolved from a git repository.
final class GitDartInstallCliExecutionScope
    extends DartInstallCliExecutionScope {
  /// Creates a git dart install scope.
  const GitDartInstallCliExecutionScope({
    required super.name,
    required super.version,
    required this.ref,
    required this.resolvedRef,
    required this.path,
  });

  /// The requested git ref.
  final String? ref;

  /// The commit the lockfile resolved.
  final String? resolvedRef;

  /// The package path inside the repository, including `.`.
  final String? path;

  @override
  String? get _source => 'git';

  @override
  List<String> get _details => [
    if (path != null) 'path: $path',
    if (ref != null) 'ref: $ref',
    if (resolvedRef != null) 'resolved-ref: $resolvedRef',
  ];
}

/// A package loaded from a directory on disk.
final class LocalDartInstallCliExecutionScope
    extends DartInstallCliExecutionScope {
  /// Creates a local dart install scope.
  const LocalDartInstallCliExecutionScope({
    required super.name,
    required super.version,
    required this.path,
    required this.relative,
  });

  /// The directory the lockfile records.
  final String? path;

  /// Whether the lockfile recorded a relative path.
  final bool? relative;

  @override
  String? get _source => 'local';

  @override
  List<String> get _details => [
    if (path != null) 'path: $path',
    if (relative != null) 'relative: $relative',
  ];
}

/// A dart install whose lockfile source does not match its directory.
final class _MismatchedDartInstallCliExecutionScope
    extends DartInstallCliExecutionScope {
  const _MismatchedDartInstallCliExecutionScope({
    required super.name,
    required super.version,
  });
}

/// Started from a `dart run <package>@` bundle.
///
/// The process image is `install/app-bundles/<package>/…/bundle/bin/<name>`.
/// The subclasses are the directory sources. A lockfile that does not agree
/// with that directory has no source subclass.
sealed class DartRunDescriptorCliExecutionScope extends CliExecutionScope {
  /// Creates a dart run descriptor scope.
  const DartRunDescriptorCliExecutionScope({
    required this.name,
    required this.version,
  });

  /// A descriptor run whose lockfile source does not match its directory.
  const factory DartRunDescriptorCliExecutionScope.mismatched({
    required String? name,
    required Version? version,
  }) = _MismatchedDartRunDescriptorCliExecutionScope;

  /// The package name.
  final String? name;

  /// The package version, when it parses.
  final Version? version;

  String? get _source => null;

  List<String> get _details => const [];

  @override
  List<String> get logLines => [
    'executionScope: dart-run-descriptor',
    if (_source case final source?) 'source: $source',
    if (name != null) 'name: $name',
    if (version != null) 'version: $version',
    ..._details,
  ];
}

/// A descriptor run of a package downloaded from a pub host.
final class HostedDartRunDescriptorCliExecutionScope
    extends DartRunDescriptorCliExecutionScope {
  /// Creates a hosted descriptor scope.
  const HostedDartRunDescriptorCliExecutionScope({
    required super.name,
    required super.version,
    required this.url,
  });

  /// The pub host, such as `https://pub.dev`.
  final String? url;

  @override
  String? get _source => 'hosted';

  @override
  List<String> get _details => [
    if (_loggedUrl(url) case final logged?) 'url: $logged',
  ];
}

/// A descriptor run of a package resolved from a git repository.
final class GitDartRunDescriptorCliExecutionScope
    extends DartRunDescriptorCliExecutionScope {
  /// Creates a git descriptor scope.
  const GitDartRunDescriptorCliExecutionScope({
    required super.name,
    required super.version,
    required this.ref,
    required this.resolvedRef,
    required this.path,
  });

  /// The requested git ref.
  final String? ref;

  /// The commit the lockfile resolved.
  final String? resolvedRef;

  /// The package path inside the repository, including `.`.
  final String? path;

  @override
  String? get _source => 'git';

  @override
  List<String> get _details => [
    if (path != null) 'path: $path',
    if (ref != null) 'ref: $ref',
    if (resolvedRef != null) 'resolved-ref: $resolvedRef',
  ];
}

/// A descriptor run of a package loaded from a directory on disk.
final class LocalDartRunDescriptorCliExecutionScope
    extends DartRunDescriptorCliExecutionScope {
  /// Creates a local descriptor scope.
  const LocalDartRunDescriptorCliExecutionScope({
    required super.name,
    required super.version,
    required this.path,
    required this.relative,
  });

  /// The directory the lockfile records.
  final String? path;

  /// Whether the lockfile recorded a relative path.
  final bool? relative;

  @override
  String? get _source => 'local';

  @override
  List<String> get _details => [
    if (path != null) 'path: $path',
    if (relative != null) 'relative: $relative',
  ];
}

/// A descriptor run whose lockfile source does not match its directory.
final class _MismatchedDartRunDescriptorCliExecutionScope
    extends DartRunDescriptorCliExecutionScope {
  const _MismatchedDartRunDescriptorCliExecutionScope({
    required super.name,
    required super.version,
  });
}

/// Started from a `dart pub global activate` snapshot.
///
/// Hosted and git read the lockfile in `global_packages`. A path snapshot
/// reads the package pubspec. A lockfile with neither hosted nor git source
/// keeps the scope and omits the source.
sealed class DartPubGlobalActivateCliExecutionScope extends CliExecutionScope {
  /// Creates a pub global scope.
  const DartPubGlobalActivateCliExecutionScope({
    required this.name,
    required this.version,
  });

  /// A pub global activation whose lockfile has no hosted or git source.
  const factory DartPubGlobalActivateCliExecutionScope.omitted({
    required String name,
    required Version? version,
  }) = _OmittedDartPubGlobalActivateCliExecutionScope;

  /// The package name from the snapshot directory.
  final String name;

  /// The package version, when it parses.
  final Version? version;

  String? get _source => null;

  List<String> get _details => const [];

  @override
  List<String> get logLines => [
    'executionScope: dart-pub-global-activate',
    if (_source case final source?) 'source: $source',
    'name: $name',
    if (version != null) 'version: $version',
    ..._details,
  ];
}

/// A globally activated package downloaded from a pub host.
final class HostedDartPubGlobalActivateCliExecutionScope
    extends DartPubGlobalActivateCliExecutionScope {
  /// Creates a hosted pub global scope.
  const HostedDartPubGlobalActivateCliExecutionScope({
    required super.name,
    required super.version,
    required this.url,
  });

  /// The pub host, such as `https://pub.dev`.
  final String? url;

  @override
  String? get _source => 'hosted';

  @override
  List<String> get _details => [
    if (_loggedUrl(url) case final logged?) 'url: $logged',
  ];
}

/// A globally activated package resolved from a git repository.
final class GitDartPubGlobalActivateCliExecutionScope
    extends DartPubGlobalActivateCliExecutionScope {
  /// Creates a git pub global scope.
  const GitDartPubGlobalActivateCliExecutionScope({
    required super.name,
    required super.version,
    required this.ref,
    required this.resolvedRef,
    required this.path,
  });

  /// The requested git ref.
  final String? ref;

  /// The commit the lockfile resolved.
  final String? resolvedRef;

  /// The package path inside the repository, including `.`.
  final String? path;

  @override
  String? get _source => 'git';

  @override
  List<String> get _details => [
    if (path != null) 'path: $path',
    if (ref != null) 'ref: $ref',
    if (resolvedRef != null) 'resolved-ref: $resolvedRef',
  ];
}

/// A globally activated package loaded from a directory on disk.
final class PathDartPubGlobalActivateCliExecutionScope
    extends DartPubGlobalActivateCliExecutionScope {
  /// Creates a path pub global scope.
  const PathDartPubGlobalActivateCliExecutionScope({
    required super.name,
    required super.version,
    required this.path,
    required this.relative,
  });

  /// The package directory that contains the snapshot.
  final String path;

  /// Path activation is recorded after the directory is absolute.
  final bool relative;

  @override
  String? get _source => 'path';

  @override
  List<String> get _details => ['path: $path', 'relative: $relative'];
}

/// A pub global activation whose lockfile has no hosted or git source.
final class _OmittedDartPubGlobalActivateCliExecutionScope
    extends DartPubGlobalActivateCliExecutionScope {
  const _OmittedDartPubGlobalActivateCliExecutionScope({
    required super.name,
    required super.version,
  });
}

/// The logged form of [url], or null when it cannot be shown safely.
///
/// HTTP(S) credentials are removed, including a token with no password
/// separator. An HTTP(S) query or fragment is removed too. Other schemes
/// drop credentials only when they contain a password. A value that does
/// not parse is omitted when it contains `://`, and kept otherwise.
String? _loggedUrl(String? url) {
  if (url == null) return null;
  final Uri uri;
  try {
    uri = Uri.parse(url);
  } on FormatException {
    if (url.contains('://')) return null;
    return url;
  }
  final http = uri.scheme == 'http' || uri.scheme == 'https';
  final userInfo = uri.userInfo;
  if (http && (userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment)) {
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: uri.path,
    ).toString();
  }
  if (userInfo.isEmpty) return url;
  if (!userInfo.contains(':')) return url;
  return uri.replace(userInfo: '').toString();
}

/// A process whose start path is not one of the recognized layouts.
final class UnknownCliExecutionScope extends CliExecutionScope {
  /// Creates an unknown scope.
  const UnknownCliExecutionScope();

  @override
  List<String> get logLines => const ['executionScope: unknown'];
}
