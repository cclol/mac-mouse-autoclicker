import Foundation
import CoreGraphics

/// Abstraktion für das Senden von Maus-Events (ermöglicht saubere Unit-Tests).
public protocol MouseEventInjecting: Sendable {
    func moveCursor(to point: CGPoint, delta: CGVector)
    func mouseDown(button: ClickAction, at point: CGPoint, clickState: Int64)
    func mouseUp(button: ClickAction, at point: CGPoint, clickState: Int64)
}

public extension MouseEventInjecting {
    func moveCursor(to point: CGPoint) {
        moveCursor(to: point, delta: .zero)
    }
}

/// Sendet Maus-Events über die offiziellen macOS CoreGraphics-APIs (`CGEvent`).
public final class CGMouseEventInjector: MouseEventInjecting, @unchecked Sendable {
    public init() {}

    private func makeSource() -> CGEventSource? {
        CGEventSource(stateID: .hidSystemState)
    }

    public func moveCursor(to point: CGPoint, delta: CGVector) {
        let source = makeSource()
        if let moveEvent = CGEvent(
            mouseEventSource: source,
            mouseType: .mouseMoved,
            mouseCursorPosition: point,
            mouseButton: .left
        ) {
            if delta.dx != 0 || delta.dy != 0 {
                moveEvent.setIntegerValueField(.mouseEventDeltaX, value: Int64(delta.dx.rounded()))
                moveEvent.setIntegerValueField(.mouseEventDeltaY, value: Int64(delta.dy.rounded()))
            }
            moveEvent.post(tap: .cghidEventTap)
        }
    }

    public func mouseDown(button: ClickAction, at point: CGPoint, clickState: Int64 = 1) {
        guard let (downType, _, cgButton) = eventTypes(for: button) else { return }
        let source = makeSource()
        if let event = CGEvent(
            mouseEventSource: source,
            mouseType: downType,
            mouseCursorPosition: point,
            mouseButton: cgButton
        ) {
            event.setIntegerValueField(.mouseEventClickState, value: clickState)
            event.post(tap: .cghidEventTap)
        }
    }

    public func mouseUp(button: ClickAction, at point: CGPoint, clickState: Int64 = 1) {
        guard let (_, upType, cgButton) = eventTypes(for: button) else { return }
        let source = makeSource()
        if let event = CGEvent(
            mouseEventSource: source,
            mouseType: upType,
            mouseCursorPosition: point,
            mouseButton: cgButton
        ) {
            event.setIntegerValueField(.mouseEventClickState, value: clickState)
            event.post(tap: .cghidEventTap)
        }
    }

    private func eventTypes(for action: ClickAction) -> (CGEventType, CGEventType, CGMouseButton)? {
        switch action {
        case .leftClick, .doubleLeftClick:
            return (.leftMouseDown, .leftMouseUp, .left)
        case .rightClick:
            return (.rightMouseDown, .rightMouseUp, .right)
        case .middleClick:
            return (.otherMouseDown, .otherMouseUp, .center)
        case .moveOnly:
            return nil
        }
    }
}
