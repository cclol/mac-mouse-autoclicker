import AppKit
import CoreGraphics

/// Overlay-Ansicht für das interaktive Auswählen einer Bildschirmposition mit Fadenkreuz.
private final class PickerOverlayView: NSView {
    var onPick: ((CGPoint) -> Void)?
    var onCancel: (() -> Void)?

    private var hoverPointInView: CGPoint?
    private var trackingAreaRef: NSTrackingArea?

    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaRef {
            removeTrackingArea(trackingAreaRef)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseMoved(with event: NSEvent) {
        hoverPointInView = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hoverPointInView = nil
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let quartzPoint = CoordinateMapper.currentQuartzMouseLocation()
        onPick?(quartzPoint)
    }

    override func rightMouseDown(with event: NSEvent) {
        onCancel?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // ESC
            onCancel?()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.14).setFill()
        dirtyRect.fill()

        // Dezentes Hinweisbanner oben mittig
        let bannerText = "Linksklick: Position wählen · Rechtsklick oder ESC: Abbrechen"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let textSize = bannerText.size(withAttributes: attrs)
        let bannerRect = NSRect(
            x: (bounds.width - textSize.width - 28) / 2,
            y: bounds.height - 76,
            width: textSize.width + 28,
            height: textSize.height + 16
        )
        let bannerPath = NSBezierPath(roundedRect: bannerRect, xRadius: 10, yRadius: 10)
        NSColor.black.withAlphaComponent(0.75).setFill()
        bannerPath.fill()
        bannerText.draw(
            at: NSPoint(x: bannerRect.minX + 14, y: bannerRect.minY + 8),
            withAttributes: attrs
        )

        // Fadenkreuz + Live-Koordinaten am Mauszeiger
        if let pt = hoverPointInView {
            let lineColor = NSColor.systemTeal.withAlphaComponent(0.85)
            lineColor.setStroke()

            let hLine = NSBezierPath()
            hLine.lineWidth = 1.0
            hLine.move(to: NSPoint(x: 0, y: pt.y))
            hLine.line(to: NSPoint(x: bounds.width, y: pt.y))
            hLine.stroke()

            let vLine = NSBezierPath()
            vLine.lineWidth = 1.0
            vLine.move(to: NSPoint(x: pt.x, y: 0))
            vLine.line(to: NSPoint(x: pt.x, y: bounds.height))
            vLine.stroke()

            let ring = NSBezierPath(ovalIn: NSRect(x: pt.x - 10, y: pt.y - 10, width: 20, height: 20))
            ring.lineWidth = 2.0
            ring.stroke()

            let quartz = CoordinateMapper.currentQuartzMouseLocation()
            let coordText = "X: \(Int(quartz.x.rounded()))  Y: \(Int(quartz.y.rounded()))"
            let coordAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
                .foregroundColor: NSColor.white
            ]
            let coordSize = coordText.size(withAttributes: coordAttrs)
            let pillX = min(pt.x + 16, bounds.width - coordSize.width - 20)
            let pillY = max(pt.y - 30, 12)
            let pillRect = NSRect(x: pillX, y: pillY, width: coordSize.width + 14, height: coordSize.height + 8)
            NSColor.black.withAlphaComponent(0.78).setFill()
            NSBezierPath(roundedRect: pillRect, xRadius: 6, yRadius: 6).fill()
            coordText.draw(at: NSPoint(x: pillRect.minX + 7, y: pillRect.minY + 4), withAttributes: coordAttrs)
        }
    }
}

private final class PickerOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Ermöglicht das bequeme Abgreifen von Bildschirmpositionen (per Overlay-Klick oder sofort via Hotkey).
@MainActor
public final class PositionPicker: ObservableObject {
    @Published public private(set) var isPicking: Bool = false

    private var overlayWindows: [NSWindow] = []
    private var feedbackWindows: [NSWindow] = []
    private var completionHandler: ((CGPoint?) -> Void)?
    private var localEscapeMonitor: Any?
    private var globalEscapeMonitor: Any?
    private var cursorPushed: Bool = false

    public init() {}

    /// Startet ein transparentes Fadenkreuz-Overlay auf allen Bildschirmen.
    /// Der Klick wird abgefangen und NICHT an darunterliegende Programme/Spiele weitergeleitet.
    public func startInteractivePick(completion: @escaping (CGPoint?) -> Void) {
        cancel()
        isPicking = true
        completionHandler = completion

        // Geöffnetes Menüleisten-Popover ausblenden, damit auch der Bereich oben rechts wählbar ist
        for win in NSApp.windows where win.isVisible && !(win is PickerOverlayWindow) {
            if win.className.contains("MenuBarExtra") || win.level == .popUpMenu || win.styleMask.contains(.borderless) {
                win.orderOut(nil)
            }
        }

        if !cursorPushed {
            NSCursor.crosshair.push()
            cursorPushed = true
        }

        localEscapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                Task { @MainActor [weak self] in
                    self?.cancel()
                }
                return nil
            }
            return event
        }
        globalEscapeMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                Task { @MainActor [weak self] in
                    self?.cancel()
                }
            }
        }

        let currentMouseCocoa = NSEvent.mouseLocation
        var keyTargetWindow: NSWindow?

        for screen in NSScreen.screens {
            let window = PickerOverlayWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isOpaque = false
            window.backgroundColor = .clear
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.ignoresMouseEvents = false

            let view = PickerOverlayView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.onPick = { [weak self] point in
                self?.finish(with: point)
            }
            view.onCancel = { [weak self] in
                self?.finish(with: nil)
            }
            window.contentView = view
            window.orderFrontRegardless()
            overlayWindows.append(window)

            if screen.frame.contains(currentMouseCocoa) {
                keyTargetWindow = window
            }
        }

        if let target = keyTargetWindow ?? overlayWindows.first {
            target.makeKeyAndOrderFront(nil)
            target.makeFirstResponder(target.contentView)
        }

        NSApp.activate(ignoringOtherApps: true)
    }

    public func cancel() {
        guard isPicking || !overlayWindows.isEmpty else { return }
        finish(with: nil)
    }

    /// Zeigt kurz (0,75 s) einen dezenten, nicht-klickbaren Ring an der aufgenommenen Position.
    public func flashMarker(at quartzPoint: CGPoint, label: String? = nil) {
        let cocoa = CoordinateMapper.quartzToCocoa(quartzPoint)
        let size: CGFloat = 56
        let rect = NSRect(x: cocoa.x - size / 2, y: cocoa.y - size / 2, width: size, height: size)

        let window = NSWindow(
            contentRect: rect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .statusBar
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let markerView = MarkerFlashView(frame: NSRect(origin: .zero, size: rect.size), label: label)
        window.contentView = markerView
        window.orderFrontRegardless()
        feedbackWindows.append(window)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [weak self, weak window] in
            window?.orderOut(nil)
            if let window {
                self?.feedbackWindows.removeAll { $0 === window }
            }
        }
    }

    private func finish(with point: CGPoint?) {
        let handler = completionHandler
        completionHandler = nil
        isPicking = false

        if let localEscapeMonitor {
            NSEvent.removeMonitor(localEscapeMonitor)
            self.localEscapeMonitor = nil
        }
        if let globalEscapeMonitor {
            NSEvent.removeMonitor(globalEscapeMonitor)
            self.globalEscapeMonitor = nil
        }

        for window in overlayWindows {
            window.orderOut(nil)
        }
        overlayWindows.removeAll()

        if cursorPushed {
            NSCursor.pop()
            cursorPushed = false
        }

        if let point {
            flashMarker(at: point)
        }
        handler?(point)
    }
}

private final class MarkerFlashView: NSView {
    private let label: String?

    init(frame: NSRect, label: String?) {
        self.label = label
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        let insetRect = bounds.insetBy(dx: 8, dy: 8)
        let circle = NSBezierPath(ovalIn: insetRect)
        NSColor.systemTeal.withAlphaComponent(0.22).setFill()
        circle.fill()
        NSColor.systemTeal.setStroke()
        circle.lineWidth = 2.5
        circle.stroke()

        let dot = NSBezierPath(ovalIn: NSRect(x: bounds.midX - 3, y: bounds.midY - 3, width: 6, height: 6))
        NSColor.white.setFill()
        dot.fill()

        if let label {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: .bold),
                .foregroundColor: NSColor.white
            ]
            let size = label.size(withAttributes: attrs)
            label.draw(
                at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2 + 12),
                withAttributes: attrs
            )
        }
    }
}
