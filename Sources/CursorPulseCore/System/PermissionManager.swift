import AppKit
import ApplicationServices
import Combine

/// Prüft und verwaltet die macOS-Berechtigung „Bedienungshilfen“ (Accessibility).
@MainActor
public final class PermissionManager: ObservableObject {
    @Published public private(set) var isAccessibilityGranted: Bool = false

    private var pollTimer: Timer?

    public init() {
        refresh()
        startPollingIfNeeded()
    }

    deinit {
        pollTimer?.invalidate()
    }

    public func refresh() {
        let granted = AXIsProcessTrusted()
        if granted != isAccessibilityGranted {
            isAccessibilityGranted = granted
        }
        if granted {
            stopPolling()
        } else {
            startPollingIfNeeded()
        }
    }

    /// Fragt die Berechtigung über das macOS-Systemprompt an und öffnet die Systemeinstellungen.
    public func requestPermissionAndOpenSettings() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)

        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        startPollingIfNeeded()
    }

    private func startPollingIfNeeded() {
        guard pollTimer == nil, !isAccessibilityGranted else { return }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }
}
