# TravelSpendPlus F-Droid first inclusion

## Completed

- Verified that GitHub and the GitLab mirror resolve `v1.1.6` to `ee2a9c7e507fbddaa1e2528bd5911096ddf5d629`. Verified the package, ABI, version code and existing public signer of all three reference APKs.
- Matched the previous reviewer's reproducibility failure to the APK difference. The old recipe compiled one ABI per run, while the reference APKs contained the native asset manifest for all three. A rebuild from the same `v1.1.6` source in a different directory also revealed the checkout path embedded in `libapp.so` and differences in `libdartjni.so`.
- Prepared the `1.1.7+25` maintenance release. `flutter analyze` reported no issues and all 299 tests passed. The staged release tree is `8bc615321a820422c7987975ef3b130611baf535`.
- Built all three `1.1.7` ABI splits at the standard F-Droid checkout path. Signed them on the Mac with the existing public key. `fdroidserver.common.verify_apks` matched all three signatures against the Linux pre-tag outputs after signing with `--alignment-preserved true`.
- Published [GitHub release v1.1.7](https://github.com/zengtao227/TravelSpendPlus/releases/tag/v1.1.7). GitHub and GitLab resolve the immutable tag to `56a69ee686938857055dad7597df44afb62e890c`. The three published files match the verified local copies byte-for-byte.
- Rebuilt from the GitLab mirror with the final F-Droid recipe. F-Droid verified the published reference signature and allowed signer for code 251. The independent build reproduced all three unsigned APK hashes, and the published signatures match those exact outputs for codes 251, 252 and 253.
- Pushed the first 1.1.7 recipe as fork commit `6b287ca3d3130c100d8ee4bb9396df893d3da57a`. Its fork pipeline passed all nine jobs. Updated the app's release runbook and recipe in GitHub commit `7ca4fc3`.
- Addressed the [latest review comment](https://gitlab.com/fdroid/fdroiddata/-/merge_requests/44806#note_3837018050) by reading the Flutter SDK commit from `app/.metadata` in the tagged source. The recipe extracts `84fc5cbb223bc12f83d65b647ff8a56caf779ffd` (Flutter 3.44.7) before starting each ABI build. Local schema, lint and extraction passed. Fork commit `e54700902ba4970cfbeb0ef940fee36c404fc573` contains that recipe. GitHub main commit `7db0163` updates the recipe copy and release runbook.
- [Final fork pipeline](https://gitlab.com/zengtao227/fdroiddata/-/pipelines/3097282102) passed all 9 jobs on `e54700902ba4970cfbeb0ef940fee36c404fc573`, including all three signature comparisons and the APK scan. Code quality artifacts only have severity `info`.
- Updated and reopened [the original MR !44806](https://gitlab.com/fdroid/fdroiddata/-/merge_requests/44806) on 2026-11-21 at 11:59 CET. The MR is open with the final commit and one added metadata file. It shows no conflicts or blocking discussions. The author cannot merge into upstream.
- The [MR pipeline in the fork](https://gitlab.com/zengtao227/fdroiddata/-/pipelines/3097312554) passed all 9 jobs. Maintainer `linsui` then rebased the submission to upstream `92d859d203813062cd78b0a9700db12d3f619b23`, making the new MR head `be8e3d725cd44d9e03e9f4ad0f8f53864905fed8`. The recipe at that head is byte-for-byte identical to the validated fork candidate. The MR still adds one metadata file.
- The [pipeline in the official F-Droid project](https://gitlab.com/fdroid/fdroiddata/-/pipelines/3097542009) passed all 9 jobs at 14:53 CET. Official traces confirm three binary matches with the allowed developer signer. The only reports over informational severity were three instances of `android.permission.INTERNET`. Updated the MR description to link that pipeline and explain the optional Frankfurter exchange-rate lookup and manual offline entry.

## Current State

- [!44806](https://gitlab.com/fdroid/fdroiddata/-/merge_requests/44806) is open awaiting F-Droid maintainers' merge. Its header is green with official-project pipeline `3097542009` for the rebased head. The original `waiting-on-response` label remains, and the requested change, CI evidence and permission explanation are present in the description. The author has no upstream merge permission.
- The F-Droid active catalog currently returns HTTP 404 for `com.zengtao.travelspendplus`.
- The final recipe is `candidate-sdk-pin-canonical.yml` in `/private/tmp/travelspend-fdroid.lvdHc8`, SHA-256 `d4be967ca83c41d88f0794e39074f9c21cecb3862dd5fae47571660a90a20904`. The remote file matches byte-for-byte. The fork adds only the app's metadata file compared with upstream.
- The task directory contains the build log `linux-postrelease-1.1.7.log`, earlier logs, the MR draft and `preflight-evidence.md`. Official validation used the disposable NAS container `travelspend-fdroid-20261121` and image digest `sha256:1ea8bef1820bff06c2974e31b4fc4c79c364cd24231b86e71fa4b926797e0dac`.

- Unreleased on `main` since 2026-12-23: fixes for stale exchange rates after a currency switch, unusable "mark as spent" amounts, duplicate or lost photos, partial backup imports, scroll position resets and clipped budgets. All 314 tests pass. The version stays `1.1.7+25` with no new tag while !44806 is pending.

## Next Steps

1. F-Droid maintainers review and merge !44806. If they request changes, work from the current rebased MR branch.
2. Verify the official catalog and APK after the publish cycle. Only then use the F-Droid package URL as the app's download link.

3. After !44806 is merged, release the unreleased fixes as a new version.
4. The owner still has to decide how the daily remaining budget should be calculated. It was left unchanged.

## Key Decisions

- Keep the public signing identity and reserve the existing `v1.1.6` tag and release assets. Use version codes `251`, `252` and `253` for the three public `v1.1.7` packages.
- Use the standard F-Droid source directory to keep the Flutter native build paths stable. Each recipe block builds the same set of targets and chooses the output for its specified architecture.
- GitHub is canonical. The application mirror is updated by its existing workflow. The original MR branch carries only the app's F-Droid metadata.

Review 时间：无。

验收标准：三个 APK 的签名复制验证通过，fork CI 通过，原 MR 合并，F-Droid 官方索引出现应用及安装包。
