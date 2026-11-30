#if os(Windows)
import Foundation
import ucrt
import WinSDK

// Narrow POSIX spellings used by the shared Core/CLI code, mapped onto the Windows CRT and Win32.
// Keep this file limited to calls whose Windows behavior matches what the call sites rely on.

/// WinSDK (pulled in by winsqlite3.h) also defines `UUID`; keep Foundation's within this module.
public typealias UUID = Foundation.UUID

public typealias pid_t = Int32
public typealias mode_t = UInt16
public typealias uid_t = Int16

// Windows has no fd-level close-on-exec, symlink-follow or non-blocking open flags; CRT fds are not inherited
// by `Process` children, so these are safe no-ops here.
public let O_CLOEXEC: Int32 = 0
public let O_NOFOLLOW: Int32 = 0
public let O_NONBLOCK: Int32 = 0

/// Strips the RFC 8089 leading "/" that Swift 6 Foundation's `URL.path` prepends before a drive letter ("/C:/...").
private func windowsNormalizedPath(_ path: UnsafePointer<CChar>) -> UnsafePointer<CChar> {
    if path[0] == CChar(UInt8(ascii: "/")),
       path[1] != 0,
       path[2] == CChar(UInt8(ascii: ":"))
    {
        return path.advanced(by: 1)
    }
    return path
}

/// Shadows the CRT `open`, which defaults to text mode and would rewrite line endings; always binary here.
public func open(_ path: UnsafePointer<CChar>, _ flags: Int32, _ mode: Int32 = 0) -> Int32 {
    var descriptor: Int32 = -1
    let writable = (mode == 0 && (flags & O_CREAT) != 0) || (mode & 0o200) != 0
    let permission = writable ? _S_IREAD | _S_IWRITE : _S_IREAD
    let error = _sopen_s(&descriptor, windowsNormalizedPath(path), flags | _O_BINARY, _SH_DENYNO, Int32(permission))
    return error == 0 ? descriptor : -1
}

public func open(_ path: UnsafePointer<CChar>, _ flags: Int32, _ mode: some BinaryInteger) -> Int32 {
    open(path, flags, Int32(truncatingIfNeeded: mode))
}

@discardableResult
public func write(_ descriptor: Int32, _ buffer: UnsafeRawPointer?, _ count: Int) -> Int {
    Int(ucrt._write(descriptor, buffer, UInt32(clamping: count)))
}

public func read(_ descriptor: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int) -> Int {
    Int(ucrt._read(descriptor, buffer, UInt32(clamping: count)))
}

/// Positioned I/O via seek + read/write. Unlike POSIX it moves the file offset; callers here use fds privately.
public func pread(_ descriptor: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int, _ offset: some BinaryInteger) -> Int {
    guard _lseeki64(descriptor, Int64(offset), SEEK_SET) >= 0 else { return -1 }
    return read(descriptor, buffer, count)
}

public func pwrite(_ descriptor: Int32, _ buffer: UnsafeRawPointer?, _ count: Int, _ offset: some BinaryInteger) -> Int {
    guard _lseeki64(descriptor, Int64(offset), SEEK_SET) >= 0 else { return -1 }
    return write(descriptor, buffer, count)
}

public func ftruncate(_ descriptor: Int32, _ length: some BinaryInteger) -> Int32 {
    _chsize_s(descriptor, Int64(length)) == 0 ? 0 : -1
}

public func fsync(_ descriptor: Int32) -> Int32 {
    _commit(descriptor)
}

public func mkdir(_ path: UnsafePointer<CChar>, _: mode_t) -> Int32 {
    _mkdir(windowsNormalizedPath(path))
}

public func chmod(_ path: UnsafePointer<CChar>, _ mode: mode_t) -> Int32 {
    _chmod(windowsNormalizedPath(path), mode & 0o200 == 0 ? _S_IREAD : _S_IREAD | _S_IWRITE)
}

/// Shadows the CRT `rename`, which fails when the destination exists; POSIX callers rely on atomic replace.
public func rename(_ source: UnsafePointer<CChar>, _ destination: UnsafePointer<CChar>) -> Int32 {
    guard MoveFileExA(
        windowsNormalizedPath(source),
        windowsNormalizedPath(destination),
        DWORD(MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH))
    else {
        _set_errno(GetLastError() == DWORD(ERROR_ACCESS_DENIED) ? EACCES : EIO)
        return -1
    }
    return 0
}

public let S_IRUSR: mode_t = 0o400
public let S_IWUSR: mode_t = 0o200

// Windows files carry ACLs, not owner IDs or mode bits: the CRT reports `st_uid == 0`, so the current
// user is 0 as well, and chmod-style tightening is left to the profile directory's inherited ACL.
public func getuid() -> uid_t { 0 }
public func geteuid() -> uid_t { 0 }
@discardableResult
public func fchmod(_: Int32, _: mode_t) -> Int32 { 0 }

public let LOCK_EX: Int32 = 2
public let LOCK_NB: Int32 = 4
public let LOCK_UN: Int32 = 8

/// `flock(2)` over `LockFileEx` on the descriptor's OS handle (whole-file byte-range lock).
public func flock(_ descriptor: Int32, _ operation: Int32) -> Int32 {
    let rawHandle = _get_osfhandle(descriptor)
    guard rawHandle != -1, let handle = HANDLE(bitPattern: rawHandle) else {
        _set_errno(EBADF)
        return -1
    }
    var overlapped = OVERLAPPED()
    if operation & LOCK_UN != 0 {
        return UnlockFileEx(handle, 0, DWORD.max, DWORD.max, &overlapped) ? 0 : -1
    }
    var flags: DWORD = operation & LOCK_EX != 0 ? DWORD(LOCKFILE_EXCLUSIVE_LOCK) : 0
    if operation & LOCK_NB != 0 { flags |= DWORD(LOCKFILE_FAIL_IMMEDIATELY) }
    guard LockFileEx(handle, flags, 0, DWORD.max, DWORD.max, &overlapped) else {
        _set_errno(GetLastError() == DWORD(ERROR_LOCK_VIOLATION) ? EWOULDBLOCK : EACCES)
        return -1
    }
    return 0
}

// The CRT has no symlink-aware stat; NTFS reparse points are already rejected by Foundation callers.
public let AT_FDCWD: Int32 = -100
public let AT_SYMLINK_NOFOLLOW: Int32 = 0x100

public func lstat(_ path: UnsafePointer<CChar>, _ info: UnsafeMutablePointer<stat>) -> Int32 {
    stat(windowsNormalizedPath(path), info)
}

public func fstatat(_: Int32, _ path: UnsafePointer<CChar>, _ info: UnsafeMutablePointer<stat>, _: Int32) -> Int32 {
    stat(windowsNormalizedPath(path), info)
}

/// Darwin-style timestamp accessors; the CRT records whole seconds only.
extension stat {
    public var st_mtimespec: timespec { timespec(tv_sec: self.st_mtime, tv_nsec: 0) }
    public var st_ctimespec: timespec { timespec(tv_sec: self.st_ctime, tv_nsec: 0) }
}

@discardableResult
public func setenv(_ name: UnsafePointer<CChar>, _ value: UnsafePointer<CChar>, _ overwrite: Int32) -> Int32 {
    if overwrite == 0, getenv(name) != nil { return 0 }
    return _putenv_s(name, value) == 0 ? 0 : -1
}

public let PATH_MAX: Int32 = 32767
public let SIGKILL: Int32 = 9
public let SIGHUP: Int32 = 1
public let SIGPIPE: Int32 = 13

/// `realpath(3)` via the CRT's `_fullpath`; callers already fall back to Foundation when this fails.
/// Like POSIX, a nil `resolved` returns a `malloc`ed buffer the caller releases with `free`.
@discardableResult
public func realpath(
    _ path: UnsafePointer<CChar>,
    _ resolved: UnsafeMutablePointer<CChar>?) -> UnsafeMutablePointer<CChar>?
{
    let normalized = windowsNormalizedPath(path)
    guard GetFileAttributesA(normalized) != INVALID_FILE_ATTRIBUTES else { return nil }
    guard let resolved else { return _fullpath(nil, normalized, 0) }
    return _fullpath(resolved, normalized, Int(PATH_MAX))
}

/// Stable volume + file index identity for Windows, where UCRT `stat().st_ino` is always 0.
func windowsFileIdentityComponents(handle: HANDLE) -> (device: UInt64, inode: UInt64)? {
    var info = BY_HANDLE_FILE_INFORMATION()
    guard GetFileInformationByHandle(handle, &info) else { return nil }
    let fileIndex = (UInt64(info.nFileIndexHigh) << 32) | UInt64(info.nFileIndexLow)
    return (device: UInt64(info.dwVolumeSerialNumber), inode: fileIndex)
}

func windowsFileIdentityComponents(at url: URL) -> (device: UInt64, inode: UInt64)? {
    url.withUnsafeFileSystemRepresentation { pointer in
        guard let pointer else { return nil }
        let wide = String(cString: pointer).utf16 + [0]
        let handle = wide.withUnsafeBufferPointer { buffer in
            CreateFileW(
                buffer.baseAddress,
                0,
                DWORD(FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE),
                nil,
                DWORD(OPEN_EXISTING),
                DWORD(FILE_FLAG_BACKUP_SEMANTICS),
                nil)
        }
        guard let handle, handle != INVALID_HANDLE_VALUE else { return nil }
        defer { CloseHandle(handle) }
        return windowsFileIdentityComponents(handle: handle)
    }
}

func windowsFileIdentity(handle: HANDLE) -> String? {
    guard let components = windowsFileIdentityComponents(handle: handle) else { return nil }
    return "\(components.device):\(components.inode)"
}

func windowsFileIdentity(descriptor: Int32) -> String? {
    let rawHandle = _get_osfhandle(descriptor)
    guard rawHandle != -1, let handle = HANDLE(bitPattern: rawHandle) else { return nil }
    return windowsFileIdentity(handle: handle)
}

func windowsFileIdentity(at url: URL) -> String? {
    guard let components = windowsFileIdentityComponents(at: url) else { return nil }
    return "\(components.device):\(components.inode)"
}

@discardableResult
public func usleep(_ microseconds: UInt32) -> Int32 {
    Sleep(DWORD(max(1, (UInt64(microseconds) + 999) / 1000)))
    return 0
}

// Windows has no POSIX process groups. Reporting "no group" makes the shared code fall back to
// signalling the root PID and its enumerated descendants, which is what Windows supports.
public func getpgrp() -> pid_t { 0 }
public func getpgid(_: pid_t) -> pid_t { -1 }
@discardableResult
public func setpgid(_: pid_t, _: pid_t) -> Int32 { -1 }

/// `kill(2)` subset: signal 0 probes for existence, any other signal terminates the process.
/// Windows has no catchable termination signal for arbitrary processes, so SIGTERM is not graceful here.
@discardableResult
public func kill(_ pid: Int32, _ signal: Int32) -> Int32 {
    guard pid > 0 else {
        _set_errno(ESRCH)
        return -1
    }
    let access = signal == 0
        ? DWORD(PROCESS_QUERY_LIMITED_INFORMATION)
        : DWORD(PROCESS_TERMINATE | PROCESS_QUERY_LIMITED_INFORMATION)
    guard let handle = OpenProcess(access, false, DWORD(pid)) else {
        _set_errno(GetLastError() == DWORD(ERROR_ACCESS_DENIED) ? EPERM : ESRCH)
        return -1
    }
    defer { CloseHandle(handle) }
    if signal == 0 {
        var exitCode: DWORD = 0
        guard GetExitCodeProcess(handle, &exitCode), exitCode == DWORD(STILL_ACTIVE) else {
            _set_errno(ESRCH)
            return -1
        }
        return 0
    }
    return TerminateProcess(handle, 1) ? 0 : -1
}
#endif
