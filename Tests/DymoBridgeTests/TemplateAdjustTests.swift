import XCTest
@testable import dymo_bridge

final class TemplateAdjustTests: XCTestCase {

    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("dymo-bridge-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        // The rules are process-wide: leave none loaded for the next test.
        try load(#"{"rules": []}"#, rules: 0)
        try FileManager.default.removeItem(at: dir)
    }

    /// Loads a rules file and checks it took effect. A file that fails to decode
    /// leaves the previous rules in place, which would make a test pass or fail
    /// on another test's rules.
    private func load(_ json: String, rules expected: Int = 1) throws {
        let file = dir.appendingPathComponent("adjust-\(UUID().uuidString).json")
        try json.write(to: file, atomically: true, encoding: .utf8)
        TemplateAdjust.load(path: file.path)
        let decoded = try JSONDecoder().decode(AdjustRules.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.rules.count, expected)
        XCTAssertEqual(TemplateAdjust.rules?.rules.count, expected)
        XCTAssertEqual(TemplateAdjust.rules?.rules.first?.trigger.objectExists, decoded.rules.first?.trigger.objectExists)
    }

    private func assertUntouched(_ label: Label, file: StaticString = #filePath, line: UInt = #line) throws {
        let original = try sample()
        XCTAssertEqual(label.objects.map(\.name), original.objects.map(\.name), file: file, line: line)
        XCTAssertEqual(label.objects.map(\.bounds), original.objects.map(\.bounds), file: file, line: line)
        XCTAssertEqual(label.objects.map { fontSize($0) }, original.objects.map { fontSize($0) }, file: file, line: line)
    }

    private func sample() throws -> Label {
        try LabelParser.parseLabel(xml: testdata("sample-label.xml"))
    }

    private func fontSize(_ obj: LabelObject) -> Double? {
        guard case .text(let runs, _, _, _) = obj.kind else { return nil }
        return runs.first?.fontSize
    }

    func testRuleRemovesMovesAndScales() throws {
        try load("""
        {"rules": [{"trigger": {"objectExists": "Details"},
                    "remove": ["Barcode"],
                    "objects": {"PatientName": {"x": 10, "y": 20, "w": 30, "h": 40, "fontScale": 2}}}]}
        """)
        var label = try sample()
        TemplateAdjust.apply(&label)
        XCTAssertEqual(label.objects.map(\.name), ["PatientName", "Details"])
        XCTAssertEqual(label.objects[0].bounds, CGRect(x: 10, y: 20, width: 30, height: 40))
        XCTAssertEqual(fontSize(label.objects[0]), 28)
        // An object the rule does not name keeps its place and size.
        XCTAssertEqual(label.objects[1].bounds, CGRect(x: 150, y: 560, width: 4740, height: 500))
        XCTAssertEqual(fontSize(label.objects[1]), 10)
    }

    func testPlacementChangesOnlyTheFieldsItGives() throws {
        try load(#"{"rules": [{"trigger": {"objectExists": "Barcode"}, "objects": {"Barcode": {"y": 900}}}]}"#)
        var label = try sample()
        TemplateAdjust.apply(&label)
        XCTAssertEqual(label.objects[2].bounds, CGRect(x: 600, y: 900, width: 3840, height: 420))
    }

    func testRuleIsSkippedWhenItsTriggerObjectIsAbsent() throws {
        try load(#"{"rules": [{"trigger": {"objectExists": "Signature"}, "remove": ["Barcode"]}]}"#)
        var label = try sample()
        TemplateAdjust.apply(&label)
        try assertUntouched(label)
    }

    func testRuleIsSkippedOnAnotherPaper() throws {
        try load(#"{"rules": [{"trigger": {"objectExists": "Details", "paperName": "30334 2-1/4 in x 1-1/4 in"}, "remove": ["Barcode"]}]}"#)
        var label = try sample()
        TemplateAdjust.apply(&label)
        try assertUntouched(label)
    }

    func testPaperNameMatchIgnoresCaseAndSurroundingSpaces() throws {
        try load(#"{"rules": [{"trigger": {"objectExists": "Details", "paperName": "30252 ADDRESS"}, "remove": ["Barcode"]}]}"#)
        var label = try sample()
        label.paperName = "  30252 Address "
        TemplateAdjust.apply(&label)
        XCTAssertEqual(label.objects.map(\.name), ["PatientName", "Details"])
    }
}
