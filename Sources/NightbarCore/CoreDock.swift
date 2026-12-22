import CoreGraphics

/// The CoreDock functions Nightbar uses, looked up by name at run time.
///
/// CoreDock is the Dock's private interface in HIServices. It reports where the Dock is from a
/// copy each app keeps, which the Dock brings up to date through the app's main run loop, so
/// reading it costs next to nothing. AppKit signs the app up for those updates; a process without
/// an `NSApplication` keeps the Dock's place from its first read. If a future macOS removes a
/// function, `load` returns nil and Nightbar leaves the Dock alone.
struct CoreDock {
    typealias GetRect = @convention(c) (UnsafeMutablePointer<CGRect>) -> Void
    /// Returns a C `Boolean`.
    typealias GetAutoHideEnabled = @convention(c) () -> UInt8

    private static let path = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"

    let getRect: GetRect
    let getAutoHideEnabled: GetAutoHideEnabled

    /// Nil when the framework or one of the functions is missing.
    static func load() -> Self? {
        guard
            let handle = dlopen(path, RTLD_LAZY),
            let getRect: GetRect = function("CoreDockGetRect", in: handle),
            let getAutoHideEnabled: GetAutoHideEnabled = function("CoreDockGetAutoHideEnabled", in: handle)
        else { return nil }

        return Self(getRect: getRect, getAutoHideEnabled: getAutoHideEnabled)
    }

    /// Where the Dock is now, as far as the app's copy knows.
    func placement() -> DockPlacement {
        var rect = CGRect.zero
        getRect(&rect)
        return DockPlacement(rect: rect, hidesAutomatically: getAutoHideEnabled() != 0)
    }

    private static func function<Function>(_ name: String, in handle: UnsafeMutableRawPointer) -> Function? {
        dlsym(handle, name).map { unsafeBitCast($0, to: Function.self) }
    }
}

/// Where the Dock is, as CoreDock reports it.
struct DockPlacement: Equatable {
    /// The Dock's area, tiles and margins included, in display coordinates: from the top left of
    /// the main display, y downwards. Its glass sits inside it (see `DockGeometry`). Empty while
    /// the Dock does not run.
    let rect: CGRect
    /// Whether the Dock hides until the pointer reaches its edge of the screen.
    let hidesAutomatically: Bool
}
