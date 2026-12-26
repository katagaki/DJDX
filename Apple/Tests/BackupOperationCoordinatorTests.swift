import Foundation

private actor Recorder {
    private(set) var running = 0
    private(set) var mostRunning = 0
    private(set) var finished: [Int] = []

    func begin() {
        running += 1
        mostRunning = max(mostRunning, running)
    }

    func end(_ index: Int) {
        running -= 1
        finished.append(index)
    }
}

private struct ExpectedFailure: Error {}

@main
struct BackupOperationCoordinatorTests {
    static func main() async throws {
        try await runsOneAtATime()
        try await continuesAfterFailure()
        print("Backup operation coordinator tests passed")
    }

    private static func runsOneAtATime() async throws {
        let coordinator = BackupOperationCoordinator()
        let recorder = Recorder()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<5 {
                group.addTask {
                    try await coordinator.run {
                        await recorder.begin()
                        try await Task.sleep(for: .milliseconds(20))
                        await recorder.end(index)
                    }
                }
            }
            try await group.waitForAll()
        }
        let finished = await recorder.finished
        let mostRunning = await recorder.mostRunning
        expect(finished.sorted() == Array(0..<5), "Every operation must finish")
        expect(mostRunning == 1, "Operations must not overlap")
    }

    private static func continuesAfterFailure() async throws {
        let coordinator = BackupOperationCoordinator()
        do {
            try await coordinator.run { throw ExpectedFailure() }
            expect(false, "A failed operation must report its error")
        } catch is ExpectedFailure {}
        let value = try await coordinator.run { 1 }
        expect(value == 1, "An operation must run after an earlier one failed")
    }

    private static func expect(_ condition: Bool, _ message: String) {
        guard !condition else { return }
        print("FAILED: \(message)")
        exit(1)
    }
}
