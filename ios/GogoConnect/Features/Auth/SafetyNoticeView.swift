import SwiftUI
import GogoKit

/// Blocking first-launch notice: physical-safety and account-risk warnings must
/// be accepted before the app will let you sign in or connect.
struct SafetyNoticeView: View {
    @Environment(ScooterStore.self) private var store

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Tokens.Space.s18) {
                    VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                        Text("Before you ride")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(Tokens.Colors.text)
                        Text("GoGoBetter is an independent, community-made client. Please read and accept this before signing in.")
                            .font(.system(size: Tokens.Fonts.body))
                            .foregroundStyle(Tokens.Colors.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, Tokens.Space.s24)

                    warning(
                        icon: "directions_bike",
                        tint: Tokens.Colors.red,
                        title: "Never use the app while riding",
                        body: "Do not interact with the app while riding or moving. Pull over, stop, and then change anything."
                    )
                    warning(
                        icon: "build",
                        tint: Tokens.Colors.yellow,
                        title: "Modifying settings carries risk",
                        body: "Changing speed limits, cruise control, regenerative braking or motor settings may violate local laws, void your warranty, or cause injury and damage."
                    )
                    warning(
                        icon: "gavel",
                        tint: Tokens.Colors.textDim,
                        title: "Unofficial client",
                        body: "This client talks to Phantomgogo's API. Using it may violate Phantomgogo's Terms of Service and carries a risk of account restriction or suspension. Use at your own risk."
                    )

                    HStack(spacing: Tokens.Space.s12) {
                        Link("Privacy", destination: URL(string: AppLinks.privacy)!)
                        Link("Terms", destination: URL(string: AppLinks.terms)!)
                        Link("Legal", destination: URL(string: AppLinks.legal)!)
                    }
                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    .tint(store.accentColor)

                    Button {
                        store.acceptSafetyNotice()
                    } label: {
                        Text("I understand — continue")
                            .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Capsule().fill(store.accentColor))
                            .foregroundStyle(Tokens.Colors.bg)
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, Tokens.Space.s32)
                }
                .padding(.horizontal, Tokens.Space.s20)
            }
        }
    }

    private func warning(icon: String, tint: Color, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.s12) {
            MaterialIcon(name: icon, size: 20, color: tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                    .foregroundStyle(Tokens.Colors.text)
                Text(body)
                    .font(.system(size: Tokens.Fonts.caption))
                    .foregroundStyle(Tokens.Colors.textDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Space.s14)
        .glassSurface(cornerRadius: Tokens.Radii.card)
    }
}

#Preview {
    SafetyNoticeView().environment(ScooterStore())
}
