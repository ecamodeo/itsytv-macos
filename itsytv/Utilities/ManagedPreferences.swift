import Foundation

/// Preferences supplied by device management (Jamf).
///
/// A configuration profile targeting this app's preference domain
/// (`com.pastapeddler.itsytv`) can pre-seed favourites by supplying a
/// `pinnedDevices` array of device names:
///
///     <key>pinnedDevices</key>
///     <array>
///         <string>Room 214 Apple TV</string>
///         <string>Library Apple TV</string>
///     </array>
///
/// Managed pins merge with the user's own pins and cannot be removed from the
/// UI. Note that user pins are stored under a *different* key
/// (`userPinnedDevices`): a key delivered by a profile is forced and cannot be
/// written back, so the two must not share a key.
///
/// School-specific. Not part of the upstream search/favourites feature.
enum ManagedPreferences {

    private static let pinnedDevicesKey = "pinnedDevices"

    static var userDefaults: UserDefaults = .standard

    /// Device names pinned by configuration profile. Empty when unmanaged.
    static func pinnedDeviceNames() -> [String] {
        userDefaults.stringArray(forKey: pinnedDevicesKey) ?? []
    }

    /// Whether a pin is administrator-supplied, and therefore not removable.
    static func isManaged(_ name: String) -> Bool {
        pinnedDeviceNames().contains(name)
    }
}
