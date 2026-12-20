import Foundation
import XCTest
@testable import IIJFetcher

final class GAPIHTTPClientTests: XCTestCase {
    private let token: HTTPStub.Reply = #"{"mioId":"MA0000000","token":"fixture-token"}"#

    func testFullRefresh_PreservesGAPISequenceAndForceUpdateScope() async throws {
        let names = ["lineInfo", "dataTraffic", "contract", "usageFee", "pastDataTraffic-hdc", "pastDataTraffic-hdd"]
        let stub = try HTTPStub([token] + names.map { .data(try gapiFixture($0)) })
        let client = MyIIJmioAPIClient(debugResponsesEnabled: false, persistSession: false, session: stub.session,
                                       appVersion: "9.8.7")
        let payload = try await client.fetchAll(credentials: fixtureCredentials, forceUpdate: true)
        XCTAssertEqual(payload.top.serviceInfoList.map(\.id), ["hdu00000001", "hdu00000002"])
        XCTAssertNil(payload.thirtyDayUsage, "Normal refresh must not request the legacy history table")

        let requests = stub.requests
        XCTAssertEqual(requests.compactMap { $0.url?.path }, [
            "/token", "/lineInfo", "/dataTraffic", "/contract", "/usageFee", "/pastDataTraffic", "/pastDataTraffic"
        ])
        guard requests.count == 7 else { return }
        let body = try JSONDecoder().decode([String: String].self, from: requests[0].bodyData())
        XCTAssertEqual(body, ["loginId": "fixture-id", "password": "fixture-password"])
        let headers = ["Cache-Control": "no-store", "Accept": "application/json", "Content-Type": "application/json",
                       "charset": "utf-8", "timeout": "45000"]
        let version = "appVersion=9.8.7"
        for request in requests {
            let path = request.url?.path
            let auth = path == "/token" ? version : "Bearer fixture-token," + version
            let traffic = ["/lineInfo", "/dataTraffic", "/pastDataTraffic"].contains(path)
            XCTAssertEqual(request.url?.host, "gapi.iijmio.jp")
            XCTAssertEqual(request.httpMethod, path == "/token" ? "POST" : "GET")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), auth)
            XCTAssertEqual(request.value(forHTTPHeaderField: "ForceUpdate"), traffic ? "1" : nil)
            for (key, value) in headers { XCTAssertEqual(request.value(forHTTPHeaderField: key), value, key) }
        }
        XCTAssertEqual(requests[2].query, ["dataDetailFlag": "1", "mainLineServiceCode": "hdu00000001"])
        XCTAssertEqual(requests[5].query, ["serviceCode": "hdc00000001"])
        XCTAssertEqual(requests[6].query, ["serviceCode": "hdd00000002", "lineServiceCode": "hdu00000002"])
    }

    func testTopRefresh_OnlyRequestsTrafficAndOmitsMissingMainLine() async throws {
        let stub = HTTPStub([token, #"{"lineInfo":{}}"#, #"{"dataTraffic":{}}"#])
        let result = try await stub.gapi.fetchTop(credentials: fixtureCredentials)
        XCTAssertTrue(result.top.serviceInfoList.isEmpty)
        XCTAssertTrue(result.dailyUsage.isEmpty)
        XCTAssertEqual(stub.requests.compactMap { $0.url?.path }, ["/token", "/lineInfo", "/dataTraffic"])
        XCTAssertEqual(stub.requests.last?.query, ["dataDetailFlag": "1"])
        XCTAssertTrue(stub.requests.allSatisfy { $0.value(forHTTPHeaderField: "ForceUpdate") == nil })
    }

    func testLogin_RejectsMissingCredentialsBeforeSendingAndIncompleteSessionsAfterLogin() async throws {
        let cases: [(Credentials, [HTTPStub.Reply])] = [
            (.init(mioId: "", password: "fixture"), []), (.init(mioId: "fixture", password: ""), []),
            (fixtureCredentials, [#"{"mioId":"fixture-id","token":""}"#]),
            (fixtureCredentials, [#"{"mioId":"","token":"fixture-token"}"#])
        ]
        for (input, replies) in cases {
            let stub = HTTPStub(replies)
            do {
                _ = try await stub.gapi.fetchTop(credentials: input)
                XCTFail("Expected invalid login")
            } catch MyIIJmioAPIError.invalidCredentials where replies.isEmpty {
                XCTAssertTrue(stub.requests.isEmpty)
            } catch MyIIJmioAPIError.invalidResponse where !replies.isEmpty {
                XCTAssertEqual(stub.requests.count, 1)
            }
        }
    }

    func testHTTPFailure_MapsStatusAndPropagatesTransportAndDecodingErrorsWithoutRetry() async throws {
        let replies: [HTTPStub.Reply] = [.http(401), .http(403), .http(505), .http(429), .http(500), "bad JSON", .timeout]
        for reply in replies {
            let stub = HTTPStub([reply])
            do {
                let _: GAPILineInfoResponse = try await stub.http.get(path: "/lineInfo", authorization: "fixture")
                XCTFail("Expected HTTP failure")
            } catch {
                switch (reply, error) {
                case (.http(401), MyIIJmioAPIError.invalidSession), (.http(403), MyIIJmioAPIError.invalidSession),
                     (.http(505), MyIIJmioAPIError.forcedUpdate), (.data, is DecodingError): break
                case (.http(let status), MyIIJmioAPIError.httpError(let code)) where [429, 500].contains(status):
                    XCTAssertEqual(code, status)
                case (.timeout, let error as URLError): XCTAssertEqual(error.code, .timedOut)
                default: XCTFail("Unexpected error for \(reply): \(error)")
                }
            }
            XCTAssertEqual(stub.requests.count, 1)
        }
    }

    func testHTTPQuery_FiltersNilAndEmptyValuesAndPreservesEscaping() async throws {
        let stub = HTTPStub([#"{"lineInfo":{}}"#])
        let _: GAPILineInfoResponse = try await stub.http.get(path: "/lineInfo", authorization: "fixture", query: [
            .init(name: "nil", value: nil), .init(name: "empty", value: ""), .init(name: "code", value: "a&b =日本語")
        ])
        XCTAssertEqual(stub.requests.first?.query, ["code": "a&b =日本語"])
    }
}

extension URLRequest {
    fileprivate var query: [String: String] {
        guard let url, let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return [:] }
        return items.reduce(into: [:]) { $0[$1.name] = $1.value ?? "" }
    }

    func bodyData() throws -> Data {
        if let httpBody { return httpBody }
        let stream = try XCTUnwrap(httpBodyStream)
        stream.open()
        defer { stream.close() }
        var data = Data(), buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(contentsOf: buffer.prefix(count))
        }
        return data
    }
}

/// セッションごとに応答列とリクエスト履歴を分離し、想定外の通信は即座に失敗させる。
final class HTTPStub {
    enum Reply: ExpressibleByStringLiteral {
        case data(Data), redirected(String, String), http(Int), timeout
        init(stringLiteral value: String) { self = .data(Data(value.utf8)) }
    }

    private static let header = "X-MioWidget-Test-ID"
    private static let lock = NSLock()
    private static var scripts: [String: (replies: ArraySlice<Reply>, requests: [URLRequest])] = [:]
    private let id = UUID().uuidString
    let session: URLSession
    var requests: [URLRequest] { Self.lock.withLock { Self.scripts[id]?.requests ?? [] } }
    var urls: [String] { requests.compactMap { $0.url?.absoluteString } }
    var gapi: MyIIJmioAPIClient {
        .init(debugResponsesEnabled: false, persistSession: false, session: session, appVersion: GAPIAppVersion.defaultValue)
    }
    var http: GAPIHTTPClient { .init(debugResponsesEnabled: false, session: session) }
    var member: MemberSiteClient { .init(session: session) }

    init(_ replies: [Reply]) {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Transport.self]
        config.httpAdditionalHeaders = [Self.header: id]
        session = URLSession(configuration: config)
        Self.lock.withLock { Self.scripts[id] = (replies[...], []) }
    }

    deinit {
        session.invalidateAndCancel()
        Self.lock.withLock { Self.scripts[id] = nil }
    }

    private static func next(_ request: URLRequest) throws -> Reply {
        try lock.withLock {
            guard let id = request.value(forHTTPHeaderField: header) else { throw URLError(.unsupportedURL) }
            scripts[id]?.requests.append(request)
            guard let reply = scripts[id]?.replies.popFirst() else { throw URLError(.badServerResponse) }
            return reply
        }
    }

    private final class Transport: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}

        override func startLoading() {
            do {
                let (status, data, endpoint) = switch try HTTPStub.next(request) {
                case .data(let data): (200, data, request.url)
                case .redirected(let url, let body): (200, Data(body.utf8), URL(string: url))
                case .http(let status): (status, Data(), request.url)
                case .timeout: throw URLError(.timedOut)
                }
                guard let url = endpoint,
                      let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)
                else { throw URLError(.badServerResponse) }
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }
    }
}
