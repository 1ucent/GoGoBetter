import SwiftUI
import PhotosUI
import UIKit
import GogoKit

struct ProfileView: View {
    @Environment(ScooterStore.self) private var store

    @State private var showSignIn = false
    @State private var avatarItem: PhotosPickerItem?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Tokens.Space.s18) {
                Text("Profile")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(Tokens.Colors.text)

                accountCard
                scooterCard
                buildCard
            }
            .padding(.horizontal, Tokens.Space.s20)
            .padding(.top, Tokens.Space.s12)
            .padding(.bottom, Tokens.Space.s56 + Tokens.Space.s40)
        }
        .background(AppBackground())
        .sheet(isPresented: $showSignIn) {
            SignInView()
                .presentationDetents([.large])
                .presentationBackground(.clear)
        }
        .onChange(of: avatarItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    store.setProfileImage(data)
                }
            }
        }
    }

    private var accountCard: some View {
        VStack(spacing: Tokens.Space.s16) {
            PhotosPicker(selection: $avatarItem, matching: .images) {
                ZStack {
                    if let image = store.profileImage {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        Circle().fill(Tokens.Colors.surfaceStrong)
                        MaterialIcon(name: "person", size: 34, color: Tokens.Colors.textDim)
                    }
                }
                .frame(width: 84, height: 84)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(Tokens.Colors.stroke, lineWidth: 1))
                .overlay(alignment: .bottomTrailing) {
                    MaterialIcon(name: "photo_camera", size: 14, color: Tokens.Colors.bg)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Tokens.Colors.accent))
                }
            }
            .buttonStyle(.plain)

            VStack(spacing: Tokens.Space.s4) {
                Text(store.accountEmail ?? "Not signed in")
                    .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                    .foregroundStyle(Tokens.Colors.text)
                Text(store.accountEmail == nil
                     ? "Sign in to sync the scooter, trips and settings."
                     : "GOGO account")
                    .font(.system(size: Tokens.Fonts.caption))
                    .foregroundStyle(Tokens.Colors.textFaint)
            }

            Button {
                if store.accountEmail == nil {
                    showSignIn = true
                } else {
                    store.signOut()
                }
            } label: {
                Text(store.accountEmail == nil ? "Sign in with GOGO account" : "Sign out")
                    .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background {
                        Capsule().fill(store.accountEmail == nil ? Tokens.Colors.accent : Tokens.Colors.surfaceStrong)
                    }
                    .foregroundStyle(store.accountEmail == nil ? Tokens.Colors.bg : Tokens.Colors.text)
            }
            .buttonStyle(.plain)
        }
        .padding(Tokens.Space.s18)
        .frame(maxWidth: .infinity)
        .glassSurface(cornerRadius: Tokens.Radii.card)
    }

    private var scooterCard: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            Text("SCOOTER")
                .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(Tokens.Colors.textFaint)

            infoRow("Name", store.snapshot.name)
            infoRow("Bluetooth", store.isConnected ? "Connected" : "Disconnected")
            infoRow("Transport", store.transportLabel)
            infoRow("Protocol", "v\(store.snapshot.protocolVersion)")
            infoRow("Gear", store.snapshot.gear.label)
            infoRow("Battery", "\(store.batteryPercent) %")
            infoRow("Zero start", store.snapshot.zeroStartEnabled ? "On" : "Off")
            infoRow("Regenerative", store.snapshot.regen.title)
            if let firmware = store.firmware {
                infoRow("Meter firmware", firmware.meterVersion)
            }
        }
        .padding(Tokens.Space.s18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: Tokens.Radii.card)
    }

    private var buildCard: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Text("PREVIEW BUILD")
                .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(Tokens.Colors.textFaint)
            Text("The dashboard, settings and this profile run on the demo scooter transport so the UI can be reviewed. CoreBluetooth transport and the GOGO account network layer are the next milestone.")
                .font(.system(size: Tokens.Fonts.caption))
                .foregroundStyle(Tokens.Colors.textDim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Tokens.Space.s18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: Tokens.Radii.card)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: Tokens.Fonts.body))
                .foregroundStyle(Tokens.Colors.textFaint)
            Spacer()
            Text(value)
                .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                .foregroundStyle(Tokens.Colors.text)
        }
    }
}

#Preview {
    ProfileView().environment(ScooterStore())
}

