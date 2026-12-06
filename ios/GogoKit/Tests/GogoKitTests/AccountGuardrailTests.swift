import XCTest
@testable import GogoKit

/// Responsible-API guardrails: transparent user agent, honest rate-limit and
/// auth failures.
final class AccountGuardrailTests: XCTestCase {
    final class StubProtocol: URLProtocol {
        static var handler: ((URLRequest) -> (Int, Data))?

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            guard let handler = Self.handler else { return }
            let (status, data) = handler(request)
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }

        override func stopLoading() {}
    }

    private func makeClient() -> AccountClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return AccountClient(session: URLSession(configuration: configuration))
    }

    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    func testRequestsIdentifyAsUnofficialClient() async throws {
        StubProtocol.handler = { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), "GoGoConnect-Unofficial/1.0")
            XCTAssertEqual(request.url?.host, "app.phantomgogo.com")
            return (200, Data(#"{"code":200,"message":"","data":{"token":"t"}}"#.utf8))
        }

        _ = try await makeClient().login(email: "a@b.c", password: "Secret1")
    }

    func testRateLimitIsSurfacedWithRetryAfter() async throws {
        StubProtocol.handler = { _ in (429, Data()) }

        do {
            _ = try await makeClient().user(token: "t")
            XCTFail("expected an error")
        } catch let error as AccountError {
            XCTAssertEqual(error, .rateLimited(retryAfter: 60))
            XCTAssertTrue(error.isRetryable)
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }

    func testHTTP401IsUnauthorised() async throws {
        StubProtocol.handler = { _ in (401, Data()) }

        do {
            _ = try await makeClient().user(token: "t")
            XCTFail("expected an error")
        } catch let error as AccountError {
            XCTAssertEqual(error, .unauthorised)
            XCTAssertTrue(error.isUnauthorised)
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }
}
