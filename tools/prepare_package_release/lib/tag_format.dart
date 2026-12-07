import 'dart:io';

import 'package:pub_semver/pub_semver.dart';

/// Placeholder for the package version in a `--tag-format` template.
const versionPlaceholder = '{version}';

/// Placeholder for the package name in a `--tag-format` template.
const namePlaceholder = '{name}';

/// Semver-shaped segment captured from a tag via [parseVersionFromTag].
const semverCapturePattern =
    r'([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?)';

/// Characters that are invalid in git ref/tag literal segments.
final invalidGitRefLiteralPattern = RegExp(
  r'[\x00-\x1f\x7f ~^:?*[\]\\]|@{|\.\.',
);

/// Validates [format] for use as `--tag-format`.
///
/// The template must contain `{version}` exactly once and literal characters
/// must be valid git ref/tag characters.
String? validateTagFormat(String format) {
  final versionCount = versionPlaceholder.allMatches(format).length;
  if (versionCount == 0) {
    return 'Tag format must contain {version} exactly once: $format';
  }
  if (versionCount > 1) {
    return 'Tag format must contain {version} exactly once: $format';
  }

  final literalOnly =
      format.replaceAll(namePlaceholder, '').replaceAll(versionPlaceholder, '');
  if (invalidGitRefLiteralPattern.hasMatch(literalOnly)) {
    return 'Tag format contains invalid git ref characters: $format';
  }
  if (literalOnly.endsWith('.')) {
    return 'Tag format literal segment cannot end with ".": $format';
  }

  return null;
}

/// Substitutes `{name}` and `{version}` into [format].
String renderTagFormat({
  required String format,
  required String name,
  required String version,
}) {
  return format
      .replaceAll(namePlaceholder, name)
      .replaceAll(versionPlaceholder, version);
}

/// Builds a `git tag -l` glob from [format] with `{version}` replaced by `*`.
String tagGlobForFormat({required String format, required String name}) {
  return format
      .replaceAll(namePlaceholder, name)
      .replaceAll(versionPlaceholder, '*');
}

/// Parses the semver from [tag] using [format] and [name].
///
/// Returns `null` when [tag] does not match the full template.
Version? parseVersionFromTag({
  required String tag,
  required String format,
  required String name,
}) {
  final pattern = _tagFormatToRegExp(format: format, name: name);
  final match = pattern.firstMatch(tag);
  if (match == null) {
    return null;
  }

  final versionText = match.group(1);
  if (versionText == null || versionText.isEmpty) {
    return null;
  }

  try {
    return Version.parse(versionText);
  } on FormatException {
    return null;
  }
}

/// A parsed release tag.
typedef ParsedReleaseTag = ({String tag, Version version});

/// One pre-release channel head: the tag and its version.
typedef PreReleaseChannel = ({String tag, Version version});

/// Stable release tag and the latest well-formed pre-release per suffix.
class ReleaseChannels {
  /// Creates channels from [stableTag], [stableVersion], and [preReleases].
  const ReleaseChannels({
    required this.stableTag,
    required this.stableVersion,
    required this.preReleases,
  });

  /// Highest tag whose version has no prerelease component.
  final String? stableTag;

  /// Version of [stableTag].
  final Version? stableVersion;

  /// Highest well-formed `<base>-<suffix>.<n>` tag for each suffix.
  ///
  /// Entries are strictly greater than [stableVersion]. Tags that are not
  /// that shape are ignored.
  final Map<String, PreReleaseChannel> preReleases;
}

/// Whether [version] keeps no leading-zero numeric identifiers.
///
/// `pub_semver` accepts `2.2.1-alpha.01` and stores the number as `1`, while
/// [Version.toString] preserves the original text. Those tags are malformed.
bool isCanonicalVersion(Version version) =>
    version.toString() == version.canonicalizedVersion;

/// Whether [suffix] is a single non-numeric semver identifier.
bool isPreReleaseSuffix(String suffix) {
  if (suffix.isEmpty || suffix.contains('.')) {
    return false;
  }
  if (RegExp(r'^[0-9]+$').hasMatch(suffix)) {
    return false;
  }
  return RegExp(r'^[0-9A-Za-z-]+$').hasMatch(suffix);
}

/// Returns the `<suffix>.<positive integer>` series of [version].
///
/// Build metadata is ignored. Any other prerelease shape returns `null`.
({String suffix, int number})? releaseSeries(Version version) {
  final preRelease = version.preRelease;
  if (preRelease.length != 2) {
    return null;
  }

  final suffix = preRelease.first;
  final number = preRelease[1];
  if (suffix is! String || !isPreReleaseSuffix(suffix)) {
    return null;
  }
  if (number is! int || number < 1) {
    return null;
  }

  return (suffix: suffix, number: number);
}

/// Groups [releases] into the stable tag and one head per pre-release suffix.
ReleaseChannels groupReleaseChannels(List<ParsedReleaseTag> releases) {
  String? stableTag;
  Version? stableVersion;

  for (final release in releases) {
    if (!isCanonicalVersion(release.version) ||
        release.version.preRelease.isNotEmpty) {
      continue;
    }
    if (stableVersion == null || release.version > stableVersion) {
      stableTag = release.tag;
      stableVersion = release.version;
    }
  }

  final preReleases = <String, PreReleaseChannel>{};
  if (stableVersion != null) {
    for (final release in releases) {
      if (!isCanonicalVersion(release.version) ||
          release.version <= stableVersion) {
        continue;
      }
      final series = releaseSeries(release.version);
      if (series == null) {
        continue;
      }
      final existing = preReleases[series.suffix];
      if (existing == null || release.version > existing.version) {
        preReleases[series.suffix] = (
          tag: release.tag,
          version: release.version,
        );
      }
    }
  }

  return ReleaseChannels(
    stableTag: stableTag,
    stableVersion: stableVersion,
    preReleases: preReleases,
  );
}

/// Lists parsed release tags for [tagFormat].
///
/// Non-matching tags and tags with unparseable versions are ignored.
({List<ParsedReleaseTag>? releases, String? errorMessage})
    listParsedReleaseTags({
  required Directory gitRoot,
  required String tagFormat,
  required String packageName,
}) {
  final formatError = validateTagFormat(tagFormat);
  if (formatError != null) {
    return (releases: null, errorMessage: formatError);
  }

  final glob = tagGlobForFormat(format: tagFormat, name: packageName);
  final result = Process.runSync('git', [
    '-C',
    gitRoot.path,
    'tag',
    '-l',
    glob,
  ]);
  if (result.exitCode != 0) {
    final stderrText = result.stderr.toString().trim();
    return (
      releases: null,
      errorMessage: stderrText.isEmpty
          ? 'Failed to list git tags matching "$glob".'
          : 'Failed to list git tags matching "$glob": $stderrText',
    );
  }

  final releases = <ParsedReleaseTag>[];
  for (final rawLine in result.stdout.toString().split('\n')) {
    final tag = rawLine.trim();
    if (tag.isEmpty) {
      continue;
    }

    final parsed = parseVersionFromTag(
      tag: tag,
      format: tagFormat,
      name: packageName,
    );
    if (parsed == null) {
      continue;
    }
    releases.add((tag: tag, version: parsed));
  }

  return (releases: releases, errorMessage: null);
}

/// Lists release tags for [tagFormat] and returns the one with the highest
/// semver.
///
/// Non-matching tags and tags with unparseable versions are ignored.
({String? tag, Version? version, String? errorMessage}) resolveLatestTag({
  required Directory gitRoot,
  required String tagFormat,
  required String packageName,
}) {
  final listed = listParsedReleaseTags(
    gitRoot: gitRoot,
    tagFormat: tagFormat,
    packageName: packageName,
  );
  if (listed.errorMessage != null) {
    return (tag: null, version: null, errorMessage: listed.errorMessage);
  }

  String? latestTag;
  Version? latestVersion;
  for (final release in listed.releases!) {
    if (latestVersion == null || release.version > latestVersion) {
      latestTag = release.tag;
      latestVersion = release.version;
    }
  }

  return (tag: latestTag, version: latestVersion, errorMessage: null);
}

RegExp _tagFormatToRegExp({required String format, required String name}) {
  final buffer = StringBuffer('^');
  var index = 0;
  while (index < format.length) {
    if (format.startsWith(namePlaceholder, index)) {
      buffer.write(RegExp.escape(name));
      index += namePlaceholder.length;
      continue;
    }
    if (format.startsWith(versionPlaceholder, index)) {
      buffer.write(semverCapturePattern);
      index += versionPlaceholder.length;
      continue;
    }
    buffer.write(RegExp.escape(format[index]));
    index++;
  }
  buffer.write(r'$');
  return RegExp(buffer.toString());
}
