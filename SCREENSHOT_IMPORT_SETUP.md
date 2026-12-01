# Postlore: screenshot import integration

This copy is based on the uploaded PostloreWorkspace-main project. The existing AppModel, PostloreEngine, post editor, data modes, mascot and cosmetics remain in place.

## Run on your Mac
1. Keep the original project as a backup. Unzip the updated project into a separate folder.
2. Open `Postlore.xcodeproj` in Xcode (the app entry point remains RootView).
3. Select the Postlore scheme and an iPhone simulator, then build (Cmd+B) and run (Cmd+R).
4. Press the center + button. Import screenshots, enter numbers manually, or choose an existing post to update.
5. Review the OCR fields, then Continue to Save. Confirm the real title, publication date/time, duration and views in the existing post editor. If a quest question appears, answer it. Tap Save.
6. The saved post opens in the Posts tab. Check the new Post growth section; reimport the same video with changed analytics to see another snapshot. If the current recap is outdated, use its existing recap update action.

To test with your own screenshot, drag its PNG/JPEG file into the running simulator, then choose it in the Photos picker. Sample/demo and personal post histories stay separate. Switch to My posts in the You tab for personal data.

## Behavior
- Screenshot recognition uses the existing on-device Vision parser and logo asset.
- Confirmed data flows through the original validation, persistence, Fuel, baseline, recap and quest code. Recaps respect the original 24-hour eligibility delay and minimum five earlier posts for a classified Lore State.
- Updates retain old snapshots and never award new-post Fuel. Missing imported metrics are blank for the new snapshot, not copied from an earlier count or made zero. Title/date/URL and known duration are retained for an existing post.
- The new optional total-play-time and traffic-source fields persist in metric snapshots. A views history chart and reading timestamps are shown in post detail.
- The new-post editor checks existing fingerprints and same-title/same-minute records. A TikTok video URL gives a more stable identity, but screenshot-only duplicate detection cannot guarantee identity when titles/dates change.
- Publication dates are manually confirmed; icon-only or ambiguous OCR readings may require manual correction. The existing engine selects nearby-age snapshots and reports comparability, but does not guarantee age-matched history. No TikTok login/API or live synchronization is added.

## Modified files
- Postlore/App/RootView.swift
- Postlore/App/AppModel.swift
- Postlore/ScreenshotImportView.swift
- Postlore/Features/Posts/PostImportFlowView.swift (new)
- Postlore/Features/Posts/PostEditorView.swift
- Postlore/Features/Recap/PostDetailView.swift
- Postlore/Models/Models.swift
- Postlore/Services/PostloreEngine.swift
- PostloreTests/ScreenshotImportPersistenceTests.swift (new)

## Verification and limits
All Swift app and test source files passed `swiftc -frontend -parse`. A temporary Linux Swift package, with only UI-only color and relative-date formatting adapted for Linux, passed 32 business-rule tests (30 existing and 2 added screenshot-persistence tests). Those tests cover snapshot updates, no additional update Fuel, absent values, and compatibility with earlier PostMetrics JSON. The Apple AppModel relaunch test, SwiftUI typechecking/build, Vision OCR, and simulator interactions require Xcode/iOS SDK and were not executed here. This is an integrated source project, not a signed or installed app.
