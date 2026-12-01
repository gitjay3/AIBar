#if os(Windows)
import Foundation
import WinSDK

/// Process-tree queries for Windows, standing in for `/proc` (Linux) and libproc (Darwin).
enum WindowsProcessTable {
    /// Direct children of `parentPID`, from a Toolhelp32 snapshot.
    ///
    /// Windows reuses PIDs and keeps a child's parent PID after the parent exits, so a child whose creation time
    /// predates its recorded parent belongs to an earlier process that held the same PID; it is skipped.
    static func childPIDs(of parentPID: pid_t) -> [pid_t] {
        guard parentPID > 0 else { return [] }
        let parentCreation = self.creationTime(of: parentPID)
        var children: [pid_t] = []
        self.forEachProcess { entry in
            guard entry.th32ParentProcessID == DWORD(parentPID), entry.th32ProcessID != DWORD(parentPID) else {
                return
            }
            let pid = pid_t(bitPattern: UInt32(entry.th32ProcessID))
            if let parentCreation, let childCreation = self.creationTime(of: pid), childCreation < parentCreation {
                return
            }
            children.append(pid)
        }
        return children.sorted()
    }

    /// Creation time in 100 ns FILETIME units; together with the PID it identifies one process instance.
    static func creationTime(of pid: pid_t) -> UInt64? {
        guard pid > 0,
              let handle = OpenProcess(DWORD(PROCESS_QUERY_LIMITED_INFORMATION), false, DWORD(pid))
        else { return nil }
        defer { CloseHandle(handle) }
        var creation = FILETIME()
        var exit = FILETIME()
        var kernel = FILETIME()
        var user = FILETIME()
        guard GetProcessTimes(handle, &creation, &exit, &kernel, &user) else { return nil }
        var exitCode: DWORD = 0
        guard GetExitCodeProcess(handle, &exitCode), exitCode == DWORD(STILL_ACTIVE) else { return nil }
        return UInt64(creation.dwHighDateTime) << 32 | UInt64(creation.dwLowDateTime)
    }

    static func executablePath(of pid: pid_t) -> String? {
        guard pid > 0,
              let handle = OpenProcess(DWORD(PROCESS_QUERY_LIMITED_INFORMATION), false, DWORD(pid))
        else { return nil }
        defer { CloseHandle(handle) }
        var buffer = [WCHAR](repeating: 0, count: Int(MAX_PATH) * 4)
        var size = DWORD(buffer.count)
        guard QueryFullProcessImageNameW(handle, 0, &buffer, &size) else { return nil }
        return String(decoding: buffer.prefix(Int(size)), as: UTF16.self)
    }

    /// PIDs whose executable image name matches an Antigravity language server or CLI binary.
    /// Runs in ~1ms via Toolhelp32 so callers avoid spawning PowerShell when Antigravity isn't running.
    static func antigravityCandidatePIDs() -> [Int] {
        var pids: [Int] = []
        self.forEachProcess { entry in
            let name = withUnsafeBytes(of: entry.szExeFile) { raw -> String in
                let chars = raw.bindMemory(to: WCHAR.self)
                let length = chars.firstIndex(of: 0) ?? chars.count
                return String(decoding: chars.prefix(length), as: UTF16.self).lowercased()
            }
            if name.hasPrefix("language_server") ||
                name.hasPrefix("language-server") ||
                name == "agy.exe" ||
                name == "antigravity-cli.exe" ||
                name == "antigravity_cli.exe"
            {
                pids.append(Int(entry.th32ProcessID))
            }
        }
        return pids
    }

    private static func forEachProcess(_ body: (PROCESSENTRY32W) -> Void) {
        let snapshot = CreateToolhelp32Snapshot(DWORD(TH32CS_SNAPPROCESS), 0)
        guard let snapshot, snapshot != INVALID_HANDLE_VALUE else { return }
        defer { CloseHandle(snapshot) }
        var entry = PROCESSENTRY32W()
        entry.dwSize = DWORD(MemoryLayout<PROCESSENTRY32W>.size)
        guard Process32FirstW(snapshot, &entry) else { return }
        repeat {
            body(entry)
        } while Process32NextW(snapshot, &entry)
    }
}
#endif

#if os(Windows)
/// `opendir`/`readdir`-style cursor over a directory snapshot (names only, no `.`/`..`).
final class WindowsDirectoryStream {
    private var names: IndexingIterator<[String]>

    init?(path: String) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: path) else { return nil }
        self.names = names.sorted().makeIterator()
    }

    func next() -> String? {
        self.names.next()
    }
}
#endif
