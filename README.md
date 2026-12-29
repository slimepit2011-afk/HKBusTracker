<p align="center">
  <img src="logo.png" alt="HK Bus Tracker Logo" width="128" />
</p>

<h1 align="center">HK Bus Tracker v3.1（香港交通實時導航）</h1>

<p align="center">
  Native SwiftUI + MapKit Hong Kong transit tracker &amp; 4-round RAPTOR trip planner for <strong>iOS 17+</strong> &amp; <strong>macOS 14+</strong>.<br/>
  All 8 HK modes · Joint-route merging · MTR best carriage &amp; exit guide · Live TD traffic alerts · HKO rain-smart routing · Widgets, Live Activities, Siri &amp; Menu Bar.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-iOS%2017%2B%20%7C%20macOS%2014%2B-0A84FF?style=flat-square&logo=apple" alt="Platform" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift" />
  <img src="https://img.shields.io/badge/HK%20Transit-8%20Modes-34C759?style=flat-square" alt="Modes" />
  <img src="https://img.shields.io/badge/API%20Key-None%20Required-5856D6?style=flat-square" alt="No API Key" />
  <img src="https://img.shields.io/badge/Tests-29%2F29%20Passing-2EA44F?style=flat-square" alt="Tests" />
  <img src="https://img.shields.io/badge/Version-3.1-1C1C1E?style=flat-square" alt="Version" />
</p>

---

## Screenshot Showcase

<p align="center">
  <img src="screenshots/01-hero.png" alt="HK Bus Tracker v3.1 Hero — Live Map, Nearby Stops & Combined Stop ETAs" width="100%" />
</p>

<table>
  <tr>
    <td width="50%" align="center">
      <img src="screenshots/02-live-etas.png" alt="Joint-Route Merging & macOS Menu Bar Countdown" /><br/>
      <sub><b>Joint-Route Merging &amp; Menu Bar Countdown</b> — 2-tier stop ETA cards with full names, Octopus fares, <code>+N</code> expansions &amp; live countdown popover.</sub>
    </td>
    <td width="50%" align="center">
      <img src="screenshots/03-trip-planner.png" alt="4-Round RAPTOR Multi-Leg Trip Planner" /><br/>
      <sub><b>4-Round RAPTOR Trip Planner</b> — Kai Tak → Central with unified Octopus fares, live ETA checks, walk distances &amp; 4-way sorting.</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="screenshots/04-mtr-carriage.png" alt="MTR Best Carriage & Exit Guide" /><br/>
      <sub><b>MTR Best Carriage &amp; Exit Guide</b> — Direction-aware train car diagram highlighting optimal transfer cars while marking &amp; avoiding EAL First Class.</sub>
    </td>
    <td width="50%" align="center">
      <img src="screenshots/05-live-nav.png" alt="Live Bilingual Voice Navigation HUD" /><br/>
      <sub><b>Live Turn-by-Turn Voice Navigation</b> — Cantonese/English speech, 1/2/3-stop alighting alerts, live + backup ETAs &amp; step timeline.</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="screenshots/06-route-detail.png" alt="Route 101 Polyline, Schedule & Closest Stop" /><br/>
      <sub><b>Full Route Polyline &amp; Schedule</b> — KMB 101 across Victoria Harbour with Closest Stop card, First/Last bus times, Reverse toggle &amp; per-stop ETAs.</sub>
    </td>
    <td width="50%" align="center">
      <img src="screenshots/07-all-modes-satellite.png" alt="Satellite View & All 8 HK Transit Modes" /><br/>
      <sub><b>Satellite Hybrid Map &amp; Light Rail</b> — Tuen Mun Ferry Pier aerial imagery with live Platform &amp; <code>1-car / 2-car</code> Light Rail departures.</sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="screenshots/08-bilingual-weather.png" alt="Traditional Chinese UI, Live HKO Weather Warnings & TD Alerts" width="92%" /><br/>
  <sub><b>Instant Bilingual UI (繁體中文 / English) &amp; Live HKO Warnings</b> — Full Traditional Chinese interface with live 20.6°C reading, official HKO Red Fire Danger Warning icon &amp; TD traffic news monitoring.</sub>
</p>

---

## Introduction

Navigating Hong Kong means juggling KMB, Citybus, Green Minibuses, New Lantao Bus, MTR Heavy Rail, Light Rail, trams, ferries, sudden rainstorms, and crowded underground interchanges. **HK Bus Tracker** unifies the entire city's public transport into a single native Apple-ecosystem app engineered for speed, clarity, and daily commuters — with **zero API keys required**.

### 繁體中文簡介
**HK Bus Tracker（香港交通實時導航）** 是一款專為 iPhone 與 Mac 打造的原生香港公共交通實時追蹤及路線規劃 App，一站式整合全港 **8 大交通工具**——九巴、城巴、專線小巴、新大嶼山巴士、港鐵、輕鐵（附單卡／雙卡及月台顯示）、叮叮電車及渡輪（天星小輪、新渡輪、港九小輪）。

App 內置智能多程轉乘引擎（RAPTOR），結合**九巴／城巴聯營線自動合併**、**實時香港天文台「避雨遮蔭優先」模式**、**運輸署特別交通消息避阻**，以及**港鐵最佳車廂（第幾卡）與最近出口導引**，配合廣東話／英語即時語音導航、鎖定畫面 Live Activity、桌面小工具、Siri／動作按鈕及 macOS 選單列實時倒數。

---

## All 8 Major Hong Kong Transit Modes

| Mode | Coverage | Data Feed |
| :--- | :--- | :--- |
| **KMB / LWB (`九巴`)** | 6,744 stops, 1,570 route variants | `data.etabus.gov.hk` |
| **Citybus (`城巴`)** | 2,594 stops, 692 directional variants | `rt.data.gov.hk` |
| **Green Minibus (`專線小巴` / GMB)** | 4,775 stops &amp; 1,156 routes | `data.etagmb.gov.hk` |
| **New Lantao Bus (`新大嶼山巴士` / NLB)** | Live routes, stops, holiday fares &amp; ETAs | `rt.data.gov.hk/v2/transport/nlb` |
| **MTR Heavy Rail (`港鐵`)** | All 97 stations across 10 lines (`TWL, ISL, KTL, TML, EAL, TCL, TKL, SIL, AEL, DRL`) | `rt.data.gov.hk/v1/transport/mtr` |
| **MTR Light Rail (`輕鐵`)** | All 68 stations &amp; 22 routes with platform &amp; **`1-car / 2-car` (`單卡 / 雙卡`)** badges | `rt.data.gov.hk/v1/transport/mtr/lrt` |
| **HK Tramways (`叮叮`)** | 36 stops (Kennedy Town ↔ Shau Kei Wan + Happy Valley Loop, `HK$3.0`) | Estimated headway timetable (`~`, no public live tram ETA feed) |
| **Ferries (`渡輪`)** | Star Ferry (`天星小輪`), Sun Ferry (`新渡輪`) &amp; **HKKF (`港九小輪`)** | Estimated headway timetables + HKKF live en-route status (`hkkfeta.com`) |

---

## Complete Function Breakdown

1. **Live Stop ETAs &amp; Joint-Route Merging (`聯營線`)** — Auto-refreshes every 30s with a `-30s` early safety buffer, merges jointly operated KMB + Citybus routes (e.g. `101`, `104`, `968`, `E21`) into one destination-aware timeline, displays 2-tier cards so full station names and Octopus fares never truncate or wrap vertically, expands `+N` upcoming buses, supports inline route filtering, and includes 5/15/20 min &amp; custom arrival notifications.
2. **4-Round RAPTOR Multi-Leg Trip Planner** — Computes 0–4 leg journeys across all 8 modes with physics-based mode speeds, paid-area MTR interchange recognition (`CEN↔HOK`, `TST↔ETS`, `MOK↔MKK`, `KOW↔AUS`, `MTR↔LRT`), anti-micro-hop &amp; overnight closure checks, live ETA direction verification, unified multi-leg MTR &amp; Airport Express fare calculation, and 4-way sorting (`Fastest`, `Least Walk`, `Fewest Transfers`, `Cheapest`).
3. **MTR Best Carriage (`最佳車廂`) &amp; Exit Guide (`出口`)** — Visual direction-aware horizontal train car diagram showing which carriage puts you closest to the transfer escalator or street exit, with mirrored **East Rail Line First Class** awareness (`UP = Car 6`, `DOWN = Car 4`) so ordinary-fare riders avoid accidental First Class boarding.
4. **Live Turn-by-Turn Bilingual Voice Navigation (`導航`)** — Floating HUD over MapKit with `AVAudioSession` background playback/voice-prompt support so Cantonese (`zh-HK`) / English announcements and configurable `Off | 1 | 2 | 3 stops` alighting alerts keep working when the screen is locked.
5. **Full Route Polyline, Schedule &amp; Closest Stop** — Displays cached road-snapped route geometry on MapKit, full Octopus fare, First/Last bus schedule (normalized `24:45 → 00:45`), 1-tap Reverse direction switch, a highlighted **Closest Stop to You** card, and live per-stop ETAs.
6. **Live HKO Weather &amp; Rain-Smart Routing** — Monitors Hong Kong Observatory 1-minute regional temperatures (1 d.p.), humidity, and official warning signal icons (Typhoon, Rainstorm, Fire Danger, Thunderstorm, etc.), automatically suggesting sheltered routing during severe weather.
7. **Live TD Special Traffic News Alerts** — Parses Transport Department `trafficnews.xml` feeds with multi-route extraction and corridor matching (`CHT`, `EHC`, `WHC`, `TOLO`), surfacing severity pills and warning flags inside trip cards without silently discarding routes.
8. **iOS Home / Lock Screen Widgets &amp; Live Activities** — App Group-synced `WidgetKit` Small/Medium/Accessory widgets showing pinned route ETAs + 1-tap commute launches, plus Dynamic Island &amp; Lock Screen Live Activities with operator brand colors, 2nd/3rd backup ETAs, and active navigation progress.
9. **Siri, App Intents, Action Button &amp; macOS Menu Bar** — Hands-free shortcuts (`NextBusHomeIntent`, `StartCommuteIntent`, `CheckFavoriteStopETAIntent`), `hkbus://` deep links, `BGAppRefreshTask` background ETA refresh, and a zero-CPU-spin macOS `MenuBarExtra` second-by-second countdown popover.
10. **Instant Bilingual UI &amp; Offline-First Core** — Toggle English ↔ 繁體中文 live without restarting. Pre-bundled offline stop/route graphs (14,000+ stops) with real `cachedAt` freshness, spatial-grid map clustering, satellite hybrid toggle, and 1-tap Home / Work commute profiles.

---

## Update Log

### v3.1 (Build 4) — December 28, 2026
*UI Readability Polish &amp; Full Code Audit Remediation*
- Redesigned `StopETASheetView` into a full-width stop header + **2-tier ETA card** layout so long station/destination names never truncate and fare/`+N` badges never wrap vertically.
- Added `.fixedSize` hardening on `OperatorBadgePill`, `FareBadgePill`, `RouteCodePlate`, `JointRouteCodePlate`, and `FRONT` train-car diagram labels; widened macOS floating inspector from `380pt` to `420pt`.
- Added proper App Group entitlements (`group.com.hkbus.HKBusTracker`) for iOS, macOS (sandboxed location + network), and Widget Extension, plus `PrivacyInfo.xcprivacy` in both targets; removed hardcoded `DEVELOPMENT_TEAM`.
- Fixed `StopCacheService` seed freshness bug, direction-blind MTR/LRT ETA verification, HKKF ferry arrival vs. departure semantics, overnight rail/tram/ferry closures, interchange walk caps (`CEN↔HOK`, `TST↔ETS`, `MOK↔MKK`), and Airport Express / unified multi-leg MTR fare math.
- Hardened background lock-screen voice navigation (`allowsBackgroundLocationUpdates` + `AVAudioSession`), serialized `LiveActivityManager` state transitions, added `parserError == nil` TD XML safety and HKO warning preservation, and prevented road-snapping offline fallbacks from poisoning disk cache.
- Fixed bundled data hygiene: corrected KMB `天平邨天怡樓` latitude, collapsed duplicate consecutive LRT graph stops, and pruned 126 phantom Citybus directions.
- **2026-12-29 Follow-up Audit Fixes (Muse Dive):**
  - Added versioned `cachedAt` wrappers &amp; refresh paths for `route_stops_graph.json`, `stop_routes_index.json`, and `gmb_route_meta.json`, plus a manual **Refresh Transit Database** button and weekly non-expensive Wi-Fi background crawl for CTB/GMB stops &amp; routes.
  - Fixed **LRT direction matching** using destination-based comparison for all 22 LRT variants (with strict `false` fallback for unknown rail directions).
  - Escalated iOS active navigation to **`Always`** location permission with an in-app rationale banner for reliable lock-screen voice guidance &amp; alighting alerts.
  - Marked Tram, Star Ferry, and Sun Ferry ETAs honestly as headway estimates (`~`, `Est.` / `預計`), and stopped HKKF from counting down destination arrival times as origin departures (now shows scheduled origin departures enriched with live en-route destination-arrival notes).
  - Migrated Favorites, pinned routes, and Home/Work/Recent commute profiles to the shared **App Group** (`group.com.hkbus.HKBusTracker`) with automatic 1-time migration from `UserDefaults.standard`, plus independent widget favorite ETA refresh on launch/background.
  - Completed a bilingual **VoiceOver accessibility** pass across ETA cards, trip planner, navigation HUD, route details, Home/Lock Screen widgets, and Live Activity (**2 → 55** `accessibilityLabel` annotations).
  - Added official **HK Public Holiday calendar** (2025–2027) for NLB holiday fares, fixed `routeMetadata(for:)` wrong-direction fallback, labeled planner fares as estimates (`~$` / `約 $`), added 150ms debounced/memoized search, hardened macOS `hkbus://commute/...` deep links, and brought `project.yml` back to parity with `project.pbxproj` (**29/29 tests passing**).

### v3.0 (Build 3) — December 28, 2026
*All 8 Transit Modes, Widgets, Siri &amp; MTR Carriage Intelligence*
- Added **NLB (`新大嶼山巴士`)**, **HK Tramways (`叮叮`)**, and **Ferries** (`Star Ferry`, `Sun Ferry`, live `HKKF`).
- Added **Home Screen &amp; Lock Screen Widgets** (`WidgetKit`), **Live Activity upgrades** (operator brand colors, 2nd/3rd backup ETAs, nav progress bar), and **Siri / Action Button App Intents** (`hkbus://` deep links).
- Added **Joint-Operated Route Merging (`聯營線`)**, **MTR Best Carriage &amp; Exit Guide**, **TD Special Traffic News** XML integration, **viewport stop clustering**, **road-snapped route polylines**, **`BGAppRefreshTask`** background ETA refresh, and custom app icon &amp; branding.

### v2.0 (Build 2) — December 20, 2026
*4-Round RAPTOR Trip Planner, Live Voice Nav &amp; HKO Weather*
- Built the commuter-intelligent **4-round RAPTOR** multi-leg planner spanning KMB, Citybus, GMB, MTR, and Light Rail with Octopus fare estimates, 4-way sorting, and Rain-Smart sheltered routing.
- Added **Live Turn-by-Turn Bilingual Voice Navigation** (`TripNavigationManager` + `TripNavigationBannerView`) with configurable `Off | 1 | 2 | 3` stop alighting alerts and street walking steps.
- Integrated live **Hong Kong Observatory** 1-minute regional temperatures, official warning signal icons, **Home / Work commute profiles**, **route polyline &amp; timetable sheets**, **custom arrival reminders**, **macOS `MenuBarExtra` live countdown**, and instant **EN / 繁中** toggle.

### v1.0 (Build 1) — November 2026
*Foundation Release*
- Core `HKBusCore` Swift Package with actor-isolated networking for KMB, Citybus, GMB, MTR &amp; Light Rail, pre-bundled offline stop graphs, MapKit canvas, favorites, and live stop ETA inspector.

---

## Architecture

```text
HKBusTracker/
├── Sources/HKBusCore/              # Shared Swift Package (iOS 17+ & macOS 14+)
│   ├── Models/                     # 8-mode schemas, MTR/LRT/Tram/Ferry directories, TrafficAlert, clusters
│   ├── Services/                   # Actor APIs, RAPTOR planner, ETA merger, road geometry, HKO, TD, Live Activity
│   ├── ViewModels/                 # BusMapViewModel & spatial-grid clustering
│   └── Resources/                  # Offline stop/route graphs & official HKO warning icons
├── HKBusTracker/                   # SwiftUI multiplatform app (iOS & macOS)
│   ├── App/Views/                  # Adaptive split-view / sheet UI, MapKit canvas, Nav HUD, Theme
│   ├── App/Intents/                # Siri Shortcuts & iPhone Action Button App Intents
│   └── PrivacyInfo.xcprivacy       # App Store privacy manifest
├── HKBusWidgetExtension/           # Home/Lock Screen widgets & Dynamic Island Live Activity
├── Tests/HKBusCoreTests/           # 29 XCTest cases covering decoding, RAPTOR, fares, LRT dir, alerts & hygiene
└── screenshots/                    # 8 multi-angle v3.1 captures
```

- **Requirements:** Xcode 16+ / Swift 5.9+, iOS 17+ or macOS 14+. Zero third-party dependencies. Zero API keys required.
- **Physical iPhone install:** Open `HKBusTracker.xcodeproj`, select your Apple Development team under **Signing &amp; Capabilities** on both `HKBusTracker` and `HKBusWidgetExtension` so App Groups (`group.com.hkbus.HKBusTracker`) provision on device.
- **Run tests:** `swift test -c release` (29/29 passing).
- **Note on Web App:** The companion web version ([hkbustracker.vercel.app](https://hkbustracker.vercel.app/)) is hosted in a separate repository outside this native Apple Swift codebase.
