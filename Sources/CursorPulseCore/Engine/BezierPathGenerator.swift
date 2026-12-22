import Foundation
import CoreGraphics

/// Ein einzelner Schritt entlang einer humanisierten Mausbewegung.
public struct MovementStep: Equatable, Sendable {
    public let point: CGPoint
    public let delayBeforeStepSeconds: Double

    public init(point: CGPoint, delayBeforeStepSeconds: Double) {
        self.point = point
        self.delayBeforeStepSeconds = delayBeforeStepSeconds
    }
}

/// Erzeugt eine sanfte, leicht geschwungene kubische Bézier-Mausbewegung mit Ease-In/Ease-Out.
public struct BezierPathGenerator {
    public init() {}

    public func generatePath<G: RandomNumberGenerator>(
        from start: CGPoint,
        to end: CGPoint,
        durationSeconds: Double,
        using rng: inout G
    ) -> [MovementStep] {
        let dx = Double(end.x - start.x)
        let dy = Double(end.y - start.y)
        let distance = hypot(dx, dy)

        if distance < 2.0 || durationSeconds <= 0.02 {
            return [MovementStep(point: end, delayBeforeStepSeconds: 0)]
        }

        // Ziel-Framerate ca. 70–90 Hz (11–14 ms pro Schritt)
        let stepCount = min(max(Int(durationSeconds / 0.012), 8), 140)
        let baseStepDelay = durationSeconds / Double(stepCount)

        // Senkrechter Einheitsvektor für leichte natürliche Bogenkrümmung
        let perpX = -dy / distance
        let perpY = dx / distance
        let curveDirection = Bool.random(using: &rng) ? 1.0 : -1.0
        let maxCurve = min(distance * 0.18, 95.0)
        let offset1 = Double.random(in: maxCurve * 0.25...maxCurve, using: &rng) * curveDirection
        let offset2 = Double.random(in: maxCurve * 0.15...(maxCurve * 0.85), using: &rng) * curveDirection

        let t1 = Double.random(in: 0.22...0.38, using: &rng)
        let t2 = Double.random(in: 0.62...0.80, using: &rng)

        let cp1 = CGPoint(
            x: Double(start.x) + dx * t1 + perpX * offset1,
            y: Double(start.y) + dy * t1 + perpY * offset1
        )
        let cp2 = CGPoint(
            x: Double(start.x) + dx * t2 + perpX * offset2,
            y: Double(start.y) + dy * t2 + perpY * offset2
        )

        var steps: [MovementStep] = []
        steps.reserveCapacity(stepCount)

        for i in 1...stepCount {
            let linearT = Double(i) / Double(stepCount)
            // Kubisches Ease-In-Out: langsamer Start, flüssige Mitte, sanftes Abbremsen am Ziel
            let easedT = easeInOutCubic(linearT)

            var pt = cubicBezier(p0: start, p1: cp1, p2: cp2, p3: end, t: easedT)

            // Leichter Mikro-Tremor nur auf Zwischenpunkten, nicht am Zielpunkt
            if i < stepCount && distance > 20 {
                let jitterAmp = min(1.2, distance * 0.004)
                pt.x += CGFloat(Double.random(in: -jitterAmp...jitterAmp, using: &rng))
                pt.y += CGFloat(Double.random(in: -jitterAmp...jitterAmp, using: &rng))
            } else {
                pt = end
            }

            let stepDelay = baseStepDelay * Double.random(in: 0.85...1.15, using: &rng)
            steps.append(MovementStep(point: pt, delayBeforeStepSeconds: stepDelay))
        }

        return steps
    }

    private func easeInOutCubic(_ t: Double) -> Double {
        if t < 0.5 {
            return 4.0 * t * t * t
        } else {
            let f = -2.0 * t + 2.0
            return 1.0 - (f * f * f) / 2.0
        }
    }

    private func cubicBezier(p0: CGPoint, p1: CGPoint, p2: CGPoint, p3: CGPoint, t: Double) -> CGPoint {
        let u = 1.0 - t
        let tt = t * t
        let uu = u * u
        let uuu = uu * u
        let ttt = tt * t

        let x = uuu * Double(p0.x)
            + 3.0 * uu * t * Double(p1.x)
            + 3.0 * u * tt * Double(p2.x)
            + ttt * Double(p3.x)

        let y = uuu * Double(p0.y)
            + 3.0 * uu * t * Double(p1.y)
            + 3.0 * u * tt * Double(p2.y)
            + ttt * Double(p3.y)

        return CGPoint(x: x, y: y)
    }
}
