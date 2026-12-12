# Contributing to `coverde`

**First off, thanks for taking the time to contribute!**

If you'd like to report a bug or join in the development of `coverde`, then here are some notes on how to do that.

<!-- Please **note** we have a [code of conduct](https://github.com/mrverdant13/coverde/blob/master/CODE_OF_CONDUCT.md), please follow it in all your interactions with the project. -->

## Contents

- [Contributing to `coverde`](#contributing-to-coverde)
  - [Contents](#contents)
  - [Reporting bugs and opening issues](#reporting-bugs-and-opening-issues)
  - [Coding Guidelines](#coding-guidelines)
    - [Pre-requisites](#pre-requisites)
    - [Pull Requests](#pull-requests)
  - [Releasing `coverde`](#releasing-coverde)
    - [pub.dev automated publishing setup](#pubdev-automated-publishing-setup)
    - [CI release workflows](#ci-release-workflows)
    - [Release runbook](#release-runbook)
    - [How CI scopes `release.check`](#how-ci-scopes-releasecheck)
    - [Prepare tool flags](#prepare-tool-flags)
    - [Release tagging](#release-tagging)

## Reporting bugs and opening issues

If you'd like a report a bug or open an issue then please:

**Check if there is an existing issue.** If that is the case, then please provide more information or give it a 👍.

When submitting an issue please describe the issue as clearly as possible, including how to
reproduce the bug, which situations it appears in, what you expected to happen, and what actually happens.

If you can include screenshots, trace data or any additional context, it could be quite helpful.

## Coding Guidelines

### Pre-requisites

- [Dart SDK][dart_link] — the published CLI advertises `>=3.10.0`. **Developing this repo needs Dart 3.13** because tools and CLI e2e depend on `very_good_analysis` 11. The published constraint stays `>=3.10.0`.
- Ripple — package discovery and script runner. Install the pinned CLI:
  ```bash
  dart install 'ripple_cli@{git: {url: https://github.com/mrverdant13/ripple.git, ref: 9f94986e5cfa3529dc480fa419f045852b4cc024}}'
  ```
- Optional local Dart binary via a gitignored `ripple_overrides.yaml` (do not commit it). CI uses PATH `dart` and needs no overlay. A local `dart:` overlay also flows into `coverde: "{{dart}} run coverde"` in [`ripple.yaml`](ripple.yaml):

```yaml
# ripple_overrides.yaml
replacements:
  dart: fvm dart
```

Shell `ripple exec` must quote each `{{key}}` token (`'{{dart}}'`) so PowerShell does not treat it as a script block. Quote only the placeholder, not the rest of the command.

Bootstrap after clone:

```bash
ripple run get
```

Named scripts live in [`ripple.yaml`](ripple.yaml). `local` and `ci-pr` are changed-package presets. Pass one with `--preset` to limit an `exec` script to packages that own the diff, plus dependents when that script declares `dependentsFilters`. Omit `--preset` to run every package that meets the script's own filters.

`local` is commits since `origin/main` plus uncommitted files. `ci-pr` is the merge-base diff against `origin/main`. Both ignore markdown. Fetch `origin/main` first; a missing ref fails the command. `format` and `format.gate` skip `coverde_monorepo`, because `dart format .` in that package walks every nested package.

Day-to-day checks for the current branch and working tree:

```bash
ripple run get --preset local
ripple run format --preset local
ripple run analyze --preset local
ripple run test --preset local
```

Full-tree checks. Dart CI runs this set on `workflow_dispatch`:

```bash
ripple run format.gate
ripple run analyze.gate --fail-fast
ripple run test --fail-fast
ripple run coverage.sanitize
ripple run coverage.check --fail-fast
ripple run coverage.export
ripple run coverage.merge
```

`coverage.export` rewrites each sanitized trace to repository-root paths at `coverage/flags/<package>.lcov.info`. `coverage.merge` feeds the local HTML report. CI uploads each exported trace with the Codecov action. The upload matrix is that run's package list from `ripple list`, and the merged trace stays on disk for the HTML report.

Pull requests run `format.gate`, `analyze.gate`, and `test` with `--preset ci-pr`. A push to `main` runs those scripts with `--changed` set to the range from the previous `main` tip through the pushed tip, still ignoring markdown. A push with no previous tip runs the full tree. `coverage.sanitize`, `coverage.check`, and `coverage.export` then run for packages that produced a trace, including dependents that `test` selected. A run that produces no trace matches no package, so those steps succeed without calling `coverde`. Each tested package is checked against its `pkg-min` threshold after the `drop-generated-code` preset. Codecov receives one flag per exported trace, named with the pubspec name, and keeps a package's previous result when that package does not upload. Spelling, the min-SDK smoke, and the generated-source check run on every pull request and every push.

### Pull Requests

**If you've got an idea for a change then please discuss it by opening an issue.**

We love pull requests, so be bold with them!

For commits, this repo follows the [Conventional Commits Specification][conventional_commit_specification_link]. Please, check its set of rules.

**Before submitting a PR, consider the following requirements**:

- PRs should include formatted Dart code.
- PRs should not include info nor warning lint highlights.
- PRs should include the latest files generated by the `build_runner` tool.
- PRs should keep each tested package's coverage at the `pkg-min` threshold in that package's `coverde.yaml`, after the root `drop-generated-code` preset removes generated files.
- PRs should keep a resultant pub score with the maximum tolerance defined in [`ripple.yaml`][_docs_ripple_file].

To easily check if these conditions are satisfied, use the Ripple scripts in [`ripple.yaml`][_docs_ripple_file].

Keep PRs scoped to **one package** when possible. Repo-root wiring (workflows, Ripple scripts, this guide) should not mix with package source changes.

Commit scopes used by release changelog generation:

- `coverde-cli` — the publishable `coverde` package in `packages/coverde_cli/`
- Tool packages use a `t-` prefix:
  - `t-readmes-resolver`
  - `t-prepare-package-release`
  - `t-wait-for-pub-dev-version`

## Releasing `coverde`

The publishable package is **`coverde`** (directory [`packages/coverde_cli/`](packages/coverde_cli/)). Version is declared in `pubspec.yaml` and generated into `lib/src/utils/package_data.dart` as `packageVersion`.

**Release invariants:**

- **One package per release PR** — a release touches only `packages/coverde_cli/pubspec.yaml`, `CHANGELOG.md`, and `lib/src/utils/package_data.dart`.
- **Tag before OIDC publish** — merging a release PR pushes annotated tag `coverde-v<version>` on the merge commit via [Release tag on merge](.github/workflows/release-tag.yaml).
- **Poll after publish** — the publish workflow polls pub.dev until the version appears.
- **No permanent tag for failed publishes** — if publish or the pub.dev poll fails, the publish workflow deletes the release tag.
- **Explicit publish opt-in** — live pub.dev publishes require a manual **Publish Dart package** dispatch with `dry_run: false` on the matching tag ref.

### pub.dev automated publishing setup

Live pub.dev publishes use **GitHub OIDC** via [`dart-lang/setup-dart@v1`](https://github.com/dart-lang/setup-dart) — no long-lived publish tokens. Complete this one-time setup on [pub.dev](https://pub.dev/packages/coverde) → **Admin** → **Automated publishing**. See [Dart automated publishing](https://dart.dev/tools/pub/automated-publishing#configuring-automated-publishing-from-github-actions-on-pubdev).

| Package   | pub.dev package | Tag pattern on pub.dev |
| --------- | --------------- | ---------------------- |
| `coverde` | `coverde`       | `coverde-v{{version}}` |

1. Enable **Publishing from GitHub Actions**.
2. Set **Repository** to `mrverdant13/coverde`.
3. Set **Tag pattern** to `coverde-v{{version}}` (for example `coverde-v0.4.1`), **not** `v{{version}}`.
4. Enable **Publishing from `workflow_dispatch` events**.
5. Optionally enable **Require GitHub Actions environment** and name it `pub-dev-publish`.

Create the GitHub environment `pub-dev-publish` with required reviewers. After the first successful OIDC publish, remove any leftover `PUB_CREDENTIALS` secret.

### CI release workflows

Regular [Dart CI](.github/workflows/ci.yaml) does not run `release.check` or publish. Release automation uses four dedicated workflows:

| Workflow | Trigger | Purpose |
| -------- | ------- | ------- |
| **[Prepare Dart package release](.github/workflows/prepare-release.yaml)** | `workflow_dispatch` — choose `coverde`, optional pre-release suffix | Runs the pinned prepare tool, pushes `coverde/chore/release-<version>`, and opens a release PR |
| **[Dart release PR check](.github/workflows/release-pr.yaml)** | Pull request to `main` when release manifests change | Runs `RIPPLE_PACKAGES`-scoped pre-publish checks when the PR title and branch match |
| **[Release tag on merge](.github/workflows/release-tag.yaml)** | Merged release PR to `main`; optional `workflow_dispatch` | Creates annotated tag `coverde-v<version>` on the merge commit |
| **[Publish Dart package](.github/workflows/publish.yaml)** | `workflow_dispatch` — choose package and `dry_run` | Pre-publish gate (`dry_run: true`) or OIDC live publish (`dry_run: false` on the matching tag ref) |

### Release runbook

1. **Prepare commits on `main`.** Merged work should use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) with scope `coverde-cli` so the prepare tool can include them.
2. **Prepare the release.** Run **Actions → Prepare Dart package release**, choose `coverde`, and leave **pre** empty for a stable release or set it to a suffix such as `dev`. The workflow checks out `main`, sets `RELEASE_PRE` from that input, and runs the prepare tool at the commit named in [prepare-release.yaml](.github/workflows/prepare-release.yaml) (`e9880e4e564482c5ae379402760af91d06c762bf`). It prepends a changelog, regenerates `package_data.dart`, then commits those files. It pushes `coverde/chore/release-<version>` and opens a PR titled `chore(coverde): release <version>`.
   - **Local writes:** `RIPPLE_PACKAGES=coverde ripple run release.prepare` (set `RELEASE_PRE=dev` for a `dev` pre-release)
   - **Local preview (dry-run):**
     ```bash
     dart run tools/prepare_package_release/prepare_package_release.dart \
       resolve \
       --cwd packages/coverde_cli \
       --tag-format '{name}-v{version}' \
       --scopes coverde-cli \
       --commit-types feat,fix,docs,refactor,perf,style,test,build,chore \
       --bumps-major '' \
       --bumps-minor feat!,fix! \
       --bumps-patch feat,fix \
       --bumps-build docs,refactor,perf,style,test,build,chore
     ```
     Add `--pre dev` for a `dev` pre-release. `--pre` wins over `RELEASE_PRE` when both are set.
3. **Review the release PR.** Confirm version, changelog, and generated `packageVersion`.
4. **Wait for release PR CI.** [Dart release PR check](.github/workflows/release-pr.yaml) runs repo-wide `format.gate` / `analyze.gate` (no `--preset`), then `RIPPLE_PACKAGES=coverde` on `test`, `pub-score.local`, and `dart pub publish --dry-run`. `RIPPLE_PACKAGES` narrows seeds only, so `test` still runs dependents of `coverde` that have tests.
5. **Merge the release PR** into `main`. [Release tag on merge](.github/workflows/release-tag.yaml) pushes `coverde-v<version>`.
6. **Publish to pub.dev.** Run **Actions → Publish Dart package**, choose **Use workflow from: Tags**, select `coverde-v<version>`, set `dry_run: false`, and approve `pub-dev-publish`. The workflow publishes via OIDC and polls pub.dev ([`tools/wait_for_pub_dev_version/wait_for_pub_dev_version.dart`](tools/wait_for_pub_dev_version/wait_for_pub_dev_version.dart)).
   - **Failure recovery:** If publish or the poll fails, the workflow deletes the tag. Recreate it with **Release tag on merge** (`workflow_dispatch` on `main`), then dispatch publish again.
   - **Pre-publish gate:** Dispatch the same workflow with `dry_run: true` to run the same pre-publish checks only.

`resolve` reads git tags, then applies the bump map to scoped commits. The stable tag is the highest `coverde-v*` version with no prerelease. Each suffix keeps the highest `<base>-<suffix>.<n>` tag that is strictly newer than that stable version; other pre-release tags are ignored. Impact is the highest matching commit since the stable tag. With no suffix, that impact is applied to the stable version. With `--pre`, an equal base continues that suffix's number and a higher base starts at `.1`. The changelog lists commits since the suffix tag when that suffix already exists, and since the stable tag otherwise. Preparation fails when that window has no scoped commit.

`release.prepare` passes coverde's `0.x` map (no constructor defaults in the tool):

- `--bumps-major` empty — resolve never produces `1.0.0`
- breaking `feat` / `fix` (`feat!`, `fix!`, or a `BREAKING CHANGE` footer) → minor (`0.4.0` → `0.5.0`, or `0.5.0-dev.1` with `--pre dev`)
- non-breaking `feat` or `fix` → patch (`0.4.0` → `0.4.1`)
- `docs`, `refactor`, `perf`, `style`, `test`, `build`, `chore` → build (`0.4.0` → `0.4.0+1`)

Highest matching component wins. A breaking type not listed as `type!` falls back to `type` (`chore!` still bumps build). A build impact cannot be published as a pre-release. Promoting to 1.x SemVer later is a `release.prepare` flag change (`--bumps-major feat!,fix!`, `--bumps-minor feat`, …).

### How CI scopes `release.check`

`release.check` in [`ripple.yaml`](ripple.yaml) is an unscoped `run:` gate and **rejects** `RIPPLE_PACKAGES`. Use it locally for the full repo.

CI runs the same steps without `--preset ci-pr`: `format.gate` and `analyze.gate` stay repo-wide; `RIPPLE_PACKAGES=coverde` scopes the seeds of `test`, `pub-score.local`, and `ripple exec --group publishable -- '{{dart}}' pub publish --dry-run`. `test` still runs dependents of `coverde` that have tests. Publish sets `RIPPLE_PACKAGES` for the whole check job, so `analyze.gate` there also analyzes dependents of `coverde`.

### Prepare tool flags

| Flag | Purpose |
| --- | --- |
| `--cwd` | Package root (`packages/coverde_cli`). |
| `--tag-format` | Embedded value: `'{name}-v{version}'` (for example `coverde-v0.4.1`). |
| `--scopes` | Embedded value: `coverde-cli`. |
| `resolve` | The only subcommand. Reads tags and scoped commits, then prints or applies the next version. |
| `--commit-types` | Embedded value: `feat,fix,docs,refactor,perf,style,test,build,chore`. Changelog inclusion filter. |
| `--bumps-major` | Embedded value: empty. Types that bump major. Required; empty opts out of `1.0.0`. |
| `--bumps-minor` | Embedded value: `feat!,fix!`. Types that bump minor. Required. |
| `--bumps-patch` | Embedded value: `feat,fix`. Types that bump patch. Required. |
| `--bumps-build` | Embedded value: `docs,refactor,perf,style,test,build,chore`. Types that bump `+N`. Required. |
| `--pre` | Optional suffix such as `dev`. Omit for a stable release. `RELEASE_PRE` is used when the flag is omitted. |
| `--allow-unsafe-bump` | Allow a pubspec version that is neither the stable release nor a pre-release channel head. A stable tag is still required. |
| `--apply` | Write `pubspec.yaml` and prepend `CHANGELOG.md`. Always passed by `release.prepare`. |

### Release tagging

Format:

```
coverde-v<version>
```

Examples: `coverde-v0.4.1`, `coverde-v0.4.1+1`. No extra `v` prefix beyond the historical `coverde-v` style.

When a tag is missing on `main`, run **Actions → Release tag on merge** on branch `main` and choose `coverde`.

[_docs_ripple_file]: https://github.com/mrverdant13/coverde/blob/main/ripple.yaml
[conventional_commit_specification_link]: https://www.conventionalcommits.org/en/v1.0.0/
[dart_link]: https://dart.dev/
