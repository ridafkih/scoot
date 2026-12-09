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

    private static var isHidden = false

    static func hide() {
        guard !isHidden else {
            return
        }

        let connection = _CGSDefaultConnection()
        _ = CGSSetConnectionProperty(connection, connection, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
        CGDisplayHideCursor(CGMainDisplayID())
        isHidden = true
    }

    static func show() {
        guard isHidden else {
            return
        }

        CGDisplayShowCursor(CGMainDisplayID())
        isHidden = false
    }

}
