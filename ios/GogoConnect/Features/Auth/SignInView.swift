import SwiftUI

struct SignInView: View {
    @Environment(ScooterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var email = ""
    @State private var password = ""
    @State private var isSecure = true
    @State private var isWorking = false
    @State private var errorMessage: String?

    private let auth: AuthService = LocalPreviewAuthService()

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Tokens.Space.s20) {
                    VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                        Text("Sign in")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(Tokens.Colors.text)
                        Text("Use your GOGO account to load your scooter, its settings and its history.")
                            .font(.system(size: Tokens.Fonts.body))
                            .foregroundStyle(Tokens.Colors.textDim)
                    }
                    .padding(.top, Tokens.Space.s16)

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
                    }

                    Button {
                        Task { await signIn() }
                    } label: {
                        HStack {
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

                    Text("Email sign-in only. SMS codes in the vendor app require an 11-digit China mobile number and are out of scope for this build.")
                        .font(.system(size: Tokens.Fonts.micro))
                        .foregroundStyle(Tokens.Colors.textFaint)
                }
                .padding(.horizontal, Tokens.Space.s20)
                .padding(.bottom, Tokens.Space.s24)
            }

            VStack {
                HStack {
                    Spacer()
                    Button("Close") { dismiss() }
                        .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.textDim)
                }
                .padding(Tokens.Space.s20)
                Spacer()
            }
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
            let session = try await auth.signIn(email: email, password: password)
            store.userEmail = session.email
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    SignInView().environment(ScooterStore())
}

