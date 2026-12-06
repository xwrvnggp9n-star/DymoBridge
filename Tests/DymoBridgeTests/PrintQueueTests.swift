import XCTest
@testable import dymo_bridge

/// The parts of PrintQueue that need no CUPS: matching, error reasons, messages.
final class PrintQueueTests: XCTestCase {

    private let turbo = CUPSQueue(name: "DYMO_LabelWriter_550_Turbo", description: "DYMO LabelWriter 550 Turbo", enabled: true)
    private let desk = CUPSQueue(name: "DYMO_LabelWriter_450", description: "Front Desk 450", enabled: true)

    func testMatchByDescriptionIgnoresCaseSpacesAndPunctuation() {
        XCTAssertEqual(PrintQueue.match(printerName: "dymo labelwriter 550 turbo", queues: [desk, turbo])?.name, turbo.name)
        XCTAssertEqual(PrintQueue.match(printerName: "Front-Desk 450", queues: [turbo, desk])?.name, desk.name)
    }

    func testMatchByQueueName() {
        XCTAssertEqual(PrintQueue.match(printerName: "DYMO_LabelWriter_450", queues: [turbo, desk])?.name, desk.name)
    }

    func testUnknownPrinterFallsBackToTheFirstQueue() {
        XCTAssertEqual(PrintQueue.match(printerName: "Some Other Printer", queues: [desk, turbo])?.name, desk.name)
        XCTAssertEqual(PrintQueue.match(printerName: "", queues: [turbo, desk])?.name, turbo.name)
    }

    func testNoQueuesMeansNoMatch() {
        XCTAssertNil(PrintQueue.match(printerName: "DYMO LabelWriter 550 Turbo", queues: []))
    }

    func testErrorReasons() {
        for reason in ["com.dymo.busy-error", "media-jam-error", "offline-report", "paused", "shutdown",
                       "media-empty", "media-needed", "media-jam", "cover-open", "door-open",
                       "input-tray-missing", "timed-out"] {
            XCTAssertTrue(PrintQueue.isErrorReason(reason), reason)
        }
        for reason in ["none", "media-low-warning", "com.dymo.ready-report", "marker-supply-low-report", ""] {
            XCTAssertFalse(PrintQueue.isErrorReason(reason), reason)
        }
    }

    func testPausedMessageNamesTheQueueAndTheReasons() {
        let paused = PrinterStatus(state: PrinterStatus.stopped, reasons: ["offline-report", "paused"], message: "", acceptingJobs: true)
        let text = PrintQueue.pausedMessage(queue: "DYMO_LabelWriter_450", printer: paused)
        XCTAssertTrue(text.hasPrefix("Label not printed: the print queue DYMO_LabelWriter_450 is paused (offline-report, paused). "), text)
        XCTAssertTrue(text.hasSuffix("then print again."), text)
    }

    func testPausedMessageForAQueueThatRejectsJobs() {
        let rejecting = PrinterStatus(state: 3, reasons: [], message: "", acceptingJobs: false)
        let text = PrintQueue.pausedMessage(queue: "Q", printer: rejecting)
        XCTAssertTrue(text.hasPrefix("Label not printed: the print queue Q is not accepting jobs. "), text)
    }
}
