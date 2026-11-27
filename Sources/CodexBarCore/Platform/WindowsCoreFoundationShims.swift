#if os(Windows)
import Foundation

// swift-corelibs-foundation does not export a `CoreFoundation` module on Windows.
// Shared parsers only need CF's boolean type check to tell JSON `true`/`false` apart
// from the numbers 1/0, so provide that narrow subset with the same spelling.

public typealias CFTypeID = UInt
public typealias CFTypeRef = AnyObject

private let windowsCFBooleanTypeID: CFTypeID = 1
private let windowsCFOtherTypeID: CFTypeID = 0

public func CFBooleanGetTypeID() -> CFTypeID {
    windowsCFBooleanTypeID
}

/// JSONSerialization on Windows returns the shared `NSNumber(value: Bool)` singletons for JSON booleans.
public func CFGetTypeID(_ value: CFTypeRef?) -> CFTypeID {
    guard let number = value as? NSNumber else { return windowsCFOtherTypeID }
    if number === NSNumber(value: true) || number === NSNumber(value: false) {
        return windowsCFBooleanTypeID
    }
    return windowsCFOtherTypeID
}
#endif
