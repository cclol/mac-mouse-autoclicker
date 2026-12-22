import Foundation
import CoreGraphics

/// Erkennt manuelle Mausbewegungen des Nutzers anhand der Abweichung vom erwarteten
/// Bewegungspfad (inkl. Toleranz für 1-Frame-Verzögerung des macOS WindowServer).
public struct MotionFailSafe {
    public private(set) var previousExpectedPosition: CGPoint?
    public private(set) var lastExpectedPosition: CGPoint?

    public init() {}

    public mutating func recordExpectedPosition(_ point: CGPoint) {
        previousExpectedPosition = lastExpectedPosition ?? point
        lastExpectedPosition = point
    }

    public mutating func reset() {
        previousExpectedPosition = nil
        lastExpectedPosition = nil
    }

    /// Gibt `true` zurück, wenn die aktuelle Mausposition weiter als `thresholdPx`
    /// vom letzten erwarteten Segment (`previousExpectedPosition` -> `lastExpectedPosition`) abweicht.
    public func detectManualMove(currentPosition: CGPoint, thresholdPx: Double) -> Bool {
        guard let last = lastExpectedPosition else { return false }
        let prev = previousExpectedPosition ?? last
        let safeThreshold = max(thresholdPx, 5.0)
        let dist = Self.distanceFromPoint(currentPosition, toSegmentStart: prev, end: last)
        return dist > safeThreshold
    }

    private static func distanceFromPoint(_ p: CGPoint, toSegmentStart a: CGPoint, end b: CGPoint) -> Double {
        let abX = Double(b.x - a.x)
        let abY = Double(b.y - a.y)
        let apX = Double(p.x - a.x)
        let apY = Double(p.y - a.y)
        let abLenSq = abX * abX + abY * abY

        if abLenSq < 1e-6 {
            return hypot(apX, apY)
        }

        let t = min(max((apX * abX + apY * abY) / abLenSq, 0.0), 1.0)
        let projX = Double(a.x) + t * abX
        let projY = Double(a.y) + t * abY
        return hypot(Double(p.x) - projX, Double(p.y) - projY)
    }
}
