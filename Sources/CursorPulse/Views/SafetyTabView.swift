import SwiftUI
import CursorPulseCore

struct SafetyTabView: View {
    @ObservedObject var profileStore: ProfileStore

    @State private var newProfileName: String = ""

    private var profile: AutomationProfile {
        profileStore.currentProfile
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                failSafeCard
                limitsCard
                profileManagementCard
                hotkeysCard
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
    }

    private var failSafeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Fail-Safe (Not-Aus)")
                .font(.subheadline.weight(.semibold))

            Toggle("Bei manueller Mausbewegung stoppen", isOn: Binding(
                get: { profile.safety.stopOnManualMouseMove },
                set: { val in
                    profileStore.updateCurrentProfile { $0.safety.stopOnManualMouseMove = val }
                }
            ))
            .font(.caption)

            if profile.safety.stopOnManualMouseMove {
                HStack {
                    Text("Empfindlichkeit")
                        .font(.caption)
                    Slider(
                        value: Binding(
                            get: { profile.safety.mouseMoveThresholdPx },
                            set: { val in
                                profileStore.updateCurrentProfile { $0.safety.mouseMoveThresholdPx = val }
                            }
                        ),
                        in: 15...120,
                        step: 5
                    )
                    Text("\(Int(profile.safety.mouseMoveThresholdPx)) px")
                        .font(.caption.monospacedDigit())
                        .frame(width: 42, alignment: .trailing)
                }
            }

            Toggle("Bei ESC-Taste sofort stoppen", isOn: Binding(
                get: { profile.safety.stopOnEscapeKey },
                set: { val in
                    profileStore.updateCurrentProfile { $0.safety.stopOnEscapeKey = val }
                }
            ))
            .font(.caption)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var limitsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Stopp-Limits")
                .font(.subheadline.weight(.semibold))

            HStack {
                Toggle("Maximale Aktionen", isOn: Binding(
                    get: { profile.safety.maxActions != nil },
                    set: { enabled in
                        profileStore.updateCurrentProfile {
                            $0.safety.maxActions = enabled ? 200 : nil
                        }
                    }
                ))
                .font(.caption)

                Spacer()

                if let maxActions = profile.safety.maxActions {
                    TextField("Anzahl", value: Binding(
                        get: { maxActions },
                        set: { val in
                            profileStore.updateCurrentProfile { $0.safety.maxActions = max(1, val) }
                        }
                    ), format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 78)
                }
            }

            HStack {
                Toggle("Zeitlimit (Minuten)", isOn: Binding(
                    get: { profile.safety.maxDurationMinutes != nil },
                    set: { enabled in
                        profileStore.updateCurrentProfile {
                            $0.safety.maxDurationMinutes = enabled ? 60 : nil
                        }
                    }
                ))
                .font(.caption)

                Spacer()

                if let maxMin = profile.safety.maxDurationMinutes {
                    TextField("Min.", value: Binding(
                        get: { maxMin },
                        set: { val in
                            profileStore.updateCurrentProfile { $0.safety.maxDurationMinutes = max(1, val) }
                        }
                    ), format: .number.precision(.fractionLength(0...1)))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 78)
                }
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var profileManagementCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Profile verwalten")
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 6) {
                Text("Aktuell:")
                    .font(.caption)
                TextField("Profilname", text: Binding(
                    get: { profile.name },
                    set: { newName in
                        profileStore.updateCurrentProfile { $0.name = newName }
                    }
                ))
                .textFieldStyle(.roundedBorder)
            }

            HStack(spacing: 6) {
                TextField("Neues Profil (z. B. Spielname)", text: $newProfileName)
                    .textFieldStyle(.roundedBorder)

                Button("Neu") {
                    profileStore.addProfile(name: newProfileName)
                    newProfileName = ""
                }
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                Button("Duplizieren") {
                    profileStore.duplicateCurrentProfile()
                }
                .controlSize(.small)

                Spacer()

                Button("Profil löschen", role: .destructive) {
                    profileStore.deleteCurrentProfile()
                }
                .controlSize(.small)
                .disabled(profileStore.profiles.count <= 1)
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var hotkeysCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Globale Tastenkürzel")
                .font(.subheadline.weight(.semibold))

            HStack {
                Text("Start / Stopp")
                    .font(.caption)
                Spacer()
                Text("⌥⌘K")
                    .font(.caption.monospaced().bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }

            HStack {
                Text("Aktuelle Mausposition speichern")
                    .font(.caption)
                Spacer()
                Text("⌥⌘P")
                    .font(.caption.monospaced().bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
