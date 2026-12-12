## 0.5.0

 - **BREAKING FEAT**: require Dart 3.7 ([#365](https://github.com/mrverdant13/coverde/issues/365)). ([076e3bb1](https://github.com/mrverdant13/coverde/commit/076e3bb16b0ad38d37e3592de1ded4f5162a19a8))
 - **BREAKING FEAT**: require Dart 3.8 ([#384](https://github.com/mrverdant13/coverde/issues/384)). ([0bc21bd1](https://github.com/mrverdant13/coverde/commit/0bc21bd1826fd774b5eab0fdbfcc503a5e596ede))
 - **BREAKING FEAT**: require Dart 3.10 ([#385](https://github.com/mrverdant13/coverde/issues/385)). ([ec269d88](https://github.com/mrverdant13/coverde/commit/ec269d88a25661bb0e2ab56859eced765674afa9))
 - **BREAKING FEAT**: remove the deprecated filter command ([#389](https://github.com/mrverdant13/coverde/issues/389)). ([b647a832](https://github.com/mrverdant13/coverde/commit/b647a8328f5d5d92e4ad57544b2cdca204af6540))
 - **BREAKING FEAT**: replace report with report lcov-html ([#390](https://github.com/mrverdant13/coverde/issues/390)). ([a75308d3](https://github.com/mrverdant13/coverde/commit/a75308d37a610806b401d059a137aeb45bc5509e))
 - **BREAKING FEAT**: replace value with report console ([#391](https://github.com/mrverdant13/coverde/issues/391)). ([90e7bf0f](https://github.com/mrverdant13/coverde/commit/90e7bf0f7f6fcc62112642e59d12578146b5c997))
 - **BREAKING FEAT**: show uncovered lines from check ([#393](https://github.com/mrverdant13/coverde/issues/393)). ([719d9eeb](https://github.com/mrverdant13/coverde/commit/719d9eebc9223051a58e493e206b0d382e3d3018))
 - **BREAKING FEAT**: add report custom and remove render ([#394](https://github.com/mrverdant13/coverde/issues/394)). ([6c601ba9](https://github.com/mrverdant13/coverde/commit/6c601ba98a3c1d23b64ad23f1d6fbb03a0eebea2))
 - **BREAKING FEAT**: add --verbose and make update checks a flag ([#422](https://github.com/mrverdant13/coverde/issues/422)). ([d04b6702](https://github.com/mrverdant13/coverde/commit/d04b6702ddcb5ee3f41884f8c996c42197135b33))
 - **BREAKING FEAT**: prompt updates from the hosted execution scope ([#447](https://github.com/mrverdant13/coverde/issues/447)). ([e2ce819e](https://github.com/mrverdant13/coverde/commit/e2ce819eeccba9f7fc234b8b6ea5244d9783f83a))
 - **FEAT**: load a transform preset from another coverde.yaml ([#363](https://github.com/mrverdant13/coverde/issues/363)). ([477afcad](https://github.com/mrverdant13/coverde/commit/477afcad7354a0f2773d84dfda45889e214246d3))
 - **FEAT**: select coverage thresholds by name ([#368](https://github.com/mrverdant13/coverde/issues/368)). ([f6662e76](https://github.com/mrverdant13/coverde/commit/f6662e7648dfa3038896b3f2b11444b90982e4ab))
 - **FEAT**: parse function coverage ([#381](https://github.com/mrverdant13/coverde/issues/381)). ([fdfe69ad](https://github.com/mrverdant13/coverde/commit/fdfe69add45b6102af2527a5f1f51a5116db2893))
 - **FEAT**: parse branch coverage ([#382](https://github.com/mrverdant13/coverde/issues/382)). ([67275b9b](https://github.com/mrverdant13/coverde/commit/67275b9b603ccda26781a06920b0a7ce66efdd72))
 - **FEAT**: render named Liquid coverage reports ([#383](https://github.com/mrverdant13/coverde/issues/383)). ([209cfa09](https://github.com/mrverdant13/coverde/commit/209cfa097cd1f9b9a0f18add2bd4a9319d6eeb82))
 - **FEAT**: log an unknown CLI execution scope ([#437](https://github.com/mrverdant13/coverde/issues/437)). ([f72f8f2c](https://github.com/mrverdant13/coverde/commit/f72f8f2c4f2cf164097d82921afa3235f2e1922d))
 - **FEAT**: log a dart install execution scope ([#438](https://github.com/mrverdant13/coverde/issues/438)). ([bdd6f255](https://github.com/mrverdant13/coverde/commit/bdd6f255843874a61ccc49ca62877c888f7b3436))
 - **FEAT**: log a dart pub global activate execution scope ([#439](https://github.com/mrverdant13/coverde/issues/439)). ([ef6fc200](https://github.com/mrverdant13/coverde/commit/ef6fc20098ba4e720fb3265058cd1db9b07fb0bc))
 - **FEAT**: resolve execution scope from the install registries ([#441](https://github.com/mrverdant13/coverde/issues/441)). ([fec7debd](https://github.com/mrverdant13/coverde/commit/fec7debdc92e9913f4bf1a01c92edbbf12361c21))
 - **FEAT**: print the package version ([#449](https://github.com/mrverdant13/coverde/issues/449)). ([7597ce90](https://github.com/mrverdant13/coverde/commit/7597ce90a44549be837ee4029451000b7b8c71a1))
 - **FIX**: preserve coverage path context ([#378](https://github.com/mrverdant13/coverde/issues/378)). ([9230b54b](https://github.com/mrverdant13/coverde/commit/9230b54ba6f9450938f4f3ebb4269530fdae43df))
 - **FIX**: merge coverage files that differ only by separator ([#380](https://github.com/mrverdant13/coverde/issues/380)). ([bda139af](https://github.com/mrverdant13/coverde/commit/bda139afca7f84928386ffa1f400f4929b880a31))
 - **FIX**: harden optimize_tests e2e on Windows ([#388](https://github.com/mrverdant13/coverde/issues/388)). ([03b2ac56](https://github.com/mrverdant13/coverde/commit/03b2ac567a66aece435ee18878a29ed2b2833d0f))
 - **FIX**: attribute the lcov-html report to coverde ([#409](https://github.com/mrverdant13/coverde/issues/409)). ([0e15b617](https://github.com/mrverdant13/coverde/commit/0e15b6176db6bbab7df9663281dc66cfbc614dd6))
 - **FIX**: open lcov-html functions on the recorded line ([#410](https://github.com/mrverdant13/coverde/issues/410)). ([9d2ec083](https://github.com/mrverdant13/coverde/commit/9d2ec0834d238530a9490c625225ee161a1fd78d))
 - **FIX**: leave unmeasured lcov-html counts blank ([#411](https://github.com/mrverdant13/coverde/issues/411)). ([41136ffa](https://github.com/mrverdant13/coverde/commit/41136ffab57f12b359c77ae37115dedaf3f6310f))
 - **FIX**: restore the logger level and reserve negated flag names ([#423](https://github.com/mrverdant13/coverde/issues/423)). ([8d10035d](https://github.com/mrverdant13/coverde/commit/8d10035d7e26e38de327cc82991787c2f98dbfc6))
 - **TEST**: bump very_good_analysis from 10.3.0 to 11.0.0 in E2E tests ([#347](https://github.com/mrverdant13/coverde/issues/347)). ([112ae135](https://github.com/mrverdant13/coverde/commit/112ae1358fb3fb0106334d46e6990cebeaff7178))
 - **TEST**: nest e2e package under e2e/suite ([#354](https://github.com/mrverdant13/coverde/issues/354)). ([0764d92b](https://github.com/mrverdant13/coverde/commit/0764d92bd6b306f0d57e837dcef6a50d461ba9c7))
 - **TEST**: add e2e min-SDK consumer smoke ([#355](https://github.com/mrverdant13/coverde/issues/355)). ([e13f9064](https://github.com/mrverdant13/coverde/commit/e13f90643b40a12ad1e26b6a4ec77487a66f238b))
 - **TEST**: golden e2e coverage for render reports ([#387](https://github.com/mrverdant13/coverde/issues/387)). ([8642e163](https://github.com/mrverdant13/coverde/commit/8642e1633de6dd2ae3fcc4357236f021a526141a))
 - **TEST**: prove transform appends wait on the output lock ([#419](https://github.com/mrverdant13/coverde/issues/419)). ([9e853b36](https://github.com/mrverdant13/coverde/commit/9e853b36e6a9570b910dbbb76c5c68b3bf445820))
 - **DOCS**: update the published README ([#372](https://github.com/mrverdant13/coverde/issues/372)). ([27ac30f7](https://github.com/mrverdant13/coverde/commit/27ac30f78f9e494cd1b37a9c398a7e2218f853e3))
 - **DOCS**: document report subcommands ([#397](https://github.com/mrverdant13/coverde/issues/397)). ([e5b18e3b](https://github.com/mrverdant13/coverde/commit/e5b18e3b614108d4d31382ef70ad55218e278030))
 - **DOCS**: regenerate README example images ([#400](https://github.com/mrverdant13/coverde/issues/400)). ([34a35700](https://github.com/mrverdant13/coverde/commit/34a35700d73782a0b0b1a72a957ba5f0290d0deb))
 - **DOCS**: describe lcov-html directory pages ([#412](https://github.com/mrverdant13/coverde/issues/412)). ([7fc09f95](https://github.com/mrverdant13/coverde/commit/7fc09f958c1519e7baee3aa980d3a7db6b83cf19))
 - **DOCS**: point the coverage badge at the coverde flag ([#458](https://github.com/mrverdant13/coverde/issues/458)). ([696855e9](https://github.com/mrverdant13/coverde/commit/696855e903f83a182597d48c537e245acd1ca265))
 - **BREAKING REFACTOR**: replace coverage entities with the streamed model ([#379](https://github.com/mrverdant13/coverde/issues/379)). ([bb749709](https://github.com/mrverdant13/coverde/commit/bb74970924c93826e32ed025b8bc3fb74a24b465))
 - **REFACTOR**: move HTML report generation off coverage entities ([#373](https://github.com/mrverdant13/coverde/issues/373)). ([3c6ee329](https://github.com/mrverdant13/coverde/commit/3c6ee329eb113c7bf5db732a23a6ef2b62c167e0))
 - **BUILD**: open the code_builder version constraint ([#366](https://github.com/mrverdant13/coverde/issues/366)). ([fd168af0](https://github.com/mrverdant13/coverde/commit/fd168af09c3d74463845db4b993ec2b6f0a33585))
 - **CHORE**: bump very_good_analysis to 11.0.0 ([#353](https://github.com/mrverdant13/coverde/issues/353)). ([3d13badf](https://github.com/mrverdant13/coverde/commit/3d13badfa6392146151ed43f4da0fb07dc6f1f29))
 - **CHORE**: bump build to 5.0.0 ([#407](https://github.com/mrverdant13/coverde/issues/407)). ([d1f72073](https://github.com/mrverdant13/coverde/commit/d1f72073c45786c30af1e06a0b6809e271e1bef4))
 - **CHORE**: drop the unused assets generator ([#450](https://github.com/mrverdant13/coverde/issues/450)). ([c4ce44bc](https://github.com/mrverdant13/coverde/commit/c4ce44bcc049fb81cde113185345153e791111ec))

## 0.5.0-dev.3

 - **BREAKING FEAT**: prompt updates from the hosted execution scope ([#447](https://github.com/mrverdant13/coverde/issues/447)). ([e2ce819e](https://github.com/mrverdant13/coverde/commit/e2ce819eeccba9f7fc234b8b6ea5244d9783f83a))

## 0.5.0-dev.2

 - **FEAT**: log an unknown CLI execution scope ([#437](https://github.com/mrverdant13/coverde/issues/437)). ([f72f8f2c](https://github.com/mrverdant13/coverde/commit/f72f8f2c4f2cf164097d82921afa3235f2e1922d))
 - **FEAT**: log a `dart install` execution scope ([#438](https://github.com/mrverdant13/coverde/issues/438), [#441](https://github.com/mrverdant13/coverde/issues/441)). ([bdd6f255](https://github.com/mrverdant13/coverde/commit/bdd6f255843874a61ccc49ca62877c888f7b3436), [fec7debd](https://github.com/mrverdant13/coverde/commit/fec7debdc92e9913f4bf1a01c92edbbf12361c21))
 - **FEAT**: log a `dart pub global activate` execution scope ([#439](https://github.com/mrverdant13/coverde/issues/439), [#441](https://github.com/mrverdant13/coverde/issues/441)). ([ef6fc200](https://github.com/mrverdant13/coverde/commit/ef6fc20098ba4e720fb3265058cd1db9b07fb0bc), [fec7debd](https://github.com/mrverdant13/coverde/commit/fec7debdc92e9913f4bf1a01c92edbbf12361c21))

## 0.5.0-dev.1

- **BREAKING FEAT**: require Dart 3.10 ([#385](https://github.com/mrverdant13/coverde/issues/385)). ([ec269d88](https://github.com/mrverdant13/coverde/commit/ec269d88a25661bb0e2ab56859eced765674afa9))
- **BREAKING FEAT**: remove the deprecated `filter` command ([#389](https://github.com/mrverdant13/coverde/issues/389)). ([b647a832](https://github.com/mrverdant13/coverde/commit/b647a8328f5d5d92e4ad57544b2cdca204af6540))
- **BREAKING FEAT**: replace `report` with `report lcov-html` ([#390](https://github.com/mrverdant13/coverde/issues/390), [#409](https://github.com/mrverdant13/coverde/issues/409), [#410](https://github.com/mrverdant13/coverde/issues/410), [#411](https://github.com/mrverdant13/coverde/issues/411)). ([a75308d3](https://github.com/mrverdant13/coverde/commit/a75308d37a610806b401d059a137aeb45bc5509e) , [0e15b617](https://github.com/mrverdant13/coverde/commit/0e15b6176db6bbab7df9663281dc66cfbc614dd6), [9d2ec083](https://github.com/mrverdant13/coverde/commit/9d2ec0834d238530a9490c625225ee161a1fd78d), [41136ffa](https://github.com/mrverdant13/coverde/commit/41136ffab57f12b359c77ae37115dedaf3f6310f))
- **BREAKING FEAT**: replace `value` with `report console` ([#391](https://github.com/mrverdant13/coverde/issues/391)). ([90e7bf0f](https://github.com/mrverdant13/coverde/commit/90e7bf0f7f6fcc62112642e59d12578146b5c997))
- **BREAKING FEAT**: show uncovered lines from `check` ([#393](https://github.com/mrverdant13/coverde/issues/393)). ([719d9eeb](https://github.com/mrverdant13/coverde/commit/719d9eebc9223051a58e493e206b0d382e3d3018))
- **BREAKING FEAT**: add `report custom` ([#383](https://github.com/mrverdant13/coverde/issues/383)). ([209cfa09](https://github.com/mrverdant13/coverde/commit/209cfa097cd1f9b9a0f18add2bd4a9319d6eeb82), [#394](https://github.com/mrverdant13/coverde/issues/394)). ([6c601ba9](https://github.com/mrverdant13/coverde/commit/6c601ba98a3c1d23b64ad23f1d6fbb03a0eebea2))
- **BREAKING FEAT**: add `--verbose` and make update checks a flag ([#422](https://github.com/mrverdant13/coverde/issues/422)). ([d04b6702](https://github.com/mrverdant13/coverde/commit/d04b6702ddcb5ee3f41884f8c996c42197135b33))
- **FEAT**: load a transform preset from another `coverde.yaml` ([#363](https://github.com/mrverdant13/coverde/issues/363)). ([477afcad](https://github.com/mrverdant13/coverde/commit/477afcad7354a0f2773d84dfda45889e214246d3))
- **FEAT**: select coverage thresholds by name ([#368](https://github.com/mrverdant13/coverde/issues/368)). ([f6662e76](https://github.com/mrverdant13/coverde/commit/f6662e7648dfa3038896b3f2b11444b90982e4ab))
- **FEAT**: parse function coverage ([#381](https://github.com/mrverdant13/coverde/issues/381)). ([fdfe69ad](https://github.com/mrverdant13/coverde/commit/fdfe69add45b6102af2527a5f1f51a5116db2893))
- **FEAT**: parse branch coverage ([#382](https://github.com/mrverdant13/coverde/issues/382)). ([67275b9b](https://github.com/mrverdant13/coverde/commit/67275b9b603ccda26781a06920b0a7ce66efdd72))
- **FIX**: preserve coverage path context ([#378](https://github.com/mrverdant13/coverde/issues/378)). ([9230b54b](https://github.com/mrverdant13/coverde/commit/9230b54ba6f9450938f4f3ebb4269530fdae43df))
- **FIX**: merge coverage files that differ only by separator ([#380](https://github.com/mrverdant13/coverde/issues/380)). ([bda139af](https://github.com/mrverdant13/coverde/commit/bda139afca7f84928386ffa1f400f4929b880a31))
- **FIX**: restore the logger level and reserve negated flag names ([#423](https://github.com/mrverdant13/coverde/issues/423)). ([8d10035d](https://github.com/mrverdant13/coverde/commit/8d10035d7e26e38de327cc82991787c2f98dbfc6))
- **TEST**: add e2e min-SDK consumer smoke ([#355](https://github.com/mrverdant13/coverde/issues/355)). ([e13f9064](https://github.com/mrverdant13/coverde/commit/e13f90643b40a12ad1e26b6a4ec77487a66f238b))
- **TEST**: harden `optimize_tests` e2e on Windows ([#388](https://github.com/mrverdant13/coverde/issues/388)). ([03b2ac56](https://github.com/mrverdant13/coverde/commit/03b2ac567a66aece435ee18878a29ed2b2833d0f))
- **TEST**: prove transform appends wait on the output lock ([#419](https://github.com/mrverdant13/coverde/issues/419)). ([9e853b36](https://github.com/mrverdant13/coverde/commit/9e853b36e6a9570b910dbbb76c5c68b3bf445820))
- **DOCS**: regenerate README example images ([#400](https://github.com/mrverdant13/coverde/issues/400)). ([34a35700](https://github.com/mrverdant13/coverde/commit/34a35700d73782a0b0b1a72a957ba5f0290d0deb))

## 0.4.1

- **FEAT**: add wider support for analyzer v12-v14 ([#320](https://github.com/mrverdant13/coverde/issues/320)). ([7f9d154c](https://github.com/mrverdant13/coverde/commit/7f9d154c6eb9eb3de74c0f09298770e5c58d3810))

## 0.4.0

- **BREAKING FEAT**: require analyzer v11+ (#306).
- **FEAT**: add test sharding support with `--total-shards` and `--shard-index` options to `optimize-tests` command (#303).
- **FEAT**: add `transform` command (#276).
- **FEAT**: support transformation presets in `coverde.yaml` to be used in `transform` command (#278).
- **CHORE**: deprecate `filter` command in favor of `transform` command (#280).

## 0.3.0+1

- **CHORE**: use git-based dependencies for tools (#256).

## 0.3.0

- **BREAKING FEAT**: use `base-directory` option instead of `paths-parent` option in `filter` command (#158).
- **BREAKING FEAT**: add `--dry-run` flag to `remove` command to preview deletions without actually deleting (#214).
- **FIX**: use platform-dependent path handling (#82).
- **FIX**: validate regex patterns in `filter` command (#212).
- **FIX**: validate threshold values in `report` command (#212).
- **FIX**: proper file deletions (#221).
- **FIX**: validate log level values in `check` and `value` commands (#222).
- **FEAT**: safer and optional update checks (#226, #232).
- **FEAT**: use Dart 3.5.0 as minimum SDK version (#114).
- **FEAT**: add `optimize-tests` command (#115).
- **FEAT**: add `file-coverage-log-level` option to `check` and `value` commands (#118).
- **FEAT**: add file locking to `filter` command to prevent race conditions when multiple processes write to the same output file (#211).
- **FEAT**: add wider support for analyzer package v8 (#233).
- **PERF**: use streaming parser for trace files (#217).
- **REFACTOR**: use `mason_logger` package for logging (#216).
- **REFACTOR**: deterministic OS detection (#219, #223).

## 0.2.0+2

- **FEAT**: optional prefix for filtered paths (#69).
- **DOCS**: update README (#70).
- **DOCS**: add topics and screenshots to Pub docs (#71).

## 0.2.0+1

- **FIX**: use proper version for update check (#67).

## 0.2.0

- **FEAT**: require Dart 3 (#52).
- **REFACTOR**: solve typos (#63).
- **FIX**: keep relative paths when filtering (#60).
- **DOCS**: use representative usage examples (#61).
- **DOCS**: update links and references (#58).

## 0.1.0+1

- **FIX**: use proper version for update check.
- **DOCS**: set README images URLs.

## 0.1.0

- **FEAT**: create `check` command.
- **FEAT**: create `filter` command.
- **FEAT**: create `remove` command.
- **FEAT**: create `report` command.
- **FEAT**: create `value` command.
- **TEST**: ensure 100% test coverage.
