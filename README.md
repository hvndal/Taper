# Prism

A live atlas of natural events on a globe. SwiftUI, iOS 17 and later. No accounts, API keys, servers or third-party libraries.

## Open it

1. Open `Prism.xcodeproj` (CI commits it). To regenerate it: `brew install xcodegen && xcodegen generate`.
2. In Signing & Capabilities, choose your team for `Prism` and `PrismWidgets`. Both use the app group `group.com.hvndal.prism`.
3. Run the `Prism` scheme. It uses `App/Resources/Prism.storekit`, so the purchase can be tried without App Store Connect.

Launch arguments: `-demo` uses the bundled data with the clock fixed at 2027-01-01 16:45 UTC. `-screen <name>` opens one screen.

## Layout

| Folder | Contents |
| --- | --- |
| `Core/` | `PrismCore` package: feeds, caching, analysis. Test with `swift test` |
| `App/` | The app |
| `Widgets/` | Home Screen and Lock Screen widgets |
| `UITests/` | One screenshot per screen, saved by CI to `docs/screenshots/` |

## Data

USGS (earthquakes), NASA EONET and FIRMS, NOAA National Hurricane Center, National Weather Service and Space Weather Prediction Center, GDACS, and CelesTrak. Satellite positions are approximate. Prism is not an emergency alert service.

The files in `App/Resources/Demo/` are real responses from these feeds, trimmed. Most were taken on 1 January 2027; the station orbits are a copy from 29 November 2026.

## Free and Pro

All hazard information is free. Prism Pro is a one-time purchase that adds unlimited watched places, replay, and widgets for watched places.
