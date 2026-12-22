import SwiftUI
import CursorPulseCore

struct PositionsTabView: View {
    @ObservedObject var coordinator: AutomationCoordinator
    @ObservedObject var profileStore: ProfileStore

    private var profile: AutomationProfile {
        profileStore.currentProfile
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Modus")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Picker("Modus", selection: Binding(
                    get: { profile.selectionMode },
                    set: { newValue in
                        profileStore.updateCurrentProfile { $0.selectionMode = newValue }
                    }
                )) {
                    ForEach(PointSelectionMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(width: 210)
            }
            .padding(.horizontal, 14)

            if profile.selectionMode == .currentCursor {
                currentCursorSettings
                    .padding(.horizontal, 14)
                Spacer()
            } else {
                listControlsBar
                    .padding(.horizontal, 14)

                if profile.points.isEmpty {
                    emptyPointsPlaceholder
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(Array(profile.points.enumerated()), id: \.element.id) { index, point in
                                PointRowCard(
                                    index: index,
                                    totalCount: profile.points.count,
                                    point: point,
                                    isActive: coordinator.activePointID == point.id && coordinator.isRunning,
                                    onUpdate: { updated in
                                        profileStore.updateCurrentProfile { p in
                                            if let idx = p.points.firstIndex(where: { $0.id == updated.id }) {
                                                p.points[idx] = updated
                                            }
                                        }
                                    },
                                    onMoveUp: { profileStore.movePoint(id: point.id, direction: -1) },
                                    onMoveDown: { profileStore.movePoint(id: point.id, direction: 1) },
                                    onDelete: { profileStore.removePoint(id: point.id) },
                                    onFlash: {
                                        coordinator.positionPicker.flashMarker(
                                            at: point.cgPoint,
                                            label: "#\(index + 1)"
                                        )
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                    }
                }
            }
        }
    }

    private var listControlsBar: some View {
        HStack(spacing: 6) {
            Button {
                coordinator.startInteractivePositionPick()
            } label: {
                Label("Auf Bildschirm wählen", systemImage: "scope")
                    .font(.caption)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button {
                coordinator.captureCurrentMousePosition()
            } label: {
                Label("⌥⌘P", systemImage: "plus.circle")
                    .font(.caption)
            }
            .controlSize(.small)
            .help("Aktuelle Mausposition als Punkt hinzufügen (globaler Hotkey: ⌥⌘P)")

            Spacer()

            if !profile.points.isEmpty {
                Button {
                    coordinator.previewPointsOnScreen()
                } label: {
                    Image(systemName: "eye")
                        .font(.caption)
                }
                .controlSize(.small)
                .help("Alle aktiven Positionen kurz auf dem Bildschirm einblenden")
            }
        }
    }

    private var emptyPointsPlaceholder: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "scope")
                .font(.system(size: 28))
                .foregroundColor(.secondary)
            Text("Noch keine Positionen angelegt")
                .font(.subheadline.weight(.medium))
            Text("Klicke oben auf „Auf Bildschirm wählen“ oder drücke im Spiel jederzeit ⌥⌘P, um deine aktuelle Mausposition hinzuzufügen.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Spacer()
        }
    }

    private var currentCursorSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Aktion")
                    .font(.subheadline)
                Spacer()
                Picker("Aktion", selection: Binding(
                    get: { profile.humanization.currentCursorAction },
                    set: { val in
                        profileStore.updateCurrentProfile { $0.humanization.currentCursorAction = val }
                    }
                )) {
                    ForEach(ClickAction.allCases) { action in
                        Text(action.displayName).tag(action)
                    }
                }
                .labelsHidden()
                .frame(width: 200)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Positions-Streuung (Radius)")
                        .font(.subheadline)
                    Spacer()
                    Text("±\(Int(profile.humanization.currentCursorJitterPx)) px")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { profile.humanization.currentCursorJitterPx },
                        set: { val in
                            profileStore.updateCurrentProfile { $0.humanization.currentCursorJitterPx = val }
                        }
                    ),
                    in: 0...30,
                    step: 1
                )
            }

            Text("Hinweis: Im Modus „Aktuelle Mausposition“ wird immer an deiner momentanen Cursor-Position geklickt oder leicht bewegt.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(12)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct PointRowCard: View {
    let index: Int
    let totalCount: Int
    let point: ClickPoint
    let isActive: Bool
    let onUpdate: (ClickPoint) -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onDelete: () -> Void
    let onFlash: () -> Void

    @State private var isExpanded: Bool = false

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Toggle("", isOn: Binding(
                    get: { point.isEnabled },
                    set: { enabled in
                        var copy = point
                        copy.isEnabled = enabled
                        onUpdate(copy)
                    }
                ))
                .labelsHidden()
                .toggleStyle(.checkbox)

                Text("#\(index + 1)")
                    .font(.caption.monospacedDigit().bold())
                    .foregroundColor(isActive ? .green : .secondary)

                TextField("Name", text: Binding(
                    get: { point.name },
                    set: { newName in
                        var copy = point
                        copy.name = newName
                        onUpdate(copy)
                    }
                ))
                .textFieldStyle(.plain)
                .font(.subheadline.weight(.medium))

                Spacer()

                Text("(\(Int(point.x)), \(Int(point.y)))")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)

                Button(action: onFlash) {
                    Image(systemName: "scope")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("Position kurz anzeigen")

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }

            HStack(spacing: 8) {
                Picker("", selection: Binding(
                    get: { point.action },
                    set: { action in
                        var copy = point
                        copy.action = action
                        onUpdate(copy)
                    }
                )) {
                    ForEach(ClickAction.allCases) { action in
                        Text(action.displayName).tag(action)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(maxWidth: 175)

                Text("±\(Int(point.jitterRadiusPx)) px")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)

                Spacer()

                Button(action: onMoveUp) {
                    Image(systemName: "arrow.up")
                        .font(.caption2)
                }
                .buttonStyle(.borderless)
                .disabled(index == 0)

                Button(action: onMoveDown) {
                    Image(systemName: "arrow.down")
                        .font(.caption2)
                }
                .buttonStyle(.borderless)
                .disabled(index >= totalCount - 1)

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.caption2)
                        .foregroundColor(.red.opacity(0.85))
                }
                .buttonStyle(.borderless)
            }

            if isExpanded {
                Divider()
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Text("X:")
                            .font(.caption)
                        TextField("X", value: Binding(
                            get: { point.x },
                            set: { val in
                                var copy = point
                                copy.x = val
                                onUpdate(copy)
                            }
                        ), format: .number.precision(.fractionLength(0)))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 68)

                        Text("Y:")
                            .font(.caption)
                        TextField("Y", value: Binding(
                            get: { point.y },
                            set: { val in
                                var copy = point
                                copy.y = val
                                onUpdate(copy)
                            }
                        ), format: .number.precision(.fractionLength(0)))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 68)

                        Spacer()
                    }

                    HStack {
                        Text("Streuungs-Radius")
                            .font(.caption)
                        Slider(
                            value: Binding(
                                get: { point.jitterRadiusPx },
                                set: { val in
                                    var copy = point
                                    copy.jitterRadiusPx = val
                                    onUpdate(copy)
                                }
                            ),
                            in: 0...40,
                            step: 1
                        )
                        Text("\(Int(point.jitterRadiusPx)) px")
                            .font(.caption.monospacedDigit())
                            .frame(width: 38, alignment: .trailing)
                    }

                    HStack {
                        Toggle("Eigenes Intervall (s)", isOn: Binding(
                            get: { point.customDelaySeconds != nil },
                            set: { enabled in
                                var copy = point
                                copy.customDelaySeconds = enabled ? 10.0 : nil
                                onUpdate(copy)
                            }
                        ))
                        .font(.caption)

                        Spacer()

                        if let custom = point.customDelaySeconds {
                            TextField("Sek.", value: Binding(
                                get: { custom },
                                set: { val in
                                    var copy = point
                                    copy.customDelaySeconds = max(0.05, val)
                                    onUpdate(copy)
                                }
                            ), format: .number.precision(.fractionLength(0...2)))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 72)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isActive ? Color.green.opacity(0.12) : Color.secondary.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isActive ? Color.green.opacity(0.6) : Color.clear, lineWidth: 1)
        )
        .opacity(point.isEnabled ? 1.0 : 0.55)
    }
}
