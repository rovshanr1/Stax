//
//  CallLog.swift
//  StaxTests
//

/// Shared between mocks when a test checks the order of calls across services.
@MainActor
final class CallLog {
    private(set) var calls: [String] = []
    func add(_ call: String) { calls.append(call) }
}
