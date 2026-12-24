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

## In Progress: 1.1.9 (stopped 2026-12-24, usage limit)

The owner approved fixing the three issues in fearmikey's !44806 comment (note 4568436420) plus the same-kind ones, then releasing 1.1.9.

- Done: fixes and version bump are on GitHub and GitLab `main` at `63cea9508040826eba25dbff056d535fcd8704c6`. `flutter analyze` is clean and all 324 tests passed.
- Done: `releases/1.1.9/TravelSpendPlus-1.1.9-legacy-update-4112.apk` is signed. It installed over 4102 on the emulator, kept the trip and shows v1.1.9+27.
- Not checked: the four fixes in the running app on the emulator.
- Started, result not seen: the NAS build in `~/travelspend-fdroid-119` (container `travelspend-fdroid-119`; `build.log`, `gates.log`, `out/`). `final.yml` there is the 1.1.9 recipe for codes 271, 272, 273 at the commit above.
- Not done: sign the three APKs and run `verify_apks`, tag `v1.1.9` on `63cea95`, GitHub release, update the !44806 recipe and description, fork pipeline, reply to fearmikey, update `docs/fdroid` and `releases/README.md`, remove the NAS directory and container.
- linsui wrote on 2026-12-23 that the MR is mostly ready, testing will take a long time, and new versions should be updated in this MR.
- Categories already saved with the label icon are not migrated. Their icon must be picked again once.

## Current State

- [GitHub release v1.1.8](https://github.com/zengtao227/TravelSpendPlus/releases/tag/v1.1.8) was published on 2026-12-23. The tag resolves to `ba20b140b59842349e0e0f5168006a1357b907d1` on GitHub and GitLab. All 319 tests passed. The APKs were built with the F-Droid Linux image and signed with the existing public key.
- [!44806](https://gitlab.com/fdroid/fdroiddata/-/merge_requests/44806) is open. Its recipe was updated from 1.1.7 to 1.1.8 (codes 261, 262, 263) at head `9dc5c00cc0c401f4216dcd554218402ff1964a47`. The [fork pipeline](https://gitlab.com/zengtao227/fdroiddata/-/pipelines/3240380720) passed all 9 jobs, with three reproducible-build matches.
- The `waiting-on-response` label was still set. The November update never answered linsui's 2026-09-15 request in the discussion. A reply was posted there on 2026-12-23. The author can't merge upstream.
- The F-Droid catalog still returns HTTP 404 for `com.zengtao.travelspendplus` (checked 2026-12-23).
- Daily budget rule, decided 2026-12-23: remaining budget divided by days left including today. Today's spending counts immediately.

## Next Steps

1. Wait for the F-Droid maintainers. Answer review comments in the discussion, not only in the description.
2. After the merge, verify the official catalog and APK. Only then use the F-Droid package URL as the app's download link.
3. Install `releases/1.1.8/TravelSpendPlus-1.1.8-legacy-update-4102.apk` over the old app on the owner's phone. The public APKs use a different signature and can't update it.

## Key Decisions

- Keep the public signing identity and reserve the existing `v1.1.6` tag and release assets. Version codes are `base*10+1..3`; `v1.1.8` uses `261`, `262` and `263`.
- Use the standard F-Droid source directory to keep the Flutter native build paths stable. Each recipe block builds the same set of targets and chooses the output for its specified architecture.
- GitHub is canonical. The application mirror is updated by its existing workflow. The original MR branch carries only the app's F-Droid metadata.

Review 时间：无。

验收标准：三个 APK 的签名复制验证通过，fork CI 通过，原 MR 合并，F-Droid 官方索引出现应用及安装包。
