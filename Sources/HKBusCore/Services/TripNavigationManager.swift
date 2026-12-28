import AVFoundation
import CoreLocation
import Foundation
import MapKit

/// Live turn-by-turn transit navigation (`導航`) state machine with bilingual Cantonese/English voice announcements.
/// Tracks user GPS position, auto-advances walking/waiting/onboard/transfer steps,
/// counts stops remaining onboard, alerts when approaching drop-off, fetches walking steps, and polls live ETAs.
@MainActor
public final class TripNavigationManager: ObservableObject {
    public static let shared = TripNavigationManager()

    public enum Phase: Equatable, Sendable {
        case walkingToBoard(legIndex: Int)
        case waitingAtStop(legIndex: Int)
        case onboardTransit(legIndex: Int)
        case walkingToDestination
        case arrived
    }

    @Published public private(set) var activeItinerary: TripItinerary?
    @Published public private(set) var phase: Phase = .arrived
    @Published public private(set) var distanceToTargetMeters: CLLocationDistance?
    @Published public private(set) var remainingTotalDistanceMeters: CLLocationDistance?
    @Published public private(set) var remainingTotalMinutes: Int?
    @Published public var alertStopsBeforeAlighting: Int = 1
    @Published public private(set) var stopsRemainingOnboard: Int?
    @Published public private(set) var nextStopNameOnboard: String?
    @Published public private(set) var approachingDropOff: Bool = false
    @Published public private(set) var activeLegETAs: [BusETA] = []
    @Published public private(set) var walkingSteps: [String] = []
    @Published public var isVoiceEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isVoiceEnabled, forKey: Self.voiceStorageKey)
            if !isVoiceEnabled {
                speechSynthesizer.stopSpeaking(at: .immediate)
            }
        }
    }

    public var activeLegETA: BusETA? { activeLegETAs.first }

    nonisolated private static let voiceStorageKey = "hkbus.nav.voiceEnabled"
    private let speechSynthesizer = AVSpeechSynthesizer()
    private var etaPollingTask: Task<Void, Never>?
    private var walkTask: Task<Void, Never>?
    private var alertedLegIndices: Set<Int> = []

    public init() {
        if UserDefaults.standard.object(forKey: Self.voiceStorageKey) == nil {
            self.isVoiceEnabled = true
        } else {
            self.isVoiceEnabled = UserDefaults.standard.bool(forKey: Self.voiceStorageKey)
        }
    }

    public var isNavigating: Bool {
        activeItinerary != nil
    }

    /// Starts live navigation for the chosen `TripItinerary` with a user-selected alighting alert (`0` = off, `1/2/3` stops before).
    public func startNavigation(itinerary: TripItinerary, currentLocation: CLLocation?, alertStopsBeforeAlighting: Int = 1) {
        activeItinerary = itinerary
        self.alertStopsBeforeAlighting = max(0, min(3, alertStopsBeforeAlighting))
        alertedLegIndices = []
        approachingDropOff = false
        activeLegETAs = []
        walkingSteps = []
        remainingTotalMinutes = itinerary.totalMinutes
        remainingTotalDistanceMeters = CLLocation(
            latitude: itinerary.originCoordinate.latitude,
            longitude: itinerary.originCoordinate.longitude
        ).distance(from: CLLocation(
            latitude: itinerary.destinationCoordinate.latitude,
            longitude: itinerary.destinationCoordinate.longitude
        ))

        if itinerary.legs.isEmpty {
            phase = .walkingToDestination
            refreshWalkingSteps(from: currentLocation?.coordinate ?? itinerary.originCoordinate, to: itinerary.destinationCoordinate)
        } else {
            phase = .walkingToBoard(legIndex: 0)
            startPollingActiveLegETA()
            refreshWalkingSteps(from: currentLocation?.coordinate ?? itinerary.originCoordinate, to: itinerary.legs[0].boardingStop.coordinate)
        }

        if let loc = currentLocation {
            updateLocation(loc)
        }
        if let firstLeg = itinerary.legs.first {
            LiveActivityManager.shared.startOrUpdateNavigationActivity(
                leg: firstLeg,
                stopsRemaining: nil,
                eta: activeLegETA,
                backupETAs: Array(activeLegETAs.dropFirst())
            )
        }
        speakCurrentStep()
    }

    public func stopNavigation() {
        etaPollingTask?.cancel()
        etaPollingTask = nil
        walkTask?.cancel()
        walkTask = nil
        speechSynthesizer.stopSpeaking(at: .immediate)
        LiveActivityManager.shared.stopTracking()
        activeItinerary = nil
        activeLegETAs = []
        walkingSteps = []
        distanceToTargetMeters = nil
        remainingTotalDistanceMeters = nil
        remainingTotalMinutes = nil
        stopsRemainingOnboard = nil
        nextStopNameOnboard = nil
        approachingDropOff = false
        alertedLegIndices = []
        phase = .arrived
    }

    // MARK: - Bilingual Voice Guidance (zh-HK Cantonese / English)

    private func spokenRouteName(for leg: TripLeg) -> String {
        if leg.busOperator == .mtr {
            return "\(leg.busOperator.displayName)\(MTRStationDirectory.localizedLineName(leg.routeCode))"
        }
        return "\(leg.busOperator.displayName) \(leg.routeCode)"
    }

    public func speakCurrentStep() {
        guard isVoiceEnabled, let itinerary = activeItinerary else { return }
        let message: String
        switch phase {
        case .walkingToBoard(let idx) where idx < itinerary.legs.count:
            let leg = itinerary.legs[idx]
            let spoken = spokenRouteName(for: leg)
            message = LocalizationHelper.text(
                en: "Walk to \(leg.boardingStop.localizedName) to board \(spoken).",
                tc: "請步行前往 \(leg.boardingStop.localizedName)，乘搭\(spoken)。"
            )
        case .waitingAtStop(let idx) where idx < itinerary.legs.count:
            let leg = itinerary.legs[idx]
            let spoken = spokenRouteName(for: leg)
            let carHintEN = leg.mtrCarriageAdvice.map { " Board \($0.shortCarLabel) (\($0.zoneEN))." } ?? ""
            let carHintTC = leg.mtrCarriageAdvice.map { " 建議上\($0.shortCarLabel)（\($0.zoneTC)）。" } ?? ""
            message = LocalizationHelper.text(
                en: "Wait at \(leg.boardingStop.localizedName) for \(spoken).\(carHintEN)",
                tc: "已到達 \(leg.boardingStop.localizedName)，請等候\(spoken)。\(carHintTC)"
            )
        case .onboardTransit(let idx) where idx < itinerary.legs.count:
            let leg = itinerary.legs[idx]
            let spoken = spokenRouteName(for: leg)
            let exitHintEN = (leg.mtrRecommendedExit ?? leg.mtrCarriageAdvice?.exitInfo).map { " Use \($0.shortTitle)." } ?? ""
            let exitHintTC = (leg.mtrRecommendedExit ?? leg.mtrCarriageAdvice?.exitInfo).map { " 落車後請往\($0.shortTitle)。" } ?? ""
            message = LocalizationHelper.text(
                en: "Onboard \(spoken). Ride \(leg.stopCount) stops and alight at \(leg.alightingStop.localizedName).\(exitHintEN)",
                tc: "正在乘搭\(spoken)，乘搭 \(leg.stopCount) 個站後於 \(leg.alightingStop.localizedName) 落車。\(exitHintTC)"
            )
        case .walkingToDestination:
            message = LocalizationHelper.text(
                en: "Walk to your destination, \(itinerary.destinationName).",
                tc: "請步行前往目的地 \(itinerary.destinationName)。"
            )
        case .arrived:
            message = LocalizationHelper.text(
                en: "You have arrived at \(itinerary.destinationName).",
                tc: "你已經到達 \(itinerary.destinationName)。"
            )
        default:
            return
        }
        speak(message)
    }

    private func speak(_ text: String) {
        guard isVoiceEnabled, !text.isEmpty else { return }
        #if os(iOS)
        // Configure playback audio session so voice navigation speaks reliably with the screen locked!
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? session.setActive(true)
        #endif
        speechSynthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        let langCode = LocalizationHelper.isTraditionalChinese ? "zh-HK" : "en-GB"
        utterance.voice = AVSpeechSynthesisVoice(language: langCode)
            ?? AVSpeechSynthesisVoice(language: LocalizationHelper.isTraditionalChinese ? "zh-TW" : "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        speechSynthesizer.speak(utterance)
    }

    // MARK: - Live GPS Tracking & Auto-Advance

    public func updateLocation(_ location: CLLocation) {
        guard let itinerary = activeItinerary, location.horizontalAccuracy >= 0 else { return }

        let destLoc = CLLocation(
            latitude: itinerary.destinationCoordinate.latitude,
            longitude: itinerary.destinationCoordinate.longitude
        )
        remainingTotalDistanceMeters = location.distance(from: destLoc)

        switch phase {
        case .walkingToBoard(let idx):
            guard idx < itinerary.legs.count else { return }
            let boardStop = itinerary.legs[idx].boardingStop
            let dist = location.distance(from: boardStop.location)
            distanceToTargetMeters = dist
            approachingDropOff = false
            updateRemainingMinutes(itinerary: itinerary, activeLegIndex: idx, currentLegRemainingMins: max(1, Int(ceil(dist / 75.0))) + itinerary.legs[idx].estimatedRideMinutes)
            if dist <= 65 {
                phase = .waitingAtStop(legIndex: idx)
                walkingSteps = []
                speakCurrentStep()
            }

        case .waitingAtStop(let idx):
            guard idx < itinerary.legs.count else { return }
            let leg = itinerary.legs[idx]
            let boardStop = leg.boardingStop
            let dist = location.distance(from: boardStop.location)
            distanceToTargetMeters = dist
            let waitMins = activeLegETA?.minutesRemaining() ?? 3
            updateRemainingMinutes(itinerary: itinerary, activeLegIndex: idx, currentLegRemainingMins: waitMins + leg.estimatedRideMinutes)
            // Require vehicle-like speed (>=4.5 m/s) OR moving meaningfully closer to the next stop to avoid false-onboard triggers!
            let movingAlongRoute: Bool = {
                guard leg.stopCoordinates.count >= 2 else { return false }
                let nextStop = leg.stopCoordinates[1]
                let boardToNext = boardStop.location.distance(from: nextStop.location)
                let userToNext = location.distance(from: nextStop.location)
                return userToNext + 80.0 < boardToNext
            }()
            if dist > 140 && (location.speed >= 4.5 || movingAlongRoute) {
                phase = .onboardTransit(legIndex: idx)
                etaPollingTask?.cancel()
                activeLegETAs = []
                walkingSteps = []
                speakCurrentStep()
            }

        case .onboardTransit(let idx):
            guard idx < itinerary.legs.count else { return }
            let leg = itinerary.legs[idx]
            let alightLoc = leg.alightingStop.location
            let distToAlight = location.distance(from: alightLoc)
            distanceToTargetMeters = distToAlight

            if !leg.stopCoordinates.isEmpty {
                var closestIdx = 0
                var closestDist = Double.greatestFiniteMagnitude
                for (i, stop) in leg.stopCoordinates.enumerated() {
                    let d = location.distance(from: stop.location)
                    if d < closestDist {
                        closestDist = d
                        closestIdx = i
                    }
                }
                let remaining = max(0, (leg.stopCoordinates.count - 1) - closestIdx)
                stopsRemainingOnboard = remaining
                let minsPerStop = (leg.busOperator == .mtr) ? 2.2 : (leg.busOperator == .lrt ? 1.9 : 1.7)
                let estMinsLeftOnLeg = max(1, Int(ceil(Double(remaining) * minsPerStop)))
                updateRemainingMinutes(itinerary: itinerary, activeLegIndex: idx, currentLegRemainingMins: estMinsLeftOnLeg)

                if closestIdx + 1 < leg.stopCoordinates.count {
                    nextStopNameOnboard = leg.stopCoordinates[closestIdx + 1].localizedName
                } else {
                    nextStopNameOnboard = leg.alightingStop.localizedName
                }

                LiveActivityManager.shared.startOrUpdateNavigationActivity(
                    leg: leg,
                    stopsRemaining: remaining,
                    eta: activeLegETA,
                    backupETAs: Array(activeLegETAs.dropFirst())
                )

                let shouldAlert = alertStopsBeforeAlighting > 0 && (
                    (remaining <= alertStopsBeforeAlighting) || (distToAlight <= Double(alertStopsBeforeAlighting) * 250.0)
                )
                approachingDropOff = shouldAlert
                if shouldAlert && !alertedLegIndices.contains(idx) {
                    alertedLegIndices.insert(idx)
                    let exitHintEN = (leg.mtrRecommendedExit ?? leg.mtrCarriageAdvice?.exitInfo).map { " Head for \($0.shortTitle)." } ?? ""
                    let exitHintTC = (leg.mtrRecommendedExit ?? leg.mtrCarriageAdvice?.exitInfo).map { " 準備前往\($0.shortTitle)。" } ?? ""
                    let voiceAlert = LocalizationHelper.text(
                        en: "Get ready to drop off! \(remaining) stops left before \(leg.alightingStop.localizedName).\(exitHintEN)",
                        tc: "準備落車！距離 \(leg.alightingStop.localizedName) 尚餘 \(remaining) 個站。\(exitHintTC)"
                    )
                    speak(voiceAlert)
                    Task {
                        await NotificationService.shared.sendAlightingAlert(
                            route: leg.routeCode,
                            operatorName: leg.busOperator.displayName,
                            stopName: leg.alightingStop.localizedName,
                            stopsRemaining: remaining
                        )
                    }
                }
            } else {
                let shouldAlert = alertStopsBeforeAlighting > 0 && (distToAlight <= Double(alertStopsBeforeAlighting) * 250.0)
                approachingDropOff = shouldAlert
                updateRemainingMinutes(itinerary: itinerary, activeLegIndex: idx, currentLegRemainingMins: max(1, Int(ceil(distToAlight / 350.0))))
            }

            let nearFinalStop = (stopsRemainingOnboard == nil) || ((stopsRemainingOnboard ?? 99) <= 1)
            if distToAlight <= 85 && nearFinalStop {
                advanceAfterAlighting(legIndex: idx, itinerary: itinerary)
            }

        case .walkingToDestination:
            let dist = location.distance(from: destLoc)
            distanceToTargetMeters = dist
            remainingTotalMinutes = max(1, Int(ceil(dist / 75.0)))
            approachingDropOff = false
            if dist <= 45 {
                phase = .arrived
                remainingTotalMinutes = 0
                speakCurrentStep()
            }

        case .arrived:
            distanceToTargetMeters = 0
            remainingTotalDistanceMeters = 0
            remainingTotalMinutes = 0
            approachingDropOff = false
        }
    }

    private func updateRemainingMinutes(itinerary: TripItinerary, activeLegIndex: Int, currentLegRemainingMins: Int) {
        var total = currentLegRemainingMins + itinerary.finalWalkMinutes
        if activeLegIndex + 1 < itinerary.legs.count {
            for i in (activeLegIndex + 1)..<itinerary.legs.count {
                let leg = itinerary.legs[i]
                let transferWalkM = (i - 1) < itinerary.transferWalkMeters.count ? itinerary.transferWalkMeters[i - 1] : 150
                total += max(1, Int(ceil(transferWalkM / 75.0))) + 4 + leg.estimatedRideMinutes
            }
        }
        remainingTotalMinutes = total
    }

    // MARK: - Manual Step Controls (helpful underground in MTR or indoors)

    public func advanceToNextStep() {
        guard let itinerary = activeItinerary else { return }
        switch phase {
        case .walkingToBoard(let idx):
            phase = .waitingAtStop(legIndex: idx)
            walkingSteps = []
            speakCurrentStep()
        case .waitingAtStop(let idx):
            phase = .onboardTransit(legIndex: idx)
            etaPollingTask?.cancel()
            walkingSteps = []
            speakCurrentStep()
        case .onboardTransit(let idx):
            advanceAfterAlighting(legIndex: idx, itinerary: itinerary)
        case .walkingToDestination:
            phase = .arrived
            walkingSteps = []
            speakCurrentStep()
        case .arrived:
            stopNavigation()
        }
    }

    public func goToPreviousStep() {
        guard let itinerary = activeItinerary else { return }
        switch phase {
        case .walkingToBoard(let idx):
            if idx > 0 {
                phase = .onboardTransit(legIndex: idx - 1)
                etaPollingTask?.cancel()
                walkingSteps = []
                speakCurrentStep()
            }
        case .waitingAtStop(let idx):
            phase = .walkingToBoard(legIndex: idx)
            refreshWalkingSteps(
                from: itinerary.originCoordinate,
                to: itinerary.legs[idx].boardingStop.coordinate
            )
            speakCurrentStep()
        case .onboardTransit(let idx):
            phase = .waitingAtStop(legIndex: idx)
            startPollingActiveLegETA()
            speakCurrentStep()
        case .walkingToDestination:
            if !itinerary.legs.isEmpty {
                phase = .onboardTransit(legIndex: itinerary.legs.count - 1)
                walkingSteps = []
                speakCurrentStep()
            }
        case .arrived:
            phase = .walkingToDestination
            if let lastAlight = itinerary.legs.last?.alightingStop.coordinate {
                refreshWalkingSteps(from: lastAlight, to: itinerary.destinationCoordinate)
            }
            speakCurrentStep()
        }
    }

    private func advanceAfterAlighting(legIndex: Int, itinerary: TripItinerary) {
        approachingDropOff = false
        stopsRemainingOnboard = nil
        nextStopNameOnboard = nil
        if legIndex + 1 < itinerary.legs.count {
            let prevStop = itinerary.legs[legIndex].alightingStop.coordinate
            let nextBoard = itinerary.legs[legIndex + 1].boardingStop.coordinate
            phase = .walkingToBoard(legIndex: legIndex + 1)
            startPollingActiveLegETA()
            refreshWalkingSteps(from: prevStop, to: nextBoard)
            speakCurrentStep()
        } else {
            etaPollingTask?.cancel()
            phase = .walkingToDestination
            let lastStop = itinerary.legs[legIndex].alightingStop.coordinate
            refreshWalkingSteps(from: lastStop, to: itinerary.destinationCoordinate)
            speakCurrentStep()
        }
    }

    // MARK: - Live ETA Polling for Active Boarding Leg

    private func startPollingActiveLegETA() {
        etaPollingTask?.cancel()
        etaPollingTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.refreshActiveLegETA()
                try? await Task.sleep(nanoseconds: 20_000_000_000)
            }
        }
    }

    private func refreshActiveLegETA() async {
        guard let itinerary = activeItinerary else { return }
        let idx: Int?
        switch phase {
        case .walkingToBoard(let i), .waitingAtStop(let i):
            idx = i
        default:
            idx = nil
        }
        guard let legIndex = idx, legIndex < itinerary.legs.count else { return }
        let leg = itinerary.legs[legIndex]

        if let etas = try? await BusAPIService.shared.fetchETAs(for: leg.boardingStop) {
            let matches = etas.filter { TripPlannerService.matchesLegDirection(eta: $0, leg: leg) }
            if !Task.isCancelled {
                activeLegETAs = Array(matches.prefix(3))
                LiveActivityManager.shared.startOrUpdateNavigationActivity(
                    leg: leg,
                    stopsRemaining: nil,
                    eta: matches.first,
                    backupETAs: Array(matches.dropFirst().prefix(2))
                )
            }
        }
    }

    private func refreshWalkingSteps(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) {
        walkTask?.cancel()
        walkTask = Task {
            let req = MKDirections.Request()
            req.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
            req.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
            req.transportType = .walking
            guard let res = try? await MKDirections(request: req).calculate(),
                  let route = res.routes.first, !Task.isCancelled else {
                return
            }
            let steps = route.steps
                .map { step -> String in
                    let instr = step.instructions.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !instr.isEmpty else { return "" }
                    return "\(instr) (\(LocalizationHelper.formatDistance(step.distance)))"
                }
                .filter { !$0.isEmpty }
            self.walkingSteps = steps
        }
    }
}
