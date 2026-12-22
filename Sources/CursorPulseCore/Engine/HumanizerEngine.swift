import Foundation
import CoreGraphics

/// Erzeugt natürlich verteilte Zeitintervalle, Klick-Haltedauern und 2D-Koordinaten-Streuung.
public struct HumanizerEngine {
    public init() {}

    /// Liefert eine standardnormalverteilte Zufallszahl N(0, 1) mittels Box-Muller-Transformation.
    public func nextGaussian<G: RandomNumberGenerator>(using rng: inout G) -> Double {
        let u1 = max(Double.random(in: Double.ulpOfOne...1.0, using: &rng), 1e-12)
        let u2 = Double.random(in: 0.0..<1.0, using: &rng)
        return sqrt(-2.0 * log(u1)) * cos(2.0 * .pi * u2)
    }

    /// Liefert eine normalverteilte Zahl im Bereich `[minVal, maxVal]` mit Schwerpunkt in der Mitte.
    public func truncatedGaussian<G: RandomNumberGenerator>(
        min minVal: Double,
        max maxVal: Double,
        using rng: inout G
    ) -> Double {
        guard maxVal > minVal else { return minVal }
        let mean = (minVal + maxVal) / 2.0
        // 3 Sigma decken ~99.7 % des Bereichs ab
        let sigma = (maxVal - minVal) / 6.0
        let sample = mean + nextGaussian(using: &rng) * sigma
        return Swift.min(Swift.max(sample, minVal), maxVal)
    }

    /// Berechnet die nächste Wartezeit in Sekunden inkl. Gauß-Jitter und gelegentlicher längerer Pause.
    public func nextIntervalSeconds<G: RandomNumberGenerator>(
        baseSeconds: Double,
        config: HumanizationConfig,
        using rng: inout G
    ) -> Double {
        let safeBase = max(baseSeconds, 0.05)
        let jitter = min(max(config.intervalJitterFraction, 0.0), 0.75)

        var delay: Double
        if jitter > 0 {
            let sigma = (safeBase * jitter) / 2.5
            let raw = safeBase + nextGaussian(using: &rng) * sigma
            let lower = max(0.03, safeBase * (1.0 - jitter))
            let upper = safeBase * (1.0 + jitter)
            delay = min(max(raw, lower), upper)
        } else {
            delay = safeBase
        }

        // Gelegentliche längere Pause für natürlichere Aktivitätsphasen
        let longPauseChance = min(max(config.occasionalLongPauseChance, 0.0), 0.5)
        if longPauseChance > 0 && Double.random(in: 0.0..<1.0, using: &rng) < longPauseChance {
            let multiplier = max(config.occasionalLongPauseMultiplier, 1.1)
            let extraFactor = truncatedGaussian(min: 1.15, max: multiplier, using: &rng)
            delay *= extraFactor
        }

        return max(delay, 0.03)
    }

    /// Berechnet die realistische Haltedauer (mouseDown -> mouseUp) in Sekunden.
    public func nextHoldDurationSeconds<G: RandomNumberGenerator>(
        config: HumanizationConfig,
        using rng: inout G
    ) -> Double {
        let low = max(config.minHoldDurationMs, 15.0)
        let high = max(config.maxHoldDurationMs, low)
        return truncatedGaussian(min: low, max: high, using: &rng) / 1000.0
    }

    /// Berechnet die Dauer für eine sanfte Mausbewegung in Sekunden, leicht skaliert nach Distanz.
    public func nextMoveDurationSeconds<G: RandomNumberGenerator>(
        distancePx: Double,
        config: HumanizationConfig,
        using rng: inout G
    ) -> Double {
        let low = max(config.minMoveDurationMs, 40.0)
        let high = max(config.maxMoveDurationMs, low)
        let baseMs = truncatedGaussian(min: low, max: high, using: &rng)

        // Kurze Strecken etwas schneller, sehr weite Strecken leicht länger
        let distanceScale: Double
        if distancePx < 40 {
            distanceScale = 0.45
        } else if distancePx < 250 {
            distanceScale = 0.75
        } else if distancePx > 1200 {
            distanceScale = 1.25
        } else {
            distanceScale = 1.0
        }

        return max(baseMs * distanceScale, 35.0) / 1000.0
    }

    /// Berechnet einen normalverteilten Zielpunkt innerhalb eines Kreisradius um `origin`.
    public func jitteredPoint<G: RandomNumberGenerator>(
        around origin: CGPoint,
        radiusPx: Double,
        using rng: inout G
    ) -> CGPoint {
        guard radiusPx > 0.1 else { return origin }
        let sigma = radiusPx / 2.5
        let dx = nextGaussian(using: &rng) * sigma
        let dy = nextGaussian(using: &rng) * sigma
        let dist = hypot(dx, dy)

        if dist <= radiusPx {
            return CGPoint(x: origin.x + dx, y: origin.y + dy)
        } else {
            let scale = radiusPx / dist
            return CGPoint(x: origin.x + dx * scale, y: origin.y + dy * scale)
        }
    }

    /// Kurze realistische Pause zwischen zwei Klicks eines Doppelklicks (Sekunden).
    public func nextDoubleClickGapSeconds<G: RandomNumberGenerator>(using rng: inout G) -> Double {
        truncatedGaussian(min: 55.0, max: 115.0, using: &rng) / 1000.0
    }
}
