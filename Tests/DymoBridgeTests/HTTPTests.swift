import XCTest
import NIOHTTP1
@testable import dymo_bridge

final class HTTPTests: XCTestCase {

    func testParseURLEncoded() {
        let parsed = HTTPRequest.parseURLEncoded("a=1&b=two+words&c=%3Cx%3E%26&empty=&flag&k=v=w")
        XCTAssertEqual(parsed, ["a": "1", "b": "two words", "c": "<x>&", "empty": "", "flag": "", "k": "v=w"])
    }

    func testParseURLEncodedSkipsABadKeyAndBlanksABadValue() {
        XCTAssertEqual(HTTPRequest.parseURLEncoded("%zz=1&ok=%zz&fine=yes"), ["ok": "", "fine": "yes"])
        XCTAssertEqual(HTTPRequest.parseURLEncoded(""), [:])
    }

    func testRequestSplitsPathQueryAndHeaders() {
        var head = HTTPRequestHead(version: .http1_1, method: .POST,
                                   uri: "/DYMO/DLS/Printing/Render%20Label?printerName=Front+Desk&n=2")
        head.headers.add(name: "Content-Type", value: "application/x-www-form-urlencoded")
        let req = HTTPRequest(head: head, body: Data("labelXml=%3CDieCutLabel%2F%3E&copies=1".utf8))
        XCTAssertEqual(req.method, "POST")
        XCTAssertEqual(req.path, "/DYMO/DLS/Printing/Render Label")
        XCTAssertEqual(req.query, ["printerName": "Front Desk", "n": "2"])
        XCTAssertEqual(req.headers, ["content-type": "application/x-www-form-urlencoded"])
        XCTAssertEqual(req.formParams, ["labelXml": "<DieCutLabel/>", "copies": "1"])
    }

    func testRequestWithNoQueryAndABodyThatIsNotText() {
        let head = HTTPRequestHead(version: .http1_1, method: .GET, uri: "/DYMO/DLS/Printing/StatusConnected")
        let req = HTTPRequest(head: head, body: Data([0xFF, 0xFE, 0xFD]))
        XCTAssertEqual(req.path, "/DYMO/DLS/Printing/StatusConnected")
        XCTAssertTrue(req.query.isEmpty)
        XCTAssertTrue(req.formParams.isEmpty)
    }

    func testEscapeXML() {
        XCTAssertEqual(escapeXML("Tom & \"Jerry\" <b>"), "Tom &amp; &quot;Jerry&quot; &lt;b&gt;")
        // The ampersand is escaped first, so an existing entity is not left half-escaped.
        XCTAssertEqual(escapeXML("&lt;"), "&amp;lt;")
        XCTAssertEqual(escapeXML("DYMO LabelWriter 550"), "DYMO LabelWriter 550")
    }
}
