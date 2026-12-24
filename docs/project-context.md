# BetteriHome

BetteriHome 1.2.0 (4) is one iPhone and iPad app for the Street house. The icon label is BetteriHome. The [repository](https://github.com/TeslaWarpDrive/streetpi), Xcode product `StreetPi`, code modules `StreetPi` and `StreetPiCore`, and bundle ID `com.streetfam.streetpi` stay the same.

Agents follow `AGENTS.md`. This file records decisions that are already closed.

## Design

Bradley approved the Briefing and ring-gauge layout on 2026-10-24, then rejected the warm near-black and orange glow the same day and picked Aurora. The remaining redesign through R5 is approved in BUILD-JOB.md; DNS Services categories and HomeKit/TV checks remain on hold.

The approved v3 Home opens with the household headline, checked time, and monitor and backup chips. The locator board and rows select the same live meter. Temperature comes first when available, followed by Processor, Memory, and Disk. Selection uses a white frame, an ivory row and two checks. The chart and its average, low and peak use the available hours of the last day. The detailed Pi pages retain ring gauges with plain labels.

The app is dark only. There is no light palette and no appearance switch.

Tabs are House, Ad blocker, Pi, and Settings. The iPad uses a sidebar.

Open straight to Home on the dark ground. The system launch storyboard has only a background.

Use the extra width on iPad for the board and rows side by side. Let large text wrap or scroll. The ad blocker follows `ad-blocker-v2.png`. Its overview opens as a sheet from Home and as the first page of the Ad blocker tab.

The only gradient is the Aurora glow family: the Home aura, the ring arcs, and the headline accent word (like “good”). No gradients elsewhere. There is no stock purple AI gradient.

The approved icon is the single universal 1024×1024 PNG in the app catalog. See `Design/AppIcon/README.md`.

Mock readings are illustrative. Never substitute them for missing values. Alerts never name a person.

## What stays

- Never change the Pi, the router, DNS, or port forwards.
- No Tailscale.
- Secrets live only in the iOS Keychain. Never commit a secret or print one.
- No analytics, ads, crash reporting, or tracking.
- No new dependency without asking.
- No Chinese-owned SDK or vendor.
- No unlicensed or GPL-3.0 code copied into the app.
- Plain-English copy.
- Accessibility and Reduce Motion. Status is never color alone.
- iOS 18 minimum. Swift 6. iPhone and iPad.
- `StreetPiCore` is pure Swift and must pass `swift test` on Linux. The app is a thin SwiftUI layer.
- Tests, previews, and snapshots use fixtures only and never call a real host. The running app shows live data: the Pi over the local network at home, then the away hostname, then the Away mailbox over https.
- ATS allows local networking for the Pi plus default https for the away hostname and the mailbox. Never set `NSAllowsArbitraryLoads`.
- Free sideload. CI produces an unsigned `.ipa` on the standard macOS runner.
- No widgets, Live Activities, Watch app, or TV app in v1.
- The design suite stays: SwiftUI Pro, Liquid Glass with a material fallback on older iOS, swift-snapshot-testing, and SF Symbols 7. Pow is unused.
- One app for the whole house. Face ID protects a destructive action, not a person.
