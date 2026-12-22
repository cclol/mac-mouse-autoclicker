import Foundation
import CoreGraphics

/// Aktion, die an einer Position ausgeführt wird.
public enum ClickAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case leftClick = "leftClick"
    case doubleLeftClick = "doubleLeftClick"
    case rightClick = "rightClick"
    case middleClick = "middleClick"
    case moveOnly = "moveOnly"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .leftClick: return "Linksklick"
        case .doubleLeftClick: return "Doppelklick"
        case .rightClick: return "Rechtsklick"
        case .middleClick: return "Mittelklick"
        case .moveOnly: return "Nur bewegen (Anti-AFK)"
        }
    }

    public var shortLabel: String {
        switch self {
        case .leftClick: return "Links"
        case .doubleLeftClick: return "2× Links"
        case .rightClick: return "Rechts"
        case .middleClick: return "Mittel"
        case .moveOnly: return "Bewegen"
        }
    }
}

/// Modus zur Auswahl des nächsten Zielpunktes.
public enum PointSelectionMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case sequential = "sequential"
    case random = "random"
    case currentCursor = "currentCursor"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sequential: return "Sequenziell (Liste)"
        case .random: return "Zufällig (Liste)"
        case .currentCursor: return "Aktuelle Mausposition"
        }
    }
}

/// Bewegungsart des Mauszeigers vor dem Klick.
public enum CursorMovementStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case smoothBezier = "smoothBezier"
    case instant = "instant"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .smoothBezier: return "Sanft (Bézier-Kurve)"
        case .instant: return "Direkt"
        }
    }
}

/// Eine gespeicherte Zielposition in globalen Quartz-Bildschirmkoordinaten (Ursprung oben-links am Hauptdisplay).
public struct ClickPoint: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var x: Double
    public var y: Double
    public var action: ClickAction
    public var jitterRadiusPx: Double
    public var isEnabled: Bool
    /// Optionales individuelles Basis-Intervall nach dieser Aktion (Sekunden). `nil` nutzt das globale Intervall.
    public var customDelaySeconds: Double?

    public init(
        id: UUID = UUID(),
        name: String,
        x: Double,
        y: Double,
        action: ClickAction = .leftClick,
        jitterRadiusPx: Double = 6.0,
        isEnabled: Bool = true,
        customDelaySeconds: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.x = x
        self.y = y
        self.action = action
        self.jitterRadiusPx = jitterRadiusPx
        self.isEnabled = isEnabled
        self.customDelaySeconds = customDelaySeconds
    }

    public var cgPoint: CGPoint {
        CGPoint(x: x, y: y)
    }
}

/// Parameter für natürlich wirkendes Timing und Bewegungsverhalten.
public struct HumanizationConfig: Codable, Equatable, Sendable {
    /// Basis-Intervall zwischen Aktionen in Sekunden.
    public var baseIntervalSeconds: Double
    /// Zufällige Streuung des Intervalls (0.0 bis 0.6, z. B. 0.25 = ±25 %).
    public var intervalJitterFraction: Double
    /// Minimale Klick-Haltedauer (mouseDown → mouseUp) in Millisekunden.
    public var minHoldDurationMs: Double
    /// Maximale Klick-Haltedauer (mouseDown → mouseUp) in Millisekunden.
    public var maxHoldDurationMs: Double
    /// Bewegungsart zum Zielpunkt.
    public var movementStyle: CursorMovementStyle
    /// Minimale Dauer der sanften Mausbewegung in Millisekunden.
    public var minMoveDurationMs: Double
    /// Maximale Dauer der sanften Mausbewegung in Millisekunden.
    public var maxMoveDurationMs: Double
    /// Standard-Aktion im Modus `currentCursor`.
    public var currentCursorAction: ClickAction
    /// Standard-Radius im Modus `currentCursor` (in Pixeln).
    public var currentCursorJitterPx: Double
    /// Gelegentliche längere Pause (Anti-Muster): Wahrscheinlichkeit pro Zyklus (0.0 bis 0.3).
    public var occasionalLongPauseChance: Double
    /// Multiplikator für eine gelegentliche längere Pause (z. B. 2.0× Basis-Intervall).
    public var occasionalLongPauseMultiplier: Double

    public init(
        baseIntervalSeconds: Double = 15.0,
        intervalJitterFraction: Double = 0.25,
        minHoldDurationMs: Double = 55.0,
        maxHoldDurationMs: Double = 125.0,
        movementStyle: CursorMovementStyle = .smoothBezier,
        minMoveDurationMs: Double = 200.0,
        maxMoveDurationMs: Double = 460.0,
        currentCursorAction: ClickAction = .leftClick,
        currentCursorJitterPx: Double = 4.0,
        occasionalLongPauseChance: Double = 0.08,
        occasionalLongPauseMultiplier: Double = 1.8
    ) {
        self.baseIntervalSeconds = baseIntervalSeconds
        self.intervalJitterFraction = intervalJitterFraction
        self.minHoldDurationMs = minHoldDurationMs
        self.maxHoldDurationMs = maxHoldDurationMs
        self.movementStyle = movementStyle
        self.minMoveDurationMs = minMoveDurationMs
        self.maxMoveDurationMs = maxMoveDurationMs
        self.currentCursorAction = currentCursorAction
        self.currentCursorJitterPx = currentCursorJitterPx
        self.occasionalLongPauseChance = occasionalLongPauseChance
        self.occasionalLongPauseMultiplier = occasionalLongPauseMultiplier
    }
}

/// Sicherheits- und Stopp-Konfiguration.
public struct SafetyConfig: Codable, Equatable, Sendable {
    /// Stoppt sofort, wenn der Nutzer die Maus manuell bewegt.
    public var stopOnManualMouseMove: Bool
    /// Toleranz in Pixeln für die Erkennung manueller Mausbewegungen.
    public var mouseMoveThresholdPx: Double
    /// Stoppt bei Druck auf ESC (wenn globale Event-Überwachung aktiv).
    public var stopOnEscapeKey: Bool
    /// Optionales Klick-/Aktionslimit (`nil` = unbegrenzt).
    public var maxActions: Int?
    /// Optionales Zeitlimit in Minuten (`nil` = unbegrenzt).
    public var maxDurationMinutes: Double?

    public init(
        stopOnManualMouseMove: Bool = true,
        mouseMoveThresholdPx: Double = 35.0,
        stopOnEscapeKey: Bool = true,
        maxActions: Int? = nil,
        maxDurationMinutes: Double? = nil
    ) {
        self.stopOnManualMouseMove = stopOnManualMouseMove
        self.mouseMoveThresholdPx = mouseMoveThresholdPx
        self.stopOnEscapeKey = stopOnEscapeKey
        self.maxActions = maxActions
        self.maxDurationMinutes = maxDurationMinutes
    }
}

/// Ein vollständiges Benutzer-Profil (z. B. pro Spiel oder Aufgabe).
public struct AutomationProfile: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var selectionMode: PointSelectionMode
    public var points: [ClickPoint]
    public var humanization: HumanizationConfig
    public var safety: SafetyConfig

    public init(
        id: UUID = UUID(),
        name: String = "Standard (Anti-AFK)",
        selectionMode: PointSelectionMode = .random,
        points: [ClickPoint] = [],
        humanization: HumanizationConfig = HumanizationConfig(),
        safety: SafetyConfig = SafetyConfig()
    ) {
        self.id = id
        self.name = name
        self.selectionMode = selectionMode
        self.points = points
        self.humanization = humanization
        self.safety = safety
    }

    public static func defaultAntiAFK() -> AutomationProfile {
        AutomationProfile(
            name: "Standard (Anti-AFK)",
            selectionMode: .random,
            points: [],
            humanization: HumanizationConfig(
                baseIntervalSeconds: 20.0,
                intervalJitterFraction: 0.30,
                minHoldDurationMs: 55.0,
                maxHoldDurationMs: 130.0,
                movementStyle: .smoothBezier,
                minMoveDurationMs: 220.0,
                maxMoveDurationMs: 480.0,
                currentCursorAction: .moveOnly,
                currentCursorJitterPx: 8.0,
                occasionalLongPauseChance: 0.10,
                occasionalLongPauseMultiplier: 1.9
            ),
            safety: SafetyConfig()
        )
    }
}
