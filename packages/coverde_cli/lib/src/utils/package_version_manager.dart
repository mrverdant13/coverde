import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:coverde/src/entities/entities.dart';
import 'package:http/http.dart' as http;
import 'package:io/ansi.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:meta/meta.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:universal_io/io.dart';
import 'package:yaml/yaml.dart' as yaml;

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

  // Long doc template identifier.
  // ignore: lines_longer_than_80_chars
  /// {@macro coverde_cli.package_version_manager_dependencies.global_lock_file_path}
  @visibleForTesting
  String? get globalLockFilePath => dependencies.globalLockFilePath;

  // Long doc template identifier.
  // ignore: lines_longer_than_80_chars
  /// {@macro coverde_cli.package_version_manager_dependencies.current_package_name}
  @visibleForTesting
  String get currentPackageName => dependencies.currentPackageName;

  // Long doc template identifier.
  // ignore: lines_longer_than_80_chars
  /// {@macro coverde_cli.package_version_manager_dependencies.current_package_version}
  @visibleForTesting
  String get currentPackageVersion => dependencies.currentPackageVersion;

  /// {@macro coverde_cli.package_version_manager_dependencies.base_url}
  @visibleForTesting
  String get baseUrl => dependencies.baseUrl;

  /// {@macro coverde_cli.package_version_manager_dependencies.raw_dart_version}
  @visibleForTesting
  String get rawDartVersion => dependencies.rawDartVersion;

  /// Get the global versioning info of the running package.
  ///
  /// Throws [StateError] if [globalLockFilePath] is `null`, or
  /// [CoverdeGetGlobalPackageInstallationInfoFailure] if a failure occurs.
  @visibleForTesting
  Future<PackageVersioningInfo> getGlobalPackageInstallationInfo() async {
    final lockFilePath = globalLockFilePath;
    if (lockFilePath == null) {
      throw StateError(
        'Cannot retrieve global package installation info without a '
        'globalLockFilePath.',
      );
    }
    final lockFile = File(lockFilePath);
    if (!FileSystemEntity.isFileSync(lockFilePath)) {
      throw AbsentGlobalLockFileForGlobalInstallationFailure(
        lockFile: lockFile,
      );
    }
    final String lockFileContent;
    try {
      lockFileContent = await lockFile.readAsString();
    } on FileSystemException catch (exception, stackTrace) {
      Error.throwWithStackTrace(
        UnreadableGlobalLockFileForGlobalInstallationFailure(
          lockFile: lockFile,
          fileSystemException: exception,
        ),
        stackTrace,
      );
    }
    final dynamic rawLockFileYaml;
    try {
      rawLockFileYaml = yaml.loadYaml(lockFileContent);
    } on yaml.YamlException catch (exception, stackTrace) {
      Error.throwWithStackTrace(
        InvalidGlobalLockFileYamlForGlobalInstallationFailure(
          lockFile: lockFile,
          yamlException: exception,
        ),
        stackTrace,
      );
    }
    if (rawLockFileYaml is! yaml.YamlMap) {
      throw InvalidGlobalLockMemberTypeForGlobalInstallationFailure(
        lockFile: lockFile,
        key: null,
        value: rawLockFileYaml,
        expectedType: yaml.YamlMap,
      );
    }
    final rawPackages = rawLockFileYaml['packages'];
    if (rawPackages is! yaml.YamlMap) {
      throw InvalidGlobalLockMemberTypeForGlobalInstallationFailure(
        lockFile: lockFile,
        key: 'packages',
        expectedType: yaml.YamlMap,
        value: rawPackages,
      );
    }
    late final yaml.YamlMap? rawDirectMainHostedPackage;
    try {
      final rawPackagesYamls = rawPackages.values.cast<yaml.YamlMap>();
      rawDirectMainHostedPackage = rawPackagesYamls.firstWhereOrNull(
        (rawPackage) =>
            rawPackage['dependency'] == 'direct main' &&
            rawPackage['source'] == 'hosted',
      );
    } on Object catch (_, stackTrace) {
      Error.throwWithStackTrace(
        InvalidGlobalLockMemberTypeForGlobalInstallationFailure(
          lockFile: lockFile,
          key: 'packages(values)',
          expectedType: Iterable<yaml.YamlMap>,
          value: rawPackages,
        ),
        stackTrace,
      );
    }
    if (rawDirectMainHostedPackage == null) {
      throw NoDirectMainHostedPackageForGlobalInstallationFailure(
        lockFile: lockFile,
      );
    }
    final rawPackageDescription = rawDirectMainHostedPackage['description'];
    if (rawPackageDescription is! yaml.YamlMap) {
      throw InvalidGlobalLockMemberTypeForGlobalInstallationFailure(
        lockFile: lockFile,
        key: [
          'packages',
          '["dependency"="direct main", "source"="hosted"]',
          'description',
        ].join('.'),
        expectedType: yaml.YamlMap,
        value: rawPackageDescription,
      );
    }
    final packageName = rawPackageDescription['name'];
    if (packageName is! String) {
      throw InvalidGlobalLockMemberTypeForGlobalInstallationFailure(
        lockFile: lockFile,
        key: [
          'packages',
          '["dependency"="direct main", "source"="hosted"]',
          'description',
          'name',
        ].join('.'),
        expectedType: String,
        value: packageName,
      );
    }
    final packageHostUrl = rawPackageDescription['url'];
    if (packageHostUrl is! String) {
      throw InvalidGlobalLockMemberTypeForGlobalInstallationFailure(
        lockFile: lockFile,
        key: [
          'packages',
          '["dependency"="direct main", "source"="hosted"]',
          'description',
          'url',
        ].join('.'),
        expectedType: String,
        value: packageHostUrl,
      );
    }
    if (Uri.tryParse(packageHostUrl) != Uri.tryParse(baseUrl)) {
      throw InvalidGlobalLockMemberValueForGlobalInstallationFailure(
        lockFile: lockFile,
        key: [
          'packages',
          '["dependency"="direct main", "source"="hosted"]',
          'description',
          'url',
        ].join('.'),
        value: packageHostUrl,
        hint: 'equal to $baseUrl',
      );
    }
    final rawPackageVersion = rawDirectMainHostedPackage['version'];
    if (rawPackageVersion is! String) {
      throw InvalidGlobalLockMemberTypeForGlobalInstallationFailure(
        lockFile: lockFile,
        key: [
          'packages',
          '["dependency"="direct main", "source"="hosted"]',
          'version',
        ].join('.'),
        expectedType: String,
        value: rawPackageVersion,
      );
    }
    late final Version packageVersion;
    try {
      packageVersion = Version.parse(rawPackageVersion);
    } on Object catch (_, stackTrace) {
      Error.throwWithStackTrace(
        InvalidGlobalLockMemberValueForGlobalInstallationFailure(
          lockFile: lockFile,
          key: [
            'packages',
            '["dependency"="direct main", "source"="hosted"]',
            'version',
          ].join('.'),
          value: rawPackageVersion,
          hint: 'a valid SemVer string',
        ),
        stackTrace,
      );
    }
    final rawSdks = rawLockFileYaml['sdks'];
    if (rawSdks is! yaml.YamlMap) {
      throw InvalidGlobalLockMemberTypeForGlobalInstallationFailure(
        lockFile: lockFile,
        key: 'sdks',
        expectedType: yaml.YamlMap,
        value: rawSdks,
      );
    }
    final rawDartVersionConstraint = rawSdks['dart'];
    if (rawDartVersionConstraint is! String) {
      throw InvalidGlobalLockMemberTypeForGlobalInstallationFailure(
        lockFile: lockFile,
        key: 'sdks.dart',
        expectedType: String,
        value: rawDartVersionConstraint,
      );
    }
    late final VersionConstraint dartVersionConstraint;
    try {
      dartVersionConstraint = VersionConstraint.parse(rawDartVersionConstraint);
    } on Object catch (_, stackTrace) {
      Error.throwWithStackTrace(
        InvalidGlobalLockMemberValueForGlobalInstallationFailure(
          lockFile: lockFile,
          key: 'sdks.dart',
          value: rawDartVersionConstraint,
          hint: 'a valid SemVer constraint string',
        ),
        stackTrace,
      );
    }
    return PackageVersioningInfo(
      packageName: packageName,
      packageVersion: packageVersion,
      dartVersionConstraint: dartVersionConstraint,
    );
  }

  /// Get the [PackageVersioningInfo]s of a remote package.
  ///
  /// Throws [CoverdeGetRemotePackageVersioningInfosFailure] if a failure
  @visibleForTesting
  Future<Iterable<PackageVersioningInfo>> getRemotePackageVersioningInfos(
    String packageName,
  ) async {
    late final http.Response packageInfoResponse;
    try {
      final packageInfoUri = Uri.parse('$baseUrl/api/packages/$packageName');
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

    PackageVersioningInfo parsePackageVersioningInfo(
      int index,
      dynamic rawVersionInfo,
    ) {
      if (rawVersionInfo is! Map<String, dynamic>) {
        throw InvalidRemotePackageVersioningInfoMemberTypeFailure(
          key: ['versions', '[$index]'].join('.'),
          expectedType: Map<String, dynamic>,
          value: rawVersionInfo,
        );
      }
      final rawVersion = rawVersionInfo['version'];
      if (rawVersion is! String) {
        throw InvalidRemotePackageVersioningInfoMemberTypeFailure(
          key: ['versions', '[$index]', 'version'].join('.'),
          expectedType: String,
          value: rawVersion,
        );
      }
      late final Version version;
      try {
        version = Version.parse(rawVersion);
      } on Object catch (_, stackTrace) {
        Error.throwWithStackTrace(
          InvalidRemotePackageVersioningInfoMemberValueFailure(
            key: ['versions', '[$index]', 'version'].join('.'),
            value: rawVersion,
            hint: 'a valid SemVer string',
          ),
          stackTrace,
        );
      }
      final rawPubspec = rawVersionInfo['pubspec'];
      if (rawPubspec is! Map<String, dynamic>) {
        throw InvalidRemotePackageVersioningInfoMemberTypeFailure(
          key: ['versions', '[$index]', 'pubspec'].join('.'),
          expectedType: Map<String, dynamic>,
          value: rawPubspec,
        );
      }
      final rawEnvironment = rawPubspec['environment'];
      if (rawEnvironment is! Map<String, dynamic>) {
        throw InvalidRemotePackageVersioningInfoMemberTypeFailure(
          key: ['versions', '[$index]', 'pubspec', 'environment'].join('.'),
          expectedType: Map<String, dynamic>,
          value: rawEnvironment,
        );
      }
      final rawDartVersionConstraint = rawEnvironment['sdk'];
      if (rawDartVersionConstraint is! String) {
        throw InvalidRemotePackageVersioningInfoMemberTypeFailure(
          key: [
            'versions',
            '[$index]',
            'pubspec',
            'environment',
            'sdk',
          ].join('.'),
          expectedType: String,
          value: rawDartVersionConstraint,
        );
      }
      late final VersionConstraint dartVersionConstraint;
      try {
        dartVersionConstraint = VersionConstraint.parse(
          rawDartVersionConstraint,
        );
      } on Object catch (_, stackTrace) {
        Error.throwWithStackTrace(
          InvalidRemotePackageVersioningInfoMemberValueFailure(
            key: [
              'versions',
              '[$index]',
              'pubspec',
              'environment',
              'sdk',
            ].join('.'),
            value: rawDartVersionConstraint,
            hint: 'a valid SemVer constraint string',
          ),
          stackTrace,
        );
      }
      return PackageVersioningInfo(
        packageName: packageName,
        packageVersion: version,
        dartVersionConstraint: dartVersionConstraint,
      );
    }

    return rawVersions.reversed.mapIndexed(parsePackageVersioningInfo);
  }

  /// Prompts the user to update the package, if possible.
  Future<void> promptUpdate() async {
    Progress? globalPackageInstallationInfoRetrievalProgress;
    Progress? remotePackageVersioningInfosRetrievalProgress;
    try {
      final String packageName;
      final Version currentPackageVersion;
      if (globalLockFilePath != null) {
        const globalPackageInstallationInfoRetrievalMessage =
            'Reviewing global package installation info...';
        globalPackageInstallationInfoRetrievalProgress = logger.progress(
          globalPackageInstallationInfoRetrievalMessage,
        );
        final currentPackageInstallationInfo =
            await getGlobalPackageInstallationInfo();
        globalPackageInstallationInfoRetrievalProgress.cancel();
        currentPackageVersion = currentPackageInstallationInfo.packageVersion;
        packageName = currentPackageInstallationInfo.packageName;
        logger.detail(
          'Global package installation info found:     '
          '$packageName @ $currentPackageVersion',
        );
      } else {
        packageName = currentPackageName;
        currentPackageVersion = Version.parse(this.currentPackageVersion);
        logger.detail(
          'Embedded package info found: '
          '$packageName @ $currentPackageVersion',
        );
      }

      const remotePackageVersioningInfosRetrievalMessage =
          'Reviewing remote package versioning infos...';
      remotePackageVersioningInfosRetrievalProgress = logger.progress(
        remotePackageVersioningInfosRetrievalMessage,
      );
      final remotePackageVersioningInfos =
          await getRemotePackageVersioningInfos(packageName);
      remotePackageVersioningInfosRetrievalProgress.cancel();

      final dartVersion = Version.parse(rawDartVersion.split(' ').first);
      final latestCompatiblePackageVersioningInfo = remotePackageVersioningInfos
          .takeWhile((remotePackageVersioningInfo) {
            final remotePackageVersion =
                remotePackageVersioningInfo.packageVersion;
            if (!remotePackageVersion.isPreRelease &&
                currentPackageVersion.isPreRelease) {
              return false;
            }
            return remotePackageVersion > currentPackageVersion;
          })
          .firstWhereOrNull((remotePackageVersioningInfo) {
            final isDartVersionConstraintAllowed = remotePackageVersioningInfo
                .dartVersionConstraint
                .allows(dartVersion);
            return isDartVersionConstraintAllowed;
          });
      if (latestCompatiblePackageVersioningInfo == null) {
        logger.warn(
          'No newer compatible version of `$packageName` is available.',
        );
        return;
      }
      final latestVersion =
          latestCompatiblePackageVersioningInfo.packageVersion;
      logger
        ..detail(
          'A newer compatible version is available: '
          '$packageName @ $latestVersion',
        )
        ..detail(
          '''Dart SDK constraint: ${latestCompatiblePackageVersioningInfo.dartVersionConstraint}''',
        );
      final unstyledUpdateMessage =
          'A new version of `$packageName` is available!';
      final styledUpdateMessage = lightYellow.wrap(unstyledUpdateMessage)!;
      final styledVersionsMessage = '''
${lightGray.wrap(currentPackageVersion.toString())} \u2192 ${lightGreen.wrap(latestVersion.toString())}''';
      final unstyledVersionsMessage = '''
$currentPackageVersion \u2192 $latestVersion''';

      final unstyledCommand = globalLockFilePath != null
          ? 'dart pub global activate $packageName $latestVersion'
          : 'dart install $packageName@$latestVersion';
      final styledCommand = wrapWith(unstyledCommand, [lightCyan, styleBold])!;
      String buildCommandMessage(String command) => 'Run $command to update.';
      final styledCommandMessage = buildCommandMessage(styledCommand);
      final unstyledCommandMessage = buildCommandMessage(unstyledCommand);

      // Calculate padding for version display to center it in the box
      final boxLength =
          [unstyledUpdateMessage.length, unstyledCommandMessage.length].max + 4;

      String addPadding(String unstyled, String styled) {
        final totalPadding = boxLength - unstyled.length;
        final leftPadding = totalPadding ~/ 2;
        final rightPadding = totalPadding - leftPadding;
        return ' ' * leftPadding + styled + ' ' * rightPadding;
      }

      final messageBuffer = StringBuffer()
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
        ..writeln('┗${'━' * boxLength}┛');
      logger.write(messageBuffer.toString());
    } on Object catch (e) {
      var errorLogged = false;
      globalPackageInstallationInfoRetrievalProgress?.cancel();
      remotePackageVersioningInfosRetrievalProgress?.cancel();
      if (e is CoverdeGetGlobalPackageInstallationInfoFailure) {
        logger.logGlobalPackageInstallationInfoRetrievalFailure(e);
        errorLogged = true;
      }
      if (e is CoverdeGetRemotePackageVersioningInfosFailure) {
        logger.logRemotePackageVersioningInfosRetrievalFailure(e);
        errorLogged = true;
      }
      if (!errorLogged) {
        logger.alert('Unexpected error while prompting update.\n$e');
      }
      logger.alert('Failed to prompt update');
    }
  }
}

/// Extension for logging [PackageVersionManager] failures.
extension PackageVersionManagerLogger on Logger {
  /// Log a [CoverdeGetGlobalPackageInstallationInfoFailure].
  void logGlobalPackageInstallationInfoRetrievalFailure(
    CoverdeGetGlobalPackageInstallationInfoFailure failure,
  ) {
    switch (failure) {
      case AbsentGlobalLockFileForGlobalInstallationFailure(:final lockFile):
        warn(
          'Absent global lock file (`${lockFile.path}`). '
          'It is likely `dart pub global activate` '
          'was not used to install the package.',
        );
      case UnreadableGlobalLockFileForGlobalInstallationFailure(
        :final lockFile,
        :final fileSystemException,
      ):
        warn(
          [
            'Unreadable global lock file (`${lockFile.path}`).',
            fileSystemException.message,
            if (fileSystemException.osError case final osError?)
              osError.message,
          ].join('\n'),
        );
      case final InvalidGlobalLockFileContentForGlobalInstallationFailure
      failure:
        final details = switch (failure) {
          InvalidGlobalLockFileYamlForGlobalInstallationFailure(
            :final yamlException,
          ) =>
            'Invalid global lock file YAML. ${yamlException.message}',
          InvalidGlobalLockMemberTypeForGlobalInstallationFailure(
            :final key,
            :final value,
            :final expectedType,
          ) =>
            'The `$key` member is '
                'expected to be a `$expectedType`. '
                'Actual value: `$value`.',
          InvalidGlobalLockMemberValueForGlobalInstallationFailure(
            :final key,
            :final value,
            :final hint,
          ) =>
            'The `$key` member value is '
                '${hint != null ? 'expected to be $hint' : 'invalid'}'
                '. '
                'Actual value: `$value`.',
          NoDirectMainHostedPackageForGlobalInstallationFailure() =>
            'No direct main hosted package found.',
        };
        err('Invalid global lock file content. $details');
    }
  }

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
