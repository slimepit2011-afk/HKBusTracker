import CoreLocation
import HKBusCore
import SwiftUI

/// V2 Floating Live Transit Navigation HUD (`導航`) over the MapKit canvas.
/// Features bilingual Cantonese/English voice guidance (`🔊`), configurable 1/2/3-stop alighting alerts,
/// remaining distance/time/arrival clock, live + backup ETAs, street walking instructions, and full trip timeline.
struct TripNavigationBannerView: View {
    var locationManager: LocationManager? = nil
    @ObservedObject var nav = TripNavigationManager.shared
    @ObservedObject private var languageSettings = LanguageSettings.shared
    @State private var showAllSteps: Bool = true

    var body: some View {
        if let itinerary = nav.activeItinerary {
            VStack(alignment: .leading, spacing: 10) {
                // 1. High-Visibility Alighting Alert Banner
                if nav.approachingDropOff {
                    HStack(spacing: 8) {
                        Image(systemName: "bell.and.waves.left.and.right.fill")
                        Text(
                            LocalizationHelper.text(
                                en: "Get ready to drop off! (\(nav.stopsRemainingOnboard ?? nav.alertStopsBeforeAlighting) stop(s) left)",
                                tc: "準備落車！（尚餘 \(nav.stopsRemainingOnboard ?? nav.alertStopsBeforeAlighting) 站）"
                            )
                        )
                        .font(.caption.bold())
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.orange, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .foregroundStyle(.white)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(
                        LocalizationHelper.text(
                            en: "Get ready to drop off, \(nav.stopsRemainingOnboard ?? nav.alertStopsBeforeAlighting) stops left",
                            tc: "準備落車，尚餘 \(nav.stopsRemainingOnboard ?? nav.alertStopsBeforeAlighting) 站"
                        )
                    )
                }

                #if os(iOS)
                if let locationManager, locationManager.needsAlwaysUpgradeForBackgroundNav {
                    HStack(spacing: 6) {
                        Image(systemName: "location.fill")
                            .font(.caption2)
                            .foregroundStyle(.blue)
                        Text(
                            LocalizationHelper.text(
                                en: "Allow Always Location for lock-screen alerts",
                                tc: "允許「永遠」定位以便鎖定畫面繼續提示"
                            )
                        )
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        Spacer()
                        Button(LocalizationHelper.text(en: "Allow", tc: "允許")) {
                            locationManager.requestAlwaysAuthorizationForNavigation()
                        }
                        .font(.caption2.bold())
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                #endif

                // 2. Top Journey Metrics Bar: Time Left • Distance Left • Est. Arrival • Voice Toggle • Close
                HStack(spacing: 8) {
                    let minsLeft = nav.remainingTotalMinutes ?? itinerary.totalMinutes
                    let arrival = Date().addingTimeInterval(TimeInterval(minsLeft * 60))

                    HStack(spacing: 5) {
                        Text(LocalizationHelper.text(en: "\(minsLeft) min left", tc: "尚餘 \(minsLeft) 分鐘"))
                            .font(.subheadline.monospacedDigit().bold())
                            .foregroundStyle(.tint)

                        if let distM = nav.remainingTotalDistanceMeters {
                            Text("• \(LocalizationHelper.formatDistance(distM))")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.secondary)
                        }

                        Text("• \(arrival.formatted(date: .omitted, time: .shortened))")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 4)

                    if !itinerary.legs.isEmpty && nav.alertStopsBeforeAlighting > 0 {
                        Label(
                            LocalizationHelper.text(
                                en: "-\(nav.alertStopsBeforeAlighting) stp",
                                tc: "前\(nav.alertStopsBeforeAlighting)站"
                            ),
                            systemImage: "bell.fill"
                        )
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(.orange.opacity(0.16), in: Capsule())
                        .foregroundStyle(.orange)
                    }

                    // Bilingual Voice Guidance Toggle (zh-HK / EN)
                    Button {
                        nav.isVoiceEnabled.toggle()
                        if nav.isVoiceEnabled {
                            nav.speakCurrentStep()
                        }
                    } label: {
                        Image(systemName: nav.isVoiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.caption.bold())
                            .padding(6)
                            .background(
                                nav.isVoiceEnabled ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.15),
                                in: Circle()
                            )
                            .foregroundStyle(nav.isVoiceEnabled ? Color.accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help(LocalizationHelper.text(en: "Toggle Voice Guidance", tc: "開關語音導航提示"))
                    .accessibilityLabel(LocalizationHelper.text(en: "Voice guidance", tc: "語音導航提示"))
                    .accessibilityValue(nav.isVoiceEnabled ? LocalizationHelper.text(en: "On", tc: "開啟") : LocalizationHelper.text(en: "Off", tc: "關閉"))

                    Button {
                        nav.stopNavigation()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(LocalizationHelper.text(en: "End Navigation", tc: "結束導航"))
                    .accessibilityLabel(LocalizationHelper.text(en: "End navigation", tc: "結束導航"))
                }

                Divider()

                // 3. Active Step Instruction + Live ETAs / Street Walking Steps
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: phaseIcon)
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(phaseTitle(itinerary: itinerary))
                            .font(.subheadline.bold())
                            .fixedSize(horizontal: false, vertical: true)

                        Text(phaseSubtitle(itinerary: itinerary))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        if !nav.activeLegETAs.isEmpty {
                            TimelineView(.periodic(from: .now, by: 15)) { context in
                                HStack(spacing: 6) {
                                    if let primary = nav.activeLegETAs.first {
                                        RouteCodePlate(
                                            busOperator: primary.busOperator,
                                            routeCode: primary.route
                                        )

                                        Text(primary.formattedCountdown(from: context.date))
                                            .font(.caption.monospacedDigit().bold())
                                            .foregroundStyle(.green)

                                        if let date = primary.etaDate {
                                            Text(date.formatted(date: .omitted, time: .shortened))
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                    }

                                    if nav.activeLegETAs.count > 1,
                                       let backup = nav.activeLegETAs.dropFirst().first {
                                        Text("• \(LocalizationHelper.text(en: "Next", tc: "下班")): \(backup.formattedCountdown(from: context.date))")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }

                        if isWalkingPhase && !nav.walkingSteps.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(nav.walkingSteps.prefix(3).enumerated()), id: \.offset) { _, step in
                                    Text("• \(step)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            .padding(.top, 2)
                        }
                    }
                }

                // Compact MTR best-carriage & exit card while walking/waiting/riding MTR
                if let legIdx = currentLegIndex,
                   legIdx < itinerary.legs.count {
                    let activeLeg = itinerary.legs[legIdx]
                    if activeLeg.busOperator == .mtr, let advice = activeLeg.mtrCarriageAdvice {
                        MTRCarriageAdviceCard(advice: advice, lineCode: activeLeg.routeCode, compact: true)
                    }
                }

                // 4. Step Controls + Speak Current Step + Timeline Toggle
                HStack(spacing: 6) {
                    Button {
                        nav.goToPreviousStep()
                    } label: {
                        Label(LocalizationHelper.text(en: "Prev", tc: "上一步"), systemImage: "chevron.left")
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityLabel(LocalizationHelper.text(en: "Previous navigation step", tc: "上一步"))

                    Button {
                        nav.advanceToNextStep()
                    } label: {
                        Label(
                            nav.phase == .arrived
                                ? LocalizationHelper.text(en: "Finish", tc: "完成")
                                : LocalizationHelper.text(en: "Next", tc: "下一步"),
                            systemImage: "chevron.right"
                        )
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .accessibilityLabel(
                        nav.phase == .arrived
                            ? LocalizationHelper.text(en: "Finish navigation", tc: "完成導航")
                            : LocalizationHelper.text(en: "Next navigation step", tc: "下一步")
                    )

                    if nav.isVoiceEnabled {
                        Button {
                            nav.speakCurrentStep()
                        } label: {
                            Image(systemName: "waveform")
                                .font(.caption2.bold())
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help(LocalizationHelper.text(en: "Repeat voice instruction", tc: "重播語音提示"))
                        .accessibilityLabel(LocalizationHelper.text(en: "Repeat voice instruction", tc: "重播語音提示"))
                    }

                    Spacer(minLength: 4)

                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            showAllSteps.toggle()
                        }
                    } label: {
                        Label(
                            LocalizationHelper.text(en: "Steps", tc: "詳細步驟"),
                            systemImage: showAllSteps ? "chevron.up" : "list.bullet"
                        )
                        .font(.caption2.weight(.medium))
                        .lineLimit(1)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityLabel(LocalizationHelper.text(en: showAllSteps ? "Hide trip steps" : "Show trip steps", tc: showAllSteps ? "隱藏詳細步驟" : "顯示詳細步驟"))
                }

                // 5. Full-Trip Timeline
                if showAllSteps {
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        if itinerary.legs.isEmpty {
                            timelineStepRow(
                                isDone: nav.phase == .arrived,
                                isActive: nav.phase == .walkingToDestination,
                                color: .cyan,
                                title: LocalizationHelper.text(
                                    en: "Walk to \(itinerary.destinationName)",
                                    tc: "步行前往 \(itinerary.destinationName)"
                                ),
                                detail: "\(LocalizationHelper.formatDistance(itinerary.initialWalkMeters)) • \(itinerary.initialWalkMinutes) min"
                            )
                        } else {
                            ForEach(Array(itinerary.legs.enumerated()), id: \.element.id) { idx, leg in
                                let activeIdx = currentLegIndex ?? (nav.phase == .walkingToDestination || nav.phase == .arrived ? itinerary.legs.count : 0)
                                let isDone = idx < activeIdx
                                let isCurrent = idx == currentLegIndex

                                timelineStepRow(
                                    isDone: isDone,
                                    isActive: isCurrent,
                                    color: leg.busOperator.pinColor,
                                    title: "\(leg.busOperator.displayName) \(leg.displayRouteName) (\(leg.stopCount) \(LocalizationHelper.text(en: "stops", tc: "站")) • ~\(leg.estimatedRideMinutes)m)",
                                    detail: LocalizationHelper.text(
                                        en: "Board: \(leg.boardingStop.localizedName) → Drop off: \(leg.alightingStop.localizedName)",
                                        tc: "上車：\(leg.boardingStop.localizedName) → 落車：\(leg.alightingStop.localizedName)"
                                    )
                                )
                            }

                            timelineStepRow(
                                isDone: nav.phase == .arrived,
                                isActive: nav.phase == .walkingToDestination,
                                color: .cyan,
                                title: LocalizationHelper.text(
                                    en: "Walk to \(itinerary.destinationName)",
                                    tc: "步行前往 \(itinerary.destinationName)"
                                ),
                                detail: "\(LocalizationHelper.formatDistance(itinerary.finalWalkMeters)) • \(itinerary.finalWalkMinutes) min"
                            )
                        }
                    }
                }
            }
            .padding(13)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.22), radius: 12, y: 4)
        }
    }

    private func timelineStepRow(isDone: Bool, isActive: Bool, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: isDone ? "checkmark.circle.fill" : (isActive ? "circle.inset.filled" : "circle"))
                .font(.caption)
                .foregroundStyle(isDone ? .green : (isActive ? color : .secondary))
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption2.bold())
                    .foregroundStyle(isActive ? .primary : .secondary)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    private var isWalkingPhase: Bool {
        switch nav.phase {
        case .walkingToBoard, .walkingToDestination: return true
        default: return false
        }
    }

    private var currentLegIndex: Int? {
        switch nav.phase {
        case .walkingToBoard(let i), .waitingAtStop(let i), .onboardTransit(let i):
            return i
        default:
            return nil
        }
    }

    private var phaseIcon: String {
        switch nav.phase {
        case .walkingToBoard, .walkingToDestination:
            return "figure.walk"
        case .waitingAtStop:
            return "clock.fill"
        case .onboardTransit(let idx):
            if let op = nav.activeItinerary?.legs[safe: idx]?.busOperator {
                return op.symbolName
            }
            return "bus.doubledecker.fill"
        case .arrived:
            return "flag.checkered.circle.fill"
        }
    }

    private func phaseTitle(itinerary: TripItinerary) -> String {
        switch nav.phase {
        case .walkingToBoard(let idx):
            let leg = itinerary.legs[idx]
            return LocalizationHelper.text(
                en: "Walk to \(leg.boardingStop.localizedName) for \(leg.busOperator.displayName) \(leg.routeCode)",
                tc: "步行往 \(leg.boardingStop.localizedName) 乘搭 \(leg.busOperator.displayName) \(leg.routeCode)"
            )
        case .waitingAtStop(let idx):
            let leg = itinerary.legs[idx]
            return LocalizationHelper.text(
                en: "Wait for \(leg.busOperator.displayName) \(leg.routeCode) at \(leg.boardingStop.localizedName)",
                tc: "於 \(leg.boardingStop.localizedName) 候車：\(leg.busOperator.displayName) \(leg.routeCode)"
            )
        case .onboardTransit(let idx):
            let leg = itinerary.legs[idx]
            return LocalizationHelper.text(
                en: "Onboard \(leg.busOperator.displayName) \(leg.routeCode) → Alight at \(leg.alightingStop.localizedName)",
                tc: "乘搭 \(leg.busOperator.displayName) \(leg.routeCode) → 於 \(leg.alightingStop.localizedName) 落車"
            )
        case .walkingToDestination:
            return LocalizationHelper.text(
                en: "Final walk to \(itinerary.destinationName)",
                tc: "最後步行前往 \(itinerary.destinationName)"
            )
        case .arrived:
            return LocalizationHelper.text(
                en: "Arrived at \(itinerary.destinationName)!",
                tc: "已到達 \(itinerary.destinationName)！"
            )
        }
    }

    private func phaseSubtitle(itinerary: TripItinerary) -> String {
        let distText = nav.distanceToTargetMeters.map { LocalizationHelper.formatDistance($0) }
        switch nav.phase {
        case .walkingToBoard(let idx):
            let leg = itinerary.legs[idx]
            let distPart = distText.map { LocalizationHelper.text(en: "\($0) away", tc: "距離 \($0)") } ?? ""
            return LocalizationHelper.text(
                en: "\(distPart) • Then ride \(leg.stopCount) stops to \(leg.alightingStop.localizedName)",
                tc: "\(distPart) • 上車後乘 \(leg.stopCount) 站往 \(leg.alightingStop.localizedName)"
            )
        case .waitingAtStop(let idx):
            let leg = itinerary.legs[idx]
            return LocalizationHelper.text(
                en: "Ride \(leg.stopCount) stops (~\(leg.estimatedRideMinutes) min) → Drop off at \(leg.alightingStop.localizedName)",
                tc: "上車後乘 \(leg.stopCount) 站 (約 \(leg.estimatedRideMinutes) 分鐘) → 於 \(leg.alightingStop.localizedName) 落車"
            )
        case .onboardTransit(let idx):
            let leg = itinerary.legs[idx]
            var parts: [String] = []
            if let rem = nav.stopsRemainingOnboard {
                parts.append(LocalizationHelper.text(en: "\(rem) stop(s) left", tc: "尚餘 \(rem) 站"))
            }
            if let next = nav.nextStopNameOnboard {
                parts.append(LocalizationHelper.text(en: "Next: \(next)", tc: "下一站：\(next)"))
            }
            if let distText {
                parts.append(LocalizationHelper.text(en: "\(distText) to \(leg.alightingStop.localizedName)", tc: "距離落車站 \(distText)"))
            }
            return parts.joined(separator: " • ")
        case .walkingToDestination:
            return distText.map {
                LocalizationHelper.text(en: "\($0) to destination", tc: "距離目的地 \($0)")
            } ?? ""
        case .arrived:
            return LocalizationHelper.text(en: "Trip completed", tc: "行程完成")
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
