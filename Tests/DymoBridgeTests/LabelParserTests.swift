import XCTest
@testable import dymo_bridge

/// Reads a file from the repo's testdata/ folder.
func testdata(_ name: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent("testdata").appendingPathComponent(name), encoding: .utf8)
}

/// A landscape 30252 Address label holding the given <ObjectInfo> blocks.
func labelXML(_ objectInfos: String, paper: String = "30252 Address") -> String {
    """
    <?xml version="1.0" encoding="utf-8"?>
    <DieCutLabel Version="8.0" Units="twips">
      <PaperOrientation>Landscape</PaperOrientation>
      <PaperName>\(paper)</PaperName>
      <DrawCommands><RoundRectangle X="0" Y="0" Width="1581" Height="5040" Rx="270" Ry="270" /></DrawCommands>
      \(objectInfos)
    </DieCutLabel>
    """
}

final class LabelParserTests: XCTestCase {

    func testSampleLabelGeometry() throws {
        let label = try LabelParser.parseLabel(xml: testdata("sample-label.xml"))
        XCTAssertEqual(label.paperName, "30252 Address")
        XCTAssertTrue(label.isLandscape)
        XCTAssertEqual(label.dieCutWidthTwips, 1581)
        XCTAssertEqual(label.dieCutHeightTwips, 5040)
        // Landscape: the canvas is the die-cut turned on its side.
        XCTAssertEqual(label.canvasWidthTwips, 5040)
        XCTAssertEqual(label.canvasHeightTwips, 1581)
    }

    func testSampleLabelObjects() throws {
        let label = try LabelParser.parseLabel(xml: testdata("sample-label.xml"))
        XCTAssertEqual(label.objects.map(\.name), ["PatientName", "Details", "Barcode"])

        let name = label.objects[0]
        XCTAssertEqual(name.bounds, CGRect(x: 150, y: 100, width: 4740, height: 450))
        XCTAssertEqual(name.rotation, 0)
        guard case .text(let runs, let hAlign, let vAlign, let fit) = name.kind else {
            return XCTFail("PatientName should be a text object")
        }
        XCTAssertEqual(runs.count, 1)
        XCTAssertEqual(runs[0].text, "TEST PATIENT")
        XCTAssertEqual(runs[0].fontFamily, "Arial")
        XCTAssertEqual(runs[0].fontSize, 14)
        XCTAssertTrue(runs[0].bold)
        XCTAssertFalse(runs[0].italic)
        XCTAssertFalse(runs[0].underline)
        XCTAssertEqual(hAlign, .left)
        XCTAssertEqual(vAlign, .top)
        XCTAssertEqual(fit, .shrink)

        let barcode = label.objects[2]
        XCTAssertEqual(barcode.bounds, CGRect(x: 600, y: 1080, width: 3840, height: 420))
        guard case .barcode(let text, let type, let showText) = barcode.kind else {
            return XCTFail("Barcode should be a barcode object")
        }
        XCTAssertEqual(text, "MRN12345")
        XCTAssertEqual(type, "Code128Auto")
        XCTAssertTrue(showText)
    }

    func testMissingPaperAndDieCutFallBackToTheAddressLabel() throws {
        let label = try LabelParser.parseLabel(xml: "<DieCutLabel Version=\"8.0\" Units=\"twips\"></DieCutLabel>")
        XCTAssertEqual(label.paperName, "30252 Address")
        XCTAssertTrue(label.isLandscape)
        XCTAssertEqual(label.dieCutWidthTwips, 1581)
        XCTAssertEqual(label.dieCutHeightTwips, 5040)
        XCTAssertTrue(label.objects.isEmpty)
    }

    func testPortraitCanvasMatchesTheDieCut() throws {
        let xml = """
        <DieCutLabel><PaperOrientation>Portrait</PaperOrientation>
        <DrawCommands><Rectangle X="0" Y="0" Width="1581" Height="5040" /></DrawCommands></DieCutLabel>
        """
        let label = try LabelParser.parseLabel(xml: xml)
        XCTAssertFalse(label.isLandscape)
        XCTAssertEqual(label.canvasWidthTwips, 1581)
        XCTAssertEqual(label.canvasHeightTwips, 5040)
    }

    func testDieCutGivenWideSideFirstIsStoredNarrowSideFirst() throws {
        let xml = """
        <DieCutLabel><DrawCommands><Rectangle X="0" Y="0" Width="5040" Height="1581" /></DrawCommands></DieCutLabel>
        """
        let label = try LabelParser.parseLabel(xml: xml)
        XCTAssertEqual(label.dieCutWidthTwips, 1581)
        XCTAssertEqual(label.dieCutHeightTwips, 5040)
    }

    func testUnsupportedRootThrows() {
        XCTAssertThrowsError(try LabelParser.parseLabel(xml: "<Envelope></Envelope>")) { error in
            guard let parseError = error as? LabelParseError else {
                return XCTFail("expected LabelParseError, got \(error)")
            }
            XCTAssertTrue(parseError.description.contains("unsupported root <Envelope>"))
        }
    }

    func testTextObjectDefaultsAndRotation() throws {
        let xml = labelXML("""
        <ObjectInfo><TextObject><Rotation>Rotation90</Rotation></TextObject>
        <Bounds X="1" Y="2" Width="3" Height="4" /></ObjectInfo>
        """)
        let obj = try XCTUnwrap(LabelParser.parseLabel(xml: xml).objects.first)
        XCTAssertEqual(obj.name, "TextObject", "an object with no <Name> is named after its element")
        XCTAssertEqual(obj.rotation, 90)
        XCTAssertEqual(obj.bounds, CGRect(x: 1, y: 2, width: 3, height: 4))
        guard case .text(let runs, let hAlign, let vAlign, let fit) = obj.kind else {
            return XCTFail("expected a text object")
        }
        XCTAssertTrue(runs.isEmpty)
        XCTAssertEqual(hAlign, .left)
        XCTAssertEqual(vAlign, .middle)
        XCTAssertEqual(fit, .shrink)
    }

    func testBarcodeDefaultsAndHiddenText() throws {
        let xml = labelXML("""
        <ObjectInfo><BarcodeObject><Name>B</Name><Text>ABC</Text><TextPosition>None</TextPosition></BarcodeObject>
        <Bounds X="0" Y="0" Width="10" Height="10" /></ObjectInfo>
        """)
        let obj = try XCTUnwrap(LabelParser.parseLabel(xml: xml).objects.first)
        guard case .barcode(let text, let type, let showText) = obj.kind else {
            return XCTFail("expected a barcode object")
        }
        XCTAssertEqual(text, "ABC")
        XCTAssertEqual(type, "Code128Auto", "a barcode with no <Type> is Code 128")
        XCTAssertFalse(showText)
    }

    func testShapeAndImageAreReadAndUnknownObjectsAreSkipped() throws {
        let xml = labelXML("""
        <ObjectInfo><ShapeObject><Name>Line</Name><ShapeType>HorizontalLine</ShapeType></ShapeObject>
        <Bounds X="0" Y="0" Width="10" Height="10" /></ObjectInfo>
        <ObjectInfo><ImageObject><Name>Logo</Name><Image>QUJD</Image></ImageObject>
        <Bounds X="0" Y="0" Width="10" Height="10" /></ObjectInfo>
        <ObjectInfo><DateTimeObject><Name>Today</Name></DateTimeObject>
        <Bounds X="0" Y="0" Width="10" Height="10" /></ObjectInfo>
        """)
        let objects = try LabelParser.parseLabel(xml: xml).objects
        XCTAssertEqual(objects.map(\.name), ["Line", "Logo"])
        guard case .shape(let kind) = objects[0].kind else { return XCTFail("expected a shape") }
        XCTAssertEqual(kind, "HorizontalLine")
        guard case .image(let base64) = objects[1].kind else { return XCTFail("expected an image") }
        XCTAssertEqual(base64, "QUJD")
    }

    func testObjectInfoWithoutBoundsIsSkipped() throws {
        let xml = labelXML("<ObjectInfo><TextObject><Name>Lost</Name></TextObject></ObjectInfo>")
        XCTAssertTrue(try LabelParser.parseLabel(xml: xml).objects.isEmpty)
    }

    func testLabelSetRecords() throws {
        let records = LabelParser.parseLabelSet(xml: try testdata("sample-labelset.xml"))
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records[0].values["PatientName"], "DOE, JANE")
        XCTAssertEqual(records[0].values["Barcode"], "MRN98765")
        XCTAssertEqual(Set(records[0].values.keys), ["PatientName", "Details", "Barcode"])
    }

    func testLabelSetThatIsNotXMLIsEmpty() {
        XCTAssertTrue(LabelParser.parseLabelSet(xml: "").isEmpty)
    }

    func testPrintParams() {
        let given = LabelParser.parsePrintParams(
            xml: "<LabelWriterPrintParams><Copies>3</Copies><JobTitle>Specimen</JobTitle></LabelWriterPrintParams>")
        XCTAssertEqual(given.copies, 3)
        XCTAssertEqual(given.jobTitle, "Specimen")

        // Zero, negative or non-numeric copies and an empty title keep the defaults.
        for copies in ["0", "-2", "many"] {
            let p = LabelParser.parsePrintParams(
                xml: "<LabelWriterPrintParams><Copies>\(copies)</Copies><JobTitle></JobTitle></LabelWriterPrintParams>")
            XCTAssertEqual(p.copies, 1, "copies \(copies)")
            XCTAssertEqual(p.jobTitle, "DymoBridge label")
        }
        XCTAssertEqual(LabelParser.parsePrintParams(xml: "").copies, 1)
    }
}
