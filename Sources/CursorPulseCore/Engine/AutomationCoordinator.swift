import Foundation
import CoreGraphics
import Combine

/// Steuert den gesamten Lebenszyklus der Klick-/Anti-AFK-Automatisierung.
@MainActor
public final class AutomationCoordinator: ObservableObject {
    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var statusMessage: String = "Bereit"
    @Published public private(set) var actionCount: Int = 0
    @Published public private(set) var lastTargetName: String?
    @Published public private(set) var activePointID: UUID?
    @Published public private(set) var nextActionAt: Date?

    public let profileStore: ProfileStore
    public let permissionManager: PermissionManager
    public let hotkeyManager: GlobalHotkeyManager
    public let positionPicker: PositionPicker

    private let humanizer = HumanizerEngine()
    private let bezier = BezierPathGenerator()
    private let targetSelector = TargetSelector()
    private let injector: MouseEventInjecting

    private var automationTask: Task<Void, Never>?
    private var currentRunID: UUID?

    public init(
        profileStore: ProfileStore? = nil,
        permissionManager: PermissionManager? = nil,
        hotkeyManager: GlobalHotkeyManager? = nil,
        positionPicker: PositionPicker? = nil,
        injector: MouseEventInjecting = CGMouseEventInjector()
    ) {
        self.profileStore = profileStore ?? ProfileStore()
        self.permissionManager = permissionManager ?? PermissionManager()
        self.hotkeyManager = hotkeyManager ?? GlobalHotkeyManager()
        self.positionPicker = positionPicker ?? PositionPicker()
        self.injector = injector

        configureHotkeys()
    }

    private func configureHotkeys() {
        hotkeyManager.onToggleAutomation = { [weak self] in
            self?.toggle()
        }
        hotkeyManager.onCapturePosition = { [weak self] in
            self?.captureCurrentMousePosition()
        }
        hotkeyManager.onEscapePressed = { [weak self] in
            guard let self, self.isRunning, self.profileStore.currentProfile.safety.stopOnEscapeKey else { return }
            self.stop(reason: "Gestoppt (ESC gedrückt)")
        }
        hotkeyManager.registerDefaults()
    }

    public func toggle() {
        if isRunning {
            stop(reason: "Manuell gestoppt")
        } else {
            start()
        }
    }

    public func captureCurrentMousePosition() {
        let pt = CoordinateMapper.currentQuartzMouseLocation()
        profileStore.addPoint(x: Double(pt.x), y: Double(pt.y))
        positionPicker.flashMarker(at: pt, label: "#\(profileStore.currentProfile.points.count)")
        statusMessage = "Position aufgenommen (\(Int(pt.x.rounded())), \(Int(pt.y.rounded())))"
    }

    public func startInteractivePositionPick() {
        positionPicker.startInteractivePick { [weak self] point in
            guard let self, let point else { return }
            self.profileStore.addPoint(x: Double(point.x), y: Double(point.y))
            self.statusMessage = "Position hinzugefügt (\(Int(point.x.rounded())), \(Int(point.y.rounded())))"
        }
    }

    public func previewPointsOnScreen() {
        for (idx, pt) in profileStore.currentProfile.points.enumerated() where pt.isEnabled {
            positionPicker.flashMarker(at: pt.cgPoint, label: "#\(idx + 1)")
        }
    }

    public func start() {
        guard !isRunning else { return }

        permissionManager.refresh()
        guard permissionManager.isAccessibilityGranted else {
            statusMessage = "Bedienungshilfen-Berechtigung fehlt"
            permissionManager.requestPermissionAndOpenSettings()
            return
        }

        let profile = profileStore.currentProfile
        if profile.selectionMode != .currentCursor {
            let enabledPoints = profile.points.filter(\.isEnabled)
            guard !enabledPoints.isEmpty else {
                statusMessage = "Bitte mindestens eine Position hinzufügen"
                return
            }
        }

        let runID = UUID()
        currentRunID = runID
        isRunning = true
        actionCount = 0
        lastTargetName = nil
        activePointID = nil
        nextActionAt = nil
        statusMessage = "Aktiv"
        targetSelector.reset()

        // ESC-Monitor immer aktivieren während eines Laufs, damit Live-Umschalten der Option sofort wirkt.
        hotkeyManager.startEscapeMonitoring()

        automationTask = Task { [weak self] in
            await self?.runAutomationLoop(runID: runID)
        }
    }

    public func stop(reason: String = "Gestoppt") {
        currentRunID = nil
        automationTask?.cancel()
        automationTask = nil
        hotkeyManager.stopEscapeMonitoring()
        isRunning = false
        activePointID = nil
        nextActionAt = nil
        statusMessage = reason
    }

    private func isRunActive(_ runID: UUID) -> Bool {
        !Task.isCancelled && isRunning && currentRunID == runID
    }

    private func runAutomationLoop(runID: UUID) async {
        var rng = SystemRandomNumberGenerator()
        var failSafe = MotionFailSafe()
        let startedAt = Date()

        // Anker für Modus „Aktuelle Mausposition“, um Random-Walk-Drift durch Jitter zu vermeiden
        var currentCursorAnchor = CoordinateMapper.currentQuartzMouseLocation()
        failSafe.recordExpectedPosition(currentCursorAnchor)

        while isRunActive(runID) {
            let profile = profileStore.currentProfile

            // Limit-Prüfungen
            if let maxActions = profile.safety.maxActions, actionCount >= maxActions {
                stop(reason: "Fertig (\(maxActions) Aktionen erreicht)")
                return
            }
            if let maxMinutes = profile.safety.maxDurationMinutes {
                let elapsedMinutes = Date().timeIntervalSince(startedAt) / 60.0
                if elapsedMinutes >= maxMinutes {
                    stop(reason: "Fertig (Zeitlimit erreicht)")
                    return
                }
            }

            let liveCursor = CoordinateMapper.currentQuartzMouseLocation()

            // Fail-Safe vor dem nächsten Zyklus prüfen
            if profile.safety.stopOnManualMouseMove {
                let effectiveThreshold = effectiveFailSafeThreshold(for: profile)
                if failSafe.detectManualMove(currentPosition: liveCursor, thresholdPx: effectiveThreshold) {
                    stop(reason: "Gestoppt (manuelle Mausbewegung)")
                    return
                }
            } else if profile.selectionMode == .currentCursor {
                // Wenn Fail-Safe aus ist und Nutzer die Maus bewusst woanders hinbewegt, Anker nachziehen
                if failSafe.detectManualMove(currentPosition: liveCursor, thresholdPx: max(profile.humanization.currentCursorJitterPx + 12, 20)) {
                    currentCursorAnchor = liveCursor
                }
            }

            let targetCursorReference = (profile.selectionMode == .currentCursor) ? currentCursorAnchor : liveCursor
            guard let target = targetSelector.nextTarget(
                mode: profile.selectionMode,
                points: profile.points,
                currentCursorLocation: targetCursorReference,
                humanization: profile.humanization,
                using: &rng
            ) else {
                stop(reason: "Keine aktive Position vorhanden")
                return
            }

            activePointID = target.id
            lastTargetName = target.name

            // Zielpunkt mit Gauß-Streuung & Display-Clamping berechnen
            let rawDestination = humanizer.jitteredPoint(
                around: target.cgPoint,
                radiusPx: target.jitterRadiusPx,
                using: &rng
            )
            let destination = CoordinateMapper.clampToDisplayBounds(rawDestination)

            // Cursor bewegen (sanfte Bézier-Kurve oder direkt)
            let movedCleanly = await moveCursor(
                from: liveCursor,
                to: destination,
                profile: profile,
                runID: runID,
                failSafe: &failSafe,
                rng: &rng
            )
            if !movedCleanly || !isRunActive(runID) {
                return
            }

            // Aktion ausführen (Klick / Doppelklick / Nur bewegen)
            await performAction(
                target.action,
                at: destination,
                humanization: profile.humanization,
                runID: runID,
                rng: &rng
            )
            failSafe.recordExpectedPosition(destination)

            if !isRunActive(runID) {
                return
            }

            actionCount += 1

            // Nochmal sofort prüfen, ob Limit gerade erreicht wurde
            if let maxActions = profile.safety.maxActions, actionCount >= maxActions {
                stop(reason: "Fertig (\(maxActions) Aktionen erreicht)")
                return
            }

            // Nächste Wartezeit humanisiert berechnen
            let baseDelay = target.customDelaySeconds ?? profile.humanization.baseIntervalSeconds
            let waitSeconds = humanizer.nextIntervalSeconds(
                baseSeconds: baseDelay,
                config: profile.humanization,
                using: &rng
            )
            nextActionAt = Date().addingTimeInterval(waitSeconds)

            let sleptCleanly = await interruptibleSleep(
                seconds: waitSeconds,
                startedAt: startedAt,
                runID: runID,
                failSafe: failSafe
            )
            if !sleptCleanly || !isRunActive(runID) {
                return
            }
        }
    }

    private func effectiveFailSafeThreshold(for profile: AutomationProfile) -> Double {
        let base = profile.safety.mouseMoveThresholdPx
        if profile.selectionMode == .currentCursor {
            return max(base, profile.humanization.currentCursorJitterPx + 15.0)
        }
        return base
    }

    private func moveCursor(
        from start: CGPoint,
        to destination: CGPoint,
        profile: AutomationProfile,
        runID: UUID,
        failSafe: inout MotionFailSafe,
        rng: inout SystemRandomNumberGenerator
    ) async -> Bool {
        switch profile.humanization.movementStyle {
        case .instant:
            let delta = CGVector(dx: destination.x - start.x, dy: destination.y - start.y)
            injector.moveCursor(to: destination, delta: delta)
            failSafe.recordExpectedPosition(destination)
            // Kurze Settle-Zeit für WindowServer, damit nachfolgende Fail-Safe-Prüfung aktuelle Koordinaten liest
            try? await Task.sleep(nanoseconds: 25_000_000)
            failSafe.recordExpectedPosition(destination)
            return isRunActive(runID)

        case .smoothBezier:
            let distance = hypot(Double(destination.x - start.x), Double(destination.y - start.y))
            let duration = humanizer.nextMoveDurationSeconds(
                distancePx: distance,
                config: profile.humanization,
                using: &rng
            )
            let steps = bezier.generatePath(
                from: start,
                to: destination,
                durationSeconds: duration,
                using: &rng
            )

            var lastPoint = start
            let threshold = effectiveFailSafeThreshold(for: profile)

            for step in steps {
                if !isRunActive(runID) { return false }

                if step.delayBeforeStepSeconds > 0 {
                    let nanos = UInt64(step.delayBeforeStepSeconds * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: nanos)
                }
                if !isRunActive(runID) { return false }

                if profile.safety.stopOnManualMouseMove {
                    let current = CoordinateMapper.currentQuartzMouseLocation()
                    if failSafe.detectManualMove(currentPosition: current, thresholdPx: threshold) {
                        stop(reason: "Gestoppt (manuelle Mausbewegung)")
                        return false
                    }
                }

                let clamped = CoordinateMapper.clampToDisplayBounds(step.point)
                let delta = CGVector(dx: clamped.x - lastPoint.x, dy: clamped.y - lastPoint.y)
                injector.moveCursor(to: clamped, delta: delta)
                failSafe.recordExpectedPosition(clamped)
                lastPoint = clamped
            }

            // Kurzes Einpendeln für WindowServer am Ende des Pfads
            try? await Task.sleep(nanoseconds: 20_000_000)
            failSafe.recordExpectedPosition(destination)
            return isRunActive(runID)
        }
    }

    private func performAction(
        _ action: ClickAction,
        at point: CGPoint,
        humanization: HumanizationConfig,
        runID: UUID,
        rng: inout SystemRandomNumberGenerator
    ) async {
        switch action {
        case .moveOnly:
            return

        case .leftClick, .rightClick, .middleClick:
            let holdSec = humanizer.nextHoldDurationSeconds(config: humanization, using: &rng)
            injector.mouseDown(button: action, at: point, clickState: 1)
            try? await Task.sleep(nanoseconds: UInt64(holdSec * 1_000_000_000))
            injector.mouseUp(button: action, at: point, clickState: 1)

        case .doubleLeftClick:
            let hold1 = humanizer.nextHoldDurationSeconds(config: humanization, using: &rng)
            let gap = humanizer.nextDoubleClickGapSeconds(using: &rng)
            let hold2 = humanizer.nextHoldDurationSeconds(config: humanization, using: &rng)

            injector.mouseDown(button: .leftClick, at: point, clickState: 1)
            try? await Task.sleep(nanoseconds: UInt64(hold1 * 1_000_000_000))
            injector.mouseUp(button: .leftClick, at: point, clickState: 1)

            try? await Task.sleep(nanoseconds: UInt64(gap * 1_000_000_000))
            if !isRunActive(runID) { return }

            injector.mouseDown(button: .leftClick, at: point, clickState: 2)
            try? await Task.sleep(nanoseconds: UInt64(hold2 * 1_000_000_000))
            injector.mouseUp(button: .leftClick, at: point, clickState: 2)
        }
    }

    private func interruptibleSleep(
        seconds: Double,
        startedAt: Date,
        runID: UUID,
        failSafe: MotionFailSafe
    ) async -> Bool {
        let endTime = Date().addingTimeInterval(seconds)

        while Date() < endTime {
            if !isRunActive(runID) { return false }

            let profile = profileStore.currentProfile
            if let maxMinutes = profile.safety.maxDurationMinutes {
                if Date().timeIntervalSince(startedAt) / 60.0 >= maxMinutes {
                    stop(reason: "Fertig (Zeitlimit erreicht)")
                    return false
                }
            }

            if profile.safety.stopOnManualMouseMove {
                let current = CoordinateMapper.currentQuartzMouseLocation()
                let threshold = effectiveFailSafeThreshold(for: profile)
                if failSafe.detectManualMove(currentPosition: current, thresholdPx: threshold) {
                    stop(reason: "Gestoppt (manuelle Mausbewegung)")
                    return false
                }
            }

            let remaining = endTime.timeIntervalSinceNow
            let slice = min(max(remaining, 0), 0.08)
            if slice > 0 {
                try? await Task.sleep(nanoseconds: UInt64(slice * 1_000_000_000))
            }
        }
        return isRunActive(runID)
    }
}
