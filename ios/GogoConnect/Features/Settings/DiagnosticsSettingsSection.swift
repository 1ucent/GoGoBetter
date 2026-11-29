import SwiftUI
import GogoKit

/// Sends tester error reports straight to the project's GitHub issue tracker.
struct DiagnosticsSettingsSection: View {
    @Environment(ScooterStore.self) private var store
    @Bindable private var reporter = ErrorReporter.shared
    @State private var reportText = ""
    @State private var showToken = false

    var body: some View {
        SettingsCard(title: "Diagnostics") {
            VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                HStack(spacing: Tokens.Space.s10) {
                    Text("Repo")
                        .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.textFaint)
                        .frame(width: 44, alignment: .leading)
                    TextField("owner/repo", text: Binding(
                        get: { reporter.repo },
                        set: { reporter.setRepo($0) }
                    ))
                    .font(.system(size: Tokens.Fonts.caption, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(Tokens.Colors.text)
                }
                .padding(Tokens.Space.s10)
                .background(RoundedRectangle(cornerRadius: Tokens.Radii.chip).fill(Tokens.Colors.surface))

                HStack(spacing: Tokens.Space.s10) {
                    Text("Token")
                        .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.textFaint)
                        .frame(width: 44, alignment: .leading)
                    Group {
                        if showToken {
                            TextField("github_pat_…", text: Binding(
                                get: { reporter.token },
                                set: { reporter.token = $0 }
                            ))
                        } else {
                            SecureField("github_pat_…", text: Binding(
                                get: { reporter.token },
                                set: { reporter.token = $0 }
                            ))
                        }
                    }
                    .font(.system(size: Tokens.Fonts.caption, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(Tokens.Colors.text)
                }
                .padding(Tokens.Space.s10)
                .background(RoundedRectangle(cornerRadius: Tokens.Radii.chip).fill(Tokens.Colors.surface))

                HStack {
                    Text("Token needs `issues: write` — kept in the Keychain.")
                        .font(.system(size: Tokens.Fonts.micro))
                        .foregroundStyle(Tokens.Colors.textFaint)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(showToken ? "Hide" : "Show") { showToken.toggle() }
                        .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                        .tint(store.accentColor)
                }

                HStack(spacing: Tokens.Space.s10) {
                    SettingsRowLabel(icon: "bolt", title: "Auto-report errors", accent: store.accentColor)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { reporter.autoReportEnabled },
                        set: { reporter.autoReportEnabled = $0; Haptics.tap() }
                    ))
                    .labelsHidden()
                    .tint(store.accentColor)
                }

                TextEditor(text: $reportText)
                    .font(.system(size: Tokens.Fonts.caption))
                    .frame(height: 80)
                    .scrollContentBackground(.hidden)
                    .padding(Tokens.Space.s8)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radii.chip).fill(Tokens.Colors.surface))

                Button {
                    Task { _ = await reporter.report(description: reportText) }
                } label: {
                    HStack(spacing: Tokens.Space.s8) {
                        if reporter.isSending { ProgressView() }
                        Text(reporter.isSending ? "Sending…" : "Send report to GitHub")
                            .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(Capsule().fill(store.accentColor.opacity(0.18)))
                    .foregroundStyle(store.accentColor)
                }
                .buttonStyle(.plain)
                .disabled(reporter.isSending)

                if let status = reporter.lastSendStatus {
                    Text(status)
                        .font(.system(size: Tokens.Fonts.micro))
                        .foregroundStyle(Tokens.Colors.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack {
                    Text("\(reporter.recent.count) recent error(s) logged")
                        .font(.system(size: Tokens.Fonts.micro))
                        .foregroundStyle(Tokens.Colors.textFaint)
                    Spacer()
                    Button("Clear log") { reporter.clearLog(); Haptics.tap() }
                        .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                        .tint(store.accentColor)
                }
            }
            .padding(Tokens.Space.s14)
        }
    }
}


/// Places where auto lock must never engage (home, work…).
struct LockZonesSettingsSection: View {
    @Environment(ScooterStore.self) private var store
    @State private var newName = "Home"

    var body: some View {
        SettingsCard(title: "Auto lock exceptions") {
            VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                Text("Auto lock stays off while you're inside these places.")
                    .font(.system(size: Tokens.Fonts.micro))
                    .foregroundStyle(Tokens.Colors.textFaint)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: Tokens.Space.s10) {
                    TextField("Name", text: $newName)
                        .font(.system(size: Tokens.Fonts.caption))
                        .foregroundStyle(Tokens.Colors.text)
                        .padding(Tokens.Space.s8)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radii.chip).fill(Tokens.Colors.surface))
                    Button {
                        store.addLockExceptionHere(named: newName.isEmpty ? "Place" : newName)
                    } label: {
                        Text("Add here")
                            .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                            .padding(.horizontal, Tokens.Space.s10)
                            .frame(height: 32)
                            .background(Capsule().fill(store.accentColor.opacity(0.18)))
                            .foregroundStyle(store.accentColor)
                    }
                    .buttonStyle(.plain)
                }

                if store.lockExceptionZones.isEmpty {
                    Text("No exceptions yet.")
                        .font(.system(size: Tokens.Fonts.micro))
                        .foregroundStyle(Tokens.Colors.textDim)
                } else {
                    ForEach(store.lockExceptionZones) { zone in
                        HStack(spacing: Tokens.Space.s10) {
                            MaterialIcon(name: "home", size: 15, color: store.accentColor)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(zone.name)
                                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                                    .foregroundStyle(Tokens.Colors.text)
                                Text(String(format: "%.0f m radius", zone.radiusMeters))
                                    .font(.system(size: Tokens.Fonts.micro))
                                    .foregroundStyle(Tokens.Colors.textFaint)
                            }
                            Spacer()
                            Button {
                                store.removeLockException(zone)
                            } label: {
                                MaterialIcon(name: "delete", size: 15, color: Tokens.Colors.red)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(Tokens.Space.s8)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radii.chip).fill(Tokens.Colors.surface))
                    }
                }
            }
            .padding(Tokens.Space.s14)
        }
    }
}
