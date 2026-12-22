import AppKit
import Carbon
import Foundation

/// Registriert globale macOS-Hotkeys über Carbon (`RegisterEventHotKey`), damit Start/Stopp
/// und Positions-Aufnahme auch aus Vollbild- oder Spielefenstern heraus zuverlässig funktionieren.
@MainActor
public final class GlobalHotkeyManager {
    public var onToggleAutomation: (() -> Void)?
    public var onCapturePosition: (() -> Void)?
    public var onEscapePressed: (() -> Void)?

    private var toggleHotKeyRef: EventHotKeyRef?
    private var captureHotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var globalEscapeMonitor: Any?
    private var localEscapeMonitor: Any?

    private static let signature: OSType = 0x4350_4C53 // 'CPLS'
    private static let toggleHotKeyID: UInt32 = 1
    private static let captureHotKeyID: UInt32 = 2

    public init() {}

    deinit {
        if let toggleHotKeyRef {
            UnregisterEventHotKey(toggleHotKeyRef)
        }
        if let captureHotKeyRef {
            UnregisterEventHotKey(captureHotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    /// Registriert `⌥⌘K` (Start/Stopp) und `⌥⌘P` (aktuelle Position speichern).
    public func registerDefaults() {
        unregisterAll()

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, userData -> OSStatus in
                guard let eventRef, let userData else { return noErr }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard err == noErr else { return err }
                guard hotKeyID.signature == GlobalHotkeyManager.signature else {
                    return OSStatus(eventNotHandledErr)
                }

                let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                let id = hotKeyID.id
                Task { @MainActor in
                    manager.handleHotKey(id: id)
                }
                return noErr
            },
            1,
            &eventSpec,
            selfPtr,
            &eventHandlerRef
        )

        guard status == noErr else { return }

        let modifiers = UInt32(optionKey | cmdKey)

        // ⌥⌘K -> Start / Stopp
        let toggleID = EventHotKeyID(signature: Self.signature, id: Self.toggleHotKeyID)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_K),
            modifiers,
            toggleID,
            GetApplicationEventTarget(),
            0,
            &toggleHotKeyRef
        )

        // ⌥⌘P -> Aktuelle Mausposition als Punkt hinzufügen
        let captureID = EventHotKeyID(signature: Self.signature, id: Self.captureHotKeyID)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_P),
            modifiers,
            captureID,
            GetApplicationEventTarget(),
            0,
            &captureHotKeyRef
        )
    }

    public func unregisterAll() {
        if let toggleHotKeyRef {
            UnregisterEventHotKey(toggleHotKeyRef)
            self.toggleHotKeyRef = nil
        }
        if let captureHotKeyRef {
            UnregisterEventHotKey(captureHotKeyRef)
            self.captureHotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        stopEscapeMonitoring()
    }

    /// Überwacht optional die ESC-Taste als globalen Not-Aus während eine Automatisierung läuft.
    public func startEscapeMonitoring() {
        stopEscapeMonitoring()
        globalEscapeMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == UInt16(kVK_Escape) {
                Task { @MainActor [weak self] in
                    self?.onEscapePressed?()
                }
            }
        }
        localEscapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == UInt16(kVK_Escape) {
                Task { @MainActor [weak self] in
                    self?.onEscapePressed?()
                }
            }
            return event
        }
    }

    public func stopEscapeMonitoring() {
        if let globalEscapeMonitor {
            NSEvent.removeMonitor(globalEscapeMonitor)
            self.globalEscapeMonitor = nil
        }
        if let localEscapeMonitor {
            NSEvent.removeMonitor(localEscapeMonitor)
            self.localEscapeMonitor = nil
        }
    }

    private func handleHotKey(id: UInt32) {
        switch id {
        case Self.toggleHotKeyID:
            onToggleAutomation?()
        case Self.captureHotKeyID:
            onCapturePosition?()
        default:
            break
        }
    }
}
