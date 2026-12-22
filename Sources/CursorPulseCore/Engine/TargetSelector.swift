import Foundation
import CoreGraphics

/// Wählt die nächste Zielposition gemäß konfiguriertem Modus aus.
public final class TargetSelector {
    private var sequentialIndex: Int = 0
    private var lastRandomPointID: UUID?

    public init() {}

    public func reset() {
        sequentialIndex = 0
        lastRandomPointID = nil
    }

    public func nextTarget<G: RandomNumberGenerator>(
        mode: PointSelectionMode,
        points: [ClickPoint],
        currentCursorLocation: CGPoint,
        humanization: HumanizationConfig,
        using rng: inout G
    ) -> ClickPoint? {
        switch mode {
        case .currentCursor:
            return ClickPoint(
                name: "Aktuelle Position",
                x: Double(currentCursorLocation.x),
                y: Double(currentCursorLocation.y),
                action: humanization.currentCursorAction,
                jitterRadiusPx: humanization.currentCursorJitterPx,
                isEnabled: true
            )

        case .sequential:
            let enabled = points.filter(\.isEnabled)
            guard !enabled.isEmpty else { return nil }
            let index = sequentialIndex % enabled.count
            sequentialIndex = (index + 1) % enabled.count
            return enabled[index]

        case .random:
            let enabled = points.filter(\.isEnabled)
            guard !enabled.isEmpty else { return nil }
            if enabled.count == 1 {
                lastRandomPointID = enabled[0].id
                return enabled[0]
            }

            let candidates = enabled.filter { $0.id != lastRandomPointID }
            let pool = candidates.isEmpty ? enabled : candidates
            let chosen = pool[Int.random(in: 0..<pool.count, using: &rng)]
            lastRandomPointID = chosen.id
            return chosen
        }
    }
}
