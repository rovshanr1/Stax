//
//  XCTestCase+WaitUntil.swift
//  StaxTests
//

import XCTest

extension XCTestCase {
    /// Polls until the condition is true. Repository saves and view-model tasks are asynchronous.
    @MainActor
    func waitUntil(timeout: TimeInterval = 2,
                   file: StaticString = #filePath,
                   line: UInt = #line,
                   _ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline {
                XCTFail("Condition not met within \(timeout) seconds", file: file, line: line)
                return
            }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }
}
