# HK Bus Tracker V3 (iOS 17+ & macOS 14+ Multiplatform)

A flagship native SwiftUI + MapKit multiplatform Hong Kong transit tracking, route inspection, multi-leg RAPTOR trip planning, and voice-guided live navigation (`導航`) app.

## V3 Highlights
- **All 8 Major Hong Kong Transit Modes**:
  - **KMB / LWB (`九巴`)**: 6,744 stops, 1,570 route variants (`data.etabus.gov.hk`)
  - **Citybus (`城巴`)**: 2,594 stops, 692 directional variants (`rt.data.gov.hk`)
  - **Green Minibus (`專線小巴` / GMB)**: 4,775 stops & 1,156 routes (`data.etagmb.gov.hk`)
  - **New Lantao Bus (`新大嶼山巴士` / NLB)**: Live routes, stops, fares & estimated arrivals (`rt.data.gov.hk/v2/transport/nlb`)
  - **MTR Heavy Rail (`港鐵`)**: All 97 heavy-rail stations across 10 lines (`TWL, ISL, KTL, TML, EAL, TCL, TKL, SIL, AEL, DRL`)
  - **MTR Light Rail (`輕鐵`)**: All 68 stations & 22 routes with platform numbers and **`1-car / 2-car` (`單卡 / 雙卡`)** badges
  - **HK Tramways (`叮叮`)**: Core Kennedy Town ↔ Shau Kei Wan + Happy Valley Loop stops with headway ETA fallback (`HK$3.0`)
  - **Ferries (`渡輪`)**: Star Ferry (`天星小輪`), Sun Ferry (`新渡輪`), and live **HKKF (`港九小輪`)** API ETAs (`hkkfeta.com/opendata`)
- **Joint-Operated Route Merging (`聯營線`)**: Automatically merges KMB & Citybus departures for shared routes (e.g., `101`, `104`, `968`, `E21`) into one chronological timeline with split crimson/amber badges and per-arrival operator pills.
- **MTR Best Train Car (`最佳車廂 / 第X卡`) & Exit Guide (`出口`)**: Direction-aware mini train diagram highlighting the fastest carriages from the **front** of the train for both MTR-to-MTR interchanges and nearest station exits (including East Rail Line 9-car `頭等` marker), spoken in Cantonese/English during `導航`.
- **Live Transport Department Traffic Alerts**: Parses official TD Special Traffic News XML (`td.gov.hk/en/special_news/trafficnews.xml`), flags disrupted routes/MTR lines with severity pills, and penalizes disrupted corridors in RAPTOR routing.
- **Stop Clustering & Smooth Road-Snapped Polylines**: Dynamic zoomed-out stop count clusters (tap to zoom) and cached `MKDirections` `.automobile` road-snapped polylines for bus routes and trip legs.
- **Home & Lock Screen Widgets + Richer Live Activity**:
  - `HKBusLiveETAsWidget` (Small, Medium, Lock Screen Rectangular/Circular/Inline)
  - `HKBusCommuteWidget` (1-tap Home & Work/School commute + live traffic alert count)
  - Upgraded `BusLiveActivityWidget` with operator brand colors, 2nd/3rd backup ETAs, navigation stop progress bar, and MTR carriage/exit hints.
- **Siri / Action Button (`AppIntents`) & Background ETA Refresh**:
  - Shortcuts: *"Next bus home in HK Bus Tracker"*, *"Start commute in HK Bus Tracker"*, *"Check favorite stop in HK Bus Tracker"*
  - `BGAppRefreshTask` keeps Lock Screen Live Activities and widgets updated while backgrounded.
- **Live HKO Weather + Rain-Smart Routing**: Live temperature, humidity, rainfall, and official HKO warnings with 1-tap `避雨遮蔭優先` toggle.

## Running on Mac & iPhone
- **Mac (Xcode or SPM)**:
  ```bash
  open /Users/jeremy/Projects/HKBusTracker/HKBusTracker.xcodeproj
  ```
- **iPhone / iPad**: Open the Xcode project, select your device/simulator (note: add App Group `group.com.hkbus.HKBusTracker` in Signing & Capabilities on both targets for cross-process widget sync on device), and press **`⌘R`**.
- **Run Unit Tests**:
  ```bash
  cd /Users/jeremy/Projects/HKBusTracker && swift test
  ```
