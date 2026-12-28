<p align="center">
  <img src="logo.png" alt="HK Bus Tracker Logo" width="120" />
</p>

<h1 align="center">HK Bus Tracker V3（香港交通實時導航）</h1>

<p align="center">
  Native SwiftUI + MapKit Hong Kong transit tracker &amp; RAPTOR trip planner for <strong>iOS 17+</strong> &amp; <strong>macOS 14+</strong>.<br/>
  All 8 HK modes · Joint-route merging · MTR best carriage &amp; exit guide · Live TD traffic alerts · Widgets &amp; Live Activities · Siri &amp; Action Button.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-iOS%2017%2B%20%7C%20macOS%2014%2B-0A84FF?style=flat-square&logo=apple" alt="Platform" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift" />
  <img src="https://img.shields.io/badge/HK%20Transit-8%20Modes-34C759?style=flat-square" alt="Modes" />
  <img src="https://img.shields.io/badge/API%20Key-None%20Required-5856D6?style=flat-square" alt="No API Key" />
  <img src="https://img.shields.io/badge/Version-3.0-1C1C1E?style=flat-square" alt="Version" />
</p>

---

## Overview

Navigating Hong Kong means juggling KMB, Citybus, minibuses, MTR, Light Rail, trams, ferries, sudden rainstorms, and crowded interchanges. **HK Bus Tracker** unifies the entire city's public transport into a single native Apple-ecosystem experience built for speed and daily commuters — with **zero API keys required**.

### 繁體中文簡介
**HK Bus Tracker（香港交通實時導航）** 是一款專為 iPhone 與 Mac 打造的原生香港公共交通實時追蹤及路線規劃 App，一站式整合全港 **8 大交通工具**——九巴、城巴、專線小巴、新大嶼山巴士、港鐵、輕鐵（附單卡／雙卡及月台顯示）、叮叮電車及渡輪（天星小輪、新渡輪、港九小輪）。

App 內置智能多程轉乘引擎（RAPTOR），結合**九巴／城巴聯營線自動合併**、**實時天文台「避雨遮蔭優先」模式**、**運輸署特別交通消息避開受阻路線**，以及**港鐵最佳車廂（第幾卡）與最近出口導引**，配合廣東話／英語即時語音導航、鎖定畫面 Live Activity、桌面小工具及 iPhone 動作按鈕（Action Button）一鍵返工返屋企。

---

## V3 Highlights

### All 8 Major Hong Kong Transit Modes
| Mode | Coverage | Data Feed |
| :--- | :--- | :--- |
| **KMB / LWB (`九巴`)** | 6,744 stops, 1,570 route variants | `data.etabus.gov.hk` |
| **Citybus (`城巴`)** | 2,594 stops, 692 directional variants | `rt.data.gov.hk` |
| **Green Minibus (`專線小巴` / GMB)** | 4,775 stops &amp; 1,156 routes | `data.etagmb.gov.hk` |
| **New Lantao Bus (`新大嶼山巴士` / NLB)** | Live routes, stops, fares &amp; estimated arrivals | `rt.data.gov.hk/v2/transport/nlb` |
| **MTR Heavy Rail (`港鐵`)** | All 97 stations across 10 lines (`TWL, ISL, KTL, TML, EAL, TCL, TKL, SIL, AEL, DRL`) | `rt.data.gov.hk/v1/transport/mtr` |
| **MTR Light Rail (`輕鐵`)** | All 68 stations &amp; 22 routes with platform &amp; **`1-car / 2-car` (`單卡 / 雙卡`)** badges | `rt.data.gov.hk/v1/transport/mtr/lrt` |
| **HK Tramways (`叮叮`)** | Kennedy Town ↔ Shau Kei Wan + Happy Valley Loop (`HK$3.0`, headway ETA fallback) | Built-in directory |
| **Ferries (`渡輪`)** | Star Ferry (`天星小輪`), Sun Ferry (`新渡輪`) &amp; live **HKKF (`港九小輪`)** ETAs | `hkkfeta.com/opendata` |

### Key Commuter Intelligence Features
- **Joint-Operated Route Merging (`聯營線`)**: Automatically merges KMB &amp; Citybus departures for shared routes (e.g., `101`, `104`, `968`, `E21`) into one chronological timeline with split crimson/amber badges and per-arrival operator pills.
- **MTR Best Train Car (`最佳車廂 / 第X卡`) &amp; Exit Guide (`出口`)**: Direction-aware mini train diagram highlighting the fastest carriages from the **front** of the train for both MTR-to-MTR interchanges and nearest station exits (including East Rail Line 9-car `頭等` marker), spoken in Cantonese/English during `導航`.
- **4-Round RAPTOR Multi-Leg Trip Planner**: Plans 0–4 transit legs (`Bus → MTR → Bus → Light Rail / Ferry`), verifies live ETAs across every leg, calculates Octopus fares (`HK$`), draws real `MKDirections` walking paths, and sorts by **Fastest**, **Least Walk**, **Fewest Transfers**, or **Cheapest**.
- **Live TD Traffic &amp; Disruption Alerts**: Parses official Transport Department Special Traffic News XML (`td.gov.hk/en/special_news/trafficnews.xml`), flags disrupted routes &amp; MTR lines, and penalizes disrupted corridors in RAPTOR.
- **Live HKO Weather + Rain-Smart Routing**: Live temperature, humidity, rainfall, and official HKO warnings in the header, plus a 1-tap **Rain-Smart (`避雨遮蔭優先`)** toggle.
- **Stop Clustering &amp; Smooth Road-Snapped Polylines**: Dynamic zoomed-out stop count clusters (tap to zoom) and cached `MKDirections` `.automobile` road-snapped polylines for bus routes and trip legs.
- **Home &amp; Lock Screen Widgets + Richer Live Activity**:
  - `HKBusLiveETAsWidget` (Small, Medium, Lock Screen Rectangular / Circular / Inline)
  - `HKBusCommuteWidget` (1-tap Home &amp; Work/School commute + live traffic alert count)
  - Upgraded `BusLiveActivityWidget` with operator/MTR brand colors, 2nd/3rd backup ETAs, active `導航` stop progress bar, and MTR carriage/exit hints.
- **Siri, Action Button (`AppIntents`) &amp; Background ETA Refresh**:
  - Shortcuts: *"Next bus home in HK Bus Tracker"*, *"Start commute in HK Bus Tracker"*, *"Check favorite stop in HK Bus Tracker"*
  - `BGAppRefreshTask` keeps Lock Screen Live Activities and widgets updated while backgrounded.
  - macOS `MenuBarExtra` live countdown.

---

## Project Structure

```text
HKBusTracker/
├── Sources/HKBusCore/           # Shared cross-platform Swift Package (Models, Services, ViewModels, Seed Data)
├── HKBusTracker/App/            # Multiplatform SwiftUI UI & Siri AppIntents
├── HKBusWidgetExtension/        # iOS Live Activity, Home Screen & Lock Screen Widgets
├── Tests/HKBusCoreTests/        # 15 unit & corridor tests (decoding, merging, TD XML, MTR cars, RAPTOR)
├── HKBusTracker.xcodeproj       # Xcode project (iOS 17+ & macOS 14+)
└── Package.swift
```

## Getting Started

### Run on iPhone / iPad / Mac via Xcode
```bash
open HKBusTracker.xcodeproj
```
Select your connected iPhone, Simulator, or Mac in the Xcode toolbar and press **`⌘R`**.

> **Physical iPhone tip:** In **Signing &amp; Capabilities**, add the **App Groups** capability with `group.com.hkbus.HKBusTracker` to both `HKBusTracker` and `HKBusWidgetExtension` so Home/Lock Screen widgets and background refresh share live data across processes.

### Run Unit Tests
```bash
swift test
```
Runs 15 tests covering KMB/Citybus/NLB/LRT/HKKF decoding, joint-operated route merging, TD XML traffic alerts, direction-aware MTR carriage &amp; exit guidance, viewport stop clustering, `SharedWidgetStore` persistence, and real Hong Kong RAPTOR corridors.
