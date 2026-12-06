import XCTest
@testable import GogoKit

final class AccountClientTests: XCTestCase {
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
        let session = URLSession(configuration: configuration)
        // Endpoints are hard-coded in the client; the stub protocol intercepts them.
        return AccountClient(session: session)
    }

    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    func testLoginPostsCredentialsAndDecodesToken() async throws {
        StubProtocol.handler = { request in
            XCTAssertEqual(request.url?.path, "/user/login")
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            return (200, Data(#"{"code":200,"message":"ok","data":{"token":"abc123"}}"#.utf8))
        }

        let token = try await makeClient().login(email: "a@b.c", password: "Secret1")
        XCTAssertEqual(token, "abc123")
    }

    func testWrongCredentialsMapToReadableError() async {
        StubProtocol.handler = { _ in
            (200, Data(#"{"code":50022,"message":""}"#.utf8))
        }

        do {
            _ = try await makeClient().login(email: "a@b.c", password: "nope")
            XCTFail("expected an error")
        } catch let error as AccountError {
            XCTAssertEqual(error, .api(code: 50022, message: ""))
            XCTAssertEqual(error.errorDescription, "Wrong email or password.")
            XCTAssertFalse(error.isUnauthorised)
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }

    func testExpiredTokenIsFlaggedAsUnauthorised() async {
        StubProtocol.handler = { _ in
            (200, Data(#"{"code":3001,"message":""}"#.utf8))
        }

        do {
            _ = try await makeClient().user(token: "expired")
            XCTFail("expected an error")
        } catch let error as AccountError {
            XCTAssertTrue(error.isUnauthorised)
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }

    func testScooterListCarriesBluetoothAddress() async throws {
        StubProtocol.handler = { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer abc123")
            let json = #"""
            {"code":200,"message":"","data":[
              {"id":"42","carName":"GOGO One","bluetooth":"A4:C1:38:12:34:56","modelId":"m1","modelCode":"GOG","img":"x"}
            ]}
            """#
            return (200, Data(json.utf8))
        }

        let scooters = try await makeClient().scooters(token: "abc123")
        XCTAssertEqual(scooters.count, 1)
        XCTAssertEqual(scooters.first?.bluetooth, "A4:C1:38:12:34:56")
        XCTAssertEqual(scooters.first?.carName, "GOGO One")
    }

    func testHTTPErrorBecomesTransportError() async {
        StubProtocol.handler = { _ in (503, Data()) }

        do {
            _ = try await makeClient().user(token: "t")
            XCTFail("expected an error")
        } catch let error as AccountError {
            XCTAssertEqual(error, .transport("HTTP 503"))
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }
}
