import XCTest
import CoreGraphics
@testable import CursorPulseCore

private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed
    }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

final class CursorPulseCoreTests: XCTestCase {
    func testHumanizerIntervalRespectsBounds() {
        let engine = HumanizerEngine()
        var rng = SeededGenerator(seed: 42)
        let config = HumanizationConfig(
            baseIntervalSeconds: 10.0,
            intervalJitterFraction: 0.25,
            occasionalLongPauseChance: 0.0
        )

        var samples: [Double] = []
        for _ in 0..<500 {
            let val = engine.nextIntervalSeconds(baseSeconds: 10.0, config: config, using: &rng)
            XCTAssertGreaterThanOrEqual(val, 7.5 - 1e-6)
            XCTAssertLessThanOrEqual(val, 12.5 + 1e-6)
            samples.append(val)
        }

        let mean = samples.reduce(0, +) / Double(samples.count)
        XCTAssertEqual(mean, 10.0, accuracy: 0.35)
    }

    func testHumanizerPointJitterStaysWithinRadius() {
        let engine = HumanizerEngine()
        var rng = SeededGenerator(seed: 1337)
        let origin = CGPoint(x: 500, y: 300)
        let radius = 12.0

        for _ in 0..<500 {
            let pt = engine.jitteredPoint(around: origin, radiusPx: radius, using: &rng)
            let dist = hypot(Double(pt.x - origin.x), Double(pt.y - origin.y))
            XCTAssertLessThanOrEqual(dist, radius + 1e-6)
        }
    }

    func testBezierPathEndsAtExactDestination() {
        let generator = BezierPathGenerator()
        var rng = SeededGenerator(seed: 99)
        let start = CGPoint(x: 100, y: 150)
        let end = CGPoint(x: 820, y: 610)

        let steps = generator.generatePath(from: start, to: end, durationSeconds: 0.3, using: &rng)
        XCTAssertGreaterThanOrEqual(steps.count, 8)
        XCTAssertEqual(steps.last?.point.x ?? -1, end.x, accuracy: 0.001)
        XCTAssertEqual(steps.last?.point.y ?? -1, end.y, accuracy: 0.001)
    }

    func testTargetSelectorSequentialAndRandomNoRepeat() {
        let selector = TargetSelector()
        var rng = SeededGenerator(seed: 7)
        let p1 = ClickPoint(name: "A", x: 10, y: 10, isEnabled: true)
        let p2 = ClickPoint(name: "B", x: 20, y: 20, isEnabled: false)
        let p3 = ClickPoint(name: "C", x: 30, y: 30, isEnabled: true)
        let points = [p1, p2, p3]
        let config = HumanizationConfig()

        let s1 = selector.nextTarget(mode: .sequential, points: points, currentCursorLocation: .zero, humanization: config, using: &rng)
        let s2 = selector.nextTarget(mode: .sequential, points: points, currentCursorLocation: .zero, humanization: config, using: &rng)
        let s3 = selector.nextTarget(mode: .sequential, points: points, currentCursorLocation: .zero, humanization: config, using: &rng)
        XCTAssertEqual(s1?.id, p1.id)
        XCTAssertEqual(s2?.id, p3.id)
        XCTAssertEqual(s3?.id, p1.id)

        selector.reset()
        var previousID: UUID?
        for _ in 0..<50 {
            let chosen = selector.nextTarget(mode: .random, points: points, currentCursorLocation: .zero, humanization: config, using: &rng)
            XCTAssertNotNil(chosen)
            XCTAssertNotEqual(chosen?.id, p2.id)
            if let prev = previousID {
                XCTAssertNotEqual(chosen?.id, prev, "Zufallsmodus sollte direkte Wiederholung vermeiden")
            }
            previousID = chosen?.id
        }
    }

    func testCoordinateMapperRoundTripAndClamping() {
        let primaryHeight: CGFloat = 1080
        let cocoa = CGPoint(x: 420, y: 200)
        let quartz = CoordinateMapper.cocoaToQuartz(cocoa, primaryScreenHeight: primaryHeight)
        XCTAssertEqual(quartz.x, 420, accuracy: 0.001)
        XCTAssertEqual(quartz.y, 880, accuracy: 0.001)

        let back = CoordinateMapper.quartzToCocoa(quartz, primaryScreenHeight: primaryHeight)
        XCTAssertEqual(back.x, cocoa.x, accuracy: 0.001)
        XCTAssertEqual(back.y, cocoa.y, accuracy: 0.001)

        let displays = [
            CGRect(x: 0, y: 0, width: 1920, height: 1080),
            CGRect(x: 1920, y: 0, width: 1440, height: 900)
        ]
        let clamped = CoordinateMapper.clampToDisplayBounds(CGPoint(x: -50, y: 500), displayBounds: displays)
        XCTAssertEqual(clamped.x, 0, accuracy: 0.001)
        XCTAssertEqual(clamped.y, 500, accuracy: 0.001)
    }

    func testMotionFailSafeDetectsManualMoveAndToleratesSegmentLag() {
        var failSafe = MotionFailSafe()
        failSafe.recordExpectedPosition(CGPoint(x: 400, y: 400))

        // Innerhalb Schwellwert -> kein Auslöser
        XCTAssertFalse(failSafe.detectManualMove(currentPosition: CGPoint(x: 410, y: 405), thresholdPx: 35))
        // Außerhalb Schwellwert -> Auslöser
        XCTAssertTrue(failSafe.detectManualMove(currentPosition: CGPoint(x: 460, y: 400), thresholdPx: 35))

        // Programmatischer Schritt von (400,400) -> (480,400):
        // Falls WindowServer noch bei (420,400) liegt (1 Frame hinterher), darf kein Fehlalarm ausgelöst werden!
        failSafe.recordExpectedPosition(CGPoint(x: 480, y: 400))
        XCTAssertFalse(failSafe.detectManualMove(currentPosition: CGPoint(x: 420, y: 400), thresholdPx: 35))
        // Zieht der Nutzer die Maus dagegen seitlich weg auf (440, 460), muss Fail-Safe auslösen!
        XCTAssertTrue(failSafe.detectManualMove(currentPosition: CGPoint(x: 440, y: 460), thresholdPx: 35))
    }

    @MainActor
    func testProfileStorePersistenceRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let fileURL = tempDir.appendingPathComponent("profiles.json")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store1 = ProfileStore(storageURL: fileURL, saveDebounceSeconds: 0.25)
        store1.addProfile(name: "Game A")
        store1.addPoint(x: 320, y: 640, action: .moveOnly)
        store1.updateCurrentProfile { $0.humanization.baseIntervalSeconds = 42.0 }
        store1.flushSave()
        let expectedID = store1.selectedProfileID

        let store2 = ProfileStore(storageURL: fileURL, saveDebounceSeconds: 0.25)
        XCTAssertEqual(store2.selectedProfileID, expectedID)
        XCTAssertEqual(store2.currentProfile.name, "Game A")
        XCTAssertEqual(store2.currentProfile.points.count, 1)
        XCTAssertEqual(store2.currentProfile.points.first?.action, .moveOnly)
        XCTAssertEqual(store2.currentProfile.humanization.baseIntervalSeconds, 42.0, accuracy: 0.001)
    }
}
