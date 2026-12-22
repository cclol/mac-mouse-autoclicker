import AppKit
import Combine
import Foundation

private struct StoredProfilesPayload: Codable {
    var selectedProfileID: UUID
    var profiles: [AutomationProfile]
}

/// Persistiert Benutzerprofile und deren Positionslisten als JSON in `Application Support`.
/// Nutzt Debouncing bei schnellen Slider-Änderungen und sichert zuverlässig beim Beenden der App.
@MainActor
public final class ProfileStore: ObservableObject {
    @Published public var profiles: [AutomationProfile] {
        didSet { scheduleSave() }
    }

    @Published public var selectedProfileID: UUID {
        didSet { scheduleSave() }
    }

    private let storageURL: URL
    private let saveDebounceSeconds: TimeInterval
    private var isLoading = false
    private var pendingSaveWorkItem: DispatchWorkItem?
    private var terminateObserver: NSObjectProtocol?

    public init(storageURL: URL? = nil, saveDebounceSeconds: TimeInterval = 0.25) {
        self.storageURL = storageURL ?? Self.defaultStorageURL()
        self.saveDebounceSeconds = max(0, saveDebounceSeconds)
        let fallback = AutomationProfile.defaultAntiAFK()
        self.profiles = [fallback]
        self.selectedProfileID = fallback.id
        load()

        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.flushSave()
            }
        }
    }

    deinit {
        pendingSaveWorkItem?.cancel()
        if let terminateObserver {
            NotificationCenter.default.removeObserver(terminateObserver)
        }
    }

    public var currentProfile: AutomationProfile {
        get {
            profiles.first(where: { $0.id == selectedProfileID }) ?? profiles[0]
        }
        set {
            if let idx = profiles.firstIndex(where: { $0.id == newValue.id }) {
                profiles[idx] = newValue
            }
        }
    }

    public func updateCurrentProfile(_ mutate: (inout AutomationProfile) -> Void) {
        var copy = currentProfile
        mutate(&copy)
        currentProfile = copy
    }

    @discardableResult
    public func addProfile(name: String) -> AutomationProfile {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = AutomationProfile(
            name: trimmed.isEmpty ? "Profil \(profiles.count + 1)" : trimmed,
            selectionMode: currentProfile.selectionMode,
            points: [],
            humanization: currentProfile.humanization,
            safety: currentProfile.safety
        )
        profiles.append(profile)
        selectedProfileID = profile.id
        flushSave()
        return profile
    }

    public func duplicateCurrentProfile() {
        var copy = currentProfile
        copy.id = UUID()
        copy.name = "\(currentProfile.name) (Kopie)"
        copy.points = currentProfile.points.map { pt in
            var p = pt
            p.id = UUID()
            return p
        }
        profiles.append(copy)
        selectedProfileID = copy.id
        flushSave()
    }

    public func deleteCurrentProfile() {
        guard profiles.count > 1 else { return }
        profiles.removeAll { $0.id == selectedProfileID }
        if let first = profiles.first {
            selectedProfileID = first.id
        }
        flushSave()
    }

    public func addPoint(x: Double, y: Double, action: ClickAction? = nil) {
        updateCurrentProfile { profile in
            let nextNumber = profile.points.count + 1
            let defaultAction = action ?? (profile.points.last?.action ?? .leftClick)
            let point = ClickPoint(
                name: "Punkt \(nextNumber)",
                x: x.rounded(),
                y: y.rounded(),
                action: defaultAction,
                jitterRadiusPx: 6.0,
                isEnabled: true
            )
            profile.points.append(point)
        }
        flushSave()
    }

    public func removePoint(id: UUID) {
        updateCurrentProfile { profile in
            profile.points.removeAll { $0.id == id }
        }
        flushSave()
    }

    public func movePoint(id: UUID, direction: Int) {
        updateCurrentProfile { profile in
            guard let idx = profile.points.firstIndex(where: { $0.id == id }) else { return }
            let targetIdx = idx + direction
            guard targetIdx >= 0 && targetIdx < profile.points.count else { return }
            profile.points.swapAt(idx, targetIdx)
        }
        flushSave()
    }

    /// Schreibt ausstehende Änderungen sofort auf die Festplatte.
    public func flushSave() {
        pendingSaveWorkItem?.cancel()
        pendingSaveWorkItem = nil
        guard !isLoading else { return }
        saveNow()
    }

    private func load() {
        isLoading = true
        defer { isLoading = false }

        guard FileManager.default.fileExists(atPath: storageURL.path) else {
            saveNow()
            return
        }

        do {
            let data = try Data(contentsOf: storageURL)
            let payload = try JSONDecoder().decode(StoredProfilesPayload.self, from: data)
            if !payload.profiles.isEmpty {
                self.profiles = payload.profiles
                if payload.profiles.contains(where: { $0.id == payload.selectedProfileID }) {
                    self.selectedProfileID = payload.selectedProfileID
                } else {
                    self.selectedProfileID = payload.profiles[0].id
                }
            }
        } catch {
            let fallback = AutomationProfile.defaultAntiAFK()
            self.profiles = [fallback]
            self.selectedProfileID = fallback.id
        }
    }

    private func scheduleSave() {
        guard !isLoading else { return }
        pendingSaveWorkItem?.cancel()

        if saveDebounceSeconds <= 0 {
            saveNow()
            return
        }

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.saveNow()
            }
        }
        pendingSaveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + saveDebounceSeconds, execute: workItem)
    }

    private func saveNow() {
        do {
            let dir = storageURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let payload = StoredProfilesPayload(
                selectedProfileID: selectedProfileID,
                profiles: profiles
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(payload)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Ignorieren, falls Dateisystem temporär gesperrt ist
        }
    }

    public static func defaultStorageURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        return base
            .appendingPathComponent("CursorPulse", isDirectory: true)
            .appendingPathComponent("profiles.json", isDirectory: false)
    }
}
