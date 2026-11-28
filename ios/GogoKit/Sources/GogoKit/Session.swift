import Foundation

/// Drives one scooter session (handshake, request/response, polling) over an
/// abstract byte transport, so the protocol logic is testable without
/// CoreBluetooth and identical on every platform.
///
/// Transport contract: `writer` sends one complete frame (the link chunks it to
/// the GATT MTU) and `receive(_:)` is called with every notification chunk.
@MainActor
public final class ScooterSession {
    public typealias Writer = ([UInt8]) async throws -> Void

    public var onEvent: ((ScooterEvent) -> Void)?

    public private(set) var protocolVersion = 0
    public private(set) var sessionKey: [UInt8] = FrameCodec.defaultKey
    public private(set) var isReady = false

    /// Bluetooth address taken from the GOGO account. Required for v1 framing
    /// (iOS never exposes a peripheral's MAC, so the backend is the only source).
    public let mac: String?

    private let writer: Writer
    private var decoder: FrameStreamDecoder
    private var pending: [UInt8: Pending] = [:]
    private var pollTask: Task<Void, Never>?
    private var nextPollGroup = 1

    private final class Pending {
        let continuation: CheckedContinuation<[UInt8], Error>
        var timeoutTask: Task<Void, Never>?

        init(_ continuation: CheckedContinuation<[UInt8], Error>) {
            self.continuation = continuation
        }
    }

    public init(mac: String?, writer: @escaping Writer) {
        self.mac = mac
        self.writer = writer
        self.decoder = FrameStreamDecoder(mac: mac ?? "00:00:00:00:00:00")
    }

    // MARK: Incoming bytes

    public func receive(_ chunk: [UInt8]) {
        for frame in decoder.append(chunk) {
            let event = TelemetryDecoder(protocolVersion: protocolVersion)
                .event(cmd: frame.cmd, payload: frame.payload)

            switch event {
            case .protocolVersion(let version):
                protocolVersion = version
                decoder.setSession(version: version, key: sessionKey)
            case .auth(_, let sort, let key):
                // The controller only re-keys after the final auth round
                // (sort >= 3); earlier rounds still use the default key.
                if let sort, sort >= 3, let key, key.count == 3 {
                    sessionKey = key
                    decoder.setSession(version: protocolVersion, key: key)
                }
            default:
                break
            }

            if let waiter = pending.removeValue(forKey: frame.cmd) {
                waiter.timeoutTask?.cancel()
                waiter.continuation.resume(returning: frame.payload)
            }
            onEvent?(event)
        }
    }

    // MARK: Outgoing frames

    public func send(_ cmd: ScooterCommand, payload: [UInt8] = []) async throws {
        if protocolVersion > 0 && mac == nil {
            throw ScooterError.missingMAC
        }
        let frame = FrameCodec.pack(
            cmd: cmd.rawValue,
            payload: payload,
            mac: mac ?? "00:00:00:00:00:00",
            version: protocolVersion,
            key: sessionKey
        )
        try await writer(frame)
    }

    /// Sends a command and waits for its reply.
    public func request(
        _ cmd: ScooterCommand,
        payload: [UInt8] = [],
        expect: ScooterCommand,
        timeout: TimeInterval = 2.0
    ) async throws -> [UInt8] {
        let key = expect.rawValue

        if let stale = pending.removeValue(forKey: key) {
            stale.timeoutTask?.cancel()
            stale.continuation.resume(throwing: ScooterError.protocolViolation("request superseded"))
        }

        return try await withCheckedThrowingContinuation { continuation in
            let waiter = Pending(continuation)
            pending[key] = waiter

            waiter.timeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.failPending(key, error: ScooterError.timedOut(command: cmd.rawValue))
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    try await self.send(cmd, payload: payload)
                } catch {
                    self.failPending(key, error: error)
                }
            }
        }
    }

    // MARK: Handshake

    /// Version check -> authentication -> time sync -> firmware, the same order
    /// the official app uses.
    public func handshake() async throws {
        isReady = false
        protocolVersion = 0
        sessionKey = FrameCodec.defaultKey
        decoder.setSession(version: 0, key: sessionKey)

        var versionAnswered = false
        if let reply = try? await request(.version, expect: .versionReply, timeout: 1.5) {
            protocolVersion = reply.count >= 2 ? (Int(reply[0]) << 8) | Int(reply[1]) : 0
            versionAnswered = true
            decoder.setSession(version: protocolVersion, key: sessionKey)
        }

        // Some scooters (e.g. LQ-AC* / A10) are v1-only and silently ignore v0
        // frames. Retry the version check with v1 framing when the MAC is known.
        if !versionAnswered, mac != nil {
            protocolVersion = 1
            decoder.setSession(version: 1, key: sessionKey)
            if let reply = try? await request(.version, expect: .versionReply, timeout: 1.5) {
                protocolVersion = reply.count >= 2 ? (Int(reply[0]) << 8) | Int(reply[1]) : 0
                versionAnswered = true
                decoder.setSession(version: protocolVersion, key: sessionKey)
            }
        }

        if !versionAnswered {
            if mac == nil { throw ScooterError.missingMAC }
            throw ScooterError.protocolViolation("the scooter did not answer the version check (v0 or v1)")
        }

        var round = 1
        var authenticated = false
        while round <= 3 {
            let payload = AuthChallenge.payload(version: protocolVersion, sort: round)
            let reply = try await request(.auth, payload: payload, expect: .authReply, timeout: 2.0)
            let result = AuthChallenge.interpretReply(reply)

            guard result.ok else {
                throw ScooterError.protocolViolation("authentication refused")
            }
            if reply.count <= 1 {
                authenticated = true
                break
            }
            if let sort = result.sort, sort >= 3 {
                if let key = result.sessionKey, key.count == 3 {
                    sessionKey = key
                    decoder.setSession(version: protocolVersion, key: key)
                }
                authenticated = true
                break
            }
            round += 1
        }
        guard authenticated else {
            throw ScooterError.protocolViolation("authentication incomplete")
        }

        await syncTime()
        _ = try? await request(.firmware, expect: .firmwareReply, timeout: 2.0)
        isReady = true
    }

    /// `0x06` — `[tzHours, year-2000, month, day, hour, minute, second]`.
    public func syncTime() async {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let now = Date()
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: now)
        let hours = max(-12, min(14, TimeZone.current.secondsFromGMT(for: now) / 3600))
        let payload: [UInt8] = [
            UInt8(bitPattern: Int8(hours)),
            UInt8((parts.year ?? 2026) % 2000),
            UInt8(parts.month ?? 1),
            UInt8(parts.day ?? 1),
            UInt8(parts.hour ?? 0),
            UInt8(parts.minute ?? 0),
            UInt8(parts.second ?? 0)
        ]
        _ = try? await request(.timeSync, payload: payload, expect: .timeReply, timeout: 1.5)
    }

    // MARK: Live values

    /// Polls groups 1 and 2 alternately at the same cadence as the vendor app.
    public func startPolling(interval: TimeInterval = 0.5) {
        pollTask?.cancel()
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let group = self.nextPollGroup
                self.nextPollGroup = group == 1 ? 2 : 1
                _ = try? await self.request(
                    .params,
                    payload: [UInt8(group)],
                    expect: .paramsReply,
                    timeout: 1.2
                )
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }

    public func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    public func requestGroup(_ group: Int) async {
        _ = try? await request(.params, payload: [UInt8(group)], expect: .paramsReply, timeout: 1.5)
    }

    /// Writes one `CMD 0x32` setting and waits for the ack.
    public func sendControl(_ command: ControlCommand) async throws {
        _ = try await request(.control, payload: command.payload, expect: .controlReply, timeout: 2.0)
    }

    /// Tears the session down and fails anything in flight.
    public func stop() {
        stopPolling()
        let waiters = Array(pending.values)
        pending.removeAll()
        for waiter in waiters {
            waiter.timeoutTask?.cancel()
            waiter.continuation.resume(throwing: ScooterError.notConnected)
        }
        isReady = false
    }

    private func failPending(_ key: UInt8, error: Error) {
        guard let waiter = pending.removeValue(forKey: key) else { return }
        waiter.timeoutTask?.cancel()
        waiter.continuation.resume(throwing: error)
    }
}
