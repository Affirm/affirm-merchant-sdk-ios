# Releasing the iOS SDK

1. Create a separate version-bump PR for `AffirmSDK.podspec`, both SDK Info.plists, README/UPGRADE examples and CHANGELOG. Account for minimum-OS/API compatibility when choosing the version.
2. Pass the unit/UI workflows and `Validate Release Distribution`. The distribution workflow checks matching version fields and SPM symlinks, builds an isolated iOS SPM consumer and runs `pod lib lint` against local source before the tag exists.
3. Complete the merchant/device testing required for the flows being enabled. Simulator/build evidence does not prove a real UK identity-verification journey.
4. After review, merge and publication approval, create the GitHub release/tag at the exact merged commit. Use the podspec version without a `v` prefix: `s.source` derives its tag from `s.version`.
5. Dispatch `release-validation.yml` at that tag. It builds the SPM consumer from the tagged checkout and uses `pod spec lint` to download/build the exact Git source tag. Verify an app consumes that version via SPM or the README's direct Git-tag CocoaPods dependency.
6. Share the release URL and upgrade notes. No standalone binary is required by the source-based package manifest.

## CocoaPods distribution changed

Public Trunk stopped accepting new podspecs by default on December 2, 2026. Do not run the old `pod trunk push` process for an ordinary release. Existing registry versions remain available. New versions can use SPM or direct Git-tag CocoaPods/Carthage dependencies.

See the [official read-only plan](https://blog.cocoapods.org/CocoaPods-Specs-Repo/), [merged server enforcement](https://github.com/CocoaPods/trunk.cocoapods.org/pull/616), and [Git-tag dependency syntax](https://guides.cocoapods.org/using/the-podfile.html#from-a-podspec-in-the-root-of-a-library-repo).
