import SwiftUI
import GogoKit

/// Full-screen sign-in. The app opens here until there is a session or the user
/// chooses the demo scooter.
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
                        .background(Capsule().fill(Tokens.Colors.accent))
                        .foregroundStyle(Tokens.Colors.bg)
                    }
                    .buttonStyle(.plain)
                    .disabled(isWorking)

                    Button {
                        Task { await store.useDemoScooter() }
                    } label: {
                        Text("Use a demo scooter")
                            .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Capsule().fill(Tokens.Colors.surface))
                            .overlay(Capsule().strokeBorder(Tokens.Colors.stroke, lineWidth: 1))
                            .foregroundStyle(Tokens.Colors.text)
                    }
                    .buttonStyle(.plain)

                    Text("Email sign-in only. The demo scooter runs the whole dashboard on simulated data — no account needed.")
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
                MaterialIcon(name: icon, size: 18, color: Tokens.Colors.accent)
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
