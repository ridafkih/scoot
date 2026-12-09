import Cocoa

private typealias CGSConnectionID = Int32

@_silgen_name("_CGSDefaultConnection")
private func _CGSDefaultConnection() -> CGSConnectionID

@_silgen_name("CGSSetConnectionProperty")
private func CGSSetConnectionProperty(
    _ connection: CGSConnectionID,
    _ targetConnection: CGSConnectionID,
    _ key: CFString,
    _ value: CFTypeRef
) -> CGError

@MainActor
enum SystemCursor {

    private static var hideCount = 0

    static func hide() {
        let connection = _CGSDefaultConnection()
        _ = CGSSetConnectionProperty(connection, connection, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
        CGDisplayHideCursor(CGMainDisplayID())
        hideCount += 1
    }

    static func show() {
        while hideCount > 0 {
            CGDisplayShowCursor(CGMainDisplayID())
            hideCount -= 1
        }
    }

}
