import SwiftUI
import GogoKit

/// Bring-your-own-key riding advisor: weather, sunrise/sunset, user rules and a
/// daily commute summary notification.
struct AIAdvisorSettingsSection: View {
    @Environment(ScooterStore.self) private var store
    @Bindable private var advisor = AIAdvisor.shared
    @State private var summaryDate = Date()
    @State private var showKey = false

    var body: some View {
        SettingsCard(title: "AI advisor (BYOK)") {
            VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                HStack(spacing: Tokens.Space.s10) {
                    SettingsRowLabel(icon: "key", title: "API key", accent: store.accentColor)
                    Spacer()
                    Button(showKey ? "Hide" : "Show") { showKey.toggle() }
                        .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                        .tint(store.accentColor)
                }
                Group {
                    if showKey {
                        TextField("sk-…", text: $advisor.apiKey)
                    } else {
                        SecureField("sk-…", text: $advisor.apiKey)
                    }
                }
                .font(.system(size: Tokens.Fonts.caption, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(Tokens.Colors.text)
                .padding(Tokens.Space.s10)
                .background(RoundedRectangle(cornerRadius: Tokens.Radii.chip).fill(Tokens.Colors.surface))

                field("Model", text: $advisor.model, placeholder: "gpt-4o-mini")
                field("Base URL", text: $advisor.baseURL, placeholder: "https://api.openai.com/v1")

                Text("RULES")
                    .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(Tokens.Colors.textFaint)
                TextEditor(text: $advisor.rules)
                    .font(.system(size: Tokens.Fonts.caption))
                    .frame(height: 96)
                    .scrollContentBackground(.hidden)
                    .padding(Tokens.Space.s8)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radii.chip).fill(Tokens.Colors.surface))
                Text("Examples: “No front fender — skip rainy days.” · “School weekdays 8–15, ride after 16:00.” · “Never ride after sunset.”")
                    .font(.system(size: Tokens.Fonts.micro))
                    .foregroundStyle(Tokens.Colors.textFaint)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: Tokens.Space.s10) {
                    SettingsRowLabel(icon: "schedule", title: "Daily summary", accent: store.accentColor)
                    Spacer()
                    DatePicker("", selection: $summaryDate, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .onChange(of: summaryDate) { _, date in
                            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                            advisor.summaryHour = parts.hour ?? 7
                            advisor.summaryMinute = parts.minute ?? 30
                        }
                }

                if let plan = advisor.lastPlan {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Best time · \(plan.window)")
                            .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                            .foregroundStyle(store.accentColor)
                        Text(plan.summary)
                            .font(.system(size: Tokens.Fonts.caption))
                            .foregroundStyle(Tokens.Colors.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(plan.advice)
                            .font(.system(size: Tokens.Fonts.micro))
                            .foregroundStyle(Tokens.Colors.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(plan.source == "ai" ? "AI" : "Weather") · \(plan.generatedAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.system(size: Tokens.Fonts.micro))
                            .foregroundStyle(Tokens.Colors.textFaint)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Tokens.Space.s10)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radii.chip).fill(Tokens.Colors.surface))
                }

                if let weather = advisor.weatherLine {
                    Text("Now: \(weather)")
                        .font(.system(size: Tokens.Fonts.micro))
                        .foregroundStyle(Tokens.Colors.textDim)
                }
                if let error = advisor.lastError {
                    Text(error)
                        .font(.system(size: Tokens.Fonts.micro))
                        .foregroundStyle(Tokens.Colors.yellow)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    Task { await advisor.generate() }
                } label: {
                    HStack(spacing: Tokens.Space.s8) {
                        if advisor.isGenerating { ProgressView() }
                        Text(advisor.isGenerating ? "Thinking…" : "Generate plan now")
                            .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(Capsule().fill(store.accentColor.opacity(0.18)))
                    .foregroundStyle(store.accentColor)
                }
                .buttonStyle(.plain)
                .disabled(advisor.isGenerating)
            }
            .padding(Tokens.Space.s14)
        }
        .onAppear {
            summaryDate = Calendar.current.date(
                bySettingHour: advisor.summaryHour,
                minute: advisor.summaryMinute,
                second: 0,
                of: Date()
            ) ?? Date()
        }
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            Text(label)
                .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textFaint)
                .frame(width: 62, alignment: .leading)
            TextField(placeholder, text: text)
                .font(.system(size: Tokens.Fonts.caption, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(Tokens.Colors.text)
        }
        .padding(Tokens.Space.s10)
        .background(RoundedRectangle(cornerRadius: Tokens.Radii.chip).fill(Tokens.Colors.surface))
    }
}
