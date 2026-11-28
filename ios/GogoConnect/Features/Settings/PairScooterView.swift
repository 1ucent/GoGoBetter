import SwiftUI
import GogoKit

/// Scans for nearby scooters and pairs one. The scooter is addressed by
/// `CBPeripheral.identifier` because iOS hides hardware addresses.
struct PairScooterView: View {
    @Environment(ScooterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AppBackground()

            VStack(alignment: .leading, spacing: Tokens.Space.s16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pair scooter")
                            .font(.system(size: Tokens.Fonts.title, weight: .bold))
                            .foregroundStyle(Tokens.Colors.text)
                        Text("Wake the scooter and keep it within a metre.")
                            .font(.system(size: Tokens.Fonts.caption))
                            .foregroundStyle(Tokens.Colors.textFaint)
                    }
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                        .tint(Tokens.Colors.accent)
                }

                if store.isScanningForPairing {
                    HStack(spacing: Tokens.Space.s10) {
                        ProgressView().tint(Tokens.Colors.accent)
                        Text("Scanning for scooters…")
                            .font(.system(size: Tokens.Fonts.caption))
                            .foregroundStyle(Tokens.Colors.textDim)
                    }
                }

                ScrollView {
                    VStack(spacing: Tokens.Space.s10) {
                        ForEach(store.discovered) { scooter in
                            row(scooter)
                        }
                    }
                }

                if store.discovered.isEmpty {
                    VStack(spacing: Tokens.Space.s8) {
                        MaterialIcon(name: "bluetooth", size: 28, color: Tokens.Colors.textFaint)
                        Text("No scooters yet")
                            .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                            .foregroundStyle(Tokens.Colors.text)
                        Text("Turn the scooter on and stay close. It advertises while the display is awake.")
                            .font(.system(size: Tokens.Fonts.caption))
                            .foregroundStyle(Tokens.Colors.textDim)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Tokens.Space.s24)
                }

                Text("iOS does not expose the scooter's Bluetooth address, so encrypted (v1) scooters need the address from your GOGO account. Plain (v0) scooters pair with the scan alone.")
                    .font(.system(size: Tokens.Fonts.micro))
                    .foregroundStyle(Tokens.Colors.textFaint)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)

                Button {
                    Task {
                        await store.connectDemo()
                        dismiss()
                    }
                } label: {
                    Text("Use the demo scooter")
                        .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Capsule().fill(Tokens.Colors.surfaceStrong))
                        .foregroundStyle(Tokens.Colors.text)
                }
                .buttonStyle(.plain)
            }
            .padding(Tokens.Space.s20)
        }
        .task { store.startPairingScan() }
        .onDisappear { store.stopPairingScan() }
    }

    private func row(_ scooter: BluetoothScooterLink.Discovered) -> some View {
        Button {
            Task {
                await store.pair(with: scooter)
                dismiss()
            }
        } label: {
            HStack(spacing: Tokens.Space.s12) {
                MaterialIcon(name: "bluetooth", size: 18, color: Tokens.Colors.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(scooter.name)
                        .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.text)
                    Text(scooter.id.uuidString.prefix(8))
                        .font(.system(size: Tokens.Fonts.micro, weight: .regular, design: .monospaced))
                        .foregroundStyle(Tokens.Colors.textFaint)
                }
                Spacer()
                Text("\(scooter.rssi) dBm")
                    .font(.system(size: Tokens.Fonts.caption, weight: .medium))
                    .foregroundStyle(Tokens.Colors.textDim)
                MaterialIcon(name: "chevron_right", size: 16, color: Tokens.Colors.textFaint)
            }
            .padding(Tokens.Space.s14)
            .glassSurface(cornerRadius: Tokens.Radii.chip, interactive: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    PairScooterView().environment(ScooterStore())
}
