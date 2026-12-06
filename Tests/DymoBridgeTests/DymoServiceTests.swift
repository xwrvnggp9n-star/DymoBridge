import XCTest
import NIOHTTP1
@testable import dymo_bridge

/// The DLS routes that need no printer. Captures go to a temp directory.
final class DymoServiceTests: XCTestCase {

    private var dir: URL!
    private var service: DymoService!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("dymo-bridge-service-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var config = Config()
        config.captureDir = dir.path
        config.dryRun = true
        config.adjustTemplates = false
        config.printWait = 0
        service = DymoService(config: config)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: dir)
    }

    private func request(_ method: HTTPMethod = .POST, _ command: String, form: [String: String] = [:]) -> HTTPRequest {
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics)! }
        let body = form.map { "\(enc($0.key))=\(enc($0.value))" }.joined(separator: "&")
        let head = HTTPRequestHead(version: .http1_1, method: method, uri: "/DYMO/DLS/Printing/\(command)")
        return HTTPRequest(head: head, body: Data(body.utf8))
    }

    private func text(_ response: HTTPResponse) -> String {
        String(decoding: response.body, as: UTF8.self)
    }

    /// The capture folders written so far, by name.
    private func captures() throws -> [String] {
        let root = dir.appendingPathComponent("captures")
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
    }

    private func captured(_ file: String, in folder: String) throws -> String {
        try String(contentsOf: dir.appendingPathComponent("captures").appendingPathComponent(folder).appendingPathComponent(file), encoding: .utf8)
    }

    func testPreflightIsAnEmpty200() {
        let response = service.handle(request(.OPTIONS, "PrintLabel"))
        XCTAssertEqual(response.status, 200)
        XCTAssertTrue(response.body.isEmpty)
    }

    func testStatusConnectedMatchesAnyCase() {
        for command in ["StatusConnected", "statusconnected", "STATUSCONNECTED"] {
            let response = service.handle(request(.GET, command))
            XCTAssertEqual(response.status, 200)
            XCTAssertEqual(text(response), "true")
        }
        XCTAssertTrue(try captures().isEmpty)
    }

    func testUnknownCommandAnswersTrueAndIsCaptured() throws {
        let response = service.handle(request(.POST, "GetJobStatus", form: ["jobId": "7"]))
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual(text(response), "true")
        let folders = try captures()
        XCTAssertEqual(folders.count, 1)
        XCTAssertTrue(folders[0].hasSuffix("-unknown-getjobstatus"), folders[0])
        XCTAssertEqual(try captured("body.raw", in: folders[0]), "jobId=7")
        XCTAssertTrue(try captured("request.txt", in: folders[0]).hasPrefix("POST /DYMO/DLS/Printing/GetJobStatus"))
    }

    func testRenderLabelReturnsAQuotedBase64PNG() throws {
        let xml = try testdata("sample-label.xml")
        let response = service.handle(request(.POST, "RenderLabel", form: ["labelXml": xml]))
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual(response.contentType, "application/json; charset=utf-8")
        let body = text(response)
        XCTAssertTrue(body.hasPrefix("\"") && body.hasSuffix("\""))
        let png = try XCTUnwrap(Data(base64Encoded: String(body.dropFirst().dropLast())))
        let px = try decode(png)
        XCTAssertEqual(px.width, 1050)
        XCTAssertEqual(px.height, 329)
        XCTAssertGreaterThan(px.darkCount, 2000)

        // The label that was sent is captured exactly, form decoding included.
        let folder = try XCTUnwrap(captures().first { $0.hasSuffix("-render") })
        XCTAssertEqual(try captured("labelXml.xml", in: folder), xml)
    }

    func testRenderLabelWithNoLabelOrABadOneIsA500() {
        XCTAssertEqual(service.handle(request(.POST, "RenderLabel")).status, 500)
        XCTAssertEqual(service.handle(request(.POST, "RenderLabel", form: ["labelXml": "<Envelope></Envelope>"])).status, 500)
    }

    func testPrintLabelWithNoLabelFailsWithAMessageTheBrowserShows() throws {
        let response = service.handle(request(.POST, "PrintLabel", form: ["printerName": "DYMO LabelWriter 550"]))
        XCTAssertEqual(response.status, 500)
        XCTAssertEqual(response.reason, "Label Not Printed")
        XCTAssertEqual(text(response), "Label not printed: the request contained no label")

        let folder = try XCTUnwrap(captures().first { $0.hasSuffix("-print") })
        XCTAssertEqual(try captured("printerName.txt", in: folder), "DYMO LabelWriter 550")
        XCTAssertEqual(try captured("result.txt", in: folder), "FAILED Label not printed: the request contained no label\n")
    }

    func testPrintLabelWithALabelItCannotParseFails() throws {
        let response = service.handle(request(.POST, "PrintLabel", form: ["labelXml": "<Envelope></Envelope>"]))
        XCTAssertEqual(response.status, 500)
        XCTAssertEqual(response.reason, "Label Not Printed")
        XCTAssertTrue(text(response).hasPrefix("Label not printed: label parse error: unsupported root <Envelope>"), text(response))
    }
}
