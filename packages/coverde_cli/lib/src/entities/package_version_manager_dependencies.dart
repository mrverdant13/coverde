import 'package:coverde/src/utils/utils.dart';
import 'package:http/http.dart' as http;
import 'package:mason_logger/mason_logger.dart';
import 'package:meta/meta.dart';

/// {@template coverde_cli.package_version_manager_dependencies}
/// Dependencies for a [PackageVersionManager].
/// {@endtemplate}
@immutable
class PackageVersionManagerDependencies {
  /// {@macro coverde_cli.package_version_manager_dependencies}
  const PackageVersionManagerDependencies({
    required this.logger,
    required this.httpClient,
    required this.baseUrl,
    required this.sdkDirectoryPath,
  });

  /// {@template coverde_cli.package_version_manager_dependencies.logger}
  /// The logger to use to log messages.
  /// {@endtemplate}
  final Logger logger;

  /// {@template coverde_cli.package_version_manager_dependencies.http_client}
  /// The HTTP client to use to interact with the Pub API.
  /// {@endtemplate}
  final http.Client httpClient;

  /// {@template coverde_cli.package_version_manager_dependencies.base_url}
  /// The base URL of the configured pub host.
  /// {@endtemplate}
  final String baseUrl;

  /// {@template coverde_cli.package_version_manager_dependencies.sdk_dir}
  /// The host Dart SDK directory, or null when none was found.
  ///
  /// The `version` file in this directory is the SDK the update check uses.
  /// {@endtemplate}
  final String? sdkDirectoryPath;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PackageVersionManagerDependencies &&
        logger == other.logger &&
        httpClient == other.httpClient &&
        baseUrl == other.baseUrl &&
        sdkDirectoryPath == other.sdkDirectoryPath;
  }

  @override
  int get hashCode => Object.hashAll([
    runtimeType,
    logger,
    httpClient,
    baseUrl,
    sdkDirectoryPath,
  ]);
}
