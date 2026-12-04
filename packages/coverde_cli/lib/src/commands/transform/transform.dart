import 'package:coverde/src/commands/commands.dart';
import 'package:coverde/src/entities/entities.dart';
import 'package:coverde/src/features/comparison/models/numeric_comparison.dart';
import 'package:coverde/src/features/coverde_config/coverde_config.dart';
import 'package:coverde/src/features/transformations/transformations.dart';
import 'package:coverde/src/utils/path.dart';
import 'package:coverde/src/utils/stage_log.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:universal_io/io.dart';

export 'failures.dart';

typedef _ExternalPresetVisit = ({
  String canonicalPath,
  String presetName,
  String label,
});

/// {@template transform_cmd}
/// A command to transform coverage info files.
/// {@endtemplate}
class TransformCommand extends CoverdeCommand {
  /// {@macro transform_cmd}
  TransformCommand() {
    argParser
      ..addOption(
        inputOption,
        abbr: inputOption[0],
        help: 'Origin coverage info file to transform.',
        defaultsTo: 'coverage/lcov.info',
        valueHelp: _inputHelpValue,
      )
      ..addOption(
        outputOption,
        abbr: outputOption[0],
        help: '''
Destination coverage info file to dump the transformed coverage data into.''',
        defaultsTo: 'coverage/transformed.lcov.info',
        valueHelp: _outputHelpValue,
      )
      ..addMultiOption(
        transformationsOption,
        abbr: transformationsOption[0],
        help: '''
Transformation steps to apply in order.
Repeat this option for each step. A value may contain commas.''',
        defaultsTo: [],
        splitCommas: false,
        allowedHelp: {
          '${KeepByRegexTransformation.identifier}=<regex>': //
              'Keep files that match the `<regex>`.',
          '${SkipByRegexTransformation.identifier}=<regex>': //
              'Skip files that match the `<regex>`.',
          '${KeepByGlobTransformation.identifier}=<glob>': //
              'Keep files that match the `<glob>`.',
          '${SkipByGlobTransformation.identifier}=<glob>': //
              'Skip files that match the `<glob>`.',
          '${KeepByCoverageTransformation.identifier}=<comparison>': //
              'Keep files that match the `<comparison>` '
              '(with reference values between 0 and 100).',
          '${SkipByCoverageTransformation.identifier}=<comparison>': //
              'Skip files that match the `<comparison>` '
              '(with reference values between 0 and 100).',
          '${RelativeTransformation.identifier}=<base-path>': //
              'Rewrite file paths to be relative to the `<base-path>`.',
          '${PresetTransformation.identifier}=<name>': //
              'Expand the `<name>` preset from `$_configFileName`.',
          '${PresetTransformation.identifier}='
                  '{name: <name>, file: <file>}': //
              'Expand the `<name>` preset from the `$_configFileName` '
              'at `<file>`.',
        },
        valueHelp: _transformationsHelpValue,
      )
      ..addFlag(
        explainFlag,
        abbr: explainFlag[0],
        help:
            'Print the resolved transformation list and exit without '
            'modifying files.',
        negatable: false,
      )
      ..addOption(
        modeOption,
        abbr: modeOption[0],
        help: 'The mode in which the $_outputHelpValue can be generated.',
        valueHelp: _modeHelpValue,
        allowed: _outModeAllowedHelp.keys,
        allowedHelp: _outModeAllowedHelp,
        defaultsTo: modeAppend,
      );
  }

  static const _inputHelpValue = 'INPUT_LCOV_FILE';
  static const _outputHelpValue = 'OUTPUT_LCOV_FILE';
  static const _transformationsHelpValue = 'TRANSFORMATIONS';
  static const _modeHelpValue = 'MODE';

  /// Mode value to append transformed content to the output file.
  @visibleForTesting
  static const modeAppend = 'a';

  /// Mode value to override the output file with the transformed content.
  @visibleForTesting
  static const modeWrite = 'w';

  static final Map<String, String> _outModeAllowedHelp = {
    modeAppend: '''
Append transformed content to the $_outputHelpValue content, if any.''',
    modeWrite: '''
Override the $_outputHelpValue content, if any, with the transformed content.''',
  };

  /// Option name for the transformation steps to apply in order.
  @visibleForTesting
  static const transformationsOption = 'transformations';

  /// Option name for the origin trace file to be transformed.
  @visibleForTesting
  static const inputOption = 'input';

  /// Option name for the resulting transformed trace file.
  @visibleForTesting
  static const outputOption = 'output';

  /// Option name for the flag to print the resolved transformation list and
  /// exit without modifying files.
  @visibleForTesting
  static const explainFlag = 'explain';

  /// Option name for the mode in which the $_outputHelpValue can be generated.
  @visibleForTesting
  static const modeOption = 'mode';

  /// The name of the configuration file.
  static const _configFileName = 'coverde.yaml';

  @override
  String get description =>
      '''
Transform a coverage trace file.

Apply a sequence of transformations to the coverage data.
The coverage data is taken from the $_inputHelpValue file and written to the $_outputHelpValue file.

Presets can be defined in $_configFileName under the `transformations` key.
''';

  @override
  String get name => 'transform';

  @override
  bool get takesArguments => false;

  @override
  Future<void> run() async {
    logCoverdeStage('transform: start');
    final argResults = this.argResults!;
    final rawTransformations = argResults.multiOption(transformationsOption);
    final explain = argResults.flag(explainFlag);

    final coverdeConfigPath = p.joinAll([
      Directory.current.path,
      _configFileName,
    ]);

    final String rawCoverdeConfig;
    try {
      rawCoverdeConfig = switch (FileSystemEntity.isFileSync(
        coverdeConfigPath,
      )) {
        true => File(coverdeConfigPath).readAsStringSync(),
        false => '{}',
      };
    } on FileSystemException catch (exception) {
      throw CoverdeTransformFileReadFailure.fromFileSystemException(
        filePath: coverdeConfigPath,
        exception: exception,
      );
    }
    final CoverdeConfig config;
    try {
      config = CoverdeConfig.fromYaml(
        rawCoverdeConfig,
        baseDirectory: p.dirname(coverdeConfigPath),
      );
    } on CoverdeConfigFromYamlFailure catch (failure, stackTrace) {
      Error.throwWithStackTrace(
        CoverdeTransformInvalidConfigFileFailure(
          configPath: coverdeConfigPath,
          failure: failure,
        ),
        stackTrace,
      );
    }

    logCoverdeStage('transform: config read');
    final steps = _resolveExternalPresets(
      _resolveSteps(
        rawTransformations: rawTransformations,
        presets: config.presets,
        configPath: coverdeConfigPath,
      ),
    );
    logCoverdeStage('transform: resolved ${steps.length} steps');

    if (explain) {
      _printExplain(steps);
      logCoverdeStage('transform: explain done');
      return;
    }

    final originPath = argResults.option(inputOption)!;
    final destinationPath = argResults.option(outputOption)!;
    final shouldOverride = argResults.option(modeOption) == modeWrite;

    if (!FileSystemEntity.isFileSync(originPath)) {
      throw CoverdeTransformTraceFileNotFoundFailure(
        traceFilePath: p.absolute(originPath),
      );
    }
    final origin = File(originPath);
    final destination = File(destinationPath);

    final CoverageDocument document;
    try {
      logCoverdeStage('transform: parsing $originPath');
      document = await CoverageDocument.parseStreaming(origin);
      logCoverdeStage(
        'transform: parsed ${document.files.length} files from $originPath',
      );
    } on FileSystemException catch (exception) {
      throw CoverdeTransformFileReadFailure.fromFileSystemException(
        filePath: originPath,
        exception: exception,
      );
    }

    logCoverdeStage('transform: applying ${steps.length} steps');
    final acceptedRawData = _applyTransformations(document, steps);
    logCoverdeStage('transform: applied ${acceptedRawData.length} records');

    try {
      destination.parent.createSync(recursive: true);
    } on FileSystemException catch (exception, stackTrace) {
      Error.throwWithStackTrace(
        CoverdeTransformDirectoryCreateFailure.fromFileSystemException(
          directoryPath: destination.parent.path,
          exception: exception,
        ),
        stackTrace,
      );
    }
    final finalContent = acceptedRawData.join('\n');

    final mode = shouldOverride ? 'write' : 'append';
    RandomAccessFile? raf;
    try {
      logCoverdeStage('transform: opening $destinationPath mode=$mode');
      raf = await destination.open(
        mode: shouldOverride ? FileMode.writeOnly : FileMode.append,
      );
      logCoverdeStage('transform: locking $destinationPath');
      await raf.lock(FileLock.blockingExclusive);
      logCoverdeStage('transform: locked $destinationPath');
      if (shouldOverride) {
        logCoverdeStage('transform: truncating $destinationPath');
        await raf.truncate(0);
        logCoverdeStage('transform: truncated $destinationPath');
      } else {
        logCoverdeStage('transform: reading length of $destinationPath');
        final length = await raf.length();
        logCoverdeStage('transform: length of $destinationPath is $length');
        await raf.setPosition(length);
        logCoverdeStage('transform: positioned $destinationPath at $length');
        if (length > 0) {
          logCoverdeStage('transform: writing separator to $destinationPath');
          await raf.writeString('\n');
        }
      }
      logCoverdeStage(
        'transform: writing ${finalContent.length} chars to $destinationPath',
      );
      await raf.writeString(finalContent);
      logCoverdeStage('transform: flushing $destinationPath');
      await raf.flush();
      logCoverdeStage('transform: flushed $destinationPath');
    } on FileSystemException catch (exception, stackTrace) {
      Error.throwWithStackTrace(
        CoverdeTransformFileWriteFailure.fromFileSystemException(
          filePath: destination.path,
          exception: exception,
        ),
        stackTrace,
      );
    } finally {
      final openFile = raf;
      if (openFile != null) {
        logCoverdeStage('transform: unlocking $destinationPath');
        await openFile.unlock();
        logCoverdeStage('transform: unlocked $destinationPath');
        logCoverdeStage('transform: closing $destinationPath');
        await openFile.close();
        logCoverdeStage('transform: closed $destinationPath');
      }
    }
    logCoverdeStage('transform: done');
  }

  void _printExplain(List<Transformation> steps) {
    var i = 1;
    final stepsWithPresetChains = steps.getStepsWithPresetChains();
    for (final (:presets, :transformation) in stepsWithPresetChains) {
      final suffix = presets.isEmpty
          ? ''
          : '   (from preset ${presets.join(presetChainSeparator)})';
      logger.info('$i. ${transformation.describe}$suffix');
      i++;
    }
  }

  List<Transformation> _resolveSteps({
    required List<String> rawTransformations,
    required List<PresetTransformation> presets,
    required String configPath,
  }) {
    final result = <Transformation>[];

    for (final untrimmedRawTransformation in rawTransformations) {
      final rawTransformation = untrimmedRawTransformation.trim();
      try {
        result.add(
          Transformation.fromCliOption(rawTransformation, presets: presets),
        );
      } on TransformationFromCliOptionFailure catch (failure, stackTrace) {
        Error.throwWithStackTrace(
          CoverdeTransformInvalidTransformCliOptionFailure(failure: failure),
          stackTrace,
        );
      }
    }

    return result;
  }

  List<String> _applyTransformations(
    CoverageDocument document,
    List<Transformation> steps,
  ) {
    var entries = [
      for (final file in document.files)
        (path: file.path, file: file, coverage: file.lineRate),
    ];

    final flatSteps = steps.flattenedSteps;
    for (final step in flatSteps) {
      switch (step) {
        case KeepByRegexTransformation(:final regex):
          entries = entries.where((e) => regex.hasMatch(e.path)).toList();
        case SkipByRegexTransformation(:final regex):
          entries = entries.where((e) => !regex.hasMatch(e.path)).toList();
        case KeepByGlobTransformation(:final glob):
          entries = entries
              .where((e) => glob.matches(_normalizePath(e.path)))
              .toList();
        case SkipByGlobTransformation(:final glob):
          entries = entries
              .where((e) => !glob.matches(_normalizePath(e.path)))
              .toList();
        case KeepByCoverageTransformation(:final comparison):
          entries = entries
              .where((e) => _matchesCoverage(e.coverage, comparison))
              .toList();
        case SkipByCoverageTransformation(:final comparison):
          entries = entries
              .where((e) => !_matchesCoverage(e.coverage, comparison))
              .toList();
        case RelativeTransformation(basePath: final bp):
          entries = entries.map((e) {
            if (!hostCanResolveCoveragePath(
              e.path,
              windowsHost: Platform.isWindows,
            )) {
              throw CoverdeTransformUnresolvedCoveragePathFailure(
                sourcePath: e.path,
              );
            }
            final newPath = p.relative(e.path, from: bp);
            return (path: newPath, file: e.file, coverage: e.coverage);
          }).toList();
      }
    }

    return [
      for (final entry in entries)
        entry.file.renderTrace(sourcePath: entry.path),
    ];
  }

  /// Normalize path for glob matching (use posix separators).
  ///
  /// `\` is a separator in a coverage path on every host.
  String _normalizePath(String pth) => coveragePathSlashForm(pth);

  List<Transformation> _resolveExternalPresets(List<Transformation> steps) {
    return [
      for (final step in steps) _resolveExternalPresetStep(step, visiting: []),
    ];
  }

  Transformation _resolveExternalPresetStep(
    Transformation step, {
    required List<_ExternalPresetVisit> visiting,
  }) {
    switch (step) {
      case ExternalPresetTransformation():
        return _loadExternalPreset(step, visiting: visiting);
      case PresetTransformation():
        return PresetTransformation(
          presetName: step.presetName,
          sourceFile: step.sourceFile,
          steps: [
            for (final nested in step.steps)
              _resolveExternalPresetStep(nested, visiting: visiting),
          ],
        );
      case LeafTransformation():
        return step;
    }
  }

  PresetTransformation _loadExternalPreset(
    ExternalPresetTransformation step, {
    required List<_ExternalPresetVisit> visiting,
  }) {
    final resolvedPath = p.normalize(
      p.isAbsolute(step.filePath)
          ? step.filePath
          : p.join(step.baseDirectory, step.filePath),
    );
    final label = '${step.presetName} in ${step.filePath}';
    if (!FileSystemEntity.isFileSync(resolvedPath)) {
      throw CoverdeTransformExternalPresetFileNotFoundFailure(
        filePath: resolvedPath,
      );
    }

    final String canonicalPath;
    try {
      canonicalPath = p.normalize(
        File(resolvedPath).resolveSymbolicLinksSync(),
      );
    } on FileSystemException catch (exception) {
      throw CoverdeTransformFileReadFailure.fromFileSystemException(
        filePath: resolvedPath,
        exception: exception,
      );
    }
    if (visiting.any(
      (visit) =>
          visit.canonicalPath == canonicalPath &&
          visit.presetName == step.presetName,
    )) {
      throw CoverdeTransformExternalPresetCycleFailure(
        cycle: [for (final visit in visiting) visit.label, label],
      );
    }

    final String rawConfig;
    try {
      rawConfig = File(resolvedPath).readAsStringSync();
    } on FileSystemException catch (exception) {
      throw CoverdeTransformFileReadFailure.fromFileSystemException(
        filePath: resolvedPath,
        exception: exception,
      );
    }

    final CoverdeConfig config;
    try {
      config = CoverdeConfig.fromYaml(
        rawConfig,
        baseDirectory: p.dirname(resolvedPath),
      );
    } on CoverdeConfigFromYamlFailure catch (failure, stackTrace) {
      Error.throwWithStackTrace(
        CoverdeTransformInvalidConfigFileFailure(
          configPath: resolvedPath,
          failure: failure,
        ),
        stackTrace,
      );
    }

    PresetTransformation? preset;
    for (final candidate in config.presets) {
      if (candidate.presetName == step.presetName) {
        preset = candidate;
        break;
      }
    }
    if (preset == null) {
      throw CoverdeTransformUnknownExternalPresetFailure(
        presetName: step.presetName,
        filePath: step.filePath,
        availablePresets: [
          for (final candidate in config.presets) candidate.presetName,
        ]..sort(),
      );
    }

    visiting.add((
      canonicalPath: canonicalPath,
      presetName: step.presetName,
      label: label,
    ));
    final resolvedSteps = [
      for (final nested in preset.steps)
        _resolveExternalPresetStep(nested, visiting: visiting),
    ];
    visiting.removeLast();
    return PresetTransformation(
      presetName: step.presetName,
      sourceFile: step.filePath,
      steps: resolvedSteps,
    );
  }
}

/// A missing line rate matches no numeric comparison.
bool _matchesCoverage(double? coverage, NumericComparison<double> comparison) {
  if (coverage == null) return false;
  return comparison.matches(coverage);
}
