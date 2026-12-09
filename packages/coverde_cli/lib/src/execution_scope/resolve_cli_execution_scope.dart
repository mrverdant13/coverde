import 'package:coverde/src/execution_scope/cli_execution_scope.dart';
import 'package:coverde/src/execution_scope/platform_snapshot.dart';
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
      return File(path).readAsStringSync();
    } on FileSystemException {
      return null;
    }
  }
}

/// The execution scope of [snapshot].
///
/// Recognizes a `dart install` launcher, a `dart run <package>@` bundle, and
/// a `dart pub global activate` snapshot. [files] reads the lockfile, the
/// pubspec, and a Windows install launcher. [pathVariable] and
/// [currentDirectory] resolve a bare or relative install launcher.
/// [executeCommands] are the programs that perform the execute check. Every
/// other process is unknown.
CliExecutionScope resolveCliExecutionScope(
  PlatformSnapshot snapshot, {
  ExecutionScopeFiles files = const IoExecutionScopeFiles(),
  String? pathVariable,
  String? currentDirectory,
  List<String>? executeCommands,
}) {
  final launch = _recognized(
    snapshot,
    files: files,
    pathVariable: pathVariable ?? Platform.environment['PATH'] ?? '',
    currentDirectory: currentDirectory,
    executeCommands: executeCommands,
  );
  if (launch != null) return _fromBundle(launch.bundle, files, run: launch.run);
  final global = _pubGlobal(snapshot);
  if (global == null) return const UnknownCliExecutionScope();
  return _fromPubGlobal(global, files);
}

/// A bundle process, and whether it was launched as `dart run <package>@`.
final class _Launch {
  const _Launch(this.bundle, {required this.run});

  final _Bundle bundle;

  /// The process is the bundle executable, with no install launcher.
  final bool run;
}

_Launch? _recognized(
  PlatformSnapshot snapshot, {
  required ExecutionScopeFiles files,
  required String pathVariable,
  required String? currentDirectory,
  required List<String>? executeCommands,
}) {
  final bundle = _bundle(snapshot.resolvedExecutable);
  if (bundle == null) return null;
  final script = _locationPath(snapshot.script);
  // Linux reports the AOT library as the script. The launched path stays
  // install/bin/<name>, including `coverde` from PATH and `./coverde`.
  final executable = snapshot.executable;
  final launched = _isInstallLauncher(executable);
  final path = launched ? executable : script;
  final name = _plainExecutable(p.basename(path));
  final launcher = launched || _isInstallLauncher(script);
  if (launcher) {
    if (name == bundle.executable) return _Launch(bundle, run: false);
    return null;
  }
  if (_plainExecutable(p.basename(executable)) == bundle.executable) {
    final resolved = _resolveInvocation(
      executable,
      currentDirectory,
      pathVariable,
      executeCommands,
    );
    if (resolved != null &&
        _isInstallLauncher(resolved) &&
        _sameTarget(resolved, snapshot.resolvedExecutable)) {
      return _Launch(bundle, run: false);
    }
  }
  // Windows `dart install` starts the bundle exe from install/bin/<name>.bat.
  // The bat is not the Dart process. A matching bat keeps dart-install.
  final bundleProcess =
      _runsBundle(executable, script, bundle) ||
      (Platform.isWindows && name == bundle.executable);
  if (!bundleProcess) return null;
  final installed = _batNamesExecutable(
    bundle,
    files,
    snapshot.resolvedExecutable,
  );
  return _Launch(bundle, run: !Platform.isWindows || !installed);
}

/// [executable] or [script] is this bundle's `bundle/bin` file.
bool _runsBundle(String executable, String script, _Bundle bundle) {
  final fromExecutable = _bundle(executable);
  if (fromExecutable != null) return _sameBundle(fromExecutable, bundle);
  final fromScript = _bundle(script);
  return fromScript != null && _sameBundle(fromScript, bundle);
}

bool _sameBundle(_Bundle left, _Bundle right) {
  return left.package == right.package &&
      left.executable == right.executable &&
      left.marker == right.marker &&
      left.id == right.id;
}

/// The Windows launcher quotes the bundle exe. Any other bat does not count.
bool _batNamesExecutable(
  _Bundle bundle,
  ExecutionScopeFiles files,
  String resolvedExecutable,
) {
  final bat = p.join(
    bundle.installDirectory,
    'bin',
    '${bundle.executable}.bat',
  );
  final target = _quotedTarget(files.read(bat));
  if (target == null) return false;
  return _sameFile(target, resolvedExecutable);
}

String? _quotedTarget(String? text) {
  if (text == null || text.isEmpty) return null;
  final target = RegExp('"([^"]*)"').firstMatch(text)?.group(1);
  if (target == null || target.isEmpty) return null;
  return target;
}

bool _sameFile(String left, String right) {
  if (_lexicalPath(left) == _lexicalPath(right)) return true;
  final canonicalLeft = _canonical(left);
  final canonicalRight = _canonical(right);
  return canonicalLeft != null && canonicalLeft == canonicalRight;
}

String _lexicalPath(String path) {
  var value = path.replaceAll(r'\', '/');
  if (value.length > 1 && value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  if (Platform.isWindows) value = value.toLowerCase();
  return p.normalize(value);
}

/// A bare name is the first command a shell would run from [pathVariable].
/// An empty or relative entry is resolved from [currentDirectory].
String? _resolveInvocation(
  String executable,
  String? currentDirectory,
  String pathVariable,
  List<String>? executeCommands,
) {
  if (p.isAbsolute(executable)) return null;
  if (p.split(executable).length > 1) {
    final base = _baseDirectory(currentDirectory);
    if (base.isEmpty) return null;
    return _layoutPath(p.join(base, executable));
  }
  final separator = Platform.isWindows ? ';' : ':';
  for (final directory in pathVariable.split(separator)) {
    final candidate = _candidate(directory, executable, currentDirectory);
    if (candidate == null || !_canRun(candidate, executeCommands)) continue;
    final layout = _layoutPath(candidate);
    if (layout != null) return layout;
  }
  return null;
}

/// Reads the working directory only when a relative entry needs it.
String _baseDirectory(String? currentDirectory) {
  if (currentDirectory != null) return currentDirectory;
  try {
    return Directory.current.path;
  } on FileSystemException {
    return '';
  }
}

/// An empty or relative [directory] is the current directory.
///
/// `..` stays in the path so the filesystem, not lexical normalization,
/// resolves a symlink parent.
String? _candidate(
  String directory,
  String executable,
  String? currentDirectory,
) {
  if (p.isAbsolute(directory)) return p.join(directory, executable);
  final base = _baseDirectory(currentDirectory);
  if (base.isEmpty) return null;
  return p.join(base, directory, executable);
}

/// The launcher path after resolving its parent, keeping the file name.
String? _layoutPath(String path) {
  final parent = _canonical(p.dirname(path));
  if (parent == null) return null;
  return p.join(parent, p.basename(path));
}

/// Programs that ask whether the current user can execute a file.
const _defaultExecuteCommands = ['/bin/test', '/usr/bin/test'];

/// A shell skips a directory, a dangling link, and a file it cannot execute.
///
/// On macOS and Linux the check is the invoking user's execute access.
/// A missing checker skips the candidate instead of aborting the command.
bool _canRun(String path, List<String>? executeCommands) {
  if (File(path).statSync().type != FileSystemEntityType.file) return false;
  if (Platform.isWindows && executeCommands == null) return true;
  return _userCanExecute(path, executeCommands ?? _defaultExecuteCommands);
}

bool _userCanExecute(String path, List<String> commands) {
  for (final command in commands) {
    final code = _executeExitCode(command, path);
    if (code == null) continue;
    return Platform.isWindows || code == 0;
  }
  return Platform.isWindows;
}

int? _executeExitCode(String command, String path) {
  try {
    return Process.runSync(command, ['-x', path]).exitCode;
  } on ProcessException {
    return null;
  }
}

bool _sameTarget(String launcher, String resolvedExecutable) {
  final launched = _canonical(launcher);
  final resolved = _canonical(resolvedExecutable);
  return launched != null && launched == resolved;
}

String? _canonical(String path) {
  try {
    return p.normalize(File(path).resolveSymbolicLinksSync());
  } on FileSystemException {
    return null;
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

bool _isInstallLauncher(String script) {
  final segments = _segments(script);
  if (segments.length < 3) return false;
  return segments[segments.length - 2] == 'bin' &&
      segments[segments.length - 3] == 'install';
}

String _plainExecutable(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.exe')) return name.substring(0, name.length - 4);
  if (lower.endsWith('.bat')) return name.substring(0, name.length - 4);
  return name;
}

List<String> _segments(String path) => p.split(path);

enum _Marker { hosted, git, local }

final class _Bundle {
  const _Bundle({
    required this.package,
    required this.executable,
    required this.lockDirectory,
    required this.installDirectory,
    required this.marker,
    required this.id,
  });

  final String package;
  final String executable;
  final String lockDirectory;

  /// The `install` directory that contains `bin` and `app-bundles`.
  final String installDirectory;
  final _Marker marker;

  /// The hosted version or git ref. Empty for a local bundle.
  final String id;
}

_Bundle? _bundle(String filePath) {
  final segments = _segments(filePath);
  if (segments.length < 6 ||
      segments[segments.length - 2] != 'bin' ||
      segments[segments.length - 3] != 'bundle') {
    return null;
  }
  final executable = _plainExecutable(segments.last);
  for (var index = 1; index < segments.length - 5; index++) {
    if (segments[index - 1] != 'install') continue;
    final bundle = _bundleAt(segments, index, executable);
    if (bundle != null) return bundle;
  }
  return null;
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
    installDirectory: p.joinAll(segments.sublist(0, index)),
    marker: marker,
    id: p.joinAll(segments.sublist(index + 3, bundleIndex)),
  );
}

CliExecutionScope _fromBundle(
  _Bundle bundle,
  ExecutionScopeFiles files, {
  required bool run,
}) {
  final entry = _directMain(
    _yamlMap(files.read(p.join(bundle.lockDirectory, 'pubspec.lock'))),
    bundle.package,
  );
  final name = bundle.package;
  if (entry == null) {
    return _scope(
      bundle.marker,
      run: run,
      name: name,
      version: _pubspecVersion(bundle.lockDirectory, files, bundle.package),
      description: null,
    );
  }
  final version = _parseVersion(entry['version']);
  if (!_sourceAgrees(bundle.marker, entry['source'])) {
    if (run) {
      return DartRunDescriptorCliExecutionScope.mismatched(
        name: name,
        version: version,
      );
    }
    return DartInstallCliExecutionScope.mismatched(
      name: name,
      version: version,
    );
  }
  return _scope(
    bundle.marker,
    run: run,
    name: name,
    version: version,
    description: _yamlMapValue(entry['description']),
  );
}

CliExecutionScope _scope(
  _Marker marker, {
  required bool run,
  required String? name,
  required Version? version,
  required YamlMap? description,
}) {
  final url = _string(description, 'url');
  final ref = _string(description, 'ref');
  final resolvedRef = _string(description, 'resolved-ref');
  final path = _string(description, 'path');
  final relative = _bool(description, 'relative');
  if (run) {
    return switch (marker) {
      _Marker.hosted => HostedDartRunDescriptorCliExecutionScope(
        name: name,
        version: version,
        url: url,
      ),
      _Marker.git => GitDartRunDescriptorCliExecutionScope(
        name: name,
        version: version,
        ref: ref,
        resolvedRef: resolvedRef,
        path: path,
      ),
      _Marker.local => LocalDartRunDescriptorCliExecutionScope(
        name: name,
        version: version,
        path: path,
        relative: relative,
      ),
    };
  }
  return switch (marker) {
    _Marker.hosted => HostedDartInstallCliExecutionScope(
      name: name,
      version: version,
      url: url,
    ),
    _Marker.git => GitDartInstallCliExecutionScope(
      name: name,
      version: version,
      ref: ref,
      resolvedRef: resolvedRef,
      path: path,
    ),
    _Marker.local => LocalDartInstallCliExecutionScope(
      name: name,
      version: version,
      path: path,
      relative: relative,
    ),
  };
}

/// A pub global process is `dart` running the activated snapshot.
///
/// The shell or batch stub is not this process. `dart pub global run` keeps
/// the source entry point, so it stays unknown.
_PubGlobal? _pubGlobal(PlatformSnapshot snapshot) {
  final script = _locationPath(snapshot.script);
  if (script.isEmpty) return null;
  return _cachedGlobal(script) ?? _pathGlobal(script);
}

/// `global_packages/<package>/bin/<snapshot>` for hosted and git.
_CachedPubGlobal? _cachedGlobal(String script) {
  final segments = _segments(script);
  if (segments.length < 4 ||
      segments[segments.length - 2] != 'bin' ||
      segments[segments.length - 4] != 'global_packages') {
    return null;
  }
  return _CachedPubGlobal(
    package: segments[segments.length - 3],
    lockDirectory: p.joinAll(segments.sublist(0, segments.length - 2)),
  );
}

/// `<package>/.dart_tool/pub|dartdev/bin/<package>/<snapshot>`.
_PathPubGlobal? _pathGlobal(String script) {
  final segments = _segments(script);
  final tool = segments.length < 6 ? '' : segments[segments.length - 4];
  if (segments.length < 6 ||
      segments[segments.length - 3] != 'bin' ||
      (tool != 'pub' && tool != 'dartdev') ||
      segments[segments.length - 5] != '.dart_tool') {
    return null;
  }
  return _PathPubGlobal(
    package: segments[segments.length - 2],
    packageRoot: p.joinAll(segments.sublist(0, segments.length - 5)),
  );
}

sealed class _PubGlobal {
  const _PubGlobal(this.package);

  final String package;
}

final class _CachedPubGlobal extends _PubGlobal {
  const _CachedPubGlobal({required String package, required this.lockDirectory})
    : super(package);

  final String lockDirectory;
}

final class _PathPubGlobal extends _PubGlobal {
  const _PathPubGlobal({required String package, required this.packageRoot})
    : super(package);

  final String packageRoot;
}

DartPubGlobalActivateCliExecutionScope _fromPubGlobal(
  _PubGlobal global,
  ExecutionScopeFiles files,
) {
  return switch (global) {
    _CachedPubGlobal() => _fromCached(global, files),
    _PathPubGlobal() => PathDartPubGlobalActivateCliExecutionScope(
      name: global.package,
      version: _pubspecVersion(global.packageRoot, files, global.package),
      path: global.packageRoot,
      relative: false,
    ),
  };
}

DartPubGlobalActivateCliExecutionScope _fromCached(
  _CachedPubGlobal global,
  ExecutionScopeFiles files,
) {
  final entry = _directMain(
    _yamlMap(files.read(p.join(global.lockDirectory, 'pubspec.lock'))),
    global.package,
  );
  if (entry == null) {
    return DartPubGlobalActivateCliExecutionScope.omitted(
      name: global.package,
      version: null,
    );
  }
  final version = _parseVersion(entry['version']);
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
    _ => DartPubGlobalActivateCliExecutionScope.omitted(
      name: global.package,
      version: version,
    ),
  };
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

Version? _pubspecVersion(
  String directory,
  ExecutionScopeFiles files,
  String package,
) {
  final doc = _yamlMap(files.read(p.join(directory, 'pubspec.yaml')));
  if (doc?['name'] != package) return null;
  return _parseVersion(doc?['version']);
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
