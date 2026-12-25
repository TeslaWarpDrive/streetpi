import XCTest
@testable import StreetPi

@MainActor
final class HomeFieldEditorTests: XCTestCase {
    func testSavedCommentStartsUnchangedAndCanBeCleared() {
        let fields = HomeFieldEditor.RequiredFields.editing(saved: "Desk")
        XCTAssertEqual(fields.initialFirst, "Desk")
        XCTAssertFalse(fields.allowsReview(first: fields.initialFirst, second: ""))
        XCTAssertFalse(fields.allowsReview(first: " Desk\n", second: ""))
        XCTAssertTrue(fields.allowsReview(first: "", second: ""))
        XCTAssertTrue(fields.allowsReview(first: "Printer", second: ""))
    }

    func testEmptyCommentRequiresANewNote() {
        let fields = HomeFieldEditor.RequiredFields.editing(saved: "")
        XCTAssertEqual(fields.initialFirst, "")
        XCTAssertFalse(fields.allowsReview(first: " \n", second: ""))
        XCTAssertTrue(fields.allowsReview(first: "Desk", second: ""))
    }

    func testNewRecordsStartBlankAndKeepTheirRequiredFields() {
        let first = HomeFieldEditor.RequiredFields.first
        let both = HomeFieldEditor.RequiredFields.both
        XCTAssertEqual(first.initialFirst, "")
        XCTAssertEqual(both.initialFirst, "")
        XCTAssertFalse(first.allowsReview(first: " ", second: "Desk"))
        XCTAssertTrue(first.allowsReview(first: "192.0.2.1", second: ""))
        XCTAssertFalse(both.allowsReview(first: "192.0.2.1", second: " "))
        XCTAssertTrue(both.allowsReview(first: "192.0.2.1", second: "desk.test"))
    }
}
