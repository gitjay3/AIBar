import Foundation

/// PATH-style list handling that matches the host platform.
///
/// POSIX keeps the historical behavior exactly: `:`-separated entries under the `PATH` key, absolute entries start
/// with `/`. Windows uses `;`, a case-insensitive `Path` key, drive-letter or UNC absolute paths, and `PATHEXT`
/// extensions for launchable files.
public enum PathList {
    #if os(Windows)
    public static let separator: Character = ";"
    #else
    public static let separator: Character = ":"
    #endif

    public static func entries(_ value: String) -> [String] {
        value.split(separator: self.separator).map(String.init)
    }

    public static func join(_ entries: [String]) -> String {
        entries.joined(separator: String(self.separator))
    }

    /// The PATH value from an environment dictionary. Windows environment names are case-insensitive.
    public static func value(in environment: [String: String]) -> String? {
        #if os(Windows)
        if let exact = environment["PATH"] { return exact }
        return environment.first { $0.key.caseInsensitiveCompare("PATH") == .orderedSame }?.value
        #else
        environment["PATH"]
        #endif
    }

    /// Sets PATH, dropping differently-cased duplicates that Windows would otherwise resolve unpredictably.
    public static func set(_ value: String, in environment: inout [String: String]) {
        #if os(Windows)
        for key in environment.keys where key != "PATH" && key.caseInsensitiveCompare("PATH") == .orderedSame {
            environment.removeValue(forKey: key)
        }
        #endif
        environment["PATH"] = value
    }

    /// Whether a PATH entry is absolute (relative entries depend on an untrusted invocation directory).
    public static func isAbsoluteDirectory(_ path: String) -> Bool {
        #if os(Windows)
        let scalars = Array(path.unicodeScalars)
        let offset = scalars.first == "/" ? 1 : 0
        if scalars.count >= offset + 3,
           CharacterSet.letters.contains(scalars[offset]),
           scalars[offset + 1] == ":",
           scalars[offset + 2] == "\\" || scalars[offset + 2] == "/"
        {
            return true
        }
        return path.hasPrefix("\\\\") || path.hasPrefix("//")
        #else
        path.hasPrefix("/")
        #endif
    }

    /// Whether a command name already names a path rather than a bare tool name.
    public static func containsPathSeparator(_ name: String) -> Bool {
        #if os(Windows)
        name.contains("/") || name.contains("\\")
        #else
        name.contains("/")
        #endif
    }

    /// Whether `path` is an existing, launchable regular file.
    ///
    /// Windows Foundation reports `isExecutableFile == true` for missing `.com`/`.cmd` paths (swift-institute/Issues#248),
    /// so existence is checked explicitly there.
    public static func isLaunchableFile(_ path: String, fileManager: FileManager) -> Bool {
        #if os(Windows)
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            return false
        }
        #endif
        return fileManager.isExecutableFile(atPath: path)
    }

    /// Candidate file names for a bare tool name inside one directory.
    public static func candidates(for binary: String, in directory: String) -> [String] {
        #if os(Windows)
        let trimmed = directory.hasSuffix("\\") || directory.hasSuffix("/") ? String(directory.dropLast()) : directory
        let base = "\(trimmed)\\\(binary)"
        let extensions = self.executableExtensions()
        let lowered = binary.lowercased()
        if extensions.contains(where: { lowered.hasSuffix($0) }) {
            return [base]
        }
        return extensions.map { base + $0 }
        #else
        ["\(directory.hasSuffix("/") ? String(directory.dropLast()) : directory)/\(binary)"]
        #endif
    }

    #if os(Windows)
    /// Launchable extensions in `PATHEXT` order, limited to the ones `Process` can start directly.
    static func executableExtensions(
        environment: [String: String] = ProcessInfo.processInfo.environment) -> [String]
    {
        let supported: Set<String> = [".exe", ".com", ".cmd", ".bat"]
        let configured = environment.first { $0.key.caseInsensitiveCompare("PATHEXT") == .orderedSame }?.value
            .split(separator: ";")
            .map { $0.lowercased() }
            .filter { supported.contains($0) } ?? []
        return configured.isEmpty ? [".exe", ".cmd", ".bat", ".com"] : configured
    }
    #endif

    /// Wraps `.cmd`/`.bat` shims in `cmd.exe /d /c` on Windows because Win32 `CreateProcessW` only runs PE binaries.
    public static func launchCommand(
        binary: String,
        arguments: [String],
        environment: [String: String] = ProcessInfo.processInfo.environment) -> (executableURL: URL, arguments: [String])
    {
        #if os(Windows)
        let lowered = binary.lowercased()
        if lowered.hasSuffix(".cmd") || lowered.hasSuffix(".bat") {
            let comspec = environment.first { $0.key.caseInsensitiveCompare("COMSPEC") == .orderedSame }?.value
                ?? "C:\\Windows\\System32\\cmd.exe"
            return (URL(fileURLWithPath: comspec), ["/d", "/c", binary] + arguments)
        }
        #else
        _ = environment
        #endif
        return (URL(fileURLWithPath: binary), arguments)
    }
}
