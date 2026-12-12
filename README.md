# coverde

[![codecov][codecov_badge]][codecov_link]

A Dart workspace for the `coverde` CLI and the tools that test, release, and document it.

The command reference lives in the [coverde CLI README](packages/coverde_cli/README.md).

## Packages

The project badge above is the whole workspace. A package badge is that package's Codecov flag. A package that did not run on a commit keeps the result from its previous upload.

| Package | What it is | Coverage |
| --- | --- | --- |
| [`coverde`](packages/coverde_cli) | CLI for optimizing tests and working with coverage traces. | [![coverde][coverde_badge]][codecov_link] |
| [`package_data_generator`](tools/package_data_generator) | Generates the package name and version constants. | [![package_data_generator][package_data_generator_badge]][codecov_link] |
| [`prepare_package_release`](tools/prepare_package_release) | Prepares the coverde release pull request. | [![prepare_package_release][prepare_package_release_badge]][codecov_link] |
| [`pub_score_checker`](tools/pub_score_checker) | Checks the pub.dev score of a package. | [![pub_score_checker][pub_score_checker_badge]][codecov_link] |
| [`readmes_resolver`](tools/readmes_resolver) | Resolves the CLI README from the command tree and examples. | [![readmes_resolver][readmes_resolver_badge]][codecov_link] |
| [`wait_for_pub_dev_version`](tools/wait_for_pub_dev_version) | Polls pub.dev until a published version appears. | [![wait_for_pub_dev_version][wait_for_pub_dev_version_badge]][codecov_link] |

These packages have no unit-test trace, so they have no coverage badge.

| Package | What it is |
| --- | --- |
| [`coverde_monorepo`](pubspec.yaml) | Workspace root. `dart format` here walks every nested package, so format skips it. |
| [`coverde_cli_e2e`](packages/coverde_cli/e2e/suite) | End-to-end tests. The e2e workflow does not emit a coverage trace. |
| [`coverde_min_sdk_smoke`](packages/coverde_cli/e2e/min_sdk_smoke) | Resolves and runs coverde on the minimum Dart SDK. |

[codecov_badge]: https://codecov.io/gh/mrverdant13/coverde/branch/main/graph/badge.svg
[codecov_link]: https://codecov.io/gh/mrverdant13/coverde
[coverde_badge]: https://codecov.io/gh/mrverdant13/coverde/branch/main/graph/badge.svg?flag=coverde
[package_data_generator_badge]: https://codecov.io/gh/mrverdant13/coverde/branch/main/graph/badge.svg?flag=package_data_generator
[prepare_package_release_badge]: https://codecov.io/gh/mrverdant13/coverde/branch/main/graph/badge.svg?flag=prepare_package_release
[pub_score_checker_badge]: https://codecov.io/gh/mrverdant13/coverde/branch/main/graph/badge.svg?flag=pub_score_checker
[readmes_resolver_badge]: https://codecov.io/gh/mrverdant13/coverde/branch/main/graph/badge.svg?flag=readmes_resolver
[wait_for_pub_dev_version_badge]: https://codecov.io/gh/mrverdant13/coverde/branch/main/graph/badge.svg?flag=wait_for_pub_dev_version
