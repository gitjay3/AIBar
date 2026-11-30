#if os(Windows)
import Foundation

/// Windows stand-in for the POSIX `SpawnedProcessGroup`: the same surface over `Foundation.Process`.
/// Windows has no process groups, so termination walks the launched PID's descendant tree instead.
package final class SpawnedProcessGroup: @unchecked Sendable {
    private let process: Process?
    private let termination: ProcessTermination
    package let pid: pid_t
    package var processGroup: pid_t? { nil }

    private init(process: Process?, pid: pid_t, termination: ProcessTermination = ProcessTermination()) {
        self.process = process
        self.pid = pid
        self.termination = termination
    }

    package static func launch(
        binary: String,
        arguments: [String],
        environment: [String: String],
        stdoutPipe: Pipe,
        stderrPipe: Pipe) throws -> SpawnedProcessGroup
    {
        let process = Process()
        let launch = PathList.launchCommand(binary: binary, arguments: arguments, environment: environment)
        process.executableURL = launch.executableURL
        process.arguments = launch.arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        let termination = ProcessTermination()
        process.terminationHandler = { termination.resolve($0.terminationStatus) }
        do {
            try process.run()
        } catch {
            throw SubprocessRunnerError.launchFailed(error.localizedDescription)
        }
        stdoutPipe.fileHandleForWriting.closeFile()
        stderrPipe.fileHandleForWriting.closeFile()
        return SpawnedProcessGroup(process: process, pid: process.processIdentifier, termination: termination)
    }

    package static func adopt(pid: pid_t, outputFileDescriptors _: [Int32]) -> SpawnedProcessGroup {
        SpawnedProcessGroup(process: nil, pid: pid)
    }

    package var isRunning: Bool {
        if let process { return process.isRunning }
        return TTYProcessTreeTerminator.processIdentity(for: self.pid) != nil
    }

    package var terminationStatus: Int32? {
        guard let process, !process.isRunning else { return nil }
        return process.terminationStatus
    }

    @discardableResult
    package func terminateSynchronously(grace _: TimeInterval = 0.4) -> Int32? {
        self.killTree()
        return self.finishSynchronously()
    }

    @discardableResult
    package func finishSynchronously(timeout: TimeInterval = 1) -> Int32? {
        let deadline = Date().addingTimeInterval(max(0, timeout))
        while self.isRunning, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        return self.terminationStatus
    }

    @discardableResult
    package func terminate(grace _: TimeInterval = 0.4) async -> Int32? {
        self.killTree()
        await self.finish()
        return self.terminationStatus
    }

    package func terminateResidualProcesses(grace _: TimeInterval = 0.4) async {
        for pid in TTYProcessTreeTerminator.descendantPIDs(of: self.pid) {
            kill(pid, SIGKILL)
        }
    }

    package func finish() async {
        guard self.process != nil else { return }
        _ = await self.termination.wait()
    }

    private func killTree() {
        TTYProcessTreeTerminator.terminateProcessTree(rootPID: self.pid, processGroup: nil, signal: SIGKILL)
    }
}
#endif
