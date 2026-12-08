import 'dart:convert';

import 'package:coverde/src/execution_scope/cli_execution_scope.dart';
import 'package:coverde/src/execution_scope/platform_snapshot.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:universal_io/io.dart';
import 'package:yaml/yaml.dart';

// Package and executable names come from the process path, not from a caller.

/// Reads text for the resolver.
abstract interface class ExecutionScopeFiles {
  /// The file text, or null when [path] is missing or unreadable.
  String? read(String path);
}

/// Reads execution-scope files from the file system.
final class IoExecutionScopeFiles implements ExecutionScopeFiles {
  /// Creates a file-system reader.
  const IoExecutionScopeFiles();

  @override
  String? read(String path) {
    try {
      return File(path).readAsStringSync();
    } on FileSystemException {
      return null;
    }
  }
}

final _snapshotFile = RegExp(r'^(.+)\.dart-(.+)\.snapshot$');

/// Classifies [snapshot] by reading the files its paths imply.
///
/// A missing file, invalid YAML or JSON, or a version that does not parse
/// leaves that detail empty. This function does not throw for those cases.
CliExecutionScope resolveCliExecutionScope(
  PlatformSnapshot snapshot, {
  ExecutionScopeFiles files = const IoExecutionScopeFiles(),
}) {
  final script = _locationPath(snapshot.script);
  final resolved = snapshot.resolvedExecutable;

  final global = _pubGlobal(script);
  if (global != null) {
    final launch = _globalLaunch(snapshot.packageConfig, global.root);
    if (launch == null) return const UnknownCliExecutionScope();
    final package = _lockPackage(
      directory: global.root,
      package: global.package,
      marker: null,
      files: files,
    );
    return PubGlobalCliExecutionScope(
      launch: launch,
      source: package.source,
      version: package.version,
    );
  }

  if (_isInstallLauncher(script)) {
    final bundle = _bundle(resolved);
    final launcher = _plainExecutable(p.basename(script));
    if (bundle == null || bundle.executable != launcher) {
      return const UnknownCliExecutionScope();
    }
    final package = _lockPackage(
      directory: bundle.lockDirectory,
      package: bundle.package,
      marker: bundle.marker,
      files: files,
    );
    return DartInstallCliExecutionScope(
      source: package.source,
      version: package.version,
    );
  }

  final remote = _bundle(script);
  if (remote != null) {
    final package = _lockPackage(
      directory: remote.lockDirectory,
      package: remote.package,
      marker: remote.marker,
      files: files,
    );
    return DartRunRemoteCliExecutionScope(
      source: package.source,
      version: package.version,
    );
  }

  final pubBin = _pubBin(script);
  if (pubBin != null) {
    return PubBinSnapshotCliExecutionScope(
      version: _packageConfigVersion(
        packageConfig: snapshot.packageConfig,
        package: pubBin,
        files: files,
      ),
    );
  }

  if (_isDirectScript(script)) {
    final pubspec = _pubspec(p.dirname(p.dirname(script)), files);
    return DirectScriptCliExecutionScope(
      packageName: pubspec.name,
      version: pubspec.version,
    );
  }

  return const UnknownCliExecutionScope();
}

String _locationPath(Uri uri) {
  // A relative file URI has an empty scheme. Its string form keeps escapes.
  if (uri.scheme.isEmpty || uri.scheme == 'file') {
    // A URI string still contains slashes, so it must not be used as a path.
    return _filePath(uri) ?? '';
  }
  return '';
}

String _pathFromLocation(String value) {
  final uri = Uri.tryParse(value);
  if (uri != null && uri.scheme == 'file') {
    return _filePath(uri) ?? value;
  }
  return value;
}

String? _filePath(Uri uri) {
  // A query or fragment has no file path. A host is a UNC path on Windows
  // and has no POSIX path.
  if (uri.hasQuery || uri.hasFragment) return null;
  if (!Platform.isWindows && uri.host.isNotEmpty) return null;
  return uri.toFilePath();
}

List<String> _segments(String filePath) => p.split(p.normalize(filePath));

String _plainExecutable(String file) {
  final lower = file.toLowerCase();
  if (lower.endsWith('.exe') || lower.endsWith('.bat')) {
    return file.substring(0, file.length - 4);
  }
  return file;
}

String? _snapshotExecutable(String file) =>
    _snapshotFile.firstMatch(file)?.group(1);

({String package, String root})? _pubGlobal(String script) {
  final segments = _segments(script);
  if (segments.length < 4 ||
      segments[segments.length - 2] != 'bin' ||
      segments[segments.length - 4] != 'global_packages') {
    return null;
  }
  final executable = _snapshotExecutable(segments.last);
  if (executable == null) return null;
  return (
    package: segments[segments.length - 3],
    root: p.joinAll(segments.sublist(0, segments.length - 2)),
  );
}

PubGlobalLaunch? _globalLaunch(String? packageConfig, String root) {
  if (packageConfig == null) return PubGlobalLaunch.binstub;
  final configPath = p.normalize(_pathFromLocation(packageConfig));
  if (p.isWithin(p.normalize(root), configPath)) {
    return PubGlobalLaunch.globalRun;
  }
  return null;
}

bool _isInstallLauncher(String script) {
  final segments = _segments(script);
  if (segments.length < 3) return false;
  return segments[segments.length - 2] == 'bin' &&
      segments[segments.length - 3] == 'install';
}

enum _Marker { hosted, local, git }

final class _Bundle {
  const _Bundle({
    required this.package,
    required this.executable,
    required this.lockDirectory,
    required this.marker,
  });

  final String package;
  final String executable;
  final String lockDirectory;
  final _Marker marker;
}

_Bundle? _bundle(String filePath) {
  final segments = _segments(filePath);
  if (segments.length < 6 ||
      segments[segments.length - 2] != 'bin' ||
      segments[segments.length - 3] != 'bundle') {
    return null;
  }
  final executable = _plainExecutable(segments.last);
  if (segments[segments.length - 4] == 'local') {
    if (segments[segments.length - 6] != 'app-bundles') return null;
    return _Bundle(
      package: segments[segments.length - 5],
      executable: executable,
      lockDirectory: p.joinAll(segments.sublist(0, segments.length - 3)),
      marker: _Marker.local,
    );
  }
  if (segments.length < 7) return null;
  final kind = segments[segments.length - 5];
  if (kind != 'hosted' && kind != 'git') return null;
  if (segments[segments.length - 7] != 'app-bundles') return null;
  return _Bundle(
    package: segments[segments.length - 6],
    executable: executable,
    lockDirectory: p.joinAll(segments.sublist(0, segments.length - 3)),
    marker: kind == 'hosted' ? _Marker.hosted : _Marker.git,
  );
}

String? _pubBin(String script) {
  final segments = _segments(script);
  if (segments.length < 5 ||
      segments[segments.length - 5] != '.dart_tool' ||
      segments[segments.length - 4] != 'pub' ||
      segments[segments.length - 3] != 'bin' ||
      _snapshotExecutable(segments.last) == null) {
    return null;
  }
  return segments[segments.length - 2];
}

bool _isDirectScript(String script) {
  final segments = _segments(script);
  if (segments.length < 2 || segments[segments.length - 2] != 'bin') {
    return false;
  }
  final lower = segments.last.toLowerCase();
  return lower.endsWith('.dart') ||
      lower.endsWith('.exe') ||
      lower.endsWith('.bat');
}

({PackageSource? source, Version? version}) _lockPackage({
  required String directory,
  required String package,
  required _Marker? marker,
  required ExecutionScopeFiles files,
}) {
  final entry = _directMain(
    _yamlMap(files.read(p.join(directory, 'pubspec.lock'))),
    package,
  );
  if (entry == null) {
    return (source: null, version: _pubspec(directory, files).version);
  }
  final version = _parseVersion(entry['version']);
  final source = _source(entry, version, marker);
  if (source == null) return (source: null, version: version);
  return (source: source, version: null);
}

YamlMap? _directMain(YamlMap? doc, String package) {
  if (doc == null) return null;
  final packages = doc['packages'];
  if (packages is! YamlMap) return null;
  final entry = packages[package];
  if (entry is! YamlMap) return null;
  if (entry['dependency'] != 'direct main') return null;
  return entry;
}

PackageSource? _source(YamlMap entry, Version? version, _Marker? marker) {
  final rawSource = entry['source'];
  if (rawSource is! String || !_agrees(marker, rawSource)) return null;
  final description = entry['description'];
  final details = description is YamlMap ? description : null;
  switch (rawSource) {
    case 'hosted':
      return HostedPackageSource(
        version: version,
        url: _string(details, 'url'),
      );
    case 'git':
      return GitPackageSource(
        version: version,
        url: _string(details, 'url'),
        ref: _string(details, 'ref'),
        resolvedRef: _string(details, 'resolved-ref'),
        path: _string(details, 'path'),
      );
    case 'path':
      return PathPackageSource(
        version: version,
        path: _string(details, 'path'),
      );
    default:
      return null;
  }
}

bool _agrees(_Marker? marker, String source) {
  return switch (marker) {
    null => true,
    _Marker.hosted => source == 'hosted',
    _Marker.local => source == 'path',
    _Marker.git => source == 'git',
  };
}

({String? name, Version? version}) _pubspec(
  String directory,
  ExecutionScopeFiles files,
) {
  final doc = _yamlMap(files.read(p.join(directory, 'pubspec.yaml')));
  if (doc == null) return (name: null, version: null);
  return (name: _string(doc, 'name'), version: _parseVersion(doc['version']));
}

YamlMap? _yamlMap(String? text) {
  if (text == null) return null;
  try {
    final doc = loadYaml(text);
    return doc is YamlMap ? doc : null;
  } on YamlException {
    return null;
  }
}

String? _string(YamlMap? map, String key) {
  if (map == null) return null;
  final value = map[key];
  if (value is! String) return null;
  return value;
}

Version? _parseVersion(Object? value) {
  if (value is! String) return null;
  try {
    return Version.parse(value);
  } on FormatException {
    return null;
  }
}

Version? _packageConfigVersion({
  required String? packageConfig,
  required String package,
  required ExecutionScopeFiles files,
}) {
  if (packageConfig == null) return null;
  final configPath = _pathFromLocation(packageConfig);
  final text = files.read(configPath);
  if (text == null) return null;
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (json is! Map) return null;
  final packages = json['packages'];
  if (packages is! List) return null;
  for (final entry in packages) {
    if (entry is! Map || entry['name'] != package) continue;
    final rootUri = entry['rootUri'];
    if (rootUri is! String) return null;
    final root = _packageRoot(configPath, rootUri);
    if (root == null) return null;
    return _pubspec(root, files).version;
  }
  return null;
}

String? _packageRoot(String configPath, String rootUri) {
  final Uri resolved;
  try {
    resolved = Uri.file(configPath).resolve(rootUri);
  } on FormatException {
    return null;
  }
  if (resolved.scheme.isNotEmpty && resolved.scheme != 'file') return null;
  return _filePath(resolved);
}
