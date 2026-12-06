import XCTest
@testable import dymo_bridge

/// Rendering at 300 dpi: 1440 twips per inch, so 5040 x 1581 twips is 1050 x 329 px.
final class LabelRendererTests: XCTestCase {

    private func sample() throws -> Label {
        try LabelParser.parseLabel(xml: testdata("sample-label.xml"))
    }

    private func blank(objects: [LabelObject] = [], landscape: Bool = true,
                       width: Double = 1581, height: Double = 5040) -> Label {
        Label(paperName: "30252 Address", isLandscape: landscape,
              dieCutWidthTwips: width, dieCutHeightTwips: height, objects: objects)
    }

    // PatientName sits at y 100...550 twips: pixel rows 21..<115. Barcode at
    // x 600...4440, y 1080...1500 twips: columns 125..<925, rows 225..<313.
    private let nameRows = 21..<115
    private let barcodeColumns = 125..<925
    private let barcodeRows = 225..<313

    func testSampleRendersAt300Dpi() throws {
        let px = try decode(LabelRenderer.render(label: sample(), record: nil))
        XCTAssertEqual(px.width, 1050)
        XCTAssertEqual(px.height, 329)
        // Tagged as 300 dpi so CUPS prints it at its physical size. PNG stores the
        // resolution as whole pixels per metre, so the size comes back rounded.
        XCTAssertEqual(Double(px.width) * 72 / px.pointSize.width, 300, accuracy: 1)
        XCTAssertEqual(Double(px.height) * 72 / px.pointSize.height, 300, accuracy: 1)
    }

    func testPortraitLabelIsTall() throws {
        let px = try decode(LabelRenderer.render(label: blank(landscape: false), record: nil))
        XCTAssertEqual(px.width, 329)
        XCTAssertEqual(px.height, 1050)
    }

    func testLabelWithNoObjectsIsWhite() throws {
        let px = try decode(LabelRenderer.render(label: blank(), record: nil))
        XCTAssertEqual(px.darkCount, 0)
        XCTAssertEqual(Array(px.rgba[0..<4]), [255, 255, 255, 255])
    }

    func testSampleDrawsTheNameAndTheBarcodeWhereTheTemplatePutsThem() throws {
        let px = try decode(LabelRenderer.render(label: sample(), record: nil))
        XCTAssertGreaterThan(px.darkCount(x: 0..<525, y: nameRows), 200)
        XCTAssertGreaterThan(px.darkCount(x: barcodeColumns, y: barcodeRows), 2000)
        // Left of the barcode, on the barcode's rows, the label is empty.
        XCTAssertEqual(px.darkCount(x: 0..<100, y: barcodeRows), 0)
    }

    func testRecordValueReplacesTheTemplateText() throws {
        let label = try sample()
        let template = try decode(LabelRenderer.render(label: label, record: nil))
        let emptied = try decode(LabelRenderer.render(label: label, record: LabelRecord(values: ["PatientName": ""])))
        let longer = try decode(LabelRenderer.render(label: label, record: LabelRecord(values: ["PatientName": "TEST PATIENT WITH A MUCH LONGER NAME"])))

        let templateInk = template.darkCount(x: 0..<1050, y: nameRows)
        XCTAssertGreaterThan(templateInk, 200)
        XCTAssertEqual(emptied.darkCount(x: 0..<1050, y: nameRows), 0)
        // A different name draws different pixels. How many depends on the font and
        // on shrink-to-fit, so only the change is checked.
        XCTAssertGreaterThan(longer.darkCount(x: 0..<1050, y: nameRows), 200)
        XCTAssertGreaterThan(template.darkMismatches(longer), 100)
        // Objects the record does not name are drawn as the template has them.
        XCTAssertEqual(emptied.darkCount(x: barcodeColumns, y: barcodeRows),
                       template.darkCount(x: barcodeColumns, y: barcodeRows))
    }

    func testRecordValueReplacesTheBarcode() throws {
        let label = try sample()
        let template = try decode(LabelRenderer.render(label: label, record: nil))
        let other = try decode(LabelRenderer.render(label: label, record: LabelRecord(values: ["Barcode": "MRN99999"])))
        XCTAssertGreaterThan(template.darkMismatches(other), 500)
        XCTAssertEqual(template.darkCount(x: 0..<1050, y: nameRows), other.darkCount(x: 0..<1050, y: nameRows))
    }

    func testHorizontalLineIsDrawnAcrossTheMiddleOfItsBounds() throws {
        // Bounds y 700...900 twips: pixel rows 145.8...187.5, middle at 166.7. The line is 2 px thick.
        let line = LabelObject(name: "Rule", kind: .shape(kind: "HorizontalLine"),
                               bounds: CGRect(x: 0, y: 700, width: 5040, height: 200), rotation: 0)
        let px = try decode(LabelRenderer.render(label: blank(objects: [line]), record: nil))
        XCTAssertEqual(px.darkCount(x: 0..<1050, y: 166..<167), 1050)
        XCTAssertEqual(px.darkCount(x: 0..<1050, y: 0..<164), 0)
        XCTAssertEqual(px.darkCount(x: 0..<1050, y: 170..<329), 0)
    }

    func testCanvasSizeLimits() {
        XCTAssertThrowsError(try LabelRenderer.render(label: blank(width: 0, height: 0), record: nil))
        // 28800 twips is 6000 px: one past the limit.
        XCTAssertThrowsError(try LabelRenderer.render(label: blank(width: 1581, height: 28800), record: nil))
        XCTAssertNoThrow(try LabelRenderer.render(label: blank(width: 1581, height: 28700), record: nil))
    }

    func testRotate180MovesTopLeftInkToBottomRight() throws {
        let png = try LabelRenderer.render(label: sample(), record: LabelRecord(values: ["Details": "", "Barcode": ""]))
        let before = try decode(png)
        let after = try decode(LabelRenderer.rotate180(png: png))
        XCTAssertEqual(after.width, before.width)
        XCTAssertEqual(after.height, before.height)
        XCTAssertEqual(after.pointSize.width, before.pointSize.width, accuracy: 0.01)
        XCTAssertEqual(after.pointSize.height, before.pointSize.height, accuracy: 0.01)

        let ink = before.darkCount(x: 0..<525, y: 0..<165)
        XCTAssertGreaterThan(ink, 200)
        XCTAssertEqual(before.darkCount(x: 525..<1050, y: 164..<329), 0)
        XCTAssertEqual(after.darkCount(x: 0..<525, y: 0..<165), 0)
        XCTAssertEqual(Double(after.darkCount(x: 525..<1050, y: 164..<329)), Double(ink), accuracy: Double(ink) * 0.02)
    }

    func testRotate180TwiceGivesBackTheSameLabel() throws {
        let png = try LabelRenderer.render(label: sample(), record: nil)
        let twice = try LabelRenderer.rotate180(png: LabelRenderer.rotate180(png: png))
        let before = try decode(png)
        let after = try decode(twice)
        XCTAssertLessThanOrEqual(before.darkMismatches(after), before.width * before.height / 1000)
    }

    func testRotate180RejectsDataThatIsNotAPNG() {
        XCTAssertThrowsError(try LabelRenderer.rotate180(png: Data("not a png".utf8)))
    }
}
