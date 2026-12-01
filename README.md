# Postlore

A SwiftUI iOS companion for TikTok creators. Each post gets a plain-language recap, a Lore State compared with the creator's own history, and one quest to try next. Fuel rewards effort, never views.

## Run
1. Open `Postlore.xcodeproj` in Xcode 16 or later (built with Xcode 27.2).
2. Pick the **Postlore** scheme and an iPhone simulator. iOS 17.0 or later.
3. Run (⌘R). Tests: ⌘U.

For a physical device, set your team under Signing & Capabilities.

## Structure
- `Postlore/Models`: entities and tunable rules (`Config.swift`: Lore thresholds, baseline size, recap delay, Fuel values).
- `Postlore/Services`: pure business logic: `LoreClassifier`, `Analytics`, `Signals`, `QuestEngine`/`QuestLibrary`, `FuelLedger`, `JourneyService`, `PostloreEngine` (all state changes), `DemoSeeder`, `NotificationService`, `JSONStore`.
- `Postlore/Features`: Onboarding, Home, Posts, Recap, Journey, Settings.
- `Postlore/DesignSystem`: palette, type, components, the vector avatar, cosmic scenes.
- `PostloreTests`: business-rule tests (Swift Testing).

## Data
Demo data and personal data are stored in separate JSON files in Application Support, only on the device. There's no TikTok integration. `DataProviders.swift` describes the boundary for a future authorized one.

## Debug screens
In Debug builds, the launch argument `-PLScreen <name>` opens a screen with in-memory demo data (`onboarding`, `empty`, `newcreator`, `pending`, `learning`, `posts`, `journey`, `you`, `settings`, `add`, `quest`, `liftoff`, `eclipse`, `orbit`, `galaxy`, `supernova`). It never touches saved data.

## Web prototype
`upload.html` and `src/` hold the earlier web Upload screen this app grew from. They aren't part of the iOS build.
