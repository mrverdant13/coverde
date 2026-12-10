import 'package:coverde/src/execution_scope/cli_execution_scope.dart';
import 'package:coverde/src/execution_scope/platform_snapshot.dart';
import 'package:dart_data_home/dart_data_home.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:universal_io/io.dart';
import 'package:yaml/yaml.dart';

/// Reads files for [resolveCliExecutionScope].
abstract interface class ExecutionScopeFiles {
  /// The contents of [path], or null when it cannot be read.
  String? read(String path);
}

/// Reads files from the local file system.
final class IoExecutionScopeFiles implements ExecutionScopeFiles {
  /// Creates a file-system reader.
  const IoExecutionScopeFiles();

  @override
  String? read(String path) {
    try {
      // `stat` classifies a named pipe without opening it. Opening a pipe
      // that has no writer blocks, which would stall the command.
      final type = FileSystemEntity.typeSync(path);
      if (type != FileSystemEntityType.file) return null;
      return File(path).readAsStringSync();
    } on FileSystemException {
      return null;
    }
  }
}

/// The execution scope of [snapshot].
///
/// A `dart install` executable is [PlatformSnapshot.resolvedExecutable] inside
/// the real app bundle. A `dart pub global activate` snapshot is
/// [PlatformSnapshot.script], or one [PlatformSnapshot.executableArguments]
/// entry when the script is not that file, inside the real pub cache.
/// [environment] supplies `DART_DATA_HOME` and `PUB_CACHE`. A lock the
/// corresponding list command would reject resolves as unknown.
///
/// [windows] selects the Windows default pub cache. Tests set it so both
/// default roots run on every platform. Callers omit it.
CliExecutionScope resolveCliExecutionScope(
  PlatformSnapshot snapshot, {
  ExecutionScopeFiles files = const IoExecutionScopeFiles(),
  Map<String, String>? environment,
  @visibleForTesting bool? windows,
}) {
  final resolved = environment ?? Platform.environment;
  final bundle = _bundleUnderRoot(snapshot.resolvedExecutable, resolved);
  if (bundle != null) return _fromBundle(bundle, files);
  final global = _pubGlobal(
    snapshot,
    resolved,
    windows: windows ?? Platform.isWindows,
  );
  if (global == null) return const UnknownCliExecutionScope();
  return _fromPubGlobal(global, files);
}

/// `getDartDataHome('install')`, or null when that root cannot be computed.
String? _installRoot(Map<String, String> environment) {
  try {
    return getDartDataHome('install', environment: environment);
  } on Object {
    return null;
  }
}

/// Pub's default cache directory, including a set but empty `PUB_CACHE`.
String? _pubCacheRoot(
  Map<String, String> environment, {
  required bool windows,
}) {
  if (environment.containsKey('PUB_CACHE')) return environment['PUB_CACHE'];
  if (windows) {
    final localAppData = environment['LOCALAPPDATA'];
    if (localAppData == null || localAppData.isEmpty) return null;
    return p.join(localAppData, 'Pub', 'Cache');
  }
  final home = environment['HOME'];
  if (home == null || home.isEmpty) return null;
  return p.join(home, '.pub-cache');
}

String _identity(String path) {
  if (path.isEmpty) return path;
  try {
    return p.normalize(File(path).resolveSymbolicLinksSync());
  } on FileSystemException {
    return p.normalize(path);
  }
}

/// The snapshot path is inside [packageDir], but its target is not.
bool _leavesPackage(String filePath, String packageDir) {
  final identity = _identity(filePath);
  if (identity == p.normalize(filePath)) return false;
  return !_isWithinRoot(identity, _identity(packageDir));
}

bool _isWithinRoot(String file, String root) {
  final normalizedRoot = p.normalize(root);
  if (normalizedRoot.isEmpty) return false;
  return p.isWithin(normalizedRoot, p.normalize(file));
}

/// `listDir` skips hidden names and symlinks. A missing fixture path is kept.
bool _isListedChild(String directory) {
  if (p.basename(directory).startsWith('.')) return false;
  try {
    final type = FileSystemEntity.typeSync(directory, followLinks: false);
    if (type == FileSystemEntityType.notFound) return true;
    return type == FileSystemEntityType.directory;
  } on FileSystemException {
    return false;
  }
}

/// A relative file URI has an empty scheme. Its string form keeps escapes.
String _locationPath(Uri uri) {
  if (uri.scheme.isEmpty || uri.scheme == 'file') {
    // A URI string still contains slashes, so it must not be used as a path.
    return _filePath(uri) ?? '';
  }
  return '';
}

/// A query or fragment has no file path. A host is a UNC path on Windows.
String? _filePath(Uri uri) {
  if (uri.hasQuery || uri.hasFragment) return null;
  if (!Platform.isWindows && uri.host.isNotEmpty) return null;
  return uri.toFilePath();
}

String _plainExecutable(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.exe')) return name.substring(0, name.length - 4);
  if (lower.endsWith('.bat')) return name.substring(0, name.length - 4);
  return name;
}

List<String> _segments(String path) => p.split(path);

/// Windows path segments match in either case.
bool _sameSegment(String left, String right) {
  final sameCase = left.toLowerCase() == right.toLowerCase();
  return left == right || (Platform.isWindows && sameCase);
}

enum _Marker { hosted, git, local }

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

_Bundle? _bundleUnderRoot(String filePath, Map<String, String> environment) {
  final root = _installRoot(environment);
  if (root == null) return null;
  final normalized = p.normalize(filePath);
  if (_isWithinRoot(normalized, root)) return _bundleInRoot(normalized, root);
  // The executable can already be canonical while the data home is a link.
  final identity = _identity(filePath);
  final canonicalRoot = _identity(root);
  if (!_isWithinRoot(identity, canonicalRoot)) return null;
  return _bundleInRoot(identity, canonicalRoot);
}

/// `isWithin` makes a relative path absolute when the other path is
/// absolute.
///
/// The split has to use that same pair. A relative root otherwise never
/// shares the absolute file's prefix.
({String file, String root}) _absolutePair(String filePath, String root) {
  if (p.isAbsolute(filePath) == p.isAbsolute(root)) {
    return (file: filePath, root: p.normalize(root));
  }
  if (p.isAbsolute(filePath)) {
    return (file: filePath, root: p.normalize(p.absolute(root)));
  }
  return (file: p.normalize(p.absolute(filePath)), root: p.normalize(root));
}

/// [root] is the `install` directory. Parsing starts at its `app-bundles`
/// child, so an earlier `app-bundles` segment inside the data home is not
/// the bundle. A git ref may still contain slashes after that child.
_Bundle? _bundleInRoot(String filePath, String root) {
  final aligned = _absolutePair(filePath, root);
  final rootSegments = _segments(aligned.root);
  final segments = _segments(aligned.file);
  final index = rootSegments.length;
  if (segments.length < index + 6 ||
      segments[segments.length - 2] != 'bin' ||
      segments[segments.length - 3] != 'bundle') {
    return null;
  }
  for (var i = 0; i < rootSegments.length; i++) {
    if (!_sameSegment(segments[i], rootSegments[i])) return null;
  }
  return _bundleAt(segments, index, _plainExecutable(segments.last));
}

/// [index] points at the `app-bundles` segment under `install`.
///
/// A git ref or hosted version may contain slashes, including another
/// `app-bundles` segment. `local` has no id segment, so a ref whose last
/// segment is `local` stays a git bundle.
_Bundle? _bundleAt(List<String> segments, int index, String executable) {
  if (segments[index] != 'app-bundles') return null;
  final marker = switch (segments[index + 2]) {
    'hosted' => _Marker.hosted,
    'git' => _Marker.git,
    'local' => _Marker.local,
    _ => null,
  };
  if (marker == null) return null;
  final bundleIndex = segments.length - 3;
  final middle = bundleIndex - (index + 3);
  if (marker == _Marker.local) {
    if (middle != 0) return null;
  } else if (middle < 1) {
    return null;
  }
  return _Bundle(
    package: segments[index + 1],
    executable: executable,
    lockDirectory: p.joinAll(segments.sublist(0, bundleIndex)),
    marker: marker,
  );
}

CliExecutionScope _fromBundle(_Bundle bundle, ExecutionScopeFiles files) {
  final entry = _singleDirectMain(
    _yamlMap(files.read(p.join(bundle.lockDirectory, 'pubspec.lock'))),
  );
  final name = bundle.package;
  if (entry == null) return const UnknownCliExecutionScope();
  final version = _parseVersion(entry['version']);
  if (!_sourceAgrees(bundle.marker, entry['source'])) {
    return DartInstallCliExecutionScope.mismatched(
      name: name,
      version: version,
    );
  }
  return _scope(
    bundle.marker,
    name: name,
    version: version,
    description: _yamlMapValue(entry['description']),
  );
}

DartInstallCliExecutionScope _scope(
  _Marker marker, {
  required String? name,
  required Version? version,
  required YamlMap? description,
}) {
  return switch (marker) {
    _Marker.hosted => HostedDartInstallCliExecutionScope(
      name: name,
      version: version,
      url: _string(description, 'url'),
    ),
    _Marker.git => GitDartInstallCliExecutionScope(
      name: name,
      version: version,
      ref: _string(description, 'ref'),
      resolvedRef: _string(description, 'resolved-ref'),
      path: _string(description, 'path'),
    ),
    _Marker.local => LocalDartInstallCliExecutionScope(
      name: name,
      version: version,
      path: _string(description, 'path'),
      relative: _bool(description, 'relative'),
    ),
  };
}

/// A pub global process is `dart` running the activated snapshot.
///
/// The shell or batch stub is not this process. `dart pub global run` keeps
/// the source entry point, so it stays unknown.
_CachedPubGlobal? _pubGlobal(
  PlatformSnapshot snapshot,
  Map<String, String> environment, {
  required bool windows,
}) {
  final script = _locationPath(snapshot.script);
  if (_parseCached(script) != null) {
    return _cachedGlobal(script, environment, windows: windows);
  }
  for (final argument in snapshot.executableArguments) {
    final found = _cachedGlobal(argument, environment, windows: windows);
    if (found != null) return found;
  }
  return null;
}

/// `global_packages/<package>/bin/<snapshot>` under the real pub cache.
_CachedPubGlobal? _cachedGlobal(
  String filePath,
  Map<String, String> environment, {
  required bool windows,
}) {
  final cache = _pubCacheRoot(environment, windows: windows);
  if (cache == null) return null;
  final parsed = _parseCached(p.normalize(filePath));
  if (parsed != null) {
    final packageDir = p.join(cache, 'global_packages', parsed.package);
    if (_isWithinRoot(filePath, packageDir) &&
        _isListedChild(parsed.lockDirectory)) {
      if (_leavesPackage(filePath, packageDir)) return null;
      return parsed;
    }
  }
  final identity = _identity(filePath);
  final canonical = _parseCached(identity);
  if (canonical == null) return null;
  final packageDir = p.join(
    _identity(cache),
    'global_packages',
    canonical.package,
  );
  if (!_isWithinRoot(identity, packageDir)) return null;
  if (!_isListedChild(canonical.lockDirectory)) return null;
  return canonical;
}

_CachedPubGlobal? _parseCached(String filePath) {
  final segments = _segments(filePath);
  if (segments.length < 4 ||
      segments[segments.length - 2] != 'bin' ||
      segments[segments.length - 4] != 'global_packages') {
    return null;
  }
  final package = segments[segments.length - 3];
  if (package.startsWith('.')) return null;
  return _CachedPubGlobal(
    package: package,
    lockDirectory: p.joinAll(segments.sublist(0, segments.length - 2)),
  );
}

final class _CachedPubGlobal {
  const _CachedPubGlobal({required this.package, required this.lockDirectory});

  final String package;
  final String lockDirectory;
}

CliExecutionScope _fromPubGlobal(
  _CachedPubGlobal global,
  ExecutionScopeFiles files,
) {
  final doc = _yamlMap(
    files.read(p.join(global.lockDirectory, 'pubspec.lock')),
  );
  // `LockFile.load` requires `sdks` to be a map when the field is present.
  if (doc != null && doc.containsKey('sdks') && doc['sdks'] is! YamlMap) {
    return const UnknownCliExecutionScope();
  }
  final entry = _packageEntry(doc, global.package);
  if (entry == null) return const UnknownCliExecutionScope();
  final version = _parseVersion(entry['version']);
  // `LockFile.load` parses the version and `list` does not catch that failure.
  if (version == null) return const UnknownCliExecutionScope();
  final description = _yamlMapValue(entry['description']);
  return switch (entry['source']) {
    'hosted' => HostedDartPubGlobalActivateCliExecutionScope(
      name: global.package,
      version: version,
      url: _string(description, 'url'),
    ),
    'git' => GitDartPubGlobalActivateCliExecutionScope(
      name: global.package,
      version: version,
      ref: _string(description, 'ref'),
      resolvedRef: _string(description, 'resolved-ref'),
      path: _string(description, 'path'),
    ),
    'path' => _pathScope(
      name: global.package,
      version: version,
      description: description,
    ),
    _ => DartPubGlobalActivateCliExecutionScope.omitted(
      name: global.package,
      version: version,
    ),
  };
}

CliExecutionScope _pathScope({
  required String name,
  required Version? version,
  required YamlMap? description,
}) {
  final path = _string(description, 'path');
  final relative = _bool(description, 'relative');
  if (path == null || relative == null) {
    return DartPubGlobalActivateCliExecutionScope.omitted(
      name: name,
      version: version,
    );
  }
  return PathDartPubGlobalActivateCliExecutionScope(
    name: name,
    version: version,
    path: path,
    relative: relative,
  );
}

bool _sourceAgrees(_Marker marker, Object? source) {
  return switch (marker) {
    _Marker.hosted => source == 'hosted',
    _Marker.git => source == 'git',
    _Marker.local => source == 'path',
  };
}

YamlMap? _yamlMapValue(Object? value) => value is YamlMap ? value : null;

String? _string(YamlMap? map, String key) {
  final value = map?[key];
  if (value is! String || value.isEmpty) return null;
  return value;
}

bool? _bool(YamlMap? map, String key) {
  final value = map?[key];
  if (value is bool) return value;
  return null;
}

/// The single `direct main` entry `dart installed` reads, or null.
YamlMap? _singleDirectMain(YamlMap? doc) {
  if (doc == null) return null;
  final packages = doc['packages'];
  if (packages is! YamlMap) return null;
  final mains = [
    for (final value in packages.values)
      if (value is YamlMap && value['dependency'] == 'direct main') value,
  ];
  if (mains.length != 1) return null;
  return mains.single;
}

/// The `packages[<name>]` entry `dart pub global list` reads, or null.
YamlMap? _packageEntry(YamlMap? doc, String package) {
  if (doc == null) return null;
  final packages = doc['packages'];
  if (packages is! YamlMap) return null;
  final entry = packages[package];
  if (entry is! YamlMap) return null;
  return entry;
}

YamlMap? _yamlMap(String? text) {
  if (text == null) return null;
  try {
    final yaml = loadYaml(text);
    if (yaml is YamlMap) return yaml;
  } on YamlException {
    return null;
  }
  return null;
}

Version? _parseVersion(Object? value) {
  if (value is! String) return null;
  try {
    return Version.parse(value);
  } on FormatException {
    return null;
  }
}
