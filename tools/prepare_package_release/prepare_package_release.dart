import 'dart:io';

import 'package:args/args.dart';
import 'package:prepare_package_release/git.dart';
import 'package:prepare_package_release/pubspec.dart';
import 'package:prepare_package_release/tag_format.dart';
import 'package:pub_semver/pub_semver.dart';

export 'package:prepare_package_release/git.dart';
export 'package:prepare_package_release/pubspec.dart';
export 'package:prepare_package_release/tag_format.dart';

/// Package metadata and paths resolved from `--cwd`.
class PackageContext {
  const PackageContext({
    required this.name,
    required this.version,
    required this.packageCwd,
    required this.gitRoot,
    this.linkContext,
  });

  final String name;
  final String version;
  final Directory packageCwd;
  final Directory gitRoot;
  final ChangelogLinkContext? linkContext;
}

/// GitHub URLs used when formatting changelog issue and commit links.
class ChangelogLinkContext {
  const ChangelogLinkContext({this.issueBase, this.commitBase});

  /// Base URL for issues, e.g. `https://github.com/owner/repo/issues`.
  final String? issueBase;

  /// Base URL for commits, e.g. `https://github.com/owner/repo/commit`.
  final String? commitBase;
}

/// Strips `/tree/...` path segments from a GitHub `repository:` URL.
///
/// Returns `null` when [repositoryUrl] is not a GitHub repository URL.
String? parseGitHubRepositoryBase(String repositoryUrl) {
  final uri = Uri.tryParse(repositoryUrl);
  if (uri == null || uri.host != 'github.com') {
    return null;
  }

  final segments =
      uri.pathSegments.where((segment) => segment.isNotEmpty).toList();
  if (segments.length < 2) {
    return null;
  }

  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    path: '/${segments[0]}/${segments[1]}',
  ).toString();
}

/// Builds [ChangelogLinkContext] from pubspec `repository:` / `issue_tracker:`.
ChangelogLinkContext? buildChangelogLinkContext({
  String? repository,
  String? issueTracker,
}) {
  final repositoryBase =
      repository == null ? null : parseGitHubRepositoryBase(repository);

  final resolvedIssueBase = issueTracker ??
      (repositoryBase == null ? null : '$repositoryBase/issues');
  final resolvedCommitBase =
      repositoryBase == null ? null : '$repositoryBase/commit';

  if (resolvedIssueBase == null && resolvedCommitBase == null) {
    return null;
  }

  return ChangelogLinkContext(
    issueBase: resolvedIssueBase,
    commitBase: resolvedCommitBase,
  );
}

/// Resolves changelog link bases from [pubspecFile].
ChangelogLinkContext? readChangelogLinkContext(File pubspecFile) {
  final fields = readPubspecRepositoryFields(pubspecFile);
  return buildChangelogLinkContext(
    repository: fields.repository,
    issueTracker: fields.issueTracker,
  );
}

/// Resolves and validates package context from [cwdPath].
///
/// [cwdPath] is normalized to an absolute directory. Validation covers the
/// package directory, `pubspec.yaml`, `CHANGELOG.md`, and git work-tree
/// membership.
({PackageContext? context, String? errorMessage}) resolvePackageContext(
  String cwdPath,
) {
  final packageCwd = Directory(cwdPath).absolute;
  if (!packageCwd.existsSync()) {
    return (
      context: null,
      errorMessage: 'Package directory does not exist: ${packageCwd.path}',
    );
  }
  if (!FileSystemEntity.isDirectorySync(packageCwd.path)) {
    return (
      context: null,
      errorMessage: 'Package path is not a directory: ${packageCwd.path}',
    );
  }

  final pubspecFile = File('${packageCwd.path}/pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    return (
      context: null,
      errorMessage: 'Missing pubspec.yaml: ${pubspecFile.path}',
    );
  }

  final pubspecFields = readPubspecNameAndVersion(pubspecFile);
  if (pubspecFields.errorMessage != null) {
    return (context: null, errorMessage: pubspecFields.errorMessage);
  }

  final changelogFile = File('${packageCwd.path}/CHANGELOG.md');
  if (!changelogFile.existsSync()) {
    return (
      context: null,
      errorMessage: 'Missing CHANGELOG.md: ${changelogFile.path}',
    );
  }

  final gitRootResult = resolveGitRoot(packageCwd);
  if (gitRootResult.errorMessage != null) {
    return (context: null, errorMessage: gitRootResult.errorMessage);
  }

  return (
    context: PackageContext(
      name: pubspecFields.name!,
      version: pubspecFields.version!,
      packageCwd: packageCwd,
      gitRoot: gitRootResult.gitRoot!,
      linkContext: readChangelogLinkContext(pubspecFile),
    ),
    errorMessage: null,
  );
}

final _conventionalCommitSubjectPattern = RegExp(
  r'^([a-zA-Z]+)(?:\(([^)]*)\))?(!)?: (.+)$',
);

/// A conventional commit parsed from a git subject line.
class ConventionalCommit {
  const ConventionalCommit({
    required this.type,
    required this.scopes,
    required this.description,
    required this.subject,
    required this.isBreakingChange,
    this.body,
    this.sha,
  });

  final String type;
  final List<String> scopes;
  final String description;
  final String subject;
  final bool isBreakingChange;
  final String? body;
  final String? sha;
}

/// Parses [subject] into a [ConventionalCommit].
///
/// Returns `null` when [subject] is not a conventional commit header.
ConventionalCommit? parseConventionalCommitSubject(String subject) {
  final trimmed = subject.trim();
  if (trimmed.isEmpty) {
    return null;
  }

  final match = _conventionalCommitSubjectPattern.firstMatch(trimmed);
  if (match == null) {
    return null;
  }

  final type = match.group(1)!.toLowerCase();
  final scopesRaw = match.group(2);
  final isBreakingChange = match.group(3) == '!';
  final description = match.group(4)!;
  if (description.isEmpty) {
    return null;
  }

  final scopes = scopesRaw == null || scopesRaw.isEmpty
      ? const <String>[]
      : scopesRaw
          .split(',')
          .map((scope) => scope.trim())
          .where((scope) => scope.isNotEmpty)
          .toList(growable: false);

  return ConventionalCommit(
    type: type,
    scopes: scopes,
    description: description,
    subject: trimmed,
    isBreakingChange: isBreakingChange,
  );
}

/// Parses a comma-separated `--commit-types` value.
///
/// Types are normalized to lowercase. Any non-empty token is accepted.
({Set<String>? types, String? errorMessage}) parseCommitTypes(String input) {
  final segments = input
      .split(',')
      .map((segment) => segment.trim())
      .where((segment) => segment.isNotEmpty);
  if (segments.isEmpty) {
    return (types: null, errorMessage: 'Commit types list must not be empty.');
  }

  return (
    types: segments.map((segment) => segment.toLowerCase()).toSet(),
    errorMessage: null,
  );
}

/// Parses a comma-separated `--scopes` value.
({Set<String>? scopes, String? errorMessage}) parseScopes(String input) {
  final segments = input
      .split(',')
      .map((segment) => segment.trim())
      .where((segment) => segment.isNotEmpty)
      .toSet();
  if (segments.isEmpty) {
    return (scopes: null, errorMessage: 'Scopes list must not be empty.');
  }

  return (scopes: segments, errorMessage: null);
}

/// Returns commits from [subjects] whose scopes intersect [allowedScopes]
/// and whose type is in [allowedTypes].
///
/// Unscoped commits, wrong scopes, non-conventional subjects, and disallowed
/// types are excluded.
List<ConventionalCommit> filterConventionalCommits({
  required Iterable<String> subjects,
  required Set<String> allowedScopes,
  required Set<String> allowedTypes,
}) {
  final filtered = <ConventionalCommit>[];

  for (final subject in subjects) {
    final commit = parseConventionalCommitSubject(subject);
    if (commit == null) {
      continue;
    }
    if (commit.scopes.isEmpty || !commit.scopes.any(allowedScopes.contains)) {
      continue;
    }
    if (!allowedTypes.contains(commit.type)) {
      continue;
    }
    filtered.add(commit);
  }

  return filtered;
}

final _breakingChangeFooterPattern = RegExp(
  'BREAKING CHANGE:',
  caseSensitive: false,
);

/// Semver component applied by [applyExplicitVersionBump].
enum ExplicitVersionBump { build, patch, minor, major }

/// Parses [versionText] as any valid semver version.
({Version? version, String? errorMessage}) parseSemverVersionText(
  String versionText,
) {
  final trimmed = versionText.trim();
  if (trimmed.isEmpty) {
    return (version: null, errorMessage: 'Version must not be empty.');
  }

  try {
    return (version: Version.parse(trimmed), errorMessage: null);
  } on FormatException {
    return (version: null, errorMessage: 'Invalid semver version: $trimmed');
  }
}

String? _preReleaseString(Version version) {
  if (version.preRelease.isEmpty) {
    return null;
  }
  return version.preRelease.join('.');
}

/// Increments the `+N` build metadata on [current], preserving prerelease.
Version incrementBuildMetadata(Version current) {
  final existing = current.build;
  late final String nextBuild;
  if (existing.isEmpty) {
    nextBuild = '1';
  } else {
    final parts = existing.toList();
    final last = parts.last;
    final number = last is int ? last : int.tryParse('$last');
    if (number != null) {
      parts[parts.length - 1] = number + 1;
    } else {
      parts.add(1);
    }
    nextBuild = parts.join('.');
  }

  return Version(
    current.major,
    current.minor,
    current.patch,
    pre: _preReleaseString(current),
    build: nextBuild,
  );
}

/// Applies [bump] to [current].
///
/// `patch`, `minor`, and `major` produce a stable version and drop prerelease
/// and build metadata. `build` increments `+N` only.
Version applyExplicitVersionBump({
  required Version current,
  required ExplicitVersionBump bump,
}) {
  switch (bump) {
    case ExplicitVersionBump.build:
      return incrementBuildMetadata(current);
    case ExplicitVersionBump.patch:
      return Version(current.major, current.minor, current.patch + 1);
    case ExplicitVersionBump.minor:
      return Version(current.major, current.minor + 1, 0);
    case ExplicitVersionBump.major:
      return Version(current.major + 1, 0, 0);
  }
}

/// Returns `true` when [commit] indicates a breaking change.
bool hasBreakingChange(ConventionalCommit commit) {
  if (commit.isBreakingChange) {
    return true;
  }
  final body = commit.body;
  if (body == null || body.isEmpty) {
    return false;
  }
  return _breakingChangeFooterPattern.hasMatch(body);
}

enum AutoBumpImpact { major, minor, patch, build }

final _policyTokenPattern = RegExp(r'^([a-z]+)(!)?$');

/// Maps conventional commit types (with optional `!`) to semver components.
///
/// All four sets are required. A single set may be empty. Every set empty is
/// invalid because auto-bump could never choose a component.
class AutoVersionBumpPolicy {
  factory AutoVersionBumpPolicy({
    required Set<String> major,
    required Set<String> minor,
    required Set<String> patch,
    required Set<String> buildNumber,
  }) {
    final parsed = parseAutoVersionBumpPolicy(
      major: major,
      minor: minor,
      patch: patch,
      buildNumber: buildNumber,
    );
    if (parsed.errorMessage != null) {
      throw ArgumentError(parsed.errorMessage);
    }
    return parsed.policy!;
  }

  AutoVersionBumpPolicy._({
    required this.major,
    required this.minor,
    required this.patch,
    required this.buildNumber,
  });

  final Set<String> major;
  final Set<String> minor;
  final Set<String> patch;
  final Set<String> buildNumber;
}

/// Parses a single policy token such as `feat` or `feat!`.
({String? token, String? errorMessage}) parseAutoBumpPolicyToken(String input) {
  final trimmed = input.trim().toLowerCase();
  if (trimmed.isEmpty) {
    return (token: null, errorMessage: 'Policy type token must not be empty.');
  }

  final match = _policyTokenPattern.firstMatch(trimmed);
  if (match == null) {
    return (
      token: null,
      errorMessage: 'Invalid policy type token: $input. '
          'Expected a conventional commit type, optionally ending with !.',
    );
  }

  final type = match.group(1)!;
  final isBreaking = match.group(2) != null;
  return (token: isBreaking ? '$type!' : type, errorMessage: null);
}

/// Parses a comma-separated policy type set. An empty string is an empty set.
({Set<String>? types, String? errorMessage}) parseAutoBumpTypeSet(
  String input,
) {
  final tokens = <String>{};
  final segments = input
      .split(',')
      .map((segment) => segment.trim())
      .where((segment) => segment.isNotEmpty);

  for (final segment in segments) {
    final parsed = parseAutoBumpPolicyToken(segment);
    if (parsed.errorMessage != null) {
      return (types: null, errorMessage: parsed.errorMessage);
    }
    tokens.add(parsed.token!);
  }

  return (types: tokens, errorMessage: null);
}

String? _autoBumpPolicyOverlapError({
  required Set<String> major,
  required Set<String> minor,
  required Set<String> patch,
  required Set<String> buildNumber,
}) {
  final seen = <String, String>{};

  String? addAll(String component, Set<String> types) {
    for (final token in types) {
      final existing = seen[token];
      if (existing != null) {
        return 'Policy type "$token" is listed in both $existing and '
            '$component.';
      }
      seen[token] = component;
    }
    return null;
  }

  return addAll('major', major) ??
      addAll('minor', minor) ??
      addAll('patch', patch) ??
      addAll('build', buildNumber);
}

/// Validates and copies type sets into an [AutoVersionBumpPolicy].
({AutoVersionBumpPolicy? policy, String? errorMessage})
    parseAutoVersionBumpPolicy({
  required Set<String> major,
  required Set<String> minor,
  required Set<String> patch,
  required Set<String> buildNumber,
}) {
  ({Set<String>? types, String? errorMessage}) normalize(Set<String> input) {
    final tokens = <String>{};
    for (final token in input) {
      final parsed = parseAutoBumpPolicyToken(token);
      if (parsed.errorMessage != null) {
        return (types: null, errorMessage: parsed.errorMessage);
      }
      tokens.add(parsed.token!);
    }
    return (types: tokens, errorMessage: null);
  }

  final normalizedMajor = normalize(major);
  if (normalizedMajor.errorMessage != null) {
    return (policy: null, errorMessage: normalizedMajor.errorMessage);
  }
  final normalizedMinor = normalize(minor);
  if (normalizedMinor.errorMessage != null) {
    return (policy: null, errorMessage: normalizedMinor.errorMessage);
  }
  final normalizedPatch = normalize(patch);
  if (normalizedPatch.errorMessage != null) {
    return (policy: null, errorMessage: normalizedPatch.errorMessage);
  }
  final normalizedBuild = normalize(buildNumber);
  if (normalizedBuild.errorMessage != null) {
    return (policy: null, errorMessage: normalizedBuild.errorMessage);
  }

  final overlap = _autoBumpPolicyOverlapError(
    major: normalizedMajor.types!,
    minor: normalizedMinor.types!,
    patch: normalizedPatch.types!,
    buildNumber: normalizedBuild.types!,
  );
  if (overlap != null) {
    return (policy: null, errorMessage: overlap);
  }

  if (normalizedMajor.types!.isEmpty &&
      normalizedMinor.types!.isEmpty &&
      normalizedPatch.types!.isEmpty &&
      normalizedBuild.types!.isEmpty) {
    return (
      policy: null,
      errorMessage: 'Auto-bump policy must include at least one commit type.',
    );
  }

  return (
    policy: AutoVersionBumpPolicy._(
      major: Set<String>.unmodifiable(normalizedMajor.types!),
      minor: Set<String>.unmodifiable(normalizedMinor.types!),
      patch: Set<String>.unmodifiable(normalizedPatch.types!),
      buildNumber: Set<String>.unmodifiable(normalizedBuild.types!),
    ),
    errorMessage: null,
  );
}

/// Returns the policy key for [commit]: `type!` when breaking, else `type`.
String autoBumpPolicyKey(ConventionalCommit commit) {
  if (hasBreakingChange(commit)) {
    return '${commit.type}!';
  }
  return commit.type;
}

AutoBumpImpact? _impactForPolicyKey(String key, AutoVersionBumpPolicy policy) {
  if (policy.major.contains(key)) {
    return AutoBumpImpact.major;
  }
  if (policy.minor.contains(key)) {
    return AutoBumpImpact.minor;
  }
  if (policy.patch.contains(key)) {
    return AutoBumpImpact.patch;
  }
  if (policy.buildNumber.contains(key)) {
    return AutoBumpImpact.build;
  }
  return null;
}

/// Resolves [commit] against [policy], falling back from `type!` to `type`.
AutoBumpImpact? autoBumpImpactForCommit({
  required ConventionalCommit commit,
  required AutoVersionBumpPolicy policy,
}) {
  final key = autoBumpPolicyKey(commit);
  final impact = _impactForPolicyKey(key, policy);
  if (impact != null) {
    return impact;
  }
  if (key.endsWith('!')) {
    return _impactForPolicyKey(commit.type, policy);
  }
  return null;
}

int _autoBumpImpactRank(AutoBumpImpact impact) {
  switch (impact) {
    case AutoBumpImpact.major:
      return 4;
    case AutoBumpImpact.minor:
      return 3;
    case AutoBumpImpact.patch:
      return 2;
    case AutoBumpImpact.build:
      return 1;
  }
}

/// Derives the highest semver impact from filtered [commits] using [policy].
///
/// Returns `null` when no commit matches any policy set.
AutoBumpImpact? determineAutoBumpImpact({
  required List<ConventionalCommit> commits,
  required AutoVersionBumpPolicy policy,
}) {
  AutoBumpImpact? highest;

  for (final commit in commits) {
    final impact = autoBumpImpactForCommit(commit: commit, policy: policy);
    if (impact == null) {
      continue;
    }
    if (highest == null ||
        _autoBumpImpactRank(impact) > _autoBumpImpactRank(highest)) {
      highest = impact;
    }
  }

  return highest;
}

Version applyImpactVersionBump({
  required Version current,
  required AutoBumpImpact impact,
}) {
  switch (impact) {
    case AutoBumpImpact.major:
      return Version(current.major + 1, 0, 0);
    case AutoBumpImpact.minor:
      return Version(current.major, current.minor + 1, 0);
    case AutoBumpImpact.patch:
      return Version(current.major, current.minor, current.patch + 1);
    case AutoBumpImpact.build:
      return applyExplicitVersionBump(
        current: current,
        bump: ExplicitVersionBump.build,
      );
  }
}

/// Applies auto bump rules from [commits] to [current] using [policy].
Version applyAutoVersionBump({
  required Version current,
  required List<ConventionalCommit> commits,
  required AutoVersionBumpPolicy policy,
}) {
  final impact = determineAutoBumpImpact(commits: commits, policy: policy);
  if (impact == null) {
    throw StateError(
      'No conventional commits available for auto version bump.',
    );
  }
  return applyImpactVersionBump(current: current, impact: impact);
}

/// Why [resolveReleaseVersion] rejected a release.
enum ResolveReleaseFailure {
  /// Stable version or suffix map is not a usable release anchor.
  invalidAnchors,

  /// `--pre` is not a single non-numeric semver identifier.
  badIdentifier,

  /// No commit matched a bump set.
  noCommits,

  /// A build impact cannot open or continue a prerelease.
  buildPrerelease,

  /// The computed version is not greater than the previous one on its channel.
  notGreater,
}

/// Wire name for [failure], used by tests and error text.
String resolveReleaseFailureReason(ResolveReleaseFailure failure) {
  switch (failure) {
    case ResolveReleaseFailure.invalidAnchors:
      return 'invalid-anchors';
    case ResolveReleaseFailure.badIdentifier:
      return 'bad-identifier';
    case ResolveReleaseFailure.noCommits:
      return 'no-commits';
    case ResolveReleaseFailure.buildPrerelease:
      return 'build-prerelease';
    case ResolveReleaseFailure.notGreater:
      return 'not-greater';
  }
}

/// Resolves the next release from [latestStableVersion] and [commits].
///
/// [preReleaseVersionsBySuffix] holds the latest `<base>-<suffix>.<n>` version
/// for each suffix. [preReleaseSuffix] selects that channel. Checks run in
/// order: invalid anchors, bad identifier, no commits, build prerelease, then
/// greater-than on the same channel.
({Version? version, ResolveReleaseFailure? failure}) resolveReleaseVersion({
  required String latestStableVersion,
  required Map<String, String> preReleaseVersionsBySuffix,
  required List<ConventionalCommit> commits,
  required AutoVersionBumpPolicy policy,
  String? preReleaseSuffix,
}) {
  final stable = _tryParseVersion(latestStableVersion);
  if (stable == null ||
      !isCanonicalVersion(stable) ||
      stable.preRelease.isNotEmpty) {
    return (version: null, failure: ResolveReleaseFailure.invalidAnchors);
  }

  final channels = <String, Version>{};
  for (final entry in preReleaseVersionsBySuffix.entries) {
    final parsed = _tryParseVersion(entry.value);
    final series = parsed == null ? null : releaseSeries(parsed);
    if (parsed == null ||
        !isCanonicalVersion(parsed) ||
        series == null ||
        series.suffix != entry.key ||
        parsed <= stable) {
      return (version: null, failure: ResolveReleaseFailure.invalidAnchors);
    }
    channels[entry.key] = parsed;
  }

  if (preReleaseSuffix != null && !isPreReleaseSuffix(preReleaseSuffix)) {
    return (version: null, failure: ResolveReleaseFailure.badIdentifier);
  }

  final impact = determineAutoBumpImpact(commits: commits, policy: policy);
  if (impact == null) {
    return (version: null, failure: ResolveReleaseFailure.noCommits);
  }

  final bumped = _bumpStable(stable, impact);
  if (preReleaseSuffix == null) {
    if (bumped <= stable) {
      return (version: null, failure: ResolveReleaseFailure.notGreater);
    }
    return (version: bumped, failure: null);
  }

  if (impact == AutoBumpImpact.build) {
    return (version: null, failure: ResolveReleaseFailure.buildPrerelease);
  }

  final nextBase = Version(bumped.major, bumped.minor, bumped.patch);
  final mapped = channels[preReleaseSuffix];
  final Version candidate;
  if (mapped != null &&
      mapped.major == nextBase.major &&
      mapped.minor == nextBase.minor &&
      mapped.patch == nextBase.patch) {
    final number = releaseSeries(mapped)!.number + 1;
    candidate = Version(
      nextBase.major,
      nextBase.minor,
      nextBase.patch,
      pre: '$preReleaseSuffix.$number',
    );
  } else {
    candidate = Version(
      nextBase.major,
      nextBase.minor,
      nextBase.patch,
      pre: '$preReleaseSuffix.1',
    );
  }

  final previous = mapped ?? stable;
  if (candidate <= previous) {
    return (version: null, failure: ResolveReleaseFailure.notGreater);
  }
  return (version: candidate, failure: null);
}

Version? _tryParseVersion(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  try {
    return Version.parse(trimmed);
  } on FormatException {
    return null;
  }
}

Version _bumpStable(Version stable, AutoBumpImpact impact) {
  switch (impact) {
    case AutoBumpImpact.major:
      return Version(stable.major + 1, 0, 0);
    case AutoBumpImpact.minor:
      return Version(stable.major, stable.minor + 1, 0);
    case AutoBumpImpact.patch:
      return Version(stable.major, stable.minor, stable.patch + 1);
    case AutoBumpImpact.build:
      return incrementBuildMetadata(stable);
  }
}

/// Maps a conventional commit type to its changelog label.
String changelogTypeLabel(String type) {
  return type.toUpperCase();
}

final _commitShaMarkdownLinkPattern = RegExp(
  r'\(\[([0-9a-f]{7,40})\]\([^)]+\)\)',
  caseSensitive: false,
);

/// Bare `(#123)` references not already wrapped in markdown link syntax.
final _bareIssueReferencePattern = RegExp(r'(?<!\[)\(#(\d+)\)');

/// Replaces bare `(#NNN)` references with markdown issue links.
String linkifyIssueReferences({
  required String description,
  required String issueBase,
}) {
  return description.replaceAllMapped(_bareIssueReferencePattern, (match) {
    final issueNumber = match.group(1)!;
    return '([#$issueNumber]($issueBase/$issueNumber))';
  });
}

/// Formats a commit SHA as a markdown link using [commitBase].
String formatCommitShaMarkdownLink({
  required String fullSha,
  required String commitBase,
}) {
  final shortSha = fullSha.length >= 8 ? fullSha.substring(0, 8) : fullSha;
  return '([$shortSha]($commitBase/$fullSha))';
}

/// Extracts a commit SHA markdown link from [body] when present.
String? extractCommitShaMarkdownLink(String? body) {
  if (body == null || body.isEmpty) {
    return null;
  }

  final match = _commitShaMarkdownLinkPattern.firstMatch(body);
  if (match == null) {
    return null;
  }

  return match.group(0);
}

/// Formats a single changelog bullet for [commit].
///
/// Preserves issue/PR links present in the subject description. When commit
/// body contains a commit SHA markdown link, it is appended after the
/// description. Otherwise, [commit]\[ConventionalCommit.sha] is linked using
/// [linkContext].
String formatChangelogBullet(
  ConventionalCommit commit, {
  ChangelogLinkContext? linkContext,
}) {
  final typeLabel = changelogTypeLabel(commit.type);
  final label = hasBreakingChange(commit) ? 'BREAKING $typeLabel' : typeLabel;
  var description = commit.description.trim();
  final issueBase = linkContext?.issueBase;
  if (issueBase != null) {
    description = linkifyIssueReferences(
      description: description,
      issueBase: issueBase,
    );
  }

  final buffer = StringBuffer(' - **$label**: $description');

  final shaLink = extractCommitShaMarkdownLink(commit.body) ??
      _commitShaLinkFromGitSha(commit.sha, linkContext?.commitBase);
  if (shaLink != null && !description.contains(shaLink)) {
    if (!description.endsWith('.')) {
      buffer.write('.');
    }
    buffer.write(' $shaLink');
  } else if (!description.endsWith('.')) {
    buffer.write('.');
  }

  return buffer.toString();
}

String? _commitShaLinkFromGitSha(String? sha, String? commitBase) {
  if (sha == null || sha.isEmpty || commitBase == null) {
    return null;
  }

  return formatCommitShaMarkdownLink(fullSha: sha, commitBase: commitBase);
}

/// Changelog groups, first to last. Later types keep their input order.
const _changelogTypeOrder = <String>[
  'feat',
  'fix',
  'test',
  'docs',
  'refactor',
  'perf',
  'style',
  'build',
  'chore',
  'ci',
];

int _changelogTypeRank(String type) {
  final index = _changelogTypeOrder.indexOf(type);
  if (index < 0) {
    return _changelogTypeOrder.length;
  }
  return index;
}

/// Groups [commits] by type. Breaking entries lead each type.
///
/// Within the breaking and non-breaking parts of a type, order stays as given.
List<ConventionalCommit> _orderChangelogCommits(
  List<ConventionalCommit> commits,
) {
  final ranked = [
    for (var index = 0; index < commits.length; index++)
      (index: index, commit: commits[index]),
  ]..sort((a, b) {
      final rankCompare = _changelogTypeRank(
        a.commit.type,
      ).compareTo(_changelogTypeRank(b.commit.type));
      if (rankCompare != 0) {
        return rankCompare;
      }
      final aBreaking = hasBreakingChange(a.commit);
      final bBreaking = hasBreakingChange(b.commit);
      if (aBreaking != bBreaking) {
        return aBreaking ? -1 : 1;
      }
      return a.index.compareTo(b.index);
    });
  return [for (final entry in ranked) entry.commit];
}

/// Builds a `## <version>` changelog section from [commits].
///
/// Entries are grouped `feat`, `fix`, `test`, then `docs` with the remaining
/// types. Breaking entries lead each group. Returns a structured error when
/// [commits] is empty.
({String? section, String? errorMessage}) buildChangelogSection({
  required String version,
  required List<ConventionalCommit> commits,
  String? latestTag,
  String? packageName,
  Set<String>? allowedTypes,
  ChangelogLinkContext? linkContext,
}) {
  if (commits.isEmpty) {
    final tagText = latestTag ?? '(none)';
    final nameText = packageName ?? '(unknown)';
    final typesText = allowedTypes == null || allowedTypes.isEmpty
        ? '(none)'
        : allowedTypes.join(', ');
    return (
      section: null,
      errorMessage: 'No commits matching scope and type filters since tag '
          '$tagText for package $nameText with allowed types: $typesText.',
    );
  }

  final lines = <String>[
    '## $version',
    '',
    for (final commit in _orderChangelogCommits(commits))
      formatChangelogBullet(commit, linkContext: linkContext),
  ];

  return (section: lines.join('\n'), errorMessage: null);
}

/// Prepends [section] to [existingChangelog], preserving existing content.
String prependChangelogSection({
  required String existingChangelog,
  required String section,
}) {
  final trimmedExisting = existingChangelog.trimRight();
  if (trimmedExisting.isEmpty) {
    return '$section\n';
  }

  return '$section\n\n$trimmedExisting\n';
}

/// Builds a release changelog by prepending a new section for [version].
({String? changelog, String? section, String? errorMessage})
    buildReleaseChangelog({
  required String version,
  required String existingChangelog,
  required List<ConventionalCommit> commits,
  String? latestTag,
  String? packageName,
  Set<String>? allowedTypes,
  ChangelogLinkContext? linkContext,
}) {
  final sectionResult = buildChangelogSection(
    version: version,
    commits: commits,
    latestTag: latestTag,
    packageName: packageName,
    allowedTypes: allowedTypes,
    linkContext: linkContext,
  );
  if (sectionResult.errorMessage != null) {
    return (
      changelog: null,
      section: null,
      errorMessage: sectionResult.errorMessage,
    );
  }

  return (
    changelog: prependChangelogSection(
      existingChangelog: existingChangelog,
      section: sectionResult.section!,
    ),
    section: sectionResult.section,
    errorMessage: null,
  );
}

/// Why the release safety gate rejected a bump.
enum ReleaseSafetyFailure {
  /// No stable release tag exists for the package.
  noReleaseTag,

  /// Pubspec version is neither the stable release nor a mapped suffix head.
  pubspecNotAKnownRelease,
}

/// Validates the tag-based release safety gate.
///
/// [currentVersion] must equal [stableVersion] or one of
/// [knownPreReleaseVersions]. When [allowUnsafeBump] is `true`, a mismatch is
/// allowed, but [stableVersion] must still exist.
({bool passed, ReleaseSafetyFailure? failure, String? errorMessage})
    checkReleaseSafetyGate({
  required Version currentVersion,
  required String? stableTag,
  required Version? stableVersion,
  required Iterable<Version> knownPreReleaseVersions,
  required String tagFormat,
  required String packageName,
  bool allowUnsafeBump = false,
}) {
  final expectedTag = renderTagFormat(
    format: tagFormat,
    name: packageName,
    version: currentVersion.toString(),
  );

  if (stableTag == null || stableVersion == null) {
    return (
      passed: false,
      failure: ReleaseSafetyFailure.noReleaseTag,
      errorMessage: 'No stable release tag found for package $packageName. '
          'An existing stable release tag is required before preparing a '
          'new release. Expected tag for current version $currentVersion: '
          '$expectedTag.',
    );
  }

  final known = <Version>{stableVersion, ...knownPreReleaseVersions};
  if (allowUnsafeBump || known.contains(currentVersion)) {
    return (passed: true, failure: null, errorMessage: null);
  }

  return (
    passed: false,
    failure: ReleaseSafetyFailure.pubspecNotAKnownRelease,
    errorMessage:
        'Package version $currentVersion does not match the stable release '
            '$stableTag ($stableVersion) or a pre-release channel head. '
            'Pass --allow-unsafe-bump for local recovery.',
  );
}

/// Loads release channels and validates the safety gate.
///
/// The returned `latestTag` is the stable tag. Pre-release heads are returned
/// separately.
({
  String? latestTag,
  Version? latestTagVersion,
  ReleaseChannels? channels,
  String? errorMessage,
}) resolveLatestTagWithSafetyGate({
  required Directory gitRoot,
  required String tagFormat,
  required String packageName,
  required Version currentVersion,
  bool allowUnsafeBump = false,
}) {
  final listed = listParsedReleaseTags(
    gitRoot: gitRoot,
    tagFormat: tagFormat,
    packageName: packageName,
  );
  if (listed.errorMessage != null) {
    return (
      latestTag: null,
      latestTagVersion: null,
      channels: null,
      errorMessage: listed.errorMessage,
    );
  }

  final channels = groupReleaseChannels(listed.releases!);
  final safetyResult = checkReleaseSafetyGate(
    currentVersion: currentVersion,
    stableTag: channels.stableTag,
    stableVersion: channels.stableVersion,
    knownPreReleaseVersions: [
      for (final channel in channels.preReleases.values) channel.version,
    ],
    tagFormat: tagFormat,
    packageName: packageName,
    allowUnsafeBump: allowUnsafeBump,
  );
  if (!safetyResult.passed) {
    return (
      latestTag: channels.stableTag,
      latestTagVersion: channels.stableVersion,
      channels: channels,
      errorMessage: safetyResult.errorMessage,
    );
  }

  return (
    latestTag: channels.stableTag,
    latestTagVersion: channels.stableVersion,
    channels: channels,
    errorMessage: null,
  );
}

/// Parses [entries] into conventional commits, preserving commit bodies.
List<ConventionalCommit> parseConventionalCommits(
  Iterable<GitCommitEntry> entries,
) {
  final commits = <ConventionalCommit>[];

  for (final entry in entries) {
    final parsed = parseConventionalCommitSubject(entry.subject);
    if (parsed == null) {
      continue;
    }

    commits.add(
      ConventionalCommit(
        type: parsed.type,
        scopes: parsed.scopes,
        description: parsed.description,
        subject: parsed.subject,
        isBreakingChange: parsed.isBreakingChange,
        body: entry.body,
        sha: entry.sha,
      ),
    );
  }

  return commits;
}

/// Collects scoped conventional commits since [latestTag].
({List<ConventionalCommit>? commits, String? errorMessage})
    collectScopedCommitsSinceTag({
  required Directory gitRoot,
  required String latestTag,
  required Set<String> allowedScopes,
  required Set<String> allowedTypes,
}) {
  final logResult = collectCommitsSinceTag(
    gitRoot: gitRoot,
    latestTag: latestTag,
  );
  if (logResult.errorMessage != null) {
    return (commits: null, errorMessage: logResult.errorMessage);
  }

  final parsed = parseConventionalCommits(logResult.commits!);
  final filtered = filterConventionalCommits(
    subjects: parsed.map((commit) => commit.subject),
    allowedScopes: allowedScopes,
    allowedTypes: allowedTypes,
  );
  final bodiesBySubject = {for (final commit in parsed) commit.subject: commit};

  return (
    commits: [
      for (final commit in filtered)
        ConventionalCommit(
          type: commit.type,
          scopes: commit.scopes,
          description: commit.description,
          subject: commit.subject,
          isBreakingChange: commit.isBreakingChange,
          body: bodiesBySubject[commit.subject]?.body,
          sha: bodiesBySubject[commit.subject]?.sha,
        ),
    ],
    errorMessage: null,
  );
}

/// A dry-run or apply plan for preparing a package release.
class PrepareReleasePlan {
  const PrepareReleasePlan({
    required this.packageContext,
    required this.tagFormat,
    required this.allowedTypes,
    required this.latestTag,
    required this.currentVersion,
    required this.nextVersion,
    required this.commits,
    required this.changelogSection,
  });

  final PackageContext packageContext;
  final String tagFormat;
  final Set<String> allowedTypes;
  final String latestTag;
  final Version currentVersion;
  final Version nextVersion;
  final List<ConventionalCommit> commits;
  final String changelogSection;

  String get packageName => packageContext.name;

  String get suggestedCommitMessage =>
      'chore($packageName): release $nextVersion';
}

/// Scoped conventional commits after [tag].
///
/// [allowedTypes] limits the changelog. When it is null, every conventional
/// type is kept.
({List<ConventionalCommit>? commits, String? errorMessage})
    _scopedCommitsSinceTag({
  required Directory gitRoot,
  required String tag,
  required Set<String> allowedScopes,
  Set<String>? allowedTypes,
}) {
  final logResult = collectCommitsSinceTag(gitRoot: gitRoot, latestTag: tag);
  if (logResult.errorMessage != null) {
    return (commits: null, errorMessage: logResult.errorMessage);
  }

  final scoped = <ConventionalCommit>[];
  for (final commit in parseConventionalCommits(logResult.commits!)) {
    final inScope = commit.scopes.any(allowedScopes.contains);
    if (!inScope) {
      continue;
    }
    if (allowedTypes != null && !allowedTypes.contains(commit.type)) {
      continue;
    }
    scoped.add(commit);
  }
  return (commits: scoped, errorMessage: null);
}

/// Builds a release plan from CLI inputs without writing files.
({PrepareReleasePlan? plan, String? errorMessage}) buildPrepareReleasePlan({
  required String cwd,
  required String tagFormat,
  required String commitTypesInput,
  required AutoVersionBumpPolicy policy,
  String? scopesInput,
  String? preReleaseSuffix,
  bool allowUnsafeBump = false,
}) {
  final contextResult = resolvePackageContext(cwd);
  if (contextResult.errorMessage != null) {
    return (plan: null, errorMessage: contextResult.errorMessage);
  }
  final packageContext = contextResult.context!;

  final formatError = validateTagFormat(tagFormat);
  if (formatError != null) {
    return (plan: null, errorMessage: formatError);
  }

  final commitTypesResult = parseCommitTypes(commitTypesInput);
  if (commitTypesResult.errorMessage != null) {
    return (plan: null, errorMessage: commitTypesResult.errorMessage);
  }
  final allowedTypes = commitTypesResult.types!;

  late final Set<String> allowedScopes;
  if (scopesInput == null || scopesInput.trim().isEmpty) {
    allowedScopes = {packageContext.name};
  } else {
    final scopesResult = parseScopes(scopesInput);
    if (scopesResult.errorMessage != null) {
      return (plan: null, errorMessage: scopesResult.errorMessage);
    }
    allowedScopes = scopesResult.scopes!;
  }

  final currentVersionResult = parseSemverVersionText(packageContext.version);
  if (currentVersionResult.errorMessage != null) {
    return (plan: null, errorMessage: currentVersionResult.errorMessage);
  }
  final currentVersion = currentVersionResult.version!;

  final safetyResult = resolveLatestTagWithSafetyGate(
    gitRoot: packageContext.gitRoot,
    tagFormat: tagFormat,
    packageName: packageContext.name,
    currentVersion: currentVersion,
    allowUnsafeBump: allowUnsafeBump,
  );
  if (safetyResult.errorMessage != null) {
    return (plan: null, errorMessage: safetyResult.errorMessage);
  }
  final channels = safetyResult.channels!;
  final stableTag = channels.stableTag!;
  final channel =
      preReleaseSuffix == null ? null : channels.preReleases[preReleaseSuffix];
  final latestTag = channel?.tag ?? stableTag;

  final impactResult = _scopedCommitsSinceTag(
    gitRoot: packageContext.gitRoot,
    tag: stableTag,
    allowedScopes: allowedScopes,
  );
  if (impactResult.errorMessage != null) {
    return (plan: null, errorMessage: impactResult.errorMessage);
  }

  final channelResult = _scopedCommitsSinceTag(
    gitRoot: packageContext.gitRoot,
    tag: latestTag,
    allowedScopes: allowedScopes,
  );
  if (channelResult.errorMessage != null) {
    return (plan: null, errorMessage: channelResult.errorMessage);
  }
  if (channelResult.commits!.isEmpty) {
    return (
      plan: null,
      errorMessage: 'No commits matching scope filters since tag '
          '$latestTag for package ${packageContext.name}.',
    );
  }

  final nextVersionResult = resolveReleaseVersion(
    latestStableVersion: channels.stableVersion.toString(),
    preReleaseVersionsBySuffix: {
      for (final entry in channels.preReleases.entries)
        entry.key: entry.value.version.toString(),
    },
    commits: impactResult.commits!,
    policy: policy,
    preReleaseSuffix: preReleaseSuffix,
  );
  if (nextVersionResult.failure != null) {
    return (
      plan: null,
      errorMessage: resolveReleaseFailureReason(nextVersionResult.failure!),
    );
  }
  final nextVersion = nextVersionResult.version!;

  final commits = <ConventionalCommit>[
    for (final commit in channelResult.commits!)
      if (allowedTypes.contains(commit.type)) commit,
  ];
  if (commits.isEmpty) {
    return (plan: null, errorMessage: 'no-commits');
  }

  final changelogFile = File('${packageContext.packageCwd.path}/CHANGELOG.md');
  final existingChangelog = changelogFile.readAsStringSync();
  final changelogResult = buildReleaseChangelog(
    version: nextVersion.toString(),
    existingChangelog: existingChangelog,
    commits: commits,
    latestTag: latestTag,
    packageName: packageContext.name,
    allowedTypes: allowedTypes,
    linkContext: packageContext.linkContext,
  );
  if (changelogResult.errorMessage != null) {
    return (plan: null, errorMessage: changelogResult.errorMessage);
  }

  return (
    plan: PrepareReleasePlan(
      packageContext: packageContext,
      tagFormat: tagFormat,
      allowedTypes: allowedTypes,
      latestTag: latestTag,
      currentVersion: currentVersion,
      nextVersion: nextVersion,
      commits: commits,
      changelogSection: changelogResult.section!,
    ),
    errorMessage: null,
  );
}

/// Writes [plan] to `<cwd>/pubspec.yaml` and `<cwd>/CHANGELOG.md`.
///
/// Only the `version:` line in pubspec is changed. When the changelog write
/// fails, any pubspec update is rolled back.
({bool applied, String? errorMessage}) applyPrepareReleasePlan(
  PrepareReleasePlan plan,
) {
  final packageCwd = plan.packageContext.packageCwd;
  final pubspecFile = File('${packageCwd.path}/pubspec.yaml');
  final changelogFile = File('${packageCwd.path}/CHANGELOG.md');

  final originalPubspec = pubspecFile.readAsStringSync();
  final originalChangelog = changelogFile.readAsStringSync();
  final newVersionText = plan.nextVersion.toString();

  final pubspecUpdate = updatePubspecVersionLine(
    pubspecContents: originalPubspec,
    newVersion: newVersionText,
  );
  if (pubspecUpdate.errorMessage != null) {
    return (applied: false, errorMessage: pubspecUpdate.errorMessage);
  }

  final updatedChangelog = prependChangelogSection(
    existingChangelog: originalChangelog,
    section: plan.changelogSection,
  );

  try {
    pubspecFile.writeAsStringSync(pubspecUpdate.contents!);
  } on IOException catch (error) {
    return (
      applied: false,
      errorMessage: 'Failed to update pubspec.yaml: $error',
    );
  }

  try {
    changelogFile.writeAsStringSync(updatedChangelog);
  } on IOException catch (error) {
    try {
      pubspecFile.writeAsStringSync(originalPubspec);
    } on IOException {
      return (
        applied: false,
        errorMessage: 'Failed to update CHANGELOG.md: $error. '
            'pubspec.yaml was updated but could not be rolled back.',
      );
    }
    return (
      applied: false,
      errorMessage: 'Failed to update CHANGELOG.md: $error. '
          'pubspec.yaml was rolled back.',
    );
  }

  return (applied: true, errorMessage: null);
}

/// Prints a human-readable dry-run plan and machine-readable summary lines.
void printPrepareReleasePlan(PrepareReleasePlan plan) {
  stdout
    ..writeln(
      'Dry run — no files will be modified. Pass --apply to write '
      'pubspec.yaml and CHANGELOG.md.',
    )
    ..writeln()
    ..writeln('Package: ${plan.packageName}')
    ..writeln('Package directory: ${plan.packageContext.packageCwd.path}')
    ..writeln('Tag format: ${plan.tagFormat}')
    ..writeln('Current version: ${plan.currentVersion}')
    ..writeln('Latest release tag: ${plan.latestTag}')
    ..writeln('Next version: ${plan.nextVersion}')
    ..writeln('Allowed commit types: ${plan.allowedTypes.join(', ')}')
    ..writeln(
      'Matching commits since ${plan.latestTag}: ${plan.commits.length}',
    )
    ..writeln()
    ..writeln('Suggested commit message:')
    ..writeln(plan.suggestedCommitMessage)
    ..writeln()
    ..writeln('Files that would change:')
    ..writeln(
      '  pubspec.yaml (version: ${plan.currentVersion} → ${plan.nextVersion})',
    )
    ..writeln('  CHANGELOG.md (prepend new section)')
    ..writeln()
    ..writeln('Changelog preview:')
    ..writeln(plan.changelogSection)
    ..writeln()
    ..writeln('package_name=${plan.packageName}')
    ..writeln('release_version=${plan.nextVersion}')
    ..writeln('package_cwd=${plan.packageContext.packageCwd.path}')
    ..writeln('tag_format=${plan.tagFormat}')
    ..writeln('latest_tag=${plan.latestTag}');
}

/// Prints apply-mode summary after files were written.
void printApplyResult(PrepareReleasePlan plan) {
  stdout
    ..writeln('Applied release changes.')
    ..writeln()
    ..writeln('Package: ${plan.packageName}')
    ..writeln('Package directory: ${plan.packageContext.packageCwd.path}')
    ..writeln('Updated version: ${plan.currentVersion} → ${plan.nextVersion}')
    ..writeln('Prepended changelog section for ${plan.nextVersion}')
    ..writeln()
    ..writeln('Suggested commit message:')
    ..writeln(plan.suggestedCommitMessage)
    ..writeln()
    ..writeln('package_name=${plan.packageName}')
    ..writeln('release_version=${plan.nextVersion}')
    ..writeln('package_cwd=${plan.packageContext.packageCwd.path}')
    ..writeln('tag_format=${plan.tagFormat}')
    ..writeln('latest_tag=${plan.latestTag}');
}

ArgParser buildPrepareReleaseArgParser() {
  return ArgParser()
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Print usage information.',
    )
    ..addOption(
      'cwd',
      help: 'Package root directory '
          '(must contain pubspec.yaml and CHANGELOG.md).',
    )
    ..addOption(
      'tag-format',
      help:
          "Tag template with {name} and {version} ''(e.g. '{name}/{version}').",
    )
    ..addOption(
      'commit-types',
      help: 'Comma-separated conventional commit types '
          'to include in the changelog.',
    )
    ..addOption(
      'scopes',
      help: 'Comma-separated conventional commit scopes to include. '
          'Defaults to the package name from pubspec.yaml.',
    )
    ..addOption(
      'bumps-major',
      help: 'Comma-separated commit types that bump major. '
          'Required. Empty means major is never bumped. '
          'Use type! for breaking commits (e.g. feat!).',
    )
    ..addOption(
      'bumps-minor',
      help: 'Comma-separated commit types that bump minor. Required.',
    )
    ..addOption(
      'bumps-patch',
      help: 'Comma-separated commit types that bump patch. Required.',
    )
    ..addOption(
      'bumps-build',
      help: 'Comma-separated commit types that bump build metadata (+N). '
          'Required.',
    )
    ..addOption(
      'pre',
      help: 'Pre-release suffix, such as dev. '
          'Omit for a stable release. '
          'RELEASE_PRE is used when this flag is omitted.',
    )
    ..addFlag(
      'allow-unsafe-bump',
      help: 'Allow release planning when the pubspec version is not the '
          'stable release or a pre-release channel head.',
    )
    ..addFlag(
      'apply',
      help: 'Write pubspec.yaml (version line only) and prepend CHANGELOG.md. '
          'Default is dry-run.',
    );
}

void printPrepareReleaseUsage() {
  stdout
    ..writeln(
      'Usage: dart run tools/prepare_package_release/prepare_package_release.dart '
      'resolve [options]',
    )
    ..writeln()
    ..writeln(buildPrepareReleaseArgParser().usage);
}

/// Parses CLI arguments for the prepare release tool.
///
/// Returns `null` when usage is invalid; callers should exit `64`.
PrepareReleaseCliOptions? parsePrepareReleaseCliOptions(
  List<String> arguments,
) {
  if (arguments.isEmpty) {
    stderr.writeln('Missing required arguments.');
    return null;
  }

  if (arguments.first == '--help' || arguments.first == '-h') {
    return const PrepareReleaseCliOptions(showHelp: true);
  }

  if (arguments.first != 'resolve') {
    stderr.writeln('Unknown command: ${arguments.first}');
    return null;
  }

  final commandArguments = arguments.sublist(1);
  if (commandArguments.contains('--help') || commandArguments.contains('-h')) {
    return const PrepareReleaseCliOptions(showHelp: true);
  }

  final parser = buildPrepareReleaseArgParser();
  try {
    final results = parser.parse(commandArguments);
    if (results['help'] == true) {
      return const PrepareReleaseCliOptions(showHelp: true);
    }

    final cwd = results['cwd'] as String?;
    if (cwd == null || cwd.isEmpty) {
      stderr.writeln('Missing value for --cwd');
      return null;
    }

    final tagFormat = results['tag-format'] as String?;
    if (tagFormat == null || tagFormat.isEmpty) {
      stderr.writeln('Missing value for --tag-format');
      return null;
    }

    final commitTypes = results['commit-types'] as String?;
    if (commitTypes == null || commitTypes.isEmpty) {
      stderr.writeln('Missing value for --commit-types');
      return null;
    }

    final scopes = results['scopes'] as String?;
    final preFlag = (results['pre'] as String?)?.trim();
    final preFromEnv = Platform.environment['RELEASE_PRE']?.trim();
    final preReleaseSuffix = (preFlag != null && preFlag.isNotEmpty)
        ? preFlag
        : (preFromEnv != null && preFromEnv.isNotEmpty)
            ? preFromEnv
            : null;

    final majorTypes = _requireParsedOption(results, 'bumps-major');
    if (majorTypes == null) {
      return null;
    }
    final minorTypes = _requireParsedOption(results, 'bumps-minor');
    if (minorTypes == null) {
      return null;
    }
    final patchTypes = _requireParsedOption(results, 'bumps-patch');
    if (patchTypes == null) {
      return null;
    }
    final buildTypes = _requireParsedOption(results, 'bumps-build');
    if (buildTypes == null) {
      return null;
    }

    final majorResult = parseAutoBumpTypeSet(majorTypes);
    if (majorResult.errorMessage != null) {
      stderr.writeln(majorResult.errorMessage);
      return null;
    }
    final minorResult = parseAutoBumpTypeSet(minorTypes);
    if (minorResult.errorMessage != null) {
      stderr.writeln(minorResult.errorMessage);
      return null;
    }
    final patchResult = parseAutoBumpTypeSet(patchTypes);
    if (patchResult.errorMessage != null) {
      stderr.writeln(patchResult.errorMessage);
      return null;
    }
    final buildResult = parseAutoBumpTypeSet(buildTypes);
    if (buildResult.errorMessage != null) {
      stderr.writeln(buildResult.errorMessage);
      return null;
    }

    final policyResult = parseAutoVersionBumpPolicy(
      major: majorResult.types!,
      minor: minorResult.types!,
      patch: patchResult.types!,
      buildNumber: buildResult.types!,
    );
    if (policyResult.errorMessage != null) {
      stderr.writeln(policyResult.errorMessage);
      return null;
    }

    return PrepareReleaseCliOptions(
      cwd: cwd,
      tagFormat: tagFormat,
      commitTypes: commitTypes,
      scopes: scopes != null && scopes.isNotEmpty ? scopes : null,
      policy: AutoVersionBumpPolicy(
        major: majorResult.types!,
        minor: minorResult.types!,
        patch: patchResult.types!,
        buildNumber: buildResult.types!,
      ),
      preReleaseSuffix: preReleaseSuffix,
      allowUnsafeBump: results['allow-unsafe-bump'] as bool? ?? false,
      apply: results['apply'] as bool? ?? false,
    );
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    return null;
  }
}

/// Parsed CLI options for [main].
class PrepareReleaseCliOptions {
  const PrepareReleaseCliOptions({
    this.showHelp = false,
    this.cwd,
    this.tagFormat,
    this.commitTypes,
    this.scopes,
    this.policy,
    this.preReleaseSuffix,
    this.allowUnsafeBump = false,
    this.apply = false,
  });

  final bool showHelp;
  final String? cwd;
  final String? tagFormat;
  final String? commitTypes;
  final String? scopes;
  final AutoVersionBumpPolicy? policy;
  final String? preReleaseSuffix;
  final bool allowUnsafeBump;
  final bool apply;
}

String? _requireParsedOption(ArgResults results, String name) {
  if (!results.wasParsed(name)) {
    stderr.writeln('Missing value for --$name');
    return null;
  }
  return results[name] as String? ?? '';
}

void main(List<String> arguments) {
  final options = parsePrepareReleaseCliOptions(arguments);
  if (options == null) {
    printPrepareReleaseUsage();
    exit(64);
  }

  if (options.showHelp) {
    printPrepareReleaseUsage();
    exit(0);
  }

  final planResult = buildPrepareReleasePlan(
    cwd: options.cwd!,
    tagFormat: options.tagFormat!,
    commitTypesInput: options.commitTypes!,
    policy: options.policy!,
    scopesInput: options.scopes,
    preReleaseSuffix: options.preReleaseSuffix,
    allowUnsafeBump: options.allowUnsafeBump,
  );
  if (planResult.errorMessage != null) {
    stderr.writeln(planResult.errorMessage);
    exit(1);
  }

  final plan = planResult.plan!;
  if (options.apply) {
    final applyResult = applyPrepareReleasePlan(plan);
    if (applyResult.errorMessage != null) {
      stderr.writeln(applyResult.errorMessage);
      exit(1);
    }
    printApplyResult(plan);
    exit(0);
  }

  printPrepareReleasePlan(plan);
  exit(0);
}
