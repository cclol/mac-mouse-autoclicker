import AppKit
import SwiftUI
import CursorPulseCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Stellt sicher, dass die App auch bei direktem Start ohne Dock-Icon in der Menüleiste läuft.
        NSApp.setActivationPolicy(.accessory)
    }
}

@main
struct CursorPulseApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var coordinator = AutomationCoordinator()

    var body: some Scene {
        MenuBarExtra {
            MenuBarRootView(coordinator: coordinator)
        } label: {
            Label(
                "CursorPulse",
                systemImage: coordinator.isRunning ? "cursorarrow.click.2" : "cursorarrow.click"
            )
            .symbolRenderingMode(.hierarchical)
        }
        .menuBarExtraStyle(.window)
    }
}
