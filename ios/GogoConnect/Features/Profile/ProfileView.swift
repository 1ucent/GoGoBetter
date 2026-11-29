import SwiftUI
import PhotosUI
import UIKit
import GogoKit

struct ProfileView: View {
    @Environment(ScooterStore.self) private var store

    @State private var avatarItem: PhotosPickerItem?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Tokens.Space.s18) {
                Text("Profile")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Tokens.Colors.text)

                accountCard
                if store.isDemoMode {
                    demoCard
                } else {
                    demoEntryCard
                }
                scooterCard
                buildCard
            }
            .padding(.horizontal, Tokens.Space.s20)
            .padding(.top, Tokens.Space.s12)
            .padding(.bottom, Tokens.Space.s24)
        }
        .background(AppBackground())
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
                        .background(Circle().fill(store.accentColor))
                }
            }
            .buttonStyle(.plain)

            VStack(spacing: Tokens.Space.s4) {
                Text(store.accountEmail ?? "Not signed in")
                    .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                    .foregroundStyle(Tokens.Colors.text)
                Text(store.isSignedIn ? "GOGO account" : "Not signed in")
                    .font(.system(size: Tokens.Fonts.caption))
                    .foregroundStyle(Tokens.Colors.textFaint)
            }

            Button {
                store.signOut()
            } label: {
                Text("Sign out")
                    .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background {
                        Capsule().fill(Tokens.Colors.surfaceStrong)
                    }
                    .foregroundStyle(Tokens.Colors.text)
            }
            .buttonStyle(.plain)
        }
        .padding(Tokens.Space.s18)
        .frame(maxWidth: .infinity)
        .glassSurface(cornerRadius: Tokens.Radii.card)
    }

    private var demoCard: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            HStack(spacing: Tokens.Space.s8) {
                MaterialIcon(name: "smart_toy", size: 18, color: store.accentColor)
                Text("Demo mode active")
                    .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                    .foregroundStyle(Tokens.Colors.text)
            }
            Text("You're controlling a simulated scooter — nothing is written to real hardware.")
                .font(.system(size: Tokens.Fonts.caption))
                .foregroundStyle(Tokens.Colors.textDim)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                store.exitDemo()
            } label: {
                Text("Exit demo mode")
                    .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Capsule().fill(store.accentColor.opacity(0.18)))
                    .foregroundStyle(store.accentColor)
            }
            .buttonStyle(.plain)
        }
        .padding(Tokens.Space.s18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: Tokens.Radii.card)
    }

    private var demoEntryCard: some View {
        Button {
            store.startDemo()
        } label: {
            HStack(spacing: Tokens.Space.s12) {
                MaterialIcon(name: "smart_toy", size: 18, color: store.accentColor)
                Text("Try a demo scooter")
                    .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                    .foregroundStyle(Tokens.Colors.text)
                Spacer()
                MaterialIcon(name: "chevron_right", size: 16, color: Tokens.Colors.textFaint)
            }
            .padding(Tokens.Space.s16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
            Text("ABOUT")
                .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(Tokens.Colors.textFaint)
            Text("GoGoBetter controls your GOGO scooter over Bluetooth — lock and unlock it, switch gears, toggle the headlight, and read live battery, range and ride data. Pair a scooter from Settings to get started.")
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

