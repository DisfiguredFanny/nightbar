import CoreFoundation

/// The SkyLight functions Nightbar uses, looked up by name at run time.
///
/// SkyLight is the private framework behind the window server. If a future macOS removes a
/// function, `load` returns nil and its users fall back to public API.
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

    /// Asks for the Spaces a window is on, whether they are shown or not.
    static let allSpacesMask: Int32 = 0x7
    static let spaceCreatedEvent: UInt32 = 1327
    static let spaceDestroyedEvent: UInt32 = 1328

    private static let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"

    /// Nightbar's connection to the window server.
    let connection: ConnectionID
    let copyManagedDisplaySpaces: CopyManagedDisplaySpaces
    let copySpacesForWindows: CopySpacesForWindows
    let addWindowsToSpaces: AddWindowsToSpaces
    let registerNotifyProc: RegisterNotifyProc

    /// Nil when the framework or one of the functions is missing.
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
            registerNotifyProc: registerNotifyProc
        )
    }

    private static func function<Function>(_ name: String, in handle: UnsafeMutableRawPointer) -> Function? {
        dlsym(handle, name).map { unsafeBitCast($0, to: Function.self) }
    }
}
