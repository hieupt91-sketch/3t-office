# Handoff: IOS-MAC-CATALYST-2911 — Designed for iPad (Mac support)

## What was done
- Enabled `SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = YES` in VNOfficeMobile Xcode project (Debug + Release configs)
- Bumped `CURRENT_PROJECT_VERSION` from 1 to 2 for App Store Connect acceptance
- No Mac Catalyst used — this is the lightweight "Designed for iPad" approach

## Build verification
- `xcodebuild build` for `generic/platform=iOS`: **BUILD SUCCEEDED**

## Test results
- Unit tests: **12 passed, 0 failures** (Phase1EngineTests)
- UI tests: **4 passed, 0 failures** (Phase1FlowUITests)
- Simulator: iPhone 17 (iOS 26.2)

## TestFlight upload
- Archive: **ARCHIVE SUCCEEDED**
- Export + upload: **Upload succeeded** (EXPORT SUCCEEDED)
- Warning (non-blocking): SDK version iOS 26.2 — starting April 2027, iOS 27 SDK required

## Commit
- `629d1640` on branch `mobile/ios-cl-2211`
- Not pushed (coordinator pushes)

## Files changed
- `ports/ios/VNOfficeMobile/VNOfficeMobile.xcodeproj/project.pbxproj`

## What Mac users get
The same iOS/iPadOS app now appears in TestFlight on Apple Silicon Macs under "iPhone & iPad Apps". It runs in iPad compatibility mode (windowed, touch-emulated via trackpad/mouse).
