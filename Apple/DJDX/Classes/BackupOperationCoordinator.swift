import Foundation

actor BackupOperationCoordinator {

    private var lastOperation: Task<Void, Never>?

    func run<Value: Sendable>(_ operation: @escaping @Sendable () async throws -> Value) async throws -> Value {
        let previous = lastOperation
        let task = Task {
            await previous?.value
            try Task.checkCancellation()
            return try await operation()
        }
        lastOperation = Task { _ = try? await task.value }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }
}
