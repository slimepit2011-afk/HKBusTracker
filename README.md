# HK Bus Tracker V2 (iOS 17+ & macOS 14+ Multiplatform)

A flagship native SwiftUI + MapKit multiplatform Hong Kong transit tracking, route inspection, multi-leg RAPTOR trip planning, and voice-guided live navigation (`導航`) app.

## V2 Highlights
- **All 5 Major Hong Kong Transit Modes (No API Key Required)**:
  - **KMB / LWB (`九巴`)**: 6,744 stops, 1,570 route variants (`data.etabus.gov.hk`)
  - **Citybus (`城巴`)**: 2,594 stops, 692 directional variants (`rt.data.gov.hk`)
  - **Green Minibus (`專線小巴` / GMB)**: 4,775 stops & 1,156 routes across HKI, KLN, and NT (`data.etagmb.gov.hk`)
  - **MTR Heavy Rail (`港鐵`)**: All 97 heavy-rail stations across 10 lines (`TWL, ISL, KTL, TML, EAL, TCL, TKL, SIL, AEL, DRL`)
  - **MTR Light Rail (`輕鐵`)**: All 68 official Light Rail stations & 22 directional routes with live platform numbers and **`1-car / 2-car` (`單卡 / 雙卡`)** badges (`rt.data.gov.hk/v1/transport/mtr/lrt/getSchedule`)
- **Official Octopus Fare Estimates (`HK$`)**: Per-route full fares and chained multi-leg Octopus interchange fare calculations across 3,566 routes.
- **Live Hong Kong Observatory (`HKO`) Weather + Rain-Smart Routing**: Live temperature, humidity, rainfall, and official HKO warnings in the header, plus a 1-tap **Rain-Smart (`避雨遮蔭優先`)** toggle that prioritizes rail and minimizes outdoor walking.
- **1-Tap Smart Commute (`🏠 Home`, `💼 Work/School`, & `🕒 Recent Places`)**: Instant 1-tap route planning from your current GPS location.
- **4-Round RAPTOR Multi-Leg Trip Planner & Voice-Guided Live `導航`**:
  - Plans 0–4 transit legs (`Bus → MTR → Bus → Light Rail / Minibus`), chains live ETAs across every leg with reachability verification, draws real `MKDirections` `.walking` street/footpath polylines, and sorts by **Fastest**, **Least Walk**, **Fewest Transfers**, or **Cheapest**.
  - Live `導航` HUD with **bilingual Cantonese (`zh-HK`) / English (`AVSpeechSynthesizer`) voice announcements**, configurable `Off | 1 | 2 | 3 stops` alighting alerts, live + backup ETAs, and step-by-step progress.
- **2D Spatial Grid Index**: Sub-millisecond viewport & nearest-stop queries across 14,300+ stops with 60fps Map/Satellite switching.
- **Live Countdowns & Reminders**: iOS Lock Screen & Dynamic Island (`ActivityKit` / `HKBusWidgetExtension`), macOS `MenuBarExtra` countdown, and `5m / 15m / 20m / Custom` push notifications.

## Running on Mac & iPhone
- **Mac (Standalone Bundle)**: Double-click `/Users/jeremy/Projects/HKBusTracker/HKBusTracker.app` or run `open /Users/jeremy/Projects/HKBusTracker/HKBusTracker.app`.
- **iPhone / Xcode**:
  ```bash
  open /Users/jeremy/Projects/HKBusTracker/HKBusTracker.xcodeproj
  ```
  Select your connected iPhone (or Simulator) in the Xcode toolbar and press **`⌘R`**.
- **Run Unit Tests**:
  ```bash
  cd /Users/jeremy/Projects/HKBusTracker && swift test
  ```
