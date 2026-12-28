---
name: deploy-app-store
description: >-
  Guides and automates building, versioning, archiving, and uploading updates of
  the Murdles Stickers iMessage sticker pack to App Store Connect. Use when the
  user wants to release a new version, bump version or build numbers, verify a
  Release build, resolve an App Store Improvement Notice, or submit an update to
  App Store Review.
---

# Deploy Murdles Stickers to the App Store

Runbook for releasing updates to the **Murdles Stickers** iMessage sticker pack.

## Project Metadata

- **Xcode Project**: `Murdles.xcodeproj`
- **Scheme**: `Murdles StickerPackExtension` (builds both `Murdles.app` and `Murdles StickerPackExtension.appex`)
- **Bundle Identifiers**:
  - Container app: `com.uncle.Murdles` (`Murdles/Info.plist`)
  - Extension: `com.uncle.Murdles.StickerPackExtension` (`Murdles StickerPackExtension/Info.plist`)
- **Apple Team ID**: `JL4F64QH99`

## Release Steps

### 1. Preflight Check

Verify installed Xcode and supported iOS deployment targets:

```bash
xcodebuild -version
xcodebuild -showsdks
```

Ensure `IPHONEOS_DEPLOYMENT_TARGET` in `Murdles.xcodeproj/project.pbxproj` is within the minimum deployment target supported by the installed Xcode version.

### 2. Bump Version / Build Number

Use [bump_version.sh](./scripts/bump_version.sh) so both targets stay in sync:

```bash
# Check current version and build across both targets
.agents/skills/deploy-app-store/scripts/bump_version.sh --show

# New App Store release version (resets build to 1)
.agents/skills/deploy-app-store/scripts/bump_version.sh 1.4

# Re-upload for an already-submitted version (increments build number)
.agents/skills/deploy-app-store/scripts/bump_version.sh 1.4
```

You can also pass an explicit build number: `bump_version.sh 1.4 3`.

### 3. Sticker Asset Updates (If Applicable)

Stickers live in `Murdles StickerPackExtension/Stickers.xcstickers/Sticker Pack.stickerpack/`.

- Formats: PNG, APNG, GIF, or JPEG (no alpha issues, ≤ 500 KB per sticker).
- `Contents.json` currently uses `"grid-size": "regular"` (recommended **408 × 408 px @3x** / 136 × 136 pt).

### 4. Verify Clean Release Build (Dry Run)

Run an unsigned Release build and verify the compiled app and extension metadata:

```bash
.agents/skills/deploy-app-store/scripts/archive_and_upload.sh --dry-run
```

Confirm `** BUILD SUCCEEDED **` and that `CFBundleShortVersionString`, `CFBundleVersion`, and `MinimumOSVersion` match across `Murdles.app` and `Murdles StickerPackExtension.appex`.

### 5. Archive and Upload to App Store Connect

#### Option A: Xcode Cloud (Automatic on Merge to `master`)

This repository is linked to an Xcode Cloud `Default` workflow via `Murdles.xcodeproj/xcshareddata/xcodecloud/manifest.json`. Pushing or merging a pull request to `master` automatically triggers the `Default` workflow, which currently runs **`Build - iOS`** (CI compile check). To make Xcode Cloud upload releases automatically, add an **Archive** action (Platform: **iOS**, Scheme: `Murdles StickerPackExtension`, Deployment Preparation: **App Store Connect**) in **Integrate → Manage Workflows… → Default**. Until that action is added, upload builds using **Option B** or **Option C**.

#### Option B: CLI (`xcodebuild`)

Requires running outside a restricted sandbox (keychain + Apple network access), with either an Apple Account signed into Xcode or App Store Connect API key env vars (`ASC_KEY_PATH`, `ASC_KEY_ID`, `ASC_ISSUER_ID`):

```bash
# Archive only (outputs /tmp/murdles-release/Murdles.xcarchive)
.agents/skills/deploy-app-store/scripts/archive_and_upload.sh --archive-only

# Archive and upload to App Store Connect using resources/ExportOptions.plist
.agents/skills/deploy-app-store/scripts/archive_and_upload.sh --upload
```

#### Option C: Xcode GUI Fallback

1. Open the project: `open Murdles.xcodeproj`
2. Check **Signing & Capabilities** for both `Murdles` and `Murdles StickerPackExtension` (Team `JL4F64QH99`, automatic signing enabled if needed).
3. Select **Any iOS Device (arm64)** as the run destination.
4. Choose **Product → Archive**.
5. In the Organizer window, click **Distribute App → App Store Connect → Upload**.

### 6. App Store Connect Submission Checklist

1. Wait for the uploaded build to finish processing under **TestFlight / Builds** in App Store Connect.
2. Create or select the matching iOS version (e.g., `1.3`) under **Distribution**.
3. Attach the processed build and fill in **What's New in This Version**.
4. Verify any required compliance fields (especially after multi-year gaps):
   - **App Privacy**: Privacy Policy URL is `https://github.com/SamSamskies/murdles-stickers/blob/master/PRIVACY.md` (from [PRIVACY.md](../../../PRIVACY.md)), and data collection is **"No, we do not collect data from this app"**.
   - **Export Compliance**: `ITSAppUsesNonExemptEncryption` is set to `false` in `Murdles/Info.plist` so uploads clear Export Compliance automatically (if prompted manually, select **"None of the algorithms mentioned above"**).
   - **Screenshots**: Ready-to-upload opaque 24-bit RGB PNGs (`hasAlpha: no`) are committed in [screenshots/](../../../screenshots):
     - **iPhone with Dynamic Island (medium display) (`1206 × 2622`)**: `screenshots/iphone_01_imessage_chat.png`, `screenshots/iphone_02_sticker_pack.png`
     - **13-inch iPad displays (`2064 × 2752`)**: `screenshots/ipad_13_01_imessage_chat.png`, `screenshots/ipad_13_02_sticker_pack.png`
     - Upload each pair to **both** the main **Previews and Screenshots** section and the **iMessage App** section for its display size.
   - **Age Rating** and **EU Trader Status** (if distributing in the EU).
5. Click **Add for Review** → **Submit to App Review**. (For App Store Improvement Notices, approval of the new version automatically resolves the notice.)

### 7. Commit and Tag

Once the release is validated/submitted:

```bash
git add -A
git commit -m "v <short_version>"
git tag "v<short_version>"
```

## Common Pitfalls

- **Unsupported `IPHONEOS_DEPLOYMENT_TARGET`**: Newer Xcode releases drop older minimum iOS targets (e.g., Xcode 27.2 requires ≥ `15.0`). Update `IPHONEOS_DEPLOYMENT_TARGET` in `Murdles.xcodeproj/project.pbxproj` if a dry run reports an unsupported deployment target.
- **Version mismatch (`ITMS-90362`)**: `Murdles/Info.plist` and `Murdles StickerPackExtension/Info.plist` must always have identical `CFBundleShortVersionString` and `CFBundleVersion`. Always use `bump_version.sh`.
- **Capability regression (`ITMS-90109`)**: Leave `UIRequiredDeviceCapabilities` in `Murdles/Info.plist` untouched so updates do not reject previously supported devices during App Store validation.
