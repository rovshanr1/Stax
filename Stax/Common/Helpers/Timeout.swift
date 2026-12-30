//
//  Timeout.swift
//  Stax
//

import Foundation

struct TimeoutError: LocalizedError {
    var errorDescription: String? { "The operation timed out." }
}

/// Returns as soon as the time is up, even if the operation ignores cancellation.
/// Firestore callbacks do: they never arrive while the device is offline.
func withTimeout<T>(seconds: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
    let gate = ContinuationGate()
    
    return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, Error>) in
        let timeoutTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, gate.tryClose() else { return }
            continuation.resume(throwing: TimeoutError())
        }
        
        Task {
            do {
                let result = try await operation()
                guard gate.tryClose() else { return }
                timeoutTask.cancel()
                continuation.resume(returning: result)
            } catch {
                guard gate.tryClose() else { return }
                timeoutTask.cancel()
                continuation.resume(throwing: error)
            }
        }
    }
}

private final class ContinuationGate {
    private var isOpen = true
    
    func tryClose() -> Bool {
        guard isOpen else { return false }
        isOpen = false
        return true
    }
}
