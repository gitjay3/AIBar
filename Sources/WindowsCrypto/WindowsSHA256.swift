#if os(Windows)
import Foundation
import WinSDK

/// Lightweight Windows-only replacement for `swift-crypto`'s `SHA256` and `HMAC<SHA256>` using the OS-provided
/// CNG `bcrypt.dll` (`BCryptHash`), avoiding compiling 600+ C/C++ files of `CCryptoBoringSSL` on Windows.
public protocol HashFunction {
    associatedtype Digest: RandomAccessCollection where Digest.Element == UInt8
}

public struct SHA256Digest: RandomAccessCollection, ContiguousBytes, Equatable, Hashable, Sendable {
    public typealias Element = UInt8
    public typealias Index = Int

    private let bytes: [UInt8]

    fileprivate init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    public var startIndex: Int { 0 }
    public var endIndex: Int { self.bytes.count }
    public subscript(position: Int) -> UInt8 { self.bytes[position] }

    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        try self.bytes.withUnsafeBytes(body)
    }
}

public struct SymmetricKey: Sendable {
    fileprivate let bytes: Data

    public init<D: ContiguousBytes>(data: D) {
        self.bytes = data.withUnsafeBytes { Data($0) }
    }
}

public struct HashedAuthenticationCode<H: HashFunction>: RandomAccessCollection, ContiguousBytes, Equatable, Hashable, Sendable {
    public typealias Element = UInt8
    public typealias Index = Int

    private let bytes: [UInt8]

    fileprivate init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    public var startIndex: Int { 0 }
    public var endIndex: Int { self.bytes.count }
    public subscript(position: Int) -> UInt8 { self.bytes[position] }

    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        try self.bytes.withUnsafeBytes(body)
    }
}

private func cngHash(algHandle: BCRYPT_ALG_HANDLE?, key: Data?, data: Data, outputSize: Int) -> [UInt8] {
    var digest = [UInt8](repeating: 0, count: outputSize)
    var emptyInput: UInt8 = 0
    var emptyKey: UInt8 = 0
    let status: NTSTATUS = data.withUnsafeBytes { inputBuffer in
        withUnsafeMutablePointer(to: &emptyInput) { emptyInPtr in
            let inputPtr: UnsafeMutablePointer<UCHAR> = if let base = inputBuffer.baseAddress, !inputBuffer.isEmpty {
                UnsafeMutablePointer(mutating: base.assumingMemoryBound(to: UCHAR.self))
            } else {
                emptyInPtr
            }
            if let key {
                return key.withUnsafeBytes { keyBuffer in
                    withUnsafeMutablePointer(to: &emptyKey) { emptyKeyPtr in
                        let keyPtr: UnsafeMutablePointer<UCHAR> = if let base = keyBuffer.baseAddress, !keyBuffer.isEmpty {
                            UnsafeMutablePointer(mutating: base.assumingMemoryBound(to: UCHAR.self))
                        } else {
                            emptyKeyPtr
                        }
                        return digest.withUnsafeMutableBufferPointer { outBuffer in
                            BCryptHash(
                                algHandle,
                                keyPtr,
                                ULONG(keyBuffer.count),
                                inputPtr,
                                ULONG(inputBuffer.count),
                                outBuffer.baseAddress,
                                ULONG(outBuffer.count))
                        }
                    }
                }
            }
            return digest.withUnsafeMutableBufferPointer { outBuffer in
                BCryptHash(
                    algHandle,
                    nil,
                    0,
                    inputPtr,
                    ULONG(inputBuffer.count),
                    outBuffer.baseAddress,
                    ULONG(outBuffer.count))
            }
        }
    }
    precondition(status >= 0, "BCryptHash failed with NTSTATUS \(status)")
    return digest
}

public enum SHA256: HashFunction {
    public typealias Digest = SHA256Digest

    // BCRYPT_SHA256_ALG_HANDLE from Windows SDK bcrypt.h (Windows 10+).
    private static var algHandle: BCRYPT_ALG_HANDLE? { BCRYPT_ALG_HANDLE(bitPattern: 0x0000_0041) }

    public static func hash<D: DataProtocol>(data: D) -> SHA256Digest {
        SHA256Digest(cngHash(algHandle: Self.algHandle, key: nil, data: Data(data), outputSize: 32))
    }
}

public enum HMAC<H: HashFunction> {
    // BCRYPT_HMAC_SHA256_ALG_HANDLE from Windows SDK bcrypt.h (Windows 10+).
    private static var hmacSHA256Handle: BCRYPT_ALG_HANDLE? { BCRYPT_ALG_HANDLE(bitPattern: 0x0000_00B1) }

    public static func authenticationCode<D: DataProtocol>(
        for data: D,
        using key: SymmetricKey) -> HashedAuthenticationCode<H>
    {
        precondition(H.self == SHA256.self, "WindowsCrypto HMAC only implements SHA256")
        return HashedAuthenticationCode(cngHash(
            algHandle: Self.hmacSHA256Handle,
            key: key.bytes,
            data: Data(data),
            outputSize: 32))
    }
}
#endif
