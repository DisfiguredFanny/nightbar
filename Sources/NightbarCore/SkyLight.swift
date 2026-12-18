import CoreFoundation

/// The SkyLight functions Nightbar uses, looked up by name at run time.
///
/// SkyLight is the private framework behind the window server. If a future macOS removes a
/// function, `load` returns nil and Nightbar talks to the window server through public API (see
/// `WindowServerFactory`).
struct SkyLight {
    typealias ConnectionID = Int32
    typealias NotifyProc =
        @convention(c) (
            UInt32, UnsafeMutableRawPointer?, Int, UnsafeMutableRawPointer?, Int32
        ) -> Void
    typealias MainConnectionID = @convention(c) () -> ConnectionID
    typealias CopyManagedDisplaySpaces = @convention(c) (ConnectionID) -> Unmanaged<CFArray>?
    typealias CopySpacesForWindows = @convention(c) (ConnectionID, Int32, CFArray) -> Unmanaged<CFArray>?
    typealias AddWindowsToSpaces = @convention(c) (ConnectionID, CFArray, CFArray) -> Void
    typealias RegisterNotifyProc = @convention(c) (ConnectionID, NotifyProc, UInt32, UnsafeMutableRawPointer?) -> Int32
    typealias RequestNotificationsForWindows = @convention(c) (ConnectionID, UnsafePointer<UInt32>, Int32) -> Int32

    /// Asks for the Spaces a window is on, whether they are shown or not.
    static let allSpacesMask: Int32 = 0x7
    static let spaceCreatedEvent: UInt32 = 1327
    static let spaceDestroyedEvent: UInt32 = 1328
    /// A window asked about with `requestNotificationsForWindows` moved. The event data is its
    /// window ID, as for the two events below.
    static let windowMovedEvent: UInt32 = 806
    /// A window asked about became visible.
    static let windowShownEvent: UInt32 = 815
    /// A window asked about became invisible.
    static let windowHiddenEvent: UInt32 = 816

    private static let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"

    /// Nightbar's connection to the window server.
    let connection: ConnectionID
    let copyManagedDisplaySpaces: CopyManagedDisplaySpaces
    let copySpacesForWindows: CopySpacesForWindows
    let addWindowsToSpaces: AddWindowsToSpaces
    let registerNotifyProc: RegisterNotifyProc
    /// Asks for the window events above for the given windows. Nil when missing: Spaces work
    /// without it.
    let requestNotificationsForWindows: RequestNotificationsForWindows?

    /// Nil when the framework or one of the functions is missing, except the optional one.
    static func load() -> Self? {
        guard
            let handle = dlopen(path, RTLD_LAZY),
            let mainConnectionID: MainConnectionID = function("SLSMainConnectionID", in: handle),
            let copyManagedDisplaySpaces: CopyManagedDisplaySpaces = function(
                "SLSCopyManagedDisplaySpaces", in: handle),
            let copySpacesForWindows: CopySpacesForWindows = function("SLSCopySpacesForWindows", in: handle),
            let addWindowsToSpaces: AddWindowsToSpaces = function("SLSAddWindowsToSpaces", in: handle),
            let registerNotifyProc: RegisterNotifyProc = function("SLSRegisterConnectionNotifyProc", in: handle)
        else { return nil }

        return Self(
            connection: mainConnectionID(),
            copyManagedDisplaySpaces: copyManagedDisplaySpaces,
            copySpacesForWindows: copySpacesForWindows,
            addWindowsToSpaces: addWindowsToSpaces,
            registerNotifyProc: registerNotifyProc,
            requestNotificationsForWindows: function("SLSRequestNotificationsForWindows", in: handle)
        )
    }

    private static func function<Function>(_ name: String, in handle: UnsafeMutableRawPointer) -> Function? {
        dlsym(handle, name).map { unsafeBitCast($0, to: Function.self) }
    }
}
