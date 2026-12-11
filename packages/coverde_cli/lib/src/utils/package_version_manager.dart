import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:coverde/src/entities/entities.dart';
import 'package:coverde/src/execution_scope/cli_execution_scope.dart';
import 'package:http/http.dart' as http;
import 'package:io/ansi.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:universal_io/io.dart';

/// {@template coverde_cli.package_version_manager}
/// A manager for checking and updating the version of a package.
/// {@endtemplate}
class PackageVersionManager {
  /// {@macro coverde_cli.package_version_manager}
  const PackageVersionManager({required this.dependencies});

  /// The internal dependencies.
  final PackageVersionManagerDependencies dependencies;

  /// {@macro coverde_cli.package_version_manager_dependencies.logger}
  @visibleForTesting
  Logger get logger => dependencies.logger;

  /// {@macro coverde_cli.package_version_manager_dependencies.http_client}
  @visibleForTesting
  http.Client get httpClient => dependencies.httpClient;

  /// {@macro coverde_cli.package_version_manager_dependencies.base_url}
  @visibleForTesting
  String get baseUrl => dependencies.baseUrl;

  /// {@macro coverde_cli.package_version_manager_dependencies.sdk_dir}
  @visibleForTesting
  String? get sdkDirectoryPath => dependencies.sdkDirectoryPath;

  /// Get the [PackageVersioningInfo]s of a remote package.
  ///
  /// [hostedOrigin] is the package server. The configured [baseUrl] is used
  /// when it is omitted.
  ///
  /// An unusable or retracted release is left out of the result. Throws
  /// [CoverdeGetRemotePackageVersioningInfosFailure] when the document itself
  /// cannot be read.
  @visibleForTesting
  Future<Iterable<PackageVersioningInfo>> getRemotePackageVersioningInfos(
    String packageName, {
    String? hostedOrigin,
  }) async {
    late final http.Response packageInfoResponse;
    try {
      final packageInfoUri = Uri.parse(
        '${hostedOrigin ?? baseUrl}/api/packages/$packageName',
      );
      packageInfoResponse = await httpClient
          .get(packageInfoUri)
          .timeout(const Duration(seconds: 5));
    } on Object catch (_, stackTrace) {
      Error.throwWithStackTrace(
        const UnexpectedRemotePackageVersioningInfosRetrievalFailure(),
        stackTrace,
      );
    }
    if (packageInfoResponse.statusCode != HttpStatus.ok) {
      throw const UnexpectedRemotePackageVersioningInfosRetrievalFailure();
    }
    late final dynamic rawPackageInfoResponse;
    try {
      rawPackageInfoResponse = jsonDecode(packageInfoResponse.body);
    } on Object catch (_, stackTrace) {
      Error.throwWithStackTrace(
        InvalidRemotePackageVersioningInfoMemberValueFailure(
          key: null,
          value: packageInfoResponse.body,
          hint: 'a valid JSON string',
        ),
        stackTrace,
      );
    }
    if (rawPackageInfoResponse is! Map<String, dynamic>) {
      throw InvalidRemotePackageVersioningInfoMemberTypeFailure(
        key: null,
        expectedType: Map<String, dynamic>,
        value: rawPackageInfoResponse,
      );
    }
    final rawVersions = rawPackageInfoResponse['versions'];
    if (rawVersions is! List) {
      throw InvalidRemotePackageVersioningInfoMemberTypeFailure(
        key: 'versions',
        expectedType: List,
        value: rawVersions,
      );
    }

    return [
      for (final rawVersion in rawVersions.reversed)
        ?_usableRelease(packageName, rawVersion),
    ];
  }

  /// Prompts for an update when [scope] is a hosted install that can take one.
  Future<void> promptUpdate(CliExecutionScope scope) async {
    final hosted = _hostedInstall(scope);
    if (hosted == null) {
      logger.detail(_skippedScopeMessage(scope));
      return;
    }
    final name = hosted.name;
    if (name == null) {
      logger.detail('The package name is missing.');
      return;
    }
    final current = hosted.version;
    if (current == null) {
      logger.detail('The package version is missing.');
      return;
    }
    final origin = _hostedOrigin(hosted.url);
    if (origin == null) {
      logger.detail('The hosted URL cannot be used.');
      return;
    }
    final sdk = _hostSdk();
    if (sdk == null) {
      logger.detail('The Dart SDK version could not be resolved.');
      return;
    }
    logger
      ..detail('Dart SDK ${sdk.version} at ${sdk.directory}.')
      ..detail('Installed $name $current from $origin.');

    Progress? remoteProgress;
    try {
      const remoteMessage = 'Reviewing package versions...';
      remoteProgress = logger.progress(remoteMessage);
      final remoteInfos = await getRemotePackageVersioningInfos(
        name,
        hostedOrigin: origin,
      );
      remoteProgress.cancel();
      final latest = _latestCompatible(
        candidates: remoteInfos,
        current: current,
        sdk: sdk.version,
      );
      if (latest == null) {
        logger.warn('No newer compatible version of `$name` is available.');
        return;
      }
      final latestVersion = latest.packageVersion;
      logger
        ..detail(
          'A newer compatible version is available: '
          '$name @ $latestVersion',
        )
        ..detail('Dart SDK constraint: ${latest.dartVersionConstraint}');
      final command = _updateCommand(
        dartInstall: hosted.dartInstall,
        customHost: origin != _hostedOrigin(baseUrl),
        origin: origin,
        name: name,
        version: latestVersion,
        sdk: sdk.version,
      );
      logger.write(
        _updateBox(
          packageName: name,
          current: current,
          latest: latestVersion,
          command: command,
        ),
      );
    } on Object catch (e) {
      remoteProgress?.cancel();
      if (e is CoverdeGetRemotePackageVersioningInfosFailure) {
        logger.logRemotePackageVersioningInfosRetrievalFailure(e);
      } else {
        logger.alert('Unexpected error while prompting update.\n$e');
      }
      logger.alert('Failed to prompt update');
    }
  }

  ({Version version, String directory})? _hostSdk() {
    final directory = sdkDirectoryPath;
    if (directory == null || directory.isEmpty) return null;
    final versionPath = p.join(directory, 'version');
    final String raw;
    try {
      // A named pipe reports as existing, and reading it waits for a writer.
      if (FileSystemEntity.typeSync(versionPath) != FileSystemEntityType.file) {
        return null;
      }
      raw = File(versionPath).readAsStringSync();
    } on FileSystemException {
      return null;
    }
    try {
      return (version: Version.parse(raw.trim()), directory: directory);
    } on FormatException {
      return null;
    }
  }
}

PackageVersioningInfo? _usableRelease(
  String packageName,
  dynamic rawVersionInfo,
) {
  if (rawVersionInfo is! Map) return null;
  if (rawVersionInfo.containsKey('retracted')) {
    final retracted = rawVersionInfo['retracted'];
    if (retracted is! bool || retracted) return null;
  }
  final rawVersion = rawVersionInfo['version'];
  if (rawVersion is! String) return null;
  final Version version;
  try {
    version = Version.parse(rawVersion);
  } on FormatException {
    return null;
  }
  final rawPubspec = rawVersionInfo['pubspec'];
  if (rawPubspec is! Map) return null;
  final rawEnvironment = rawPubspec['environment'];
  if (rawEnvironment is! Map) return null;
  final rawSdk = rawEnvironment['sdk'];
  if (rawSdk is! String) return null;
  final VersionConstraint dartVersionConstraint;
  try {
    dartVersionConstraint = VersionConstraint.parse(rawSdk);
  } on FormatException {
    return null;
  }
  return PackageVersioningInfo(
    packageName: packageName,
    packageVersion: version,
    dartVersionConstraint: dartVersionConstraint,
  );
}

final class _HostedInstall {
  const _HostedInstall({
    required this.dartInstall,
    required this.name,
    required this.version,
    required this.url,
  });

  final bool dartInstall;
  final String? name;
  final Version? version;
  final String? url;
}

_HostedInstall? _hostedInstall(CliExecutionScope scope) {
  return switch (scope) {
    HostedDartInstallCliExecutionScope(
      :final name,
      :final version,
      :final url,
    ) =>
      _HostedInstall(dartInstall: true, name: name, version: version, url: url),
    HostedDartPubGlobalActivateCliExecutionScope(
      :final name,
      :final version,
      :final url,
    ) =>
      _HostedInstall(
        dartInstall: false,
        name: name,
        version: version,
        url: url,
      ),
    _ => null,
  };
}

(String, String?) _scopeLabel(CliExecutionScope scope) {
  return switch (scope) {
    HostedDartInstallCliExecutionScope() => ('dart-install', 'hosted'),
    GitDartInstallCliExecutionScope() => ('dart-install', 'git'),
    LocalDartInstallCliExecutionScope() => ('dart-install', 'local'),
    DartInstallCliExecutionScope() => ('dart-install', null),
    HostedDartPubGlobalActivateCliExecutionScope() => (
      'dart-pub-global-activate',
      'hosted',
    ),
    GitDartPubGlobalActivateCliExecutionScope() => (
      'dart-pub-global-activate',
      'git',
    ),
    PathDartPubGlobalActivateCliExecutionScope() => (
      'dart-pub-global-activate',
      'path',
    ),
    DartPubGlobalActivateCliExecutionScope() => (
      'dart-pub-global-activate',
      null,
    ),
    UnknownCliExecutionScope() => ('unknown', null),
  };
}

String _skippedScopeMessage(CliExecutionScope scope) {
  final (label, source) = _scopeLabel(scope);
  if (source == null) {
    return 'No update check for execution scope $label.';
  }
  return 'No update check for execution scope $label. source: $source.';
}

/// The `scheme://host` form of [raw], or null when it cannot be installed from.
String? _hostedOrigin(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || !uri.hasScheme) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  if (uri.userInfo.isNotEmpty || uri.host.isEmpty) return null;
  if (uri.path.isNotEmpty && uri.path != '/') return null;
  final defaultPort = uri.scheme == 'https' ? 443 : 80;
  final port = uri.hasPort && uri.port != defaultPort ? ':${uri.port}' : '';
  final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
  return '${uri.scheme}://$host$port';
}

PackageVersioningInfo? _latestCompatible({
  required Iterable<PackageVersioningInfo> candidates,
  required Version current,
  required Version sdk,
}) {
  PackageVersioningInfo? best;
  for (final candidate in candidates) {
    final version = candidate.packageVersion;
    if (!current.isPreRelease && version.isPreRelease) continue;
    if (version.compareTo(current) <= 0) continue;
    if (!candidate.dartVersionConstraint.allows(sdk)) continue;
    if (best == null || version.compareTo(best.packageVersion) > 0) {
      best = candidate;
    }
  }
  return best;
}

String _updateCommand({
  required bool dartInstall,
  required bool customHost,
  required String origin,
  required String name,
  required Version version,
  required Version sdk,
}) {
  final latest = version.toString();
  if (!dartInstall) {
    if (!customHost) return 'dart pub global activate $name $latest';
    return 'dart pub global activate --hosted-url $origin $name $latest';
  }
  final atLeast312 = sdk.compareTo(Version(3, 12, 0)) >= 0;
  if (atLeast312) {
    if (!customHost) return 'dart install "$name@$latest"';
    return 'dart install "$name@{hosted: $origin, version: $latest}"';
  }
  if (!customHost) return 'dart install $name $latest';
  return 'dart install --hosted-url $origin $name $latest';
}

String _updateBox({
  required String packageName,
  required Version current,
  required Version latest,
  required String command,
}) {
  final unstyledUpdateMessage = 'A new version of `$packageName` is available!';
  final styledUpdateMessage = lightYellow.wrap(unstyledUpdateMessage)!;
  final styledVersionsMessage =
      '${lightGray.wrap(current.toString())} \u2192 '
      '${lightGreen.wrap(latest.toString())}';
  final unstyledVersionsMessage = '$current \u2192 $latest';
  final styledCommand = wrapWith(command, [lightCyan, styleBold])!;
  String buildCommandMessage(String value) => 'Run $value to update.';
  final styledCommandMessage = buildCommandMessage(styledCommand);
  final unstyledCommandMessage = buildCommandMessage(command);
  final boxLength =
      [
        unstyledUpdateMessage.length,
        unstyledVersionsMessage.length,
        unstyledCommandMessage.length,
      ].max +
      4;

  String addPadding(String unstyled, String styled) {
    final totalPadding = boxLength - unstyled.length;
    final leftPadding = totalPadding ~/ 2;
    final rightPadding = totalPadding - leftPadding;
    return ' ' * leftPadding + styled + ' ' * rightPadding;
  }

  return (StringBuffer()
        ..writeln('┏${'━' * boxLength}┓')
        ..writeln('┃${' ' * boxLength}┃')
        ..writeln('┃${addPadding(unstyledUpdateMessage, styledUpdateMessage)}┃')
        ..writeln(
          '┃${addPadding(unstyledVersionsMessage, styledVersionsMessage)}┃',
        )
        ..writeln(
          '┃${addPadding(unstyledCommandMessage, styledCommandMessage)}┃',
        )
        ..writeln('┃${' ' * boxLength}┃')
        ..writeln('┗${'━' * boxLength}┛'))
      .toString();
}

/// Extension for logging [PackageVersionManager] failures.
extension PackageVersionManagerLogger on Logger {
  /// Log a [CoverdeGetRemotePackageVersioningInfosFailure].
  void logRemotePackageVersioningInfosRetrievalFailure(
    CoverdeGetRemotePackageVersioningInfosFailure failure,
  ) {
    switch (failure) {
      case UnexpectedRemotePackageVersioningInfosRetrievalFailure():
        err('Unexpected remote package versioning infos retrieval failure.');
      case final InvalidRemotePackageVersioningInfoFailure failure:
        final details = switch (failure) {
          InvalidRemotePackageVersioningInfoMemberTypeFailure(
            :final key,
            :final value,
            :final expectedType,
          ) =>
            'The `$key` member is '
                'expected to be a `$expectedType`. '
                'Actual value: `$value`.',
          InvalidRemotePackageVersioningInfoMemberValueFailure(
            :final key,
            :final value,
            :final hint,
          ) =>
            'The `$key` member value is '
                '${hint != null ? 'expected to be $hint' : 'invalid'}'
                '. '
                'Actual value: `$value`.',
        };
        err('Invalid remote package versioning info. $details');
    }
  }
}
