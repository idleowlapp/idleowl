import AppKit

/// What the stand-ins for SkyLight's functions, which can't capture anything, were asked and answer.
nonisolated(unsafe) private var levelAnswer: Int32 = 400
nonisolated(unsafe) private var spaceAnswer: UInt64 = 7
nonisolated(unsafe) private var windowSpaces: [UInt64] = [7]
nonisolated(unsafe) private var destroyed: [UInt64] = []

@main
private enum LockScreenSpaceTests {
    private static let symbols: Set<String> = [
        "SLSMainConnectionID", "SLSSpaceCreate", "SLSSpaceDestroy", "SLSSpaceSetAbsoluteLevel",
        "SLSSpaceGetAbsoluteLevel", "SLSShowSpaces", "SLSSpaceAddWindowsAndRemoveFromSpaces",
        "SLSCopySpacesForWindows"
    ]

    private static let skyLight = SkyLight(
        mainConnectionID: { 1 },
        spaceCreate: { _, _, _ in spaceAnswer },
        spaceDestroy: { destroyed.append($1) },
        spaceSetAbsoluteLevel: { _, _, _ in },
        spaceGetAbsoluteLevel: { _, _ in levelAnswer },
        showSpaces: { _, _ in },
        spaceAddWindowsAndRemoveFromSpaces: { _, _, _, _ in },
        copySpacesForWindows: { _, _, _ in Unmanaged.passRetained(windowSpaces as CFArray) }
    )

    static func main() throws {
        testMissingSymbols()
        try testSpace()
        testRefusals()
        print("LockScreenSpaceTests passed")
    }

    private static func testMissingSymbols() {
        // Never called, only looked up.
        let somewhere = UnsafeMutableRawPointer(bitPattern: 0x1000)
        var asked: Set<String> = []
        let whole = SkyLight.load { asked.insert($0); return somewhere }
        precondition((try? whole.get()) != nil)
        precondition(asked == symbols)

        for symbol in symbols {
            let result = SkyLight.load { $0 == symbol ? nil : somewhere }
            guard case .failure(let unavailable) = result else { preconditionFailure("\(symbol) is needed") }
            precondition(unavailable.reason == "SkyLight has no \(symbol)")
        }
    }

    private static func testSpace() throws {
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        var space: LockScreenSpace? = try LockScreenSpace(skyLight: skyLight)
        precondition(space?.add(window) == true)
        windowSpaces = [1]
        precondition(space?.add(window) == false, "A window macOS left where it was isn't raised")
        precondition(destroyed.isEmpty)
        space = nil
        precondition(destroyed == [7], "The space goes with the object")
    }

    private static func testRefusals() {
        destroyed = []
        levelAnswer = 0
        precondition(refusal() == "the space is at level 0, not 400")
        precondition(destroyed == [7], "A space of no use isn't left behind")
        spaceAnswer = 0
        precondition(refusal() == "the window server made no space")
    }

    private static func refusal() -> String? {
        do {
            _ = try LockScreenSpace(skyLight: skyLight)
            return nil
        } catch {
            return (error as? SkyLight.Unavailable)?.reason
        }
    }
}
