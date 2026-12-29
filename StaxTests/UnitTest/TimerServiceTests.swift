//
//  TimerServiceTests.swift
//  StaxTests
//

import XCTest
@testable import Stax

@MainActor
final class TimerServiceTests: XCTestCase {

    //MARK: - Rest timer
    func test_restTimer_start_isRunningWithFullProgress() {
        let sut = RestTimerService()
        defer { sut.stop() }

        sut.start(for: 60)

        guard case .running(let remaining, let progress, _) = sut.currentState else {
            return XCTFail("Expected running, got \(sut.currentState)")
        }
        XCTAssertEqual(remaining, 60, accuracy: 1)
        XCTAssertEqual(progress, 1, accuracy: 0.02)
    }

    func test_restTimer_reachesFinished() async {
        let sut = RestTimerService()
        sut.start(for: 0.15)

        await waitUntil { sut.currentState == .finished }
    }

    func test_restTimer_stop_isIdle() {
        let sut = RestTimerService()
        sut.start(for: 60)

        sut.stop()

        XCTAssertEqual(sut.currentState, .idle)
    }

    func test_restTimer_zeroDuration_cancelsRunningTimer() {
        let sut = RestTimerService()
        sut.start(for: 60)

        sut.start(for: 0)

        XCTAssertEqual(sut.currentState, .idle)
    }

    //MARK: - Workout timer
    func test_workoutTimer_continuesFromInitialTime() async {
        let sut = WorkoutTimerService()
        sut.setInitialTime(100)
        XCTAssertEqual(sut.secondsElapsed, 100)

        sut.start()
        await waitUntil(timeout: 4) { sut.secondsElapsed > 100 }
        sut.stop()

        XCTAssertEqual(sut.secondsElapsed, 101, accuracy: 0.9)
    }
}
