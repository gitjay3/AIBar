#if os(Windows)
import WinSDK

/// Windows has no process groups, so a caller that kills the CLI with `TerminateProcess` (the desktop app's
/// refresh deadline, Task Manager) would leave provider CLIs and their helpers running. Putting the CLI in a
/// kill-on-close job ties every descendant to the CLI's lifetime: children join the job automatically, and the
/// kernel closes the last job handle when this process exits, terminating the rest of the tree.
public enum WindowsChildProcessJob {
    @discardableResult
    public static func containDescendants() -> Bool {
        // Default security attributes: the handle is not inheritable, so no child can keep the job alive.
        guard let job = CreateJobObjectW(nil, nil) else { return false }
        var limits = JOBOBJECT_EXTENDED_LIMIT_INFORMATION()
        limits.BasicLimitInformation.LimitFlags = DWORD(JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE)
        let configured = SetInformationJobObject(
            job,
            JobObjectExtendedLimitInformation,
            &limits,
            DWORD(MemoryLayout<JOBOBJECT_EXTENDED_LIMIT_INFORMATION>.size))
        // Jobs nest since Windows 8, so this also works when a launcher already placed the CLI in a job.
        guard configured, AssignProcessToJobObject(job, GetCurrentProcess()) else {
            CloseHandle(job)
            return false
        }
        // Keep the handle open for the life of the process; closing it would terminate the CLI itself.
        return true
    }
}
#endif
