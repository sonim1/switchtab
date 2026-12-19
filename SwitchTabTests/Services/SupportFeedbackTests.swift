import XCTest
@testable import SwitchTab

final class SupportFeedbackTests: XCTestCase {
    private func feedback(email: String = "user+mac@example.com", message: String = "첫 줄\nsecond line") -> SupportFeedback {
        SupportFeedback(version: "1.2.0", build: "120", email: email, message: message)
    }

    func testRequestContainsOnlyTheDisclosedFields() throws {
        let value = feedback(email: " user+mac@example.com ")
        let request = try value.request()
        XCTAssertEqual(request.url?.absoluteString, "https://switchtab.royjen.com/api/feedback")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let data = try XCTUnwrap(request.httpBody)
        let payload = try JSONDecoder().decode([String: String].self, from: data)
        XCTAssertEqual(payload, [
            "service": "SwitchTab", "version": "1.2.0", "build": "120",
            "os": value.os, "architecture": value.architecture,
            "email": "user+mac@example.com", "message": "첫 줄\nsecond line"
        ])
        XCTAssertTrue(value.os.hasPrefix("macOS "))
        #if arch(arm64)
        XCTAssertEqual(value.architecture, "Apple Silicon")
        #endif
    }

    func testRejectsEmptyOrUnsafeFieldsBeforeNetworking() {
        for email in ["", "plain", "a@b", "x..y@domain.test", "x@y..test", "x@-y.com", "a@b.com,me@b.com",
                      "a@b.com\r\nBcc: bad@example.com", "a@b.com\n", String(repeating: "a", count: 65) + "@b.com"] {
            XCTAssertThrowsError(try feedback(email: email).request(), email)
        }
        for message in ["", "\n \t", "zero\u{0000}byte", String(repeating: "a", count: 8193)] {
            XCTAssertThrowsError(try feedback(message: message).request())
        }
        XCTAssertTrue(feedback(message: String(repeating: "a", count: 8192)).isValid)
    }

    func testOnlyAnAcceptedSubmissionShowsSuccess() throws {
        for status in [200, 301, 404, 422, 429, 503] {
            XCTAssertThrowsError(try SupportFeedback.checkStatus(status))
        }
        XCTAssertNoThrow(try SupportFeedback.checkStatus(204))
    }
}
