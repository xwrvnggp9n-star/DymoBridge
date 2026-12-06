import XCTest
@testable import dymo_bridge

final class BarcodeTests: XCTestCase {

    func testSquareSymbologies() {
        XCTAssertTrue(Barcode.isSquareSymbology("QRCode"))
        XCTAssertTrue(Barcode.isSquareSymbology("DataMatrix"))
        XCTAssertTrue(Barcode.isSquareSymbology("aztec"))
        XCTAssertFalse(Barcode.isSquareSymbology("Code128Auto"))
        XCTAssertFalse(Barcode.isSquareSymbology("Code39"))
    }

    func testCode39Width() throws {
        // Code 39: every character is 9 elements, 3 wide (3 px) and 6 narrow (1 px),
        // so 15 px, with a 1 px gap between characters. "AB" is framed as *AB*:
        // 4 characters and 3 gaps.
        let image = try XCTUnwrap(Barcode.generate(text: "AB", type: "Code39"))
        XCTAssertEqual(image.width, 4 * 15 + 3)
        XCTAssertEqual(image.height, 40)
    }

    /// The top pixel row of a greyscale barcode: true where the pixel is black.
    private func bars(_ image: CGImage) throws -> [Bool] {
        let data = try XCTUnwrap(image.dataProvider?.data as Data?)
        XCTAssertEqual(image.bitsPerPixel, 8)
        return (0..<image.width).map { data[$0] < 128 }
    }

    private func pixels(_ image: CGImage) throws -> Data {
        try XCTUnwrap(image.dataProvider?.data as Data?)
    }

    func testCode39StartStopPattern() throws {
        // Empty text is just the start and stop characters, "**". The Code 39
        // asterisk is: narrow bar, wide space, narrow bar, narrow space, wide bar,
        // narrow space, wide bar, narrow space, narrow bar (wide = 3 px, narrow = 1 px).
        let star = "X...X.XXX.XXX.X"
        let expected = (star + "." + star).map { $0 == "X" }
        let image = try XCTUnwrap(Barcode.generate(text: "", type: "Code39"))
        XCTAssertEqual(try bars(image), expected)
    }

    func testCode39IsCaseInsensitive() throws {
        let lower = try XCTUnwrap(Barcode.generate(text: "ab", type: "Code39"))
        let upper = try XCTUnwrap(Barcode.generate(text: "AB", type: "Code39"))
        let other = try XCTUnwrap(Barcode.generate(text: "AC", type: "Code39"))
        XCTAssertEqual(try bars(lower), try bars(upper))
        XCTAssertNotEqual(try bars(upper), try bars(other))
    }

    func testCode39RejectsACharacterOutsideItsAlphabet() {
        XCTAssertNil(Barcode.generate(text: "A~B", type: "Code39"))
    }

    func testCode128AndQRRender() throws {
        let code128 = try XCTUnwrap(Barcode.generate(text: "MRN12345", type: "Code128Auto"))
        XCTAssertGreaterThan(code128.width, code128.height)
        let qr = try XCTUnwrap(Barcode.generate(text: "MRN12345", type: "QRCode"))
        XCTAssertEqual(qr.width, qr.height)
    }

    func testUnknownTypeFallsBackToCode128() throws {
        let fallback = try XCTUnwrap(Barcode.generate(text: "MRN12345", type: "Mystery"))
        let code128 = try XCTUnwrap(Barcode.generate(text: "MRN12345", type: "Code128Auto"))
        let other = try XCTUnwrap(Barcode.generate(text: "MRN12346", type: "Code128Auto"))
        XCTAssertEqual(try pixels(fallback), try pixels(code128))
        XCTAssertNotEqual(try pixels(code128), try pixels(other))
    }
}
