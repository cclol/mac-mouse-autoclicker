import SwiftUI
import CursorPulseCore

private enum IntervalUnit: String, CaseIterable, Identifiable {
    case milliseconds = "ms"
    case seconds = "Sek."
    case minutes = "Min."

    var id: String { rawValue }

    var multiplierToSeconds: Double {
        switch self {
        case .milliseconds: return 0.001
        case .seconds: return 1.0
        case .minutes: return 60.0
        }
    }
}

struct HumanizationTabView: View {
    @ObservedObject var profileStore: ProfileStore
    @State private var unit: IntervalUnit = .seconds

    private var config: HumanizationConfig {
        profileStore.currentProfile.humanization
    }

    private var displayIntervalValue: Double {
        config.baseIntervalSeconds / unit.multiplierToSeconds
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                intervalCard
                movementCard
                clickHoldCard
                longPauseCard
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .onAppear {
            syncInitialUnit()
        }
        .onChange(of: profileStore.selectedProfileID) { _ in
            syncInitialUnit()
        }
    }

    private func syncInitialUnit() {
        let sec = config.baseIntervalSeconds
        if sec < 1.0 {
            unit = .milliseconds
        } else if sec >= 120.0 && sec.truncatingRemainder(dividingBy: 60.0) == 0 {
            unit = .minutes
        } else {
            unit = .seconds
        }
    }

    private func formatDuration(_ seconds: Double) -> String {
        if seconds < 1.0 {
            return "\(Int((seconds * 1000.0).rounded())) ms"
        } else if seconds >= 120.0 {
            return String(format: "%.1f Min.", seconds / 60.0)
        } else {
            return String(format: "%.2f s", seconds)
        }
    }

    private var intervalCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Klick-Intervall & Gauß-Streuung")
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 8) {
                Text("Basis-Intervall")
                    .font(.caption)
                Spacer()
                TextField("Intervall", value: Binding(
                    get: { displayIntervalValue },
                    set: { newVal in
                        let seconds = max(0.05, newVal * unit.multiplierToSeconds)
                        profileStore.updateCurrentProfile { $0.humanization.baseIntervalSeconds = seconds }
                    }
                ), format: .number.precision(.fractionLength(0...2)))
                .textFieldStyle(.roundedBorder)
                .frame(width: 78)

                Picker("Einheit", selection: $unit) {
                    ForEach(IntervalUnit.allCases) { u in
                        Text(u.rawValue).tag(u)
                    }
                }
                .labelsHidden()
                .frame(width: 72)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Zufalls-Streuung (Jitter)")
                        .font(.caption)
                    Spacer()
                    Text("±\(Int((config.intervalJitterFraction * 100).rounded())) %")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                }

                Slider(
                    value: Binding(
                        get: { config.intervalJitterFraction },
                        set: { val in
                            profileStore.updateCurrentProfile { $0.humanization.intervalJitterFraction = val }
                        }
                    ),
                    in: 0.0...0.50,
                    step: 0.05
                )

                let low = max(0.03, config.baseIntervalSeconds * (1.0 - config.intervalJitterFraction))
                let high = config.baseIntervalSeconds * (1.0 + config.intervalJitterFraction)
                Text("Effektiver Bereich: \(formatDuration(low)) – \(formatDuration(high)) (Normalverteilung)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var movementCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Mausbewegung")
                .font(.subheadline.weight(.semibold))

            HStack {
                Text("Bewegungsstil")
                    .font(.caption)
                Spacer()
                Picker("", selection: Binding(
                    get: { config.movementStyle },
                    set: { style in
                        profileStore.updateCurrentProfile { $0.humanization.movementStyle = style }
                    }
                )) {
                    ForEach(CursorMovementStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .labelsHidden()
                .frame(width: 185)
            }

            if config.movementStyle == .smoothBezier {
                HStack {
                    Text("Bewegungsdauer")
                        .font(.caption)
                    Spacer()
                    Text("\(Int(config.minMoveDurationMs)) – \(Int(config.maxMoveDurationMs)) ms")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                HStack(spacing: 10) {
                    Slider(
                        value: Binding(
                            get: { config.minMoveDurationMs },
                            set: { val in
                                profileStore.updateCurrentProfile { p in
                                    p.humanization.minMoveDurationMs = val
                                    if p.humanization.maxMoveDurationMs < val {
                                        p.humanization.maxMoveDurationMs = val
                                    }
                                }
                            }
                        ),
                        in: 60...600,
                        step: 20
                    )
                    Slider(
                        value: Binding(
                            get: { config.maxMoveDurationMs },
                            set: { val in
                                profileStore.updateCurrentProfile { p in
                                    p.humanization.maxMoveDurationMs = max(val, p.humanization.minMoveDurationMs)
                                }
                            }
                        ),
                        in: 100...900,
                        step: 20
                    )
                }
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var clickHoldCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Klick-Haltedauer (Down → Up)")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int(config.minHoldDurationMs)) – \(Int(config.maxHoldDurationMs)) ms")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 10) {
                Slider(
                    value: Binding(
                        get: { config.minHoldDurationMs },
                        set: { val in
                            profileStore.updateCurrentProfile { p in
                                p.humanization.minHoldDurationMs = val
                                if p.humanization.maxHoldDurationMs < val {
                                    p.humanization.maxHoldDurationMs = val
                                }
                            }
                        }
                    ),
                    in: 20...150,
                    step: 5
                )
                Slider(
                    value: Binding(
                        get: { config.maxHoldDurationMs },
                        set: { val in
                            profileStore.updateCurrentProfile { p in
                                p.humanization.maxHoldDurationMs = max(val, p.humanization.minHoldDurationMs)
                            }
                        }
                    ),
                    in: 30...250,
                    step: 5
                )
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var longPauseCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Gelegentliche längere Pausen")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int((config.occasionalLongPauseChance * 100).rounded())) % · bis \(String(format: "%.1f×", config.occasionalLongPauseMultiplier))")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            }

            Slider(
                value: Binding(
                    get: { config.occasionalLongPauseChance },
                    set: { val in
                        profileStore.updateCurrentProfile { $0.humanization.occasionalLongPauseChance = val }
                    }
                ),
                in: 0.0...0.30,
                step: 0.02
            )

            if config.occasionalLongPauseChance > 0 {
                HStack {
                    Text("Pausen-Faktor")
                        .font(.caption)
                    Slider(
                        value: Binding(
                            get: { config.occasionalLongPauseMultiplier },
                            set: { val in
                                profileStore.updateCurrentProfile { $0.humanization.occasionalLongPauseMultiplier = val }
                            }
                        ),
                        in: 1.2...3.5,
                        step: 0.1
                    )
                }
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
