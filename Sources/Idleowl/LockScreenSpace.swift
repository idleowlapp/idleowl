import AppKit

/// The functions of the private SkyLight framework that put a window above the lock screen; there is no
/// public way to. They're looked up at run time, so a macOS without one of them only costs the badge
/// its place there. It's all of them or nothing: a macOS that dropped one may have changed the others.
struct SkyLight {
    struct Unavailable: Error, Equatable {
        let reason: String
    }

    typealias Lookup = (_ symbol: String) -> UnsafeMutableRawPointer?

    private static let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"

    let mainConnectionID: @convention(c) () -> Int32
    let spaceCreate: @convention(c) (_ connection: Int32, _ one: Int32, _ options: CFDictionary?) -> UInt64
    let spaceDestroy: @convention(c) (_ connection: Int32, _ space: UInt64) -> Void
    let spaceSetAbsoluteLevel: @convention(c) (_ connection: Int32, _ space: UInt64, _ level: Int32) -> Void
    let spaceGetAbsoluteLevel: @convention(c) (_ connection: Int32, _ space: UInt64) -> Int32
    let showSpaces: @convention(c) (_ connection: Int32, _ spaces: CFArray) -> Void
    let spaceAddWindowsAndRemoveFromSpaces:
        @convention(c) (_ connection: Int32, _ space: UInt64, _ windows: CFArray, _ mask: Int32) -> Void
    let copySpacesForWindows:
        @convention(c) (_ connection: Int32, _ mask: Int32, _ windows: CFArray) -> Unmanaged<CFArray>?

    static func load() -> Result<SkyLight, Unavailable> {
        guard let handle = dlopen(path, RTLD_LAZY) else {
            return .failure(Unavailable(reason: "SkyLight didn't load"))
        }
        return load { dlsym(handle, $0) }
    }

    static func load(lookup: Lookup) -> Result<SkyLight, Unavailable> {
        var missing: [String] = []
        func function<Function>(_ symbol: String, as type: Function.Type) -> Function? {
            guard let address = lookup(symbol) else {
                missing.append(symbol)
                return nil
            }
            return unsafeBitCast(address, to: type)
        }

        let mainConnectionID = function("SLSMainConnectionID", as: (@convention(c) () -> Int32).self)
        let spaceCreate = function(
            "SLSSpaceCreate", as: (@convention(c) (Int32, Int32, CFDictionary?) -> UInt64).self)
        let spaceDestroy = function("SLSSpaceDestroy", as: (@convention(c) (Int32, UInt64) -> Void).self)
        let spaceSetAbsoluteLevel = function(
            "SLSSpaceSetAbsoluteLevel", as: (@convention(c) (Int32, UInt64, Int32) -> Void).self)
        let spaceGetAbsoluteLevel = function(
            "SLSSpaceGetAbsoluteLevel", as: (@convention(c) (Int32, UInt64) -> Int32).self)
        let showSpaces = function("SLSShowSpaces", as: (@convention(c) (Int32, CFArray) -> Void).self)
        let spaceAddWindowsAndRemoveFromSpaces = function(
            "SLSSpaceAddWindowsAndRemoveFromSpaces",
            as: (@convention(c) (Int32, UInt64, CFArray, Int32) -> Void).self)
        let copySpacesForWindows = function(
            "SLSCopySpacesForWindows", as: (@convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?).self)

        guard let mainConnectionID, let spaceCreate, let spaceDestroy, let spaceSetAbsoluteLevel,
              let spaceGetAbsoluteLevel, let showSpaces, let spaceAddWindowsAndRemoveFromSpaces,
              let copySpacesForWindows else {
            return .failure(Unavailable(reason: "SkyLight has no \(missing.joined(separator: ", "))"))
        }
        return .success(SkyLight(
            mainConnectionID: mainConnectionID,
            spaceCreate: spaceCreate,
            spaceDestroy: spaceDestroy,
            spaceSetAbsoluteLevel: spaceSetAbsoluteLevel,
            spaceGetAbsoluteLevel: spaceGetAbsoluteLevel,
            showSpaces: showSpaces,
            spaceAddWindowsAndRemoveFromSpaces: spaceAddWindowsAndRemoveFromSpaces,
            copySpacesForWindows: copySpacesForWindows
        ))
    }
}

/// A space above the lock screen, for as long as this object lives. Windows added to it show there.
final class LockScreenSpace {
    /// Where macOS puts notifications on the lock screen, which is itself at 300.
    private static let level: Int32 = 400
    /// The current spaces, the others and those of full-screen apps.
    private static let userSpaces: Int32 = 7
    /// Those, and the ones made by programs, such as this one.
    private static let allSpaces: Int32 = 15

    private static let skyLight = SkyLight.load()

    private let skyLight: SkyLight
    private let connection: Int32
    private let id: UInt64

    /// Throws `SkyLight.Unavailable` if this macOS doesn't let it, having changed nothing.
    convenience init() throws {
        try self.init(skyLight: Self.skyLight.get())
    }

    init(skyLight: SkyLight) throws {
        let connection = skyLight.mainConnectionID()
        guard connection != 0 else {
            throw SkyLight.Unavailable(reason: "no connection to the window server")
        }
        let id = skyLight.spaceCreate(connection, 1, nil)
        guard id != 0 else {
            throw SkyLight.Unavailable(reason: "the window server made no space")
        }
        // What the calls return isn't documented, so it's what they did that is checked.
        skyLight.spaceSetAbsoluteLevel(connection, id, Self.level)
        let level = skyLight.spaceGetAbsoluteLevel(connection, id)
        guard level == Self.level else {
            skyLight.spaceDestroy(connection, id)
            throw SkyLight.Unavailable(reason: "the space is at level \(level), not \(Self.level)")
        }
        skyLight.showSpaces(connection, [id] as CFArray)
        self.skyLight = skyLight
        self.connection = connection
        self.id = id
    }

    isolated deinit {
        skyLight.spaceDestroy(connection, id)
    }

    /// Moves a window that is on screen here, and says whether it's here now.
    func add(_ window: NSWindow) -> Bool {
        guard window.windowNumber > 0 else { return false }
        let windows = [window.windowNumber] as CFArray
        skyLight.spaceAddWindowsAndRemoveFromSpaces(connection, id, windows, Self.userSpaces)
        let spaces = skyLight.copySpacesForWindows(connection, Self.allSpaces, windows)?
            .takeRetainedValue() as? [NSNumber]
        return spaces?.contains { $0.uint64Value == id } == true
    }
}
