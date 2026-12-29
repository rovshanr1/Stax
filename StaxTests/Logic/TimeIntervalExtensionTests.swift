//
//  TimeIntervalExtensionTests.swift
//  StaxTests
//

import XCTest
@testable import Stax

final class TimeIntervalExtensionTests: XCTestCase {

    func test_formatDuration_underOneHour() {
        XCTAssertEqual(TimeInterval(0).formatDuration(), "00s")
        XCTAssertEqual(TimeInterval(59).formatDuration(), "59s")
        XCTAssertEqual(TimeInterval(60).formatDuration(), "01m 00s")
        XCTAssertEqual(TimeInterval(3599).formatDuration(), "59m 59s")
    }

    func test_formatDuration_keepsHoursWhenMinutesAreZero() {
        XCTAssertEqual(TimeInterval(3600).formatDuration(), "01h 00m 00s")
        XCTAssertEqual(TimeInterval(3630).formatDuration(), "01h 00m 30s")
        XCTAssertEqual(TimeInterval(7200).formatDuration(), "02h 00m 00s")
    }

    func test_formatDuration_hoursAndMinutes() {
        XCTAssertEqual(TimeInterval(3660).formatDuration(), "01h 01m 00s")
    }
}
