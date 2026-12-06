import SwiftUI
import GogoKit

/// Full-screen sign-in. The app opens here until the user signs in.
struct LoginGateView: View {
    @Environment(ScooterStore.self) private var store

    @State private var email = ""
    @State private var password = ""
    @State private var isSecure = true
    @State private var isWorking = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            AppBackground()

            GeometryReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: Tokens.Space.s24) {
                    VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                        Text("GoGoBetter")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(Tokens.Colors.text)
                        Text("Sign in with your GOGO account to load your scooter, its settings and its history.")
                            .font(.system(size: Tokens.Fonts.body))
                            .foregroundStyle(Tokens.Colors.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, Tokens.Space.s40)

                    VStack(spacing: Tokens.Space.s12) {
                        field(title: "Email", icon: "email") {
                            TextField("you@example.com", text: $email)
                                .keyboardType(.emailAddress)
                                .textContentType(.username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }

                        field(title: "Password", icon: "lock") {
                            HStack(spacing: Tokens.Space.s8) {
                                Group {
                                    if isSecure {
                                        SecureField("Password", text: $password)
                                    } else {
                                        TextField("Password", text: $password)
                                    }
                                }
                                .textContentType(.password)

                                Button {
                                    isSecure.toggle()
                                } label: {
                                    MaterialIcon(
                                        name: isSecure ? "visibility_off" : "visibility",
                                        size: 18,
                                        color: Tokens.Colors.textFaint
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: Tokens.Fonts.caption))
                            .foregroundStyle(Tokens.Colors.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                        Text("Unofficial client")
                            .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                            .foregroundStyle(Tokens.Colors.yellow)
                        Text("GoGoBetter is an independent, community-made app. It is not affiliated with, endorsed by, or sponsored by Phantomgogo, Levoit or VeSync, and contains no proprietary assets from the official app.")
                            .font(.system(size: Tokens.Fonts.micro))
                            .foregroundStyle(Tokens.Colors.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: Tokens.Space.s12) {
                            Link("Privacy", destination: URL(string: AppLinks.privacy)!)
                            Link("Terms", destination: URL(string: AppLinks.terms)!)
                            Link("Legal", destination: URL(string: AppLinks.legal)!)
                        }
                        .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                        .tint(store.accentColor)
                    }
                    .padding(Tokens.Space.s12)
                    .glassSurface(cornerRadius: Tokens.Radii.chip)

                    Button {
                        Task { await signIn() }
                    } label: {
                        HStack(spacing: Tokens.Space.s8) {
                            if isWorking {
                                ProgressView().tint(Tokens.Colors.bg)
                            } else {
                                Text("Sign in")
                                    .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Capsule().fill(store.accentColor))
                        .foregroundStyle(Tokens.Colors.bg)
                    }
                    .buttonStyle(.plain)
                    .disabled(isWorking)

                    Text("Sign in with your GOGO account, then pair your scooter from Settings to control it over Bluetooth.")
                        .font(.system(size: Tokens.Fonts.micro))
                        .foregroundStyle(Tokens.Colors.textFaint)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        store.startDemo()
                        Haptics.success()
                    } label: {
                        HStack(spacing: Tokens.Space.s8) {
                            MaterialIcon(name: "smart_toy", size: 18, color: store.accentColor)
                            Text("Try a demo scooter")
                                .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                                .foregroundStyle(store.accentColor)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Capsule().fill(store.accentColor.opacity(0.14)))
                        .overlay(Capsule().strokeBorder(store.accentColor.opacity(0.35), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Text("Demo mode runs a simulated scooter — no account or hardware needed. Exit it any time from Profile.")
                        .font(.system(size: Tokens.Fonts.micro))
                        .foregroundStyle(Tokens.Colors.textFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, Tokens.Space.s20)
                .padding(.vertical, Tokens.Space.s24)
                .frame(minHeight: proxy.size.height, alignment: .center)
                }
            }
        }
        .onAppear {
            if email.isEmpty, let saved = store.accountEmail { email = saved }
        }
    }

    private func field<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            Text(title.uppercased())
                .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(Tokens.Colors.textFaint)
            HStack(spacing: Tokens.Space.s10) {
                MaterialIcon(name: icon, size: 18, color: store.accentColor)
                content()
                    .font(.system(size: Tokens.Fonts.body))
                    .foregroundStyle(Tokens.Colors.text)
            }
            .padding(Tokens.Space.s14)
            .glassSurface(cornerRadius: Tokens.Radii.chip)
        }
    }

    private func signIn() async {
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }
        do {
            try await store.signIn(email: email, password: password)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    LoginGateView().environment(ScooterStore())
}
