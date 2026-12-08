import 'package:pub_semver/pub_semver.dart';

/// How this process was started.
sealed class CliExecutionScope {
  const CliExecutionScope();

  /// Verbose lines for this scope. Null details are omitted.
  List<String> get logLines;
}

/// Started from a `dart install` executable.
final class DartInstallCliExecutionScope extends CliExecutionScope {
  /// Creates a dart install scope.
  const DartInstallCliExecutionScope({
    required this.source,
    required this.name,
    required this.version,
    required this.url,
    required this.ref,
    required this.resolvedRef,
    required this.path,
    required this.relative,
  });

  /// `hosted`, `git`, or `local`. Null when the lockfile source disagrees.
  final String? source;

  /// The package name.
  final String? name;

  /// The package version, when it parses.
  final Version? version;

  /// The hosted or git URL.
  final String? url;

  /// The requested git ref.
  final String? ref;

  /// The commit the lockfile resolved.
  final String? resolvedRef;

  /// The git subdirectory, or the local package directory.
  final String? path;

  /// Whether the lockfile recorded a relative path.
  final bool? relative;

  @override
  List<String> get logLines => [
    'executionScope: dart-install',
    if (source != null) 'source: $source',
    if (name != null) 'name: $name',
    if (version != null) 'version: $version',
    ...switch (source) {
      'hosted' => [if (_loggedUrl(url) case final logged?) 'url: $logged'],
      'git' => [
        if (path != null) 'path: $path',
        if (ref != null) 'ref: $ref',
        if (resolvedRef != null) 'resolved-ref: $resolvedRef',
        if (_loggedUrl(url) case final logged?) 'url: $logged',
      ],
      'local' => [
        if (path != null) 'path: $path',
        if (relative != null) 'relative: $relative',
      ],
      _ => const <String>[],
    },
  ];
}

/// The logged form of [url], or null when it cannot be shown safely.
///
/// HTTP(S) credentials are removed, including a token with no password
/// separator. Other schemes drop credentials only when they contain a
/// password. A value that does not parse is omitted when it contains `://`,
/// and kept otherwise.
String? _loggedUrl(String? url) {
  if (url == null) return null;
  final Uri uri;
  try {
    uri = Uri.parse(url);
  } on FormatException {
    if (url.contains('://')) return null;
    return url;
  }
  final userInfo = uri.userInfo;
  if (userInfo.isEmpty) return url;
  final http = uri.scheme == 'http' || uri.scheme == 'https';
  if (!http && !userInfo.contains(':')) return url;
  return uri.replace(userInfo: '').toString();
}

/// A process whose start path is not one of the recognized layouts.
final class UnknownCliExecutionScope extends CliExecutionScope {
  /// Creates an unknown scope.
  const UnknownCliExecutionScope();

  @override
  List<String> get logLines => const ['executionScope: unknown'];
}
