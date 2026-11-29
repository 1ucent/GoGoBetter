import Foundation

/// Practical tips shown on the Home tab (hideable in Settings).
enum ScooterTips {
    static let tips: [String] = [
        "Battery sag: below 25% the A10's voltage drops under load, so the last bar disappears fast. Charge at 30% instead of riding to 0.",
        "Hills eat range: every 100 m of climbing costs about 11% of a full battery on an A10. The Trips → Plan mode accounts for it.",
        "Cold weather cuts capacity. A battery kept indoors overnight can lose 15–20% of range on a freezing ride.",
        "Tyre pressure matters: 45–50 PSI on the A10's 8.5-inch tyres keeps rolling resistance low and range up.",
        "Lock the scooter with the app before you walk away — auto lock only fires once the Bluetooth signal drops.",
        "Gear L (Walk Mode) nearly doubles range compared with Sport; use it for long errands or strong headwinds.",
        "Regenerative braking recovers a little energy downhill, but it is not free range — brake early gently.",
        "Stalling on a steep hill? Above roughly 15° of incline the A10 motor gives up. Use Trips → Plan to spot those slopes first.",
        "Charge to 80–90% for daily riding; a full 100% charge is best saved for the day before a long trip.",
        "The scooter sleeps after inactivity. Wake it with a short push or a press on its own power button before pairing.",
        "Ride with the app open to record trips — you get distance, average speed and climb for every ride.",
        "If pairing fails, check that no other phone is still connected to the scooter's Bluetooth."
    ]
}
